"""Claim & NGO/User Lambda: /v1/me*, /v1/ngo/applications, /v1/ngo/tickets*, atomic claim, status."""

import json
import os
from typing import Any

import boto3
from boto3.dynamodb.conditions import Attr, Key
from botocore.exceptions import ClientError

from wh_common.auth import get_jwt_claims, get_user_groups
from wh_common.db import parties_table, tickets_table, to_ddb
from wh_common.events import append_event, utc_now_iso
from wh_common.geo import encode_geohash, geohash_neighbors
from wh_common.ids import generate_ulid
from wh_common.logging_utils import get_logger, log_event, mask_phone
from wh_common.models import (
    TicketStatus,
    error_response,
    is_valid_transition,
    json_response,
)

logger = get_logger(__name__)


def _parse_body(event: dict[str, Any]) -> dict[str, Any]:
    raw = event.get("body") or "{}"
    return raw if isinstance(raw, dict) else json.loads(raw)


def _get_party_by_sub(sub: str) -> dict[str, Any] | None:
    items = parties_table().query(
        IndexName="sub",
        KeyConditionExpression=Key("cognito_sub").eq(sub),
        Limit=1,
    ).get("Items", [])
    return items[0] if items else None


def _require_approved_ngo(claims: dict[str, Any]) -> tuple[dict[str, Any] | None, dict[str, Any] | None]:
    groups = get_user_groups(claims)
    sub = claims.get("sub", "")
    party = _get_party_by_sub(sub)
    if "ngo" not in groups or not party or party.get("type") != "NGO" or party.get("verification_status") != "APPROVED":
        return None, error_response(403, "FORBIDDEN", "Approved NGO account required")
    return party, None


def _sanitize_ticket_for_ngo(ticket: dict[str, Any], is_claimer: bool) -> dict[str, Any]:
    out = {
        "ticket_id": ticket["ticket_id"],
        "status": ticket["status"],
        "channel": ticket.get("channel"),
        "intent": ticket.get("intent"),
        "need_type": ticket.get("need_type"),
        "urgency": ticket.get("urgency"),
        "location_text": ticket.get("location_text"),
        "people_count": ticket.get("people_count"),
        "summary_en": ticket.get("summary_en"),
        "sla_deadline": ticket.get("sla_deadline"),
        "created_at": ticket.get("created_at"),
        "updated_at": ticket.get("updated_at"),
        "demo": bool(ticket.get("demo", False)),
    }
    if is_claimer:
        out["caller_phone"] = ticket.get("caller_phone")
        out["caller_display_name"] = ticket.get("caller_display_name")
        out["lat"] = ticket.get("lat")
        out["lon"] = ticket.get("lon")
    else:
        out["caller_phone_masked"] = mask_phone(ticket.get("caller_phone"))
        if ticket.get("lat") is not None and ticket.get("lon") is not None:
            out["approx_lat"] = round(float(ticket["lat"]), 2)
            out["approx_lon"] = round(float(ticket["lon"]), 2)
    return out


def _handle_me(claims: dict[str, Any]) -> dict[str, Any]:
    sub = claims.get("sub", "")
    party = _get_party_by_sub(sub)
    return json_response(
        200,
        {
            "sub": sub,
            "email": claims.get("email"),
            "groups": sorted(get_user_groups(claims)),
            "party": party,
        },
    )


def _handle_register_device(event: dict[str, Any], claims: dict[str, Any]) -> dict[str, Any]:
    body = _parse_body(event)
    token = body.get("fcm_token", "").strip()
    if not token:
        return error_response(400, "VALIDATION_ERROR", "fcm_token is required")
    party = _get_party_by_sub(claims.get("sub", ""))
    if not party:
        return error_response(404, "NOT_FOUND", "No linked party profile found")
    tokens = list(dict.fromkeys((party.get("fcm_tokens") or []) + [token]))
    parties_table().update_item(
        Key={"party_id": party["party_id"]},
        UpdateExpression="SET fcm_tokens = :t",
        ExpressionAttributeValues={":t": tokens},
    )
    return json_response(200, {"registered": True, "count": len(tokens)})


