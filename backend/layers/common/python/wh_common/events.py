"""Append-only audit log helper for wh-events."""

from datetime import datetime, timezone
from typing import Any
from wh_common.db import events_table, to_ddb
from wh_common.ids import generate_ulid


def utc_now_iso() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def append_event(
    entity_id: str,
    event_type: str,
    actor: str = "system",
    from_status: str | None = None,
    to_status: str | None = None,
    payload: dict[str, Any] | None = None,
) -> dict[str, Any]:
    """Append an audit event to wh-events. Never pass PII in payload."""
    ts = utc_now_iso()
    ulid = generate_ulid()
    item: dict[str, Any] = {
        "ticket_id": entity_id,
        "ts_ulid": f"{ts}#{ulid}",
        "type": event_type,
        "actor": actor,
        "created_at": ts,
    }
    if from_status is not None:
        item["from_status"] = from_status
    if to_status is not None:
        item["to_status"] = to_status
    if payload:
        item["payload"] = payload
    events_table().put_item(Item=to_ddb(item))
    return item
