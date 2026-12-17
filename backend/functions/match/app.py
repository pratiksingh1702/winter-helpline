"""Match Lambda: scores nearby approved NGOs and dispatches Wave 1 / Wave 2 notifications."""

from typing import Any
from boto3.dynamodb.conditions import Key

from wh_common.config import get_int_env
from wh_common.db import parties_table, tickets_table, to_ddb
from wh_common.events import append_event, utc_now_iso
from wh_common.geo import geohash_neighbors, haversine_km
from wh_common.logging_utils import get_logger, log_event
from wh_common.models import TicketStatus
from wh_common.notifier import get_notifier

logger = get_logger(__name__)


def score_ngo_candidate(
    party: dict[str, Any],
    ticket_lat: float,
    ticket_lon: float,
    need_type: str | None,
) -> float:
    needs_served = set(party.get("needs_served") or [])
    need_match = 1.0 if (need_type and need_type in needs_served) else 0.3

    p_lat = float(party.get("lat", ticket_lat))
    p_lon = float(party.get("lon", ticket_lon))
    radius = max(1.0, float(party.get("service_radius_km", 10.0)))
    dist_km = haversine_km(ticket_lat, ticket_lon, p_lat, p_lon)
    distance_score = max(0.0, 1.0 - (dist_km / radius))

    slots = int(party.get("capacity_open_slots", 0))
    capacity_score = min(1.0, slots / 5.0)

    sc = party.get("score_components") or {}
    response_rate = float(sc.get("claim_rate", 0.5))
    return round(
        0.40 * need_match + 0.30 * distance_score + 0.15 * capacity_score + 0.15 * response_rate,
        4,
    )


def lambda_handler(event: dict[str, Any], context: Any) -> dict[str, Any]:
    ticket_id = event["ticket_id"]
    wave = int(event.get("wave", 1))

    t_tbl = tickets_table()
    ticket = t_tbl.get_item(Key={"ticket_id": ticket_id}).get("Item")
    if not ticket:
        return {"ticket_id": ticket_id, "notified": []}

    gh5 = ticket.get("geohash5")
    if not gh5:
        return {"ticket_id": ticket_id, "notified": [], "reason": "no_geohash"}

    t_lat = float(ticket.get("lat", 30.9010))
    t_lon = float(ticket.get("lon", 75.8573))
    need_type = ticket.get("need_type")
    already_notified = set(ticket.get("notified_party_ids") or [])

    rings = 1 if wave == 1 else 2
    limit = get_int_env("WAVE1_COUNT", 3) if wave == 1 else get_int_env("WAVE2_COUNT", 5)
    cells = geohash_neighbors(gh5, rings=rings)

    p_tbl = parties_table()
    candidates: list[tuple[float, dict[str, Any]]] = []
    volunteers: list[dict[str, Any]] = []

    for cell in cells:
        items = p_tbl.query(
            IndexName="geo5-type",
            KeyConditionExpression=Key("geohash5").eq(cell),
        ).get("Items", [])
        for party in items:
            pid = party["party_id"]
            if pid in already_notified:
                continue
            if party.get("verification_status") != "APPROVED" or not party.get("available", True):
                continue
            ptype = party.get("type")
            if ptype == "NGO":
                if int(party.get("capacity_open_slots", 0)) <= 0:
                    continue
                if need_type and need_type not in (party.get("needs_served") or []):
                    continue
                sc = score_ngo_candidate(party, t_lat, t_lon, need_type)
                candidates.append((sc, party))
            elif ptype in ("VOLUNTEER", "DONOR") and wave == 1:
                if not need_type or need_type in (party.get("needs_served") or []):
                    volunteers.append(party)

    candidates.sort(key=lambda x: x[0], reverse=True)
    selected = [p for _, p in candidates[:limit]]

    notifier = get_notifier()
    loc_label = ticket.get("location_text") or "nearby"
    people = ticket.get("people_count") or 1
    need_label = (need_type or "Help").capitalize()
    body = f"{need_label} needed near {loc_label}, {people} people. Tap to claim."

    notified_ids: list[str] = []
    for ngo in selected:
        notifier.send(
            ngo,
            "Winter Helpline: Help Needed",
            body,
            {"ticket_id": ticket_id, "type": "TICKET_MATCH"},
        )
        notified_ids.append(ngo["party_id"])

    # Notify nearby volunteers/donors without any caller details
    for vol in volunteers[:3]:
        notifier.send(
            vol,
            "Need Nearby",
            f"{need_label} needed near {loc_label}. Coordinated via verified NGOs.",
            {"ticket_id": ticket_id, "type": "NEED_NEARBY"},
        )

    merged = list(dict.fromkeys(list(already_notified) + notified_ids))
    now = utc_now_iso()
    update_expr = "SET notified_party_ids = :np, updated_at = :u"
    expr_vals: dict[str, Any] = {":np": merged, ":u": now}
    if ticket.get("status") in (TicketStatus.TRIAGED.value, TicketStatus.MATCHING.value) and notified_ids:
        update_expr += ", #s = :s"
        expr_vals[":s"] = TicketStatus.NOTIFIED.value
        t_tbl.update_item(
            Key={"ticket_id": ticket_id},
            UpdateExpression=update_expr,
            ExpressionAttributeNames={"#s": "status"},
            ExpressionAttributeValues=to_ddb(expr_vals),
        )
    else:
        t_tbl.update_item(
            Key={"ticket_id": ticket_id},
            UpdateExpression=update_expr,
            ExpressionAttributeValues=to_ddb(expr_vals),
        )

    append_event(
        ticket_id,
        "WAVE_NOTIFIED",
        actor="system",
        to_status=TicketStatus.NOTIFIED.value if notified_ids else None,
        payload={"wave": wave, "notified_party_ids": notified_ids},
    )
    log_event(logger, "Wave matching completed", ticket_id=ticket_id, wave=wave, count=len(notified_ids))
    return {"ticket_id": ticket_id, "wave": wave, "notified": notified_ids}