def _handle_ngo_apply(event: dict[str, Any], claims: dict[str, Any]) -> dict[str, Any]:
    sub = claims.get("sub", "")
    if _get_party_by_sub(sub):
        return error_response(409, "CONFLICT", "Party application already exists for this user")
    body = _parse_body(event)
    name = (body.get("name") or "").strip()
    if not name:
        return error_response(400, "VALIDATION_ERROR", "NGO name is required")
    lat = float(body.get("lat", 30.9010))
    lon = float(body.get("lon", 75.8573))
    party_id = generate_ulid()
    now = utc_now_iso()
    item = {
        "party_id": party_id,
        "type": "NGO",
        "verification_status": "PENDING",
        "name": name,
        "org_registration_info": body.get("org_registration_info", ""),
        "contact_phone": body.get("contact_phone", ""),
        "email": claims.get("email", ""),
        "cognito_sub": sub,
        "lat": lat,
        "lon": lon,
        "geohash5": encode_geohash(lat, lon, 5),
        "service_radius_km": float(body.get("service_radius_km", 10.0)),
        "needs_served": body.get("needs_served") or ["SHELTER", "BLANKET", "FOOD"],
        "capacity_open_slots": int(body.get("capacity_open_slots", 5)),
        "available": True,
        "fcm_tokens": [],
        "score_components": {"n": 0, "insufficient_data": True},
        "created_at": now,
        "demo": False,
    }
    parties_table().put_item(Item=to_ddb(item))
    return json_response(201, {"party_id": party_id, "verification_status": "PENDING"})


def _handle_ngo_list_tickets(event: dict[str, Any], claims: dict[str, Any]) -> dict[str, Any]:
    party, err = _require_approved_ngo(claims)
    if err:
        return err
    scope = (event.get("queryStringParameters") or {}).get("scope", "nearby")
    tbl = tickets_table()
    if scope == "claimed":
        items = tbl.scan(FilterExpression=Attr("claimed_by_party_id").eq(party["party_id"])).get("Items", [])
        return json_response(200, {"tickets": [_sanitize_ticket_for_ngo(t, True) for t in items]})

    gh5 = party.get("geohash5")
    cells = geohash_neighbors(gh5, rings=2) if gh5 else []
    open_states = {TicketStatus.TRIAGED.value, TicketStatus.MATCHING.value, TicketStatus.NOTIFIED.value, TicketStatus.ESCALATED.value}
    results = []
    seen = set()
    for cell in cells:
        items = tbl.query(
            IndexName="geo5-created",
            KeyConditionExpression=Key("geohash5").eq(cell),
            ScanIndexForward=False,
            Limit=25,
        ).get("Items", [])
        for it in items:
            if it["ticket_id"] not in seen and it.get("status") in open_states:
                seen.add(it["ticket_id"])
                results.append(_sanitize_ticket_for_ngo(it, False))
    return json_response(200, {"tickets": results})


def _handle_ngo_get_ticket(event: dict[str, Any], claims: dict[str, Any]) -> dict[str, Any]:
    party, err = _require_approved_ngo(claims)
    if err:
        return err
    ticket_id = (event.get("pathParameters") or {}).get("id")
    item = tickets_table().get_item(Key={"ticket_id": ticket_id}).get("Item")
    if not item:
        return error_response(404, "NOT_FOUND", "Ticket not found")
    is_claimer = item.get("claimed_by_party_id") == party["party_id"]
    return json_response(200, _sanitize_ticket_for_ngo(item, is_claimer))


def _handle_ngo_claim(event: dict[str, Any], claims: dict[str, Any]) -> dict[str, Any]:
    party, err = _require_approved_ngo(claims)
    if err:
        return err
    ticket_id = (event.get("pathParameters") or {}).get("id")
    tbl = tickets_table()
    now = utc_now_iso()
    try:
        resp = tbl.update_item(
            Key={"ticket_id": ticket_id},
            UpdateExpression="SET claimed_by_party_id = :pid, claimed_at = :now, #s = :claimed, updated_at = :now",
            ConditionExpression="#s IN (:m, :n, :e) AND attribute_not_exists(claimed_by_party_id)",
            ExpressionAttributeNames={"#s": "status"},
            ExpressionAttributeValues={
                ":pid": party["party_id"],
                ":now": now,
                ":claimed": TicketStatus.CLAIMED.value,
                ":m": TicketStatus.MATCHING.value,
                ":n": TicketStatus.NOTIFIED.value,
                ":e": TicketStatus.ESCALATED.value,
            },
            ReturnValues="ALL_NEW",
        )
    except ClientError as exc:
        if exc.response["Error"]["Code"] == "ConditionalCheckFailedException":
            return error_response(409, "CONFLICT", "Ticket already claimed or not claimable")
        raise

    append_event(
        ticket_id,
        "CLAIMED",
        actor=party["party_id"],
        to_status=TicketStatus.CLAIMED.value,
        payload={"party_id": party["party_id"]},
    )
    log_event(logger, "Ticket claimed", ticket_id=ticket_id, party_id=party["party_id"])
    return json_response(200, _sanitize_ticket_for_ngo(resp["Attributes"], True))


