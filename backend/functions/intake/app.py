"""Intake Lambda: missed-call webhook, public guest ticket create, status, confirm, cancel."""

import json
import os
from datetime import datetime, timedelta, timezone
from typing import Any

import boto3
from botocore.config import Config
from boto3.dynamodb.conditions import Key
from jsonschema import ValidationError, validate

from wh_common.auth import verify_phone_bridge_api_key
from wh_common.config import get_env, get_ssm_parameter
from wh_common.db import parties_table, tickets_table, to_ddb
from wh_common.events import append_event, utc_now_iso
from wh_common.geo import encode_geohash
from wh_common.ids import (
    generate_tracking_token,
    generate_ulid,
    hash_phone,
    normalize_phone_e164,
    verify_token,
)
from wh_common.logging_utils import get_logger, log_event
from wh_common.models import (
    Channel,
    TicketStatus,
    error_response,
    is_valid_transition,
    json_response,
)
from wh_common.schemas import (
    AUDIO_URL_REQUEST_SCHEMA,
    CANCEL_TICKET_SCHEMA,
    CONFIRM_TICKET_SCHEMA,
    MISSED_CALL_SCHEMA,
    PUBLIC_TICKET_CREATE_SCHEMA,
)

logger = get_logger(__name__)

_STATUS_MESSAGES = {
    TicketStatus.NEEDS_DETAILS.value: "We received your missed call. An operator will call you back shortly.",
    TicketStatus.EXTRACTING.value: "We received your request and are reviewing the details.",
    TicketStatus.UNCLEAR.value: "An operator is reviewing your request and may contact you for details.",
    TicketStatus.TRIAGED.value: "Your request is ready and we are finding nearby NGOs.",
    TicketStatus.MATCHING.value: "Looking for nearby verified NGOs to help.",
    TicketStatus.NOTIFIED.value: "Nearby verified NGOs have been notified.",
    TicketStatus.CLAIMED.value: "An NGO has accepted your request and is arranging help.",
    TicketStatus.ARRANGED.value: "Help has been arranged by the NGO.",
    TicketStatus.RESOLVED.value: "This request has been marked as completed.",
    TicketStatus.ESCALATED.value: "No NGO has claimed yet; a human operator is following up.",
    TicketStatus.CLOSED_NO_MATCH.value: "Sorry, no nearby NGO was available to take this request.",
    TicketStatus.CANCELLED.value: "This request has been cancelled.",
}


def _parse_body(event: dict[str, Any]) -> dict[str, Any]:
    raw = event.get("body") or "{}"
    if isinstance(raw, dict):
        return raw
    return json.loads(raw)


def _get_salt() -> str:
    param_name = get_env("PHONE_HASH_SALT_PARAM")
    return get_ssm_parameter(param_name, with_decryption=True)


def _handle_missed_call(event: dict[str, Any]) -> dict[str, Any]:
    if not verify_phone_bridge_api_key(event.get("headers")):
        return error_response(401, "UNAUTHORIZED", "Invalid or missing API key")

    try:
        body = _parse_body(event)
        validate(instance=body, schema=MISSED_CALL_SCHEMA)
        e164 = normalize_phone_e164(body["caller_number"])
    except (json.JSONDecodeError, ValidationError, ValueError) as exc:
        return error_response(400, "VALIDATION_ERROR", str(exc))

    salt = _get_salt()
    c_hash = hash_phone(e164, salt)
    cutoff = (datetime.now(timezone.utc) - timedelta(minutes=10)).strftime("%Y-%m-%dT%H:%M:%SZ")

    tbl = tickets_table()
    recent = tbl.query(
        IndexName="caller-created",
        KeyConditionExpression=Key("caller_hash").eq(c_hash) & Key("created_at").gte(cutoff),
        ScanIndexForward=False,
        Limit=1,
    ).get("Items", [])

    if recent:
        existing = recent[0]
        append_event(
            existing["ticket_id"],
            "MISSED_CALL_DEDUPED",
            actor="phone_bridge",
            payload={"device_id": body["device_id"], "occurred_at": body["occurred_at"]},
        )
        log_event(logger, "Missed call deduped", ticket_id=existing["ticket_id"])
        return json_response(
            200,
            {
                "ticket_id": existing["ticket_id"],
                "status": existing["status"],
                "deduped": True,
            },
        )

    now = utc_now_iso()
    ticket_id = generate_ulid()
    item = {
        "ticket_id": ticket_id,
        "status": TicketStatus.NEEDS_DETAILS.value,
        "channel": Channel.MISSED_CALL.value,
        "caller_phone": e164,
        "caller_hash": c_hash,
        "consent_recorded": False,
        "created_at": now,
        "updated_at": now,
        "demo": False,
    }
    tbl.put_item(Item=to_ddb(item))
    append_event(
        ticket_id,
        "TICKET_CREATED",
        actor="phone_bridge",
        to_status=TicketStatus.NEEDS_DETAILS.value,
        payload={"channel": Channel.MISSED_CALL.value, "device_id": body["device_id"]},
    )
    log_event(logger, "Missed-call ticket created", ticket_id=ticket_id)
    return json_response(
        201,
        {
            "ticket_id": ticket_id,
            "status": TicketStatus.NEEDS_DETAILS.value,
            "deduped": False,
        },
    )


