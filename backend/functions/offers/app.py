"""Offers Lambda: donor item offers and NGO offer routing/acceptance."""

import json
from typing import Any

from boto3.dynamodb.conditions import Attr, Key
from botocore.exceptions import ClientError

from wh_common.auth import get_jwt_claims, get_user_groups
from wh_common.db import offers_table, parties_table, tickets_table, to_ddb
from wh_common.events import append_event, utc_now_iso
from wh_common.geo import encode_geohash, geohash_neighbors, haversine_km
from wh_common.ids import generate_ulid
from wh_common.logging_utils import get_logger, log_event
from wh_common.models import error_response, json_response
from wh_common.notifier import get_notifier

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
    party = _get_party_by_sub(claims.get("sub", ""))
    if "ngo" not in groups or not party or party.get("type") != "NGO" or party.get("verification_status") != "APPROVED":
        return None, error_response(403, "FORBIDDEN", "Approved NGO account required")
    return party, None


def _match_and_notify_ngo(offer: dict[str, Any]) -> str | None:
    gh5 = offer.get("geohash5")
    if not gh5:
        return None
    cells = geohash_neighbors(gh5, rings=2)
    o_lat = float(offer.get("lat", 30.9010))
    o_lon = float(offer.get("lon", 75.8573))
    item_type = offer.get("item_type")

    # Count nearby open NEED tickets of same type (count only, no PII)
    open_needs_count = 0
    for cell in cells:
        t_items = tickets_table().query(
            IndexName="geo5-created",
            KeyConditionExpression=Key("geohash5").eq(cell),
        ).get("Items", [])
        for t in t_items:
            if t.get("status") in ("TRIAGED", "MATCHING", "NOTIFIED", "ESCALATED") and t.get("need_type") == item_type:
                open_needs_count += 1

    best_ngo = None
    best_dist = 9999.0
    for cell in cells:
        p_items = parties_table().query(
            IndexName="geo5-type",
            KeyConditionExpression=Key("geohash5").eq(cell),
        ).get("Items", [])
        for p in p_items:
            if p.get("type") == "NGO" and p.get("verification_status") == "APPROVED" and p.get("available", True):
                d = haversine_km(o_lat, o_lon, float(p.get("lat", o_lat)), float(p.get("lon", o_lon)))
                if d < best_dist:
                    best_dist = d
                    best_ngo = p

    if best_ngo:
        qty = offer.get("quantity", 1)
        get_notifier().send(
            best_ngo,
            "Donor Offer Nearby",
            f"A donor nearby offers {qty} {item_type}; {open_needs_count} open {item_type} needs nearby.",
            {"offer_id": offer["offer_id"], "type": "OFFER_NEARBY"},
        )
        return best_ngo["party_id"]
    return None


def _handle_create_offer(event: dict[str, Any], claims: dict[str, Any]) -> dict[str, Any]:
    body = _parse_body(event)
    item_type = (body.get("item_type") or "").strip().upper()
    if not item_type:
        return error_response(400, "VALIDATION_ERROR", "item_type is required")
    qty = int(body.get("quantity", 1))
    lat = float(body.get("lat", 30.9010))
    lon = float(body.get("lon", 75.8573))
    sub = claims.get("sub", "")
    party = _get_party_by_sub(sub) if sub else None

    offer_id = generate_ulid()
    now = utc_now_iso()
    item: dict[str, Any] = {
        "offer_id": offer_id,
        "donor_party_id": party["party_id"] if party else None,
        "donor_sub": sub or None,
        "donor_contact": body.get("donor_contact", ""),
        "item_type": item_type,
        "quantity": qty,
        "location_text": body.get("location_text", "Ludhiana"),
        "lat": lat,
        "lon": lon,
        "geohash5": encode_geohash(lat, lon, 5),
        "available_until": body.get("available_until", ""),
        "status": "OPEN",
        "status_created": f"OPEN#{now}",
        "created_at": now,
        "demo": bool(body.get("demo", False)),
    }
    offers_table().put_item(Item=to_ddb(item))
    append_event(offer_id, "OFFER_CREATED", actor=sub or "guest", to_status="OPEN", payload={"item_type": item_type, "quantity": qty})
    notified_ngo = _match_and_notify_ngo(item)
    log_event(logger, "Offer created", offer_id=offer_id, notified_ngo=notified_ngo)
    return json_response(201, {"offer_id": offer_id, "status": "OPEN", "notified_ngo_id": notified_ngo})


