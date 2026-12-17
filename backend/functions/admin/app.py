"""Operator & Admin Lambda: /v1/operator/* endpoints."""

import json
import os
from datetime import datetime, timezone
from typing import Any

import boto3
from boto3.dynamodb.conditions import Attr, Key

from wh_common.auth import get_jwt_claims, get_user_groups
from wh_common.config import get_env, get_float_env
from wh_common.db import events_table, parties_table, tickets_table, to_ddb
from wh_common.events import append_event, utc_now_iso
from wh_common.geo import encode_geohash
from wh_common.logging_utils import get_logger, log_event
from wh_common.models import TicketStatus, error_response, is_valid_transition, json_response

import utils.transport
import utils.session
logger = get_logger(__name__)


def _parse_body(event: dict[str, Any]) -> dict[str, Any]:
    raw = event.get("body") or "{}"
    return raw if isinstance(raw, dict) else json.loads(raw)


def _require_operator(claims: dict[str, Any]) -> dict[str, Any] | None:
    groups = get_user_groups(claims)
    if not (groups & {"operator", "admin"}):
        return error_response(403, "FORBIDDEN", "Operator role required")
    return None


def _handle_queue(claims: dict[str, Any]) -> dict[str, Any]:
    tbl = tickets_table()
    all_items = tbl.scan(Limit=200).get("Items", [])
    buckets: dict[str, list[dict[str, Any]]] = {
        "life_threatening": [],
        "needs_details": [],
        "unclear": [],
        "escalated": [],
        "unmatched_recordings": [],
        "claimed_no_progress": [],
    }
    for it in all_items:
        st = it.get("status")
        if it.get("urgency") == "LIFE_THREATENING" and st not in (TicketStatus.RESOLVED.value, TicketStatus.CANCELLED.value, TicketStatus.CLOSED_NO_MATCH.value):
            buckets["life_threatening"].append(it)
        if st == TicketStatus.NEEDS_DETAILS.value:
            buckets["needs_details"].append(it)
        elif st == TicketStatus.UNCLEAR.value:
            buckets["unclear"].append(it)
        elif st == TicketStatus.ESCALATED.value:
            buckets["escalated"].append(it)
        if it.get("unmatched_recording"):
            buckets["unmatched_recordings"].append(it)
        if it.get("claimed_no_progress"):
            buckets["claimed_no_progress"].append(it)
    return json_response(200, {"buckets": buckets})


def _handle_get_ticket(event: dict[str, Any]) -> dict[str, Any]:
    tid = (event.get("pathParameters") or {}).get("id")
    item = tickets_table().get_item(Key={"ticket_id": tid}).get("Item")
    if not item:
        return error_response(404, "NOT_FOUND", "Ticket not found")
    evts = events_table().query(KeyConditionExpression=Key("ticket_id").eq(tid)).get("Items", [])
    return json_response(200, {"ticket": item, "events": evts})


def _handle_patch_ticket(event: dict[str, Any], actor: str) -> dict[str, Any]:
    tid = (event.get("pathParameters") or {}).get("id")
    body = _parse_body(event)
    tbl = tickets_table()
    item = tbl.get_item(Key={"ticket_id": tid}).get("Item")
    if not item:
        return error_response(404, "NOT_FOUND", "Ticket not found")

    editable = ("intent", "need_type", "location_text", "people_count", "urgency", "caller_display_name", "lat", "lon")
    clauses = ["updated_at = :u"]
    vals: dict[str, Any] = {":u": utc_now_iso()}
    changed = []
    for k in editable:
        if k in body:
            clauses.append(f"{k} = :{k}")
            vals[f":{k}"] = body[k]
            changed.append(k)
    if "lat" in body and "lon" in body:
        lat, lon = float(body["lat"]), float(body["lon"])
        clauses.extend(["geohash5 = :gh5", "geohash7 = :gh7"])
        vals[":gh5"] = encode_geohash(lat, lon, 5)
        vals[":gh7"] = encode_geohash(lat, lon, 7)

    tbl.update_item(Key={"ticket_id": tid}, UpdateExpression="SET " + ", ".join(clauses), ExpressionAttributeValues=to_ddb(vals))
    append_event(tid, "OPERATOR_EDIT", actor=actor, payload={"fields": changed})
    return json_response(200, {"ticket_id": tid, "updated": changed})