def _handle_public_create(event: dict[str, Any]) -> dict[str, Any]:
    try:
        body = _parse_body(event)
        validate(instance=body, schema=PUBLIC_TICKET_CREATE_SCHEMA)
        e164 = normalize_phone_e164(body["phone"]) if body.get("phone") else None
    except (json.JSONDecodeError, ValidationError, ValueError) as exc:
        return error_response(400, "VALIDATION_ERROR", str(exc))

    tbl = tickets_table()
    c_hash = None
    if e164:
        c_hash = hash_phone(e164, _get_salt())
        hour_ago = (datetime.now(timezone.utc) - timedelta(hours=1)).strftime("%Y-%m-%dT%H:%M:%SZ")
        recent_count = tbl.query(
            IndexName="caller-created",
            KeyConditionExpression=Key("caller_hash").eq(c_hash) & Key("created_at").gte(hour_ago),
            Select="COUNT",
        ).get("Count", 0)
        if recent_count >= 3:
            return error_response(429, "RATE_LIMITED", "Too many requests from this phone number. Please try later.")

    raw_token, token_hash = generate_tracking_token()
    now = utc_now_iso()
    ticket_id = generate_ulid()
    has_text = bool(body.get("text") or body.get("keywords"))
    channel = Channel.APP_TEXT.value if has_text else Channel.APP_VOICE.value

    item: dict[str, Any] = {
        "ticket_id": ticket_id,
        "status": TicketStatus.EXTRACTING.value,
        "channel": channel,
        "tracking_token_hash": token_hash,
        "consent_recorded": False,
        "created_at": now,
        "updated_at": now,
        "demo": False,
    }
    if body.get("intent_hint"):
        item["intent"] = body["intent_hint"]
    if body.get("text"):
        item["raw_text"] = body["text"]
    if body.get("keywords"):
        item["keywords"] = body["keywords"]
    if body.get("location_text"):
        item["location_text"] = body["location_text"]
    if body.get("lat") is not None and body.get("lon") is not None:
        lat = float(body["lat"])
        lon = float(body["lon"])
        item["lat"] = lat
        item["lon"] = lon
        item["geohash5"] = encode_geohash(lat, lon, 5)
        item["geohash7"] = encode_geohash(lat, lon, 7)
    if e164 and c_hash:
        item["caller_phone"] = e164
        item["caller_hash"] = c_hash
    if body.get("display_name"):
        item["caller_display_name"] = body["display_name"]
    if body.get("language"):
        item["language"] = body["language"]

    tbl.put_item(Item=to_ddb(item))
    append_event(
        ticket_id,
        "TICKET_CREATED",
        actor="guest",
        to_status=TicketStatus.EXTRACTING.value,
        payload={"channel": channel},
    )

    extract_fn = os.environ.get("EXTRACT_FUNCTION_NAME", "")
    if has_text and extract_fn:
        boto3.client("lambda").invoke(
            FunctionName=extract_fn,
            InvocationType="Event",
            Payload=json.dumps({"ticket_id": ticket_id}).encode("utf-8"),
        )

    log_event(logger, "Public ticket created", ticket_id=ticket_id, channel=channel)
    return json_response(
        201,
        {
            "ticket_id": ticket_id,
            "tracking_token": raw_token,
            "status": TicketStatus.EXTRACTING.value,
        },
    )


