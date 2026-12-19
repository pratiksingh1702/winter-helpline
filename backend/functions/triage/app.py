"""Triage Lambda: deterministic 112 emergency rules, out-of-area check, geocoding & geohash."""

import json
import os
import re
from typing import Any

import boto3

from wh_common.config import get_env, get_float_env
from wh_common.db import offers_table, tickets_table, to_ddb
from wh_common.events import append_event, utc_now_iso
from wh_common.geo import encode_geohash, haversine_km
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
    "ludhiana bus stand": (30.8975, 75.8446),
    "bus stand": (30.8975, 75.8446),
    "बस स्टैंड": (30.8975, 75.8446),
    "ludhiana railway station": (30.9126, 75.8481),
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


_SPECIFIC_SPOT_MARKERS = (
    "road",
    "street",
    "st ",
    "lane",
    "gali",
    "chowk",
    "gate",
    "market",
    "bazar",
    "bazaar",
    "mandi",
    "station",
    "bus stand",
    "stand",
    "nagar",
    "colony",
    "enclave",
    "vihar",
    "sector",
    "phase",
    "park",
    "hospital",
    "temple",
    "mandir",
    "gurdwara",
    "gurudwara",
    "masjid",
    "church",
    "school",
    "college",
    "university",
    "bridge",
    "flyover",
    "near",
    "opp",
    "opposite",
    "behind",
    "pind",
    "village",
    "town",
    "रोड",
    "गली",
    "चौक",
    "गेट",
    "बाजार",
    "स्टेशन",
    "बस स्टैंड",
    "नगर",
    "कॉलोनी",
    "सेक्टर",
    "अस्पताल",
    "मंदिर",
    "गुरुद्वारा",
    "मस्जिद",
    "पास",
)

_LOCAL_CITY_TOKENS = {"ludhiana", "लुधियाना"}
_CITY_QUALIFIERS = {"city", "district", "dist", "punjab", "india", "शहर", "जिला", "ज़िला", "पंजाब"}


def _has_specific_spot(lower: str) -> bool:
    return any(marker in lower for marker in _SPECIFIC_SPOT_MARKERS)


def _is_city_level_only(location_text: str) -> bool:
    lower = (location_text or "").lower().strip()
    if not lower or _has_specific_spot(lower):
        return False
    tokens = [t for t in re.split(r"[\s,.;:/\-]+", lower) if t]
    non_qualifier = [t for t in tokens if t not in _CITY_QUALIFIERS]
    return bool(non_qualifier) and all(t in _LOCAL_CITY_TOKENS for t in non_qualifier)


def _geocode_location(location_text: str) -> tuple[float | None, float | None, float, str | None]:
    """Return (lat, lon, confidence, reason_if_rejected)."""
    if not location_text:
        return None, None, 0.0, "missing_location"
    lower = location_text.lower().strip()
    bias_lat = get_float_env("GEO_BIAS_LAT", 30.9010)
    bias_lon = get_float_env("GEO_BIAS_LON", 75.8573)
    service_radius_km = get_float_env("SERVICE_AREA_RADIUS_KM", 35.0)

    # Known local Ludhiana landmarks (exact match)
    if lower in _LUDHIANA_LANDMARKS:
        lat, lon = _LUDHIANA_LANDMARKS[lower]
        return lat, lon, 0.85, None

    if _is_city_level_only(location_text):
        return None, None, 0.2, "city_level_only"

    try:
        client = boto3.client("geo-places", region_name=get_env("AWS_REGION", "ap-south-1"))
        resp = client.geocode(
            QueryText=location_text,
            BiasPosition=[bias_lon, bias_lat],
            Filter={"IncludeCountries": ["IND"]},
            MaxResults=3,
        )
        items = resp.get("ResultItems", [])
        if items:
            top = items[0]
            pos = top.get("Position", [])
            score = float(top.get("MatchScores", {}).get("Overall", 0.7))
            if len(pos) == 2 and score >= 0.45:
                lat, lon = float(pos[1]), float(pos[0])
                # Check if multiple results exist in different cities (>30km apart) with close scores
                if len(items) > 1:
                    second = items[1]
                    s_pos = second.get("Position", [])
                    s_score = float(second.get("MatchScores", {}).get("Overall", 0.0))
                    if len(s_pos) == 2 and (score - s_score) < 0.08:
                        spread_km = haversine_km(lat, lon, float(s_pos[1]), float(s_pos[0]))
                        if spread_km > 30.0:
                            return None, None, score, "ambiguous_city"
                dist_km = haversine_km(lat, lon, bias_lat, bias_lon)
                if dist_km > service_radius_km:
                    return lat, lon, score, "outside_service_area"
                if top.get("PlaceType") in ("Locality", "District", "Region", "Municipality") and not _has_specific_spot(lower):
                    return None, None, min(score, 0.25), "city_level_only"
                return lat, lon, score, None
    except Exception as exc:
        log_event(logger, "geo-places geocode fallback", error_type=type(exc).__name__)

    for key, (lat, lon) in _LUDHIANA_LANDMARKS.items():
        if key in lower and not any(other in lower for other in ("jalandhar", "chandigarh", "amritsar", "delhi", "जालंधर", "चंडीगढ़")):
            return lat, lon, 0.7, None
    return None, None, 0.0, "unresolved_location"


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
    geo_reason = None

    if lat is None or lon is None:
        lat, lon, loc_conf, geo_reason = _geocode_location(location_text or "")

    missing = list(ticket.get("missing_fields") or [])
    if (lat is None or geo_reason is not None) and "location" not in missing:
        missing.append("location")

    operator_note = None
    if geo_reason in ("outside_service_area", "ambiguous_city"):
        operator_note = "location outside service area"
        next_status = TicketStatus.UNCLEAR.value
        lat = None
        lon = None
    elif geo_reason == "city_level_only":
        operator_note = "approximate location: confirm exact spot with caller"
        next_status = TicketStatus.UNCLEAR.value
        lat = None
        lon = None
    elif intent == "UNCLEAR" or confidence < min_conf:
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
    if operator_note:
        expr += ", operator_note = :on"
        update_vals[":on"] = operator_note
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
    event_payload: dict[str, Any] = {"urgency": urgency, "show_112_notice": is_emergency}
    if operator_note:
        event_payload["note"] = operator_note
    append_event(
        ticket_id,
        "TRIAGED",
        actor="system",
        to_status=next_status,
        payload=event_payload,
    )
    log_event(logger, "Ticket triaged", ticket_id=ticket_id, status=next_status, urgency=urgency, geo_reason=geo_reason)
    return {"ticket_id": ticket_id, "status": next_status, "urgency": urgency, "note": operator_note}
