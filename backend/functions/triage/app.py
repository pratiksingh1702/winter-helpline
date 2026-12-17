"""Triage Lambda: deterministic 112 emergency rules, confidence checks, geocoding & geohash."""

import json
import os
from typing import Any

import boto3

from wh_common.config import get_env, get_float_env
from wh_common.db import offers_table, tickets_table, to_ddb
from wh_common.events import append_event, utc_now_iso
from wh_common.geo import encode_geohash
from wh_common.ids import generate_ulid
from wh_common.logging_utils import get_logger, log_event
from wh_common.models import TicketStatus, Urgency

logger = get_logger(__name__)

_EMERGENCY_KEYWORDS = (
    "cannot breathe",
    "chest pain",
    "unconscious",
    "severe bleeding",
    "bleeding heavily",
    "collapsed",
    "suicide",
    "kill myself",
    "violence",
    "fire",
    "साँस",
    "सांस",
    "सीने में दर्द",
    "बेहोश",
    "खून बह",
    "आग",
    "आत्महत्या",
    "mar jaunga",
    "saans",
    "behosh",
)

_LUDHIANA_LANDMARKS: dict[str, tuple[float, float]] = {
    "bus stand": (30.8975, 75.8446),
    "बस स्टैंड": (30.8975, 75.8446),
    "railway station": (30.9126, 75.8481),
    "रेलवे स्टेशन": (30.9126, 75.8481),
    "clock tower": (30.9112, 75.8533),
    "ghanta ghar": (30.9112, 75.8533),
    "घंटाघर": (30.9112, 75.8533),
    "sarabha nagar": (30.8856, 75.8225),
    "सराभा नगर": (30.8856, 75.8225),
    "model town": (30.8852, 75.8435),
    "मॉडल टाउन": (30.8852, 75.8435),
    "fountain chowk": (30.9038, 75.8407),
    "dmc": (30.9102, 75.8147),
    "cmc": (30.9107, 75.8622),
}


def check_emergency(text: str, safety_flags: list[str] | None) -> bool:
    flags = set(safety_flags or [])
    if flags & {"medical_emergency", "violence", "self_harm"}:
        return True
    lower = (text or "").lower()
    return any(kw in lower for kw in _EMERGENCY_KEYWORDS)


def _geocode_location(location_text: str) -> tuple[float | None, float | None, float]:
    if not location_text:
        return None, None, 0.0
    lower = location_text.lower()
    try:
        bias_lat = get_float_env("GEO_BIAS_LAT", 30.9010)
        bias_lon = get_float_env("GEO_BIAS_LON", 75.8573)
        client = boto3.client("geo-places", region_name=get_env("AWS_REGION", "ap-south-1"))
        resp = client.geocode(
            QueryText=f"{location_text}, Ludhiana, Punjab",
            BiasPosition=[bias_lon, bias_lat],
            MaxResults=1,
        )
        items = resp.get("ResultItems", [])
        if items:
            pos = items[0].get("Position", [])
            score = float(items[0].get("MatchScores", {}).get("Overall", 0.7))
            if len(pos) == 2 and score >= 0.45:
                return float(pos[1]), float(pos[0]), score
    except Exception as exc:
        log_event(logger, "geo-places geocode fallback", error_type=type(exc).__name__)

    for key, (lat, lon) in _LUDHIANA_LANDMARKS.items():
        if key in lower:
            return lat, lon, 0.7
    return None, None, 0.0