def _handle_public_status(event: dict[str, Any]) -> dict[str, Any]:
    ticket_id = (event.get("pathParameters") or {}).get("id")
    token = (event.get("queryStringParameters") or {}).get("token", "")
    if not ticket_id:
        return error_response(400, "VALIDATION_ERROR", "Missing ticket id")

    item = tickets_table().get_item(Key={"ticket_id": ticket_id}).get("Item")
    if not item:
        return error_response(404, "NOT_FOUND", "Ticket not found")
    if not verify_token(token, item.get("tracking_token_hash", "")):
        return error_response(403, "FORBIDDEN", "Invalid tracking token")

    helper_name = None
    helper_phone = item.get("helper_phone")
    if item.get("claimed_by_party_id"):
        party = parties_table().get_item(Key={"party_id": item["claimed_by_party_id"]}).get("Item")
        if party:
            helper_name = party.get("name")
            if not helper_phone:
                helper_phone = party.get("phone")

    status = item["status"]
    return json_response(
        200,
        {
            "ticket_id": ticket_id,
            "status": status,
            "message": _STATUS_MESSAGES.get(status, "Request is being processed."),
            "helper_name": helper_name,
            "helper_phone": helper_phone,
            "show_112_notice": item.get("urgency") == "LIFE_THREATENING",
            "recipient_confirmed": item.get("recipient_confirmed"),
            "created_at": item.get("created_at"),
            "updated_at": item.get("updated_at"),
            "demo": bool(item.get("demo", False)),
        },
    )


def _handle_public_confirm(event: dict[str, Any]) -> dict[str, Any]:
    ticket_id = (event.get("pathParameters") or {}).get("id")
    try:
        body = _parse_body(event)
        validate(instance=body, schema=CONFIRM_TICKET_SCHEMA)
    except (json.JSONDecodeError, ValidationError) as exc:
        return error_response(400, "VALIDATION_ERROR", str(exc))

    tbl = tickets_table()
    item = tbl.get_item(Key={"ticket_id": ticket_id}).get("Item")
    if not item:
        return error_response(404, "NOT_FOUND", "Ticket not found")
    if not verify_token(body["tracking_token"], item.get("tracking_token_hash", "")):
        return error_response(403, "FORBIDDEN", "Invalid tracking token")

    now = utc_now_iso()
    tbl.update_item(
        Key={"ticket_id": ticket_id},
        UpdateExpression="SET recipient_confirmed = :rc, updated_at = :u",
        ExpressionAttributeValues={":rc": body["helped"], ":u": now},
    )
    append_event(
        ticket_id,
        "RECIPIENT_CONFIRMED",
        actor="guest",
        payload={"helped": body["helped"]},
    )
    return json_response(200, {"ticket_id": ticket_id, "recipient_confirmed": body["helped"]})


def _schedule_purge(ticket_id: str) -> None:
    sm_arn = os.environ.get("PURGE_STATE_MACHINE_ARN", "")
    if not sm_arn:
        return
    delay = int(os.environ.get("PURGE_DELAY_SECONDS", "30"))
    boto3.client("stepfunctions", region_name=get_env("AWS_REGION", "ap-south-1")).start_execution(
        stateMachineArn=sm_arn,
        input=json.dumps({"ticket_id": ticket_id, "delay_seconds": delay}),
    )


