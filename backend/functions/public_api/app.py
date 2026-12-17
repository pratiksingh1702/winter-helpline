"""Public API Lambda: approved NGOs list and transparency profile (aggregates only, zero PII)."""

from typing import Any
from boto3.dynamodb.conditions import Attr

from wh_common.db import parties_table
from wh_common.models import error_response, json_response


def _sanitize_public_ngo(party: dict[str, Any]) -> dict[str, Any]:
    sc = party.get("score_components") or {"n": 0, "insufficient_data": True}
    n = int(sc.get("n", 0))
    if n < 5:
        sc_out = {
            "n": n,
            "verified_completed_count": int(sc.get("verified_completed_count", 0)),
            "insufficient_data": True,
        }
    else:
        sc_out = sc
    return {
        "party_id": party["party_id"],
        "name": party.get("name"),
        "needs_served": party.get("needs_served") or [],
        "service_radius_km": party.get("service_radius_km"),
        "available": bool(party.get("available", True)),
        "score_components": sc_out,
        "demo": bool(party.get("demo", False)),
    }


def lambda_handler(event: dict[str, Any], context: Any) -> dict[str, Any]:
    route = event.get("routeKey", "")
    p_tbl = parties_table()
    if route == "GET /v1/public/ngos":
        items = p_tbl.scan(
            FilterExpression=Attr("type").eq("NGO") & Attr("verification_status").eq("APPROVED")
        ).get("Items", [])
        return json_response(200, {"ngos": [_sanitize_public_ngo(p) for p in items]})

    if route == "GET /v1/public/ngos/{id}":
        pid = (event.get("pathParameters") or {}).get("id")
        item = p_tbl.get_item(Key={"party_id": pid}).get("Item")
        if not item or item.get("type") != "NGO" or item.get("verification_status") != "APPROVED":
            return error_response(404, "NOT_FOUND", "Approved NGO not found")
        return json_response(200, {"ngo": _sanitize_public_ngo(item)})

    return error_response(404, "NOT_FOUND", f"Unsupported route: {route}")