def _handle_start_matching(event: dict[str, Any], actor: str) -> dict[str, Any]:
    tid = (event.get("pathParameters") or {}).get("id")
    body = _parse_body(event)
    tbl = tickets_table()
    item = tbl.get_item(Key={"ticket_id": tid}).get("Item")
    if not item:
        return error_response(404, "NOT_FOUND", "Ticket not found")
    current = item["status"]
    if current != TicketStatus.TRIAGED.value:
        if not is_valid_transition(current, TicketStatus.TRIAGED.value):
            return error_response(409, "ILLEGAL_TRANSITION", f"Cannot start matching from {current}")
    sm_arn = get_env("STATE_MACHINE_ARN")
    scale = float(body.get("sla_scale") or get_float_env("SLA_SCALE_DEFAULT", 1.0))
    sfn = boto3.client("stepfunctions", region_name=get_env("AWS_REGION", "ap-south-1"))
    ex = sfn.start_execution(stateMachineArn=sm_arn, input=json.dumps({"ticket_id": tid, "sla_scale": scale}))
    tbl.update_item(
        Key={"ticket_id": tid},
        UpdateExpression="SET #s = :s, execution_arn = :ea, updated_at = :u",
        ExpressionAttributeNames={"#s": "status"},
        ExpressionAttributeValues={":s": TicketStatus.MATCHING.value, ":ea": ex["executionArn"], ":u": utc_now_iso()},
    )
    append_event(tid, "MATCHING_STARTED", actor=actor, from_status=current, to_status=TicketStatus.MATCHING.value)
    return json_response(200, {"ticket_id": tid, "execution_arn": ex["executionArn"]})


def _handle_consent(event: dict[str, Any], actor: str) -> dict[str, Any]:
    tid = (event.get("pathParameters") or {}).get("id")
    body = _parse_body(event)
    consent = bool(body.get("consent_recorded", True))
    tickets_table().update_item(
        Key={"ticket_id": tid},
        UpdateExpression="SET consent_recorded = :c, updated_at = :u",
        ExpressionAttributeValues={":c": consent, ":u": utc_now_iso()},
    )
    append_event(tid, "CONSENT_UPDATED", actor=actor, payload={"consent_recorded": consent})
    return json_response(200, {"ticket_id": tid, "consent_recorded": consent})


def _handle_close_no_match(event: dict[str, Any], actor: str) -> dict[str, Any]:
    tid = (event.get("pathParameters") or {}).get("id")
    tbl = tickets_table()
    item = tbl.get_item(Key={"ticket_id": tid}).get("Item")
    if not item:
        return error_response(404, "NOT_FOUND", "Ticket not found")
    current = item["status"]
    if not is_valid_transition(current, TicketStatus.CLOSED_NO_MATCH.value):
        return error_response(409, "ILLEGAL_TRANSITION", f"Cannot close no-match from {current}")
    tbl.update_item(
        Key={"ticket_id": tid},
        UpdateExpression="SET #s = :s, outcome = :o, resolved_at = :u, updated_at = :u",
        ExpressionAttributeNames={"#s": "status"},
        ExpressionAttributeValues={":s": TicketStatus.CLOSED_NO_MATCH.value, ":o": "NO_MATCH", ":u": utc_now_iso()},
    )
    append_event(tid, "CLOSED_NO_MATCH", actor=actor, from_status=current, to_status=TicketStatus.CLOSED_NO_MATCH.value)
    purge_sm = os.environ.get("PURGE_STATE_MACHINE_ARN", "")
    if purge_sm:
        delay = int(os.environ.get("PURGE_DELAY_SECONDS", "30"))
        boto3.client("stepfunctions", region_name=get_env("AWS_REGION", "ap-south-1")).start_execution(
            stateMachineArn=purge_sm,
            input=json.dumps({"ticket_id": tid, "delay_seconds": delay}),
        )
    return json_response(200, {"ticket_id": tid, "status": TicketStatus.CLOSED_NO_MATCH.value})


def _handle_list_parties(event: dict[str, Any]) -> dict[str, Any]:
    status = (event.get("queryStringParameters") or {}).get("status", "PENDING")
    items = parties_table().scan(FilterExpression=Attr("verification_status").eq(status)).get("Items", [])
    return json_response(200, {"parties": items})