def _handle_public_cancel(event: dict[str, Any]) -> dict[str, Any]:
    ticket_id = (event.get("pathParameters") or {}).get("id")
    try:
        body = _parse_body(event)
        validate(instance=body, schema=CANCEL_TICKET_SCHEMA)
    except (json.JSONDecodeError, ValidationError) as exc:
        return error_response(400, "VALIDATION_ERROR", str(exc))

    tbl = tickets_table()
    item = tbl.get_item(Key={"ticket_id": ticket_id}).get("Item")
    if not item:
        return error_response(404, "NOT_FOUND", "Ticket not found")
    if not verify_token(body["tracking_token"], item.get("tracking_token_hash", "")):
        return error_response(403, "FORBIDDEN", "Invalid tracking token")

    current_status = item["status"]
    if not is_valid_transition(current_status, TicketStatus.CANCELLED.value):
        return error_response(
            409,
            "ILLEGAL_TRANSITION",
            f"Cannot cancel ticket in status {current_status}",
        )

    now = utc_now_iso()
    tbl.update_item(
        Key={"ticket_id": ticket_id},
        UpdateExpression="SET #s = :s, updated_at = :u",
        ExpressionAttributeNames={"#s": "status"},
        ExpressionAttributeValues={":s": TicketStatus.CANCELLED.value, ":u": now},
    )
    append_event(
        ticket_id,
        "TICKET_CANCELLED",
        actor="guest",
        from_status=current_status,
        to_status=TicketStatus.CANCELLED.value,
    )
    _schedule_purge(ticket_id)
    return json_response(200, {"ticket_id": ticket_id, "status": TicketStatus.CANCELLED.value})


def _handle_public_audio_url(event: dict[str, Any]) -> dict[str, Any]:
    ticket_id = (event.get("pathParameters") or {}).get("id")
    try:
        body = _parse_body(event)
        validate(instance=body, schema=AUDIO_URL_REQUEST_SCHEMA)
    except (json.JSONDecodeError, ValidationError) as exc:
        return error_response(400, "VALIDATION_ERROR", str(exc))

    item = tickets_table().get_item(Key={"ticket_id": ticket_id}).get("Item")
    if not item:
        return error_response(404, "NOT_FOUND", "Ticket not found")
    if not verify_token(body["tracking_token"], item.get("tracking_token_hash", "")):
        return error_response(403, "FORBIDDEN", "Invalid tracking token")

    ctype = body["content_type"]
    ext = ctype.split("/")[-1].replace("mpeg", "mp3")
    key = f"uploads/{ticket_id}/audio.{ext}"
    bucket = get_env("AUDIO_BUCKET")
    region = get_env("AWS_REGION", "ap-south-1")
    s3 = boto3.client(
        "s3",
        region_name=region,
        endpoint_url=f"https://s3.{region}.amazonaws.com",
        config=Config(signature_version="s3v4", s3={"addressing_style": "virtual"}),
    )
    upload_url = s3.generate_presigned_url(
        "put_object",
        Params={"Bucket": bucket, "Key": key, "ContentType": ctype},
        ExpiresIn=300,
    )
    return json_response(200, {"upload_url": upload_url, "key": key, "expires_in": 300})


