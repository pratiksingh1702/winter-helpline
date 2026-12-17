"""Purge Lambda: removes PII from DynamoDB & deletes S3 audio/transcripts while keeping anonymous record."""

from datetime import datetime, timedelta, timezone
from typing import Any

import boto3

from wh_common.config import get_env
from wh_common.db import tickets_table
from wh_common.events import append_event, utc_now_iso
from wh_common.logging_utils import get_logger, log_event

logger = get_logger(__name__)

_PII_ATTRIBUTES = (
    "caller_phone",
    "caller_hash",
    "caller_display_name",
    "location_text",
    "lat",
    "lon",
    "geohash7",
    "raw_text",
    "audio_key",
    "transcript_key",
    "tracking_token_hash",
)


def purge_ticket(ticket_id: str) -> dict[str, Any]:
    tbl = tickets_table()
    item = tbl.get_item(Key={"ticket_id": ticket_id}).get("Item")
    if not item:
        return {"ticket_id": ticket_id, "skipped": "not_found"}

    bucket = get_env("AUDIO_BUCKET")
    s3 = boto3.client("s3", region_name=get_env("AWS_REGION", "ap-south-1"))
    deleted_s3 = []
    for key_attr in ("audio_key", "transcript_key"):
        key = item.get(key_attr)
        if key and bucket:
            try:
                s3.delete_object(Bucket=bucket, Key=key)
                deleted_s3.append(key)
            except Exception as exc:
                log_event(logger, "S3 delete warning", ticket_id=ticket_id, error=type(exc).__name__)

    now = utc_now_iso()
    tbl.update_item(
        Key={"ticket_id": ticket_id},
        UpdateExpression="SET purged_at = :p, updated_at = :u REMOVE " + ", ".join(_PII_ATTRIBUTES),
        ExpressionAttributeValues={":p": now, ":u": now},
    )
    append_event(
        ticket_id,
        "PII_PURGED",
        actor="system",
        payload={"deleted_s3_count": len(deleted_s3)},
    )
    log_event(logger, "Ticket PII purged", ticket_id=ticket_id, deleted_s3_count=len(deleted_s3))
    return {"ticket_id": ticket_id, "purged": True, "deleted_s3_count": len(deleted_s3)}


def lambda_handler(event: dict[str, Any], context: Any) -> dict[str, Any]:
    if event.get("ticket_id"):
        return purge_ticket(event["ticket_id"])

    # Daily backstop: purge any ticket older than 7 days in any state, and strip caller_hash > 1h
    now_dt = datetime.now(timezone.utc)
    cutoff_7d = (now_dt - timedelta(days=7)).strftime("%Y-%m-%dT%H:%M:%SZ")
    cutoff_1h = (now_dt - timedelta(hours=1)).strftime("%Y-%m-%dT%H:%M:%SZ")

    tbl = tickets_table()
    items = tbl.scan(Limit=500).get("Items", [])
    purged_7d = 0
    stripped_hash = 0
    for it in items:
        if it.get("purged_at"):
            continue
        created = it.get("created_at", "")
        if created and created < cutoff_7d:
            purge_ticket(it["ticket_id"])
            purged_7d += 1
        elif created and created < cutoff_1h and it.get("caller_hash") and it.get("status") in ("RESOLVED", "CLOSED_NO_MATCH", "CANCELLED"):
            tbl.update_item(
                Key={"ticket_id": it["ticket_id"]},
                UpdateExpression="REMOVE caller_hash",
            )
            stripped_hash += 1
    return {"purged_7d": purged_7d, "stripped_hash": stripped_hash}