def _handle_my_offers(claims: dict[str, Any]) -> dict[str, Any]:
    sub = claims.get("sub", "")
    items = offers_table().scan(FilterExpression=Attr("donor_sub").eq(sub)).get("Items", [])
    return json_response(200, {"offers": items})


def _handle_ngo_nearby_offers(claims: dict[str, Any]) -> dict[str, Any]:
    party, err = _require_approved_ngo(claims)
    if err:
        return err
    gh5 = party.get("geohash5")
    cells = geohash_neighbors(gh5, rings=2) if gh5 else []
    results = []
    for cell in cells:
        items = offers_table().query(
            IndexName="geo5-status",
            KeyConditionExpression=Key("geohash5").eq(cell) & Key("status_created").begins_with("OPEN#"),
        ).get("Items", [])
        for it in items:
            safe = dict(it)
            safe.pop("donor_contact", None)
            results.append(safe)
    return json_response(200, {"offers": results})


def _handle_ngo_accept_offer(event: dict[str, Any], claims: dict[str, Any]) -> dict[str, Any]:
    party, err = _require_approved_ngo(claims)
    if err:
        return err
    offer_id = (event.get("pathParameters") or {}).get("id")
    now = utc_now_iso()
    try:
        resp = offers_table().update_item(
            Key={"offer_id": offer_id},
            UpdateExpression="SET #s = :m, status_created = :sc, routed_via_ngo_id = :nid",
            ConditionExpression="#s = :open",
            ExpressionAttributeNames={"#s": "status"},
            ExpressionAttributeValues={
                ":m": "MATCHED",
                ":sc": f"MATCHED#{now}",
                ":nid": party["party_id"],
                ":open": "OPEN",
            },
            ReturnValues="ALL_NEW",
        )
    except ClientError as exc:
        if exc.response["Error"]["Code"] == "ConditionalCheckFailedException":
            return error_response(409, "CONFLICT", "Offer already accepted or not open")
        raise
    append_event(offer_id, "OFFER_ACCEPTED", actor=party["party_id"], from_status="OPEN", to_status="MATCHED")
    return json_response(200, {"offer": resp["Attributes"]})


def _handle_ngo_fulfill_offer(event: dict[str, Any], claims: dict[str, Any]) -> dict[str, Any]:
    party, err = _require_approved_ngo(claims)
    if err:
        return err
    offer_id = (event.get("pathParameters") or {}).get("id")
    now = utc_now_iso()
    try:
        offers_table().update_item(
            Key={"offer_id": offer_id},
            UpdateExpression="SET #s = :f, status_created = :sc",
            ConditionExpression="#s = :m AND routed_via_ngo_id = :nid",
            ExpressionAttributeNames={"#s": "status"},
            ExpressionAttributeValues={
                ":f": "FULFILLED",
                ":sc": f"FULFILLED#{now}",
                ":m": "MATCHED",
                ":nid": party["party_id"],
            },
        )
    except ClientError as exc:
        if exc.response["Error"]["Code"] == "ConditionalCheckFailedException":
            return error_response(409, "CONFLICT", "Offer cannot be marked fulfilled")
        raise
    append_event(offer_id, "OFFER_FULFILLED", actor=party["party_id"], from_status="MATCHED", to_status="FULFILLED")
    return json_response(200, {"offer_id": offer_id, "status": "FULFILLED"})


def lambda_handler(event: dict[str, Any], context: Any) -> dict[str, Any]:
    route = event.get("routeKey", "")
    claims = get_jwt_claims(event)
    if not claims.get("sub"):
        return error_response(401, "UNAUTHORIZED", "Authentication required")

    if route == "POST /v1/offers":
        return _handle_create_offer(event, claims)
    if route == "GET /v1/offers/mine":
        return _handle_my_offers(claims)
    if route == "GET /v1/ngo/offers/nearby":
        return _handle_ngo_nearby_offers(claims)
    if route == "POST /v1/ngo/offers/{id}/accept":
        return _handle_ngo_accept_offer(event, claims)
    if route == "POST /v1/ngo/offers/{id}/fulfilled":
        return _handle_ngo_fulfill_offer(event, claims)
    return error_response(404, "NOT_FOUND", f"Unsupported route: {route}")