def _handle_exotel_hook(event: dict[str, Any]) -> dict[str, Any]:
    """Handle Exotel Passthru / Voicemail webhook (GET query or POST form/JSON)."""
    import urllib.parse
    import urllib.request

    params: dict[str, str] = {}
    for k, v in (event.get("queryStringParameters") or {}).items():
        if v is not None:
            params[str(k)] = str(v)

    raw_body = event.get("body") or ""
    if raw_body:
        if event.get("isBase64Encoded"):
            import base64

            raw_body = base64.b64decode(raw_body).decode("utf-8", errors="replace")
        if raw_body.strip().startswith("{"):
            try:
                parsed = json.loads(raw_body)
                if isinstance(parsed, dict):
                    for k, v in parsed.items():
                        if v is not None:
                            params[str(k)] = str(v)
            except Exception:
                pass
        else:
            for k, vals in urllib.parse.parse_qs(raw_body).items():
                if vals:
                    params[str(k)] = str(vals[0])

    raw_from = (params.get("From") or params.get("CallFrom") or "").strip()
    call_sid = (params.get("CallSid") or "").strip()
    recording_url = (params.get("RecordingUrl") or "").strip()

    try:
        phone = normalize_phone_e164(raw_from) if raw_from else ""
    except ValueError:
        phone = raw_from[:20]

    salt = get_ssm_parameter(get_env("PHONE_HASH_SALT_PARAM"))
    caller_hash = hash_phone(phone, salt) if phone else f"exotel_{generate_ulid()}"
    ticket_id = generate_ulid()
    raw_token, token_hash = generate_tracking_token()
    now = utc_now_iso()

    audio_uploaded = False
    audio_key = None
    if recording_url:
        import base64
        import time

        headers = {"User-Agent": "WinterHelpline/1.0"}
        try:
            exo_key = get_ssm_parameter(get_env("EXOTEL_API_KEY_PARAM", "/winter-helpline/dev/exotel_api_key"))
            exo_tok = get_ssm_parameter(get_env("EXOTEL_API_TOKEN_PARAM", "/winter-helpline/dev/exotel_api_token"))
            if exo_key and exo_tok:
                creds = base64.b64encode(f"{exo_key}:{exo_tok}".encode("utf-8")).decode("ascii")
                headers["Authorization"] = f"Basic {creds}"
        except Exception as exc:
            log_event(logger, "Exotel SSM creds unavailable", ticket_id=ticket_id, error=str(exc)[:120])

        for attempt in range(3):
            try:
                req = urllib.request.Request(recording_url, headers=headers)
                with urllib.request.urlopen(req, timeout=10) as resp:
                    audio_bytes = resp.read()
                if audio_bytes:
                    ext = "wav" if ".wav" in recording_url.lower() else "mp3"
                    ctype = "audio/wav" if ext == "wav" else "audio/mpeg"
                    audio_key = f"uploads/{ticket_id}/audio.{ext}"
                    bucket = get_env("AUDIO_BUCKET")
                    s3 = boto3.client("s3", region_name=get_env("AWS_REGION", "ap-south-1"))
                    s3.put_object(Bucket=bucket, Key=audio_key, Body=audio_bytes, ContentType=ctype)
                    audio_uploaded = True
                    break
            except Exception as exc:
                if attempt < 2:
                    time.sleep(2)
                else:
                    log_event(logger, "Exotel recording download failed", ticket_id=ticket_id, error=str(exc)[:120])

    status = TicketStatus.EXTRACTING.value if audio_uploaded else TicketStatus.NEEDS_DETAILS.value
    item: dict[str, Any] = {
        "ticket_id": ticket_id,
        "status": status,
        "channel": Channel.MISSED_CALL.value,
        "intent": "UNKNOWN",
        "caller_phone": phone or None,
        "caller_phone_hash": caller_hash,
        "tracking_token_hash": token_hash,
        "exotel_call_sid": call_sid or None,
        "audio_s3_key": audio_key,
        "created_at": now,
        "updated_at": now,
        "sla_scale": 1.0,
        "demo": False,
    }
    tickets_table().put_item(Item=to_ddb(item))
    append_event(
        ticket_id,
        "CREATED",
        actor="exotel",
        to_status=status,
        payload={"channel": Channel.MISSED_CALL.value, "has_recording": audio_uploaded},
    )
    log_event(logger, "Exotel hook ticket created", ticket_id=ticket_id, has_recording=audio_uploaded)
    return json_response(200, {"ok": True, "ticket_id": ticket_id, "status": status})


def lambda_handler(event: dict[str, Any], context: Any) -> dict[str, Any]:
    route_key = event.get("routeKey", "")
    if route_key == "POST /v1/intake/missed-call":
        return _handle_missed_call(event)
    if route_key in ("GET /v1/hooks/exotel", "POST /v1/hooks/exotel"):
        return _handle_exotel_hook(event)
    if route_key == "POST /v1/public/tickets":
        return _handle_public_create(event)
    if route_key == "POST /v1/public/tickets/{id}/audio-url":
        return _handle_public_audio_url(event)
    if route_key == "GET /v1/public/tickets/{id}":
        return _handle_public_status(event)
    if route_key == "POST /v1/public/tickets/{id}/confirm":
        return _handle_public_confirm(event)
    if route_key == "POST /v1/public/tickets/{id}/cancel":
        return _handle_public_cancel(event)
    return error_response(404, "NOT_FOUND", f"Unsupported route: {route_key}")