def lambda_handler(event: dict[str, Any], context: Any) -> dict[str, Any]:
    ticket_id = event.get("ticket_id")
    if not ticket_id:
        return {"error": "missing ticket_id"}

    tbl = tickets_table()
    ticket = tbl.get_item(Key={"ticket_id": ticket_id}).get("Item")
    if not ticket:
        return {"error": "ticket_not_found"}

    input_text = event.get("input_text") or ticket.get("raw_text") or ticket.get("summary_en") or ""
    safety_flags = ticket.get("safety_flags") or []
    is_emergency = check_emergency(input_text, safety_flags)

    urgency = Urgency.LIFE_THREATENING.value if is_emergency else ticket.get("urgency", Urgency.MEDIUM.value)
    confidence = float(ticket.get("confidence", 0.0))
    min_conf = get_float_env("EXTRACT_MIN_CONFIDENCE", 0.6)
    intent = ticket.get("intent", "UNCLEAR")
    need_type = ticket.get("need_type")
    location_text = ticket.get("location_text")

    lat = float(ticket["lat"]) if ticket.get("lat") is not None else None
    lon = float(ticket["lon"]) if ticket.get("lon") is not None else None
    loc_conf = float(ticket.get("location_confidence", 1.0 if lat is not None else 0.0))

    if lat is None or lon is None:
        lat, lon, loc_conf = _geocode_location(location_text or "")

    missing = list(ticket.get("missing_fields") or [])
    if lat is None and "location" not in missing:
        missing.append("location")

    # Determine next status
    if intent == "UNCLEAR" or confidence < min_conf:
        next_status = TicketStatus.UNCLEAR.value
    elif intent == "NEED" and (not need_type or lat is None):
        next_status = TicketStatus.UNCLEAR.value
    elif intent == "OFFER":
        offer_id = generate_ulid()
        now = utc_now_iso()
        offer_item: dict[str, Any] = {
            "offer_id": offer_id,
            "item_type": need_type or "OTHER",
            "quantity": ticket.get("quantity", 1),
            "location_text": location_text or "Ludhiana",
            "status": "OPEN",
            "status_created": f"OPEN#{now}",
            "created_at": now,
            "demo": bool(ticket.get("demo", False)),
        }
        if lat is not None and lon is not None:
            offer_item["lat"] = lat
            offer_item["lon"] = lon
            offer_item["geohash5"] = encode_geohash(lat, lon, 5)
        offers_table().put_item(Item=to_ddb(offer_item))
        next_status = TicketStatus.TRIAGED.value
        append_event(ticket_id, "OFFER_CREATED", actor="system", payload={"offer_id": offer_id})
    else:
        next_status = TicketStatus.TRIAGED.value

    sla_scale = float(ticket.get("sla_scale") or get_float_env("SLA_SCALE_DEFAULT", 1.0))
    execution_arn = None
    sm_arn = os.environ.get("STATE_MACHINE_ARN", "")
    if next_status == TicketStatus.TRIAGED.value and intent == "NEED" and sm_arn:
        sfn = boto3.client("stepfunctions", region_name=get_env("AWS_REGION", "ap-south-1"))
        ex = sfn.start_execution(
            stateMachineArn=sm_arn,
            input=json.dumps({"ticket_id": ticket_id, "sla_scale": sla_scale}),
        )
        execution_arn = ex["executionArn"]
        next_status = TicketStatus.MATCHING.value

    update_vals: dict[str, Any] = {
        ":s": next_status,
        ":ur": urgency,
        ":mf": missing,
        ":lc": loc_conf,
        ":u": utc_now_iso(),
    }
    expr = "SET #s = :s, urgency = :ur, missing_fields = :mf, location_confidence = :lc, updated_at = :u"
    if execution_arn:
        expr += ", execution_arn = :ea, sla_scale = :sc"
        update_vals[":ea"] = execution_arn
        update_vals[":sc"] = sla_scale
    if lat is not None and lon is not None:
        expr += ", lat = :lat, lon = :lon, geohash5 = :gh5, geohash7 = :gh7"
        update_vals[":lat"] = lat
        update_vals[":lon"] = lon
        update_vals[":gh5"] = encode_geohash(lat, lon, 5)
        update_vals[":gh7"] = encode_geohash(lat, lon, 7)

    tbl.update_item(
        Key={"ticket_id": ticket_id},
        UpdateExpression=expr,
        ExpressionAttributeNames={"#s": "status"},
        ExpressionAttributeValues=to_ddb(update_vals),
    )
    append_event(
        ticket_id,
        "TRIAGED",
        actor="system",
        to_status=next_status,
        payload={"urgency": urgency, "show_112_notice": is_emergency},
    )
    log_event(logger, "Ticket triaged", ticket_id=ticket_id, status=next_status, urgency=urgency)
    return {"ticket_id": ticket_id, "status": next_status, "urgency": urgency}
