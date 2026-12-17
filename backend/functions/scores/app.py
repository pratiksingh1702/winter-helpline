"""Scores Lambda: computes aggregate NGO transparency score components."""

import statistics
from datetime import datetime
from typing import Any

from boto3.dynamodb.conditions import Attr

from wh_common.db import parties_table, tickets_table, to_ddb


def _parse_iso(ts: str | None) -> float | None:
    if not ts:
        return None
    try:
        return datetime.fromisoformat(ts.replace("Z", "+00:00")).timestamp()
    except ValueError:
        return None


def compute_ngo_scores(party_id: str) -> dict[str, Any]:
    all_tickets = tickets_table().scan(Limit=500).get("Items", [])
    notified_count = 0
    claimed_tickets = []
    for t in all_tickets:
        if party_id in (t.get("notified_party_ids") or []):
            notified_count += 1
        if t.get("claimed_by_party_id") == party_id:
            claimed_tickets.append(t)

    claimed_count = len(claimed_tickets)
    resolved = [t for t in claimed_tickets if t.get("status") == "RESOLVED"]
    confirmed_yes = [t for t in resolved if t.get("recipient_confirmed") is True]
    confirmed_asked = [t for t in resolved if t.get("recipient_confirmed") is not None]

    claim_times = []
    for t in claimed_tickets:
        c_at = _parse_iso(t.get("created_at"))
        cl_at = _parse_iso(t.get("claimed_at"))
        if c_at and cl_at and cl_at >= c_at:
            claim_times.append(cl_at - c_at)

    n = claimed_count
    if n < 5:
        return {
            "n": n,
            "verified_completed_count": len(resolved),
            "insufficient_data": True,
        }

    return {
        "n": n,
        "verified_completed_count": len(resolved),
        "median_seconds_to_claim": int(statistics.median(claim_times)) if claim_times else None,
        "claim_rate": round(claimed_count / max(1, notified_count), 3),
        "resolution_rate": round(len(resolved) / max(1, claimed_count), 3),
        "recipient_confirmation_rate": (
            round(len(confirmed_yes) / len(confirmed_asked), 3) if confirmed_asked else None
        ),
        "insufficient_data": False,
    }


def lambda_handler(event: dict[str, Any], context: Any) -> dict[str, Any]:
    p_tbl = parties_table()
    party_id = event.get("party_id")
    if party_id:
        party_ids = [party_id]
    else:
        ngos = p_tbl.scan(FilterExpression=Attr("type").eq("NGO") & Attr("verification_status").eq("APPROVED")).get("Items", [])
        party_ids = [p["party_id"] for p in ngos]

    updated = {}
    for pid in party_ids:
        existing = p_tbl.get_item(Key={"party_id": pid}).get("Item") or {}
        # Preserve seeded demo scores when sample size from live tickets is 0
        scores = compute_ngo_scores(pid)
        if existing.get("demo") and scores["n"] == 0 and (existing.get("score_components") or {}).get("n", 0) > 0:
            continue
        p_tbl.update_item(
            Key={"party_id": pid},
            UpdateExpression="SET score_components = :sc",
            ExpressionAttributeValues={":sc": to_ddb(scores)},
        )
        updated[pid] = scores
    return {"updated": updated}