def _handle_party_decision(event: dict[str, Any], approve: bool, actor: str) -> dict[str, Any]:
    pid = (event.get("pathParameters") or {}).get("id")
    p_tbl = parties_table()
    party = p_tbl.get_item(Key={"party_id": pid}).get("Item")
    if not party:
        return error_response(404, "NOT_FOUND", "Party not found")
    new_status = "APPROVED" if approve else "REJECTED"
    p_tbl.update_item(
        Key={"party_id": pid},
        UpdateExpression="SET verification_status = :vs",
        ExpressionAttributeValues={":vs": new_status},
    )
    if approve and party.get("email") and get_env("USER_POOL_ID"):
        try:
            cognito = boto3.client("cognito-idp", region_name=get_env("AWS_REGION", "ap-south-1"))
            cognito.admin_add_user_to_group(
                UserPoolId=get_env("USER_POOL_ID"),
                Username=party["email"],
                GroupName="ngo",
            )
        except Exception as exc:
            log_event(logger, "Cognito group add warning", party_id=pid, error=type(exc).__name__)
    return json_response(200, {"party_id": pid, "verification_status": new_status})


def _handle_attach_recording(event: dict[str, Any], actor: str) -> dict[str, Any]:
    tid = (event.get("pathParameters") or {}).get("id")
    body = _parse_body(event)
    audio_key = (body.get("audio_key") or "").strip()
    if not audio_key:
        return error_response(400, "VALIDATION_ERROR", "audio_key is required")
    tbl = tickets_table()
    item = tbl.get_item(Key={"ticket_id": tid}).get("Item")
    if not item:
        return error_response(404, "NOT_FOUND", "Ticket not found")

    bucket = get_env("AUDIO_BUCKET")
    transcribe = boto3.client("transcribe", region_name=get_env("AWS_REGION", "ap-south-1"))
    ext = os.path.splitext(audio_key.lower())[1].lstrip(".") or "mp3"
    job_name = f"wh-{tid}-{int(datetime.now(timezone.utc).timestamp())}"
    transcribe.start_transcription_job(
        TranscriptionJobName=job_name,
        Media={"MediaFileUri": f"s3://{bucket}/{audio_key}"},
        MediaFormat=ext if ext in ("mp3", "wav", "mp4", "m4a", "ogg", "webm", "amr", "flac") else "mp3",
        IdentifyLanguage=True,
        LanguageOptions=["hi-IN", "en-IN"],
        OutputBucketName=bucket,
        OutputKey=f"transcripts/{tid}.json",
    )
    tbl.update_item(
        Key={"ticket_id": tid},
        UpdateExpression="SET #s = :s, audio_key = :ak, unmatched_recording = :f, updated_at = :u",
        ExpressionAttributeNames={"#s": "status"},
        ExpressionAttributeValues={":s": TicketStatus.EXTRACTING.value, ":ak": audio_key, ":f": False, ":u": utc_now_iso()},
    )
    append_event(tid, "RECORDING_ATTACHED", actor=actor, to_status=TicketStatus.EXTRACTING.value, payload={"job_name": job_name})
    return json_response(200, {"ticket_id": tid, "job_name": job_name, "status": TicketStatus.EXTRACTING.value})


def lambda_handler(event: dict[str, Any], context: Any) -> dict[str, Any]:
    claims = get_jwt_claims(event)
    err = _require_operator(claims)
    if err:
        return err
    actor = f"operator:{claims.get('sub', 'unknown')}"
    route = event.get("routeKey", "")

    if route == "GET /v1/operator/queue":
        return _handle_queue(claims)
    if route == "GET /v1/operator/tickets/{id}":
        return _handle_get_ticket(event)
    if route == "PATCH /v1/operator/tickets/{id}":
        return _handle_patch_ticket(event, actor)
    if route == "POST /v1/operator/tickets/{id}/start-matching":
        return _handle_start_matching(event, actor)
    if route == "POST /v1/operator/tickets/{id}/consent":
        return _handle_consent(event, actor)
    if route == "POST /v1/operator/tickets/{id}/close-no-match":
        return _handle_close_no_match(event, actor)
    if route == "POST /v1/operator/tickets/{id}/note":
        tid = (event.get("pathParameters") or {}).get("id")
        note = (_parse_body(event).get("note") or "")[:300]
        append_event(tid, "OPERATOR_NOTE", actor=actor, payload={"note": note})
        return json_response(200, {"ticket_id": tid, "noted": True})
    if route == "POST /v1/operator/tickets/{id}/attach-recording":
        return _handle_attach_recording(event, actor)
    if route == "GET /v1/operator/parties":
        return _handle_list_parties(event)
    if route == "POST /v1/operator/parties/{id}/approve":
        return _handle_party_decision(event, True, actor)
    if route == "POST /v1/operator/parties/{id}/reject":
        return _handle_party_decision(event, False, actor)
    return error_response(404, "NOT_FOUND", f"Unsupported route: {route}")
