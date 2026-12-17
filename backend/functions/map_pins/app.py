"""Public Live Map Pins API: drop, list, and resolve community winter aid & hazard pins."""

import json
import time
from typing import Any
from boto3.dynamodb.conditions import Attr

from wh_common.db import pins_table, to_ddb
from wh_common.events import utc_now_iso
from wh_common.geo import encode_geohash
from wh_common.ids import generate_ulid
from wh_common.models import error_response, json_response

VALID_PIN_TYPES = {
    "NEED_HELP",
    "FREE_FOOD",
    "FREE_SHELTER",
    "ITEM_AVAILABLE",
    "HAZARD",
}


def _parse_body(event: dict[str, Any]) -> dict[str, Any]:
    raw = event.get("body") or "{}"
    if event.get("isBase64Encoded"):
        import base64

        raw = base64.b64decode(raw).decode("utf-8", errors="replace")
    try:
        return json.loads(raw) if isinstance(raw, str) else dict(raw)
    except Exception:
        return {}


def _sanitize_pin(item: dict[str, Any]) -> dict[str, Any]:
    return {
        "pin_id": item["pin_id"],
        "pin_type": item.get("pin_type", "NEED_HELP"),
        "title": item.get("title", ""),
        "description": item.get("description", ""),
        "lat": float(item["lat"]),
        "lon": float(item["lon"]),
        "geohash5": item.get("geohash5", ""),
        "status": item.get("status", "ACTIVE"),
        "created_at": item.get("created_at", ""),
        "demo": bool(item.get("demo", False)),
    }


def lambda_handler(event: dict[str, Any], context: Any) -> dict[str, Any]:
    route = event.get("routeKey", "")
    tbl = pins_table()
    now_epoch = int(time.time())

    if route == "GET /v1/public/pins":
        items = tbl.scan(
            FilterExpression=Attr("status").eq("ACTIVE") & Attr("expires_at_epoch").gt(now_epoch)
        ).get("Items", [])
        items.sort(key=lambda x: str(x.get("created_at", "")), reverse=True)
        return json_response(200, {"pins": [_sanitize_pin(p) for p in items[:100]]})

    if route == "POST /v1/public/pins":
        body = _parse_body(event)
        pin_type = str(body.get("pin_type") or "").strip().upper()
        if pin_type not in VALID_PIN_TYPES:
            return error_response(400, "VALIDATION_ERROR", f"pin_type must be one of {sorted(VALID_PIN_TYPES)}")

        title = str(body.get("title") or "").strip()[:80]
        if not title:
            return error_response(400, "VALIDATION_ERROR", "title is required")
        description = str(body.get("description") or "").strip()[:240]

        try:
            lat = float(body["lat"])
            lon = float(body["lon"])
        except (KeyError, TypeError, ValueError):
            return error_response(400, "VALIDATION_ERROR", "valid lat and lon are required")
        if not (-90 <= lat <= 90 and -180 <= lon <= 180):
            return error_response(400, "VALIDATION_ERROR", "lat/lon out of range")

        ttl_hours = int(max(1, min(24, int(body.get("ttl_hours") or 6))))
        pin_id = generate_ulid()
        now_iso = utc_now_iso()
        item = {
            "pin_id": pin_id,
            "pin_type": pin_type,
            "title": title,
            "description": description,
            "lat": lat,
            "lon": lon,
            "geohash5": encode_geohash(lat, lon, 5),
            "status": "ACTIVE",
            "created_at": now_iso,
            "expires_at_epoch": now_epoch + ttl_hours * 3600,
            "demo": bool(body.get("demo", False)),
        }
        tbl.put_item(Item=to_ddb(item))
        return json_response(201, {"pin": _sanitize_pin(item)})

    if route == "POST /v1/public/pins/{id}/resolve":
        pin_id = (event.get("pathParameters") or {}).get("id")
        if not pin_id:
            return error_response(400, "VALIDATION_ERROR", "Missing pin id")
        existing = tbl.get_item(Key={"pin_id": pin_id}).get("Item")
        if not existing:
            return error_response(404, "NOT_FOUND", "Pin not found")
        tbl.update_item(
            Key={"pin_id": pin_id},
            UpdateExpression="SET #s = :s, resolved_at = :now",
            ExpressionAttributeNames={"#s": "status"},
            ExpressionAttributeValues={":s": "RESOLVED", ":now": utc_now_iso()},
        )
        return json_response(200, {"pin_id": pin_id, "status": "RESOLVED"})

    return error_response(404, "NOT_FOUND", f"Unsupported route: {route}")
