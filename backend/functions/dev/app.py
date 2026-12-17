"""Dev-only helpers (gated by ENABLE_DEV_ENDPOINTS=true)."""

import json
import os
from typing import Any

import boto3
from boto3.dynamodb.conditions import Attr, Key

from wh_common.config import get_bool_env, get_env
from wh_common.db import events_table, offers_table, parties_table, tickets_table, to_ddb
from wh_common.events import append_event, utc_now_iso
from wh_common.ids import generate_tracking_token, generate_ulid
from wh_common.models import Channel, TicketStatus, error_response, json_response


def lambda_handler(event: dict[str, Any], context: Any) -> dict[str, Any]:
    if not get_bool_env("ENABLE_DEV_ENDPOINTS", False):
        return error_response(403, "FORBIDDEN", "Dev endpoints are disabled")

    route = event.get("routeKey", "")
    if route == "POST /v1/dev/tickets/from-text":
        body = json.loads(event.get("body") or "{}")
        ticket_id = generate_ulid()
        raw_token, token_hash = generate_tracking_token()
        now = utc_now_iso()
        sla_scale = float(body.get("sla_scale", 0.1))
        item = {
            "ticket_id": ticket_id,
            "status": TicketStatus.EXTRACTING.value,
            "channel": body.get("channel", Channel.DEV.value),
            "raw_text": body.get("text", ""),
            "tracking_token_hash": token_hash,
            "sla_scale": sla_scale,
            "consent_recorded": False,
            "created_at": now,
            "updated_at": now,
            "demo": bool(body.get("demo", True)),
        }
        tickets_table().put_item(Item=to_ddb(item))
        append_event(ticket_id, "TICKET_CREATED", actor="dev", to_status=TicketStatus.EXTRACTING.value)

        extract_fn = get_env("EXTRACT_FUNCTION_NAME")
        if extract_fn:
            boto3.client("lambda").invoke(
                FunctionName=extract_fn,
                InvocationType="RequestResponse",
                Payload=json.dumps({"ticket_id": ticket_id}).encode("utf-8"),
            )
        updated = tickets_table().get_item(Key={"ticket_id": ticket_id}).get("Item")
        return json_response(201, {"ticket_id": ticket_id, "tracking_token": raw_token, "ticket": updated})

    if route == "GET /v1/dev/ticket/{id}/trace":
        tid = (event.get("pathParameters") or {}).get("id")
        t = tickets_table().get_item(Key={"ticket_id": tid}).get("Item")
        evts = events_table().query(KeyConditionExpression=Key("ticket_id").eq(tid)).get("Items", [])
        return json_response(200, {"ticket": t, "events": evts})

    if route == "POST /v1/dev/reset-demo":
        deleted = 0
        for tbl, pk in ((tickets_table(), "ticket_id"), (parties_table(), "party_id"), (offers_table(), "offer_id")):
            items = tbl.scan(FilterExpression=Attr("demo").eq(True)).get("Items", [])
            for it in items:
                tbl.delete_item(Key={pk: it[pk]})
                deleted += 1
        return json_response(200, {"deleted": deleted})

    return error_response(404, "NOT_FOUND", f"Unsupported route: {route}")