def _handle_ngo_status(event: dict[str, Any], claims: dict[str, Any]) -> dict[str, Any]:
    party, err = _require_approved_ngo(claims)
    if err:
        return err
    ticket_id = (event.get("pathParameters") or {}).get("id")
    body = _parse_body(event)
    target = body.get("status")
    if target not in (TicketStatus.ARRANGED.value, TicketStatus.RESOLVED.value):
        return error_response(400, "VALIDATION_ERROR", "Status must be ARRANGED or RESOLVED")

    tbl = tickets_table()
    item = tbl.get_item(Key={"ticket_id": ticket_id}).get("Item")
    if not item:
        return error_response(404, "NOT_FOUND", "Ticket not found")
    if item.get("claimed_by_party_id") != party["party_id"]:
        return error_response(403, "FORBIDDEN", "Only the claiming NGO can update status")
    current = item["status"]
    if not is_valid_transition(current, target):
        return error_response(409, "ILLEGAL_TRANSITION", f"Cannot transition from {current} to {target}")

    now = utc_now_iso()
    ts_field = "arranged_at" if target == TicketStatus.ARRANGED.value else "resolved_at"
    expr = f"SET #s = :s, {ts_field} = :now, updated_at = :now"
    vals: dict[str, Any] = {":s": target, ":now": now}
    helper_phone = str(body.get("helper_phone") or "").strip()[:20]
    if helper_phone:
        expr += ", helper_phone = :hp"
        vals[":hp"] = helper_phone
    if target == TicketStatus.RESOLVED.value:
        expr += ", outcome = :o"
        vals[":o"] = "HELPED"
    tbl.update_item(
        Key={"ticket_id": ticket_id},
        UpdateExpression=expr,
        ExpressionAttributeNames={"#s": "status"},
        ExpressionAttributeValues=vals,
    )
    append_event(
        ticket_id,
        "OUTCOME_SET" if target == TicketStatus.RESOLVED.value else "ARRANGED",
        actor=party["party_id"],
        from_status=current,
        to_status=target,
        payload={"note": (body.get("note") or "")[:200]},
    )

    scores_fn = os.environ.get("SCORES_FUNCTION_NAME", "")
    if target == TicketStatus.RESOLVED.value and scores_fn:
        boto3.client("lambda").invoke(
            FunctionName=scores_fn,
            InvocationType="Event",
            Payload=json.dumps({"party_id": party["party_id"]}).encode("utf-8"),
        )
    purge_sm = os.environ.get("PURGE_STATE_MACHINE_ARN", "")
    if target == TicketStatus.RESOLVED.value and purge_sm:
        delay = int(os.environ.get("PURGE_DELAY_SECONDS", "30"))
        boto3.client("stepfunctions", region_name=os.environ.get("AWS_REGION", "ap-south-1")).start_execution(
            stateMachineArn=purge_sm,
            input=json.dumps({"ticket_id": ticket_id, "delay_seconds": delay}),
        )
    return json_response(200, {"ticket_id": ticket_id, "status": target})


def _handle_ngo_availability(event: dict[str, Any], claims: dict[str, Any]) -> dict[str, Any]:
    party, err = _require_approved_ngo(claims)
    if err:
        return err
    body = _parse_body(event)
    clauses = []
    vals: dict[str, Any] = {}
    if "available" in body:
        clauses.append("available = :av")
        vals[":av"] = bool(body["available"])
    if "capacity_open_slots" in body:
        clauses.append("capacity_open_slots = :cap")
        vals[":cap"] = max(0, int(body["capacity_open_slots"]))
    if not clauses:
        return error_response(400, "VALIDATION_ERROR", "Provide available or capacity_open_slots")
    resp = parties_table().update_item(
        Key={"party_id": party["party_id"]},
        UpdateExpression="SET " + ", ".join(clauses),
        ExpressionAttributeValues=vals,
        ReturnValues="ALL_NEW",
    )
    attrs = resp["Attributes"]
    return json_response(
        200,
        {
            "party_id": party["party_id"],
            "available": bool(attrs.get("available", True)),
            "capacity_open_slots": int(attrs.get("capacity_open_slots", 0)),
        },
    )


def lambda_handler(event: dict[str, Any], context: Any) -> dict[str, Any]:
    route_key = event.get("routeKey", "")
    claims = get_jwt_claims(event)
    if not claims.get("sub"):
        return error_response(401, "UNAUTHORIZED", "Authentication required")

    if route_key == "GET /v1/me":
        return _handle_me(claims)
    if route_key == "POST /v1/me/devices":
        return _handle_register_device(event, claims)
    if route_key == "POST /v1/ngo/applications":
        return _handle_ngo_apply(event, claims)
    if route_key == "GET /v1/ngo/tickets":
        return _handle_ngo_list_tickets(event, claims)
    if route_key == "GET /v1/ngo/tickets/{id}":
        return _handle_ngo_get_ticket(event, claims)
    if route_key == "POST /v1/ngo/tickets/{id}/claim":
        return _handle_ngo_claim(event, claims)
    if route_key == "POST /v1/ngo/tickets/{id}/status":
        return _handle_ngo_status(event, claims)
    if route_key == "PATCH /v1/ngo/availability":
        return _handle_ngo_availability(event, claims)
    return error_response(404, "NOT_FOUND", f"Unsupported route: {route_key}")
