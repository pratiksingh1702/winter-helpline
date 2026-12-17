"""Campaigns Lambda: public campaign listing, NGO creation, user join/pledge."""

import json
from typing import Any

from boto3.dynamodb.conditions import Key

from wh_common.auth import get_jwt_claims, get_user_groups
from wh_common.db import campaigns_table, parties_table, pledges_table, to_ddb
from wh_common.events import utc_now_iso
from wh_common.ids import generate_ulid
from wh_common.models import error_response, json_response


import utils.transport
import utils.session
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


def _list_public_campaigns() -> dict[str, Any]:
    camps = campaigns_table().scan(Limit=50).get("Items", [])
    p_tbl = pledges_table()
    enriched = []
    for c in camps:
        cid = c["campaign_id"]
        pledges = p_tbl.query(KeyConditionExpression=Key("campaign_id").eq(cid)).get("Items", [])
        pledged_qty = sum(int(p.get("qty", 0)) for p in pledges)
        delivered_qty = sum(int(p.get("qty", 0)) for p in pledges if p.get("status") == "CONFIRMED_DELIVERED")
        enriched.append({**c, "pledged_qty": pledged_qty, "confirmed_delivered_qty": delivered_qty})
    return json_response(200, {"campaigns": enriched})


def lambda_handler(event: dict[str, Any], context: Any) -> dict[str, Any]:
    route = event.get("routeKey", "")
    if route == "GET /v1/public/campaigns":
        return _list_public_campaigns()

    claims = get_jwt_claims(event)
    sub = claims.get("sub", "")
    if not sub:
        return error_response(401, "UNAUTHORIZED", "Authentication required")

    if route == "POST /v1/ngo/campaigns":
        groups = get_user_groups(claims)
        party = _get_party_by_sub(sub)
        if "ngo" not in groups or not party or party.get("verification_status") != "APPROVED":
            return error_response(403, "FORBIDDEN", "Approved NGO required")
        body = _parse_body(event)
        cid = generate_ulid()
        item = {
            "campaign_id": cid,
            "ngo_id": party["party_id"],
            "title": body.get("title", "Winter Drive"),
            "need_type": body.get("need_type", "BLANKET"),
            "goal_qty": int(body.get("goal_qty", 50)),
            "unit": body.get("unit", "items"),
            "start_date": body.get("start_date", utc_now_iso()[:10]),
            "end_date": body.get("end_date", ""),
            "status": "ACTIVE",
            "demo": False,
        }
        campaigns_table().put_item(Item=to_ddb(item))
        return json_response(201, {"campaign": item})

    if route in ("POST /v1/campaigns/{id}/join", "POST /v1/campaigns/{id}/pledge"):
        cid = (event.get("pathParameters") or {}).get("id")
        if not campaigns_table().get_item(Key={"campaign_id": cid}).get("Item"):
            return error_response(404, "NOT_FOUND", "Campaign not found")
        body = _parse_body(event)
        qty = int(body.get("qty", 1)) if route.endswith("/pledge") else 0
        pid = generate_ulid()
        item = {
            "campaign_id": cid,
            "pledge_id": pid,
            "user_id": sub,
            "qty": qty,
            "status": "PLEDGED",
            "created_at": utc_now_iso(),
            "demo": False,
        }
        pledges_table().put_item(Item=to_ddb(item))
        return json_response(201, {"pledge": item})

    if route == "POST /v1/ngo/campaigns/{id}/pledges/{pledge_id}/confirm":
        groups = get_user_groups(claims)
        party = _get_party_by_sub(sub)
        is_op = bool(groups & {"operator", "admin"})
        is_ngo = "ngo" in groups and party and party.get("verification_status") == "APPROVED"
        if not (is_op or is_ngo):
            return error_response(403, "FORBIDDEN", "Approved NGO or operator required")
        cid = (event.get("pathParameters") or {}).get("id")
        pid = (event.get("pathParameters") or {}).get("pledge_id")
        p_tbl = pledges_table()
        pledge = p_tbl.get_item(Key={"campaign_id": cid, "pledge_id": pid}).get("Item")
        if not pledge:
            return error_response(404, "NOT_FOUND", "Pledge not found")
        p_tbl.update_item(
            Key={"campaign_id": cid, "pledge_id": pid},
            UpdateExpression="SET #s = :s, confirmed_at = :u",
            ExpressionAttributeNames={"#s": "status"},
            ExpressionAttributeValues={":s": "CONFIRMED_DELIVERED", ":u": utc_now_iso()},
        )
        return json_response(200, {"campaign_id": cid, "pledge_id": pid, "status": "CONFIRMED_DELIVERED"})

    return error_response(404, "NOT_FOUND", f"Unsupported route: {route}")
