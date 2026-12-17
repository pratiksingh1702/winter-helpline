"""Step Functions lifecycle helper steps."""

from datetime import datetime, timedelta, timezone
from typing import Any

from wh_common.db import parties_table, tickets_table, to_ddb
from wh_common.events import append_event, utc_now_iso
from wh_common.logging_utils import get_logger, log_event
from wh_common.models import TicketStatus
from wh_common.notifier import get_notifier

logger = get_logger(__name__)


def lambda_handler(event: dict[str, Any], context: Any) -> dict[str, Any]:
    action = event["action"]
    ticket_id = event["ticket_id"]
    tbl = tickets_table()
    now = utc_now_iso()

    if action == "init":
        scale = float(event.get("sla_scale", 1.0))
        deadline = (datetime.now(timezone.utc) + timedelta(seconds=int(600 * scale))).strftime("%Y-%m-%dT%H:%M:%SZ")
        tbl.update_item(
            Key={"ticket_id": ticket_id},
            UpdateExpression="SET #s = :s, sla_scale = :sc, sla_deadline = :dl, updated_at = :u",
            ExpressionAttributeNames={"#s": "status"},
            ExpressionAttributeValues=to_ddb(
                {":s": TicketStatus.MATCHING.value, ":sc": scale, ":dl": deadline, ":u": now}
            ),
        )
        return {
            "ticket_id": ticket_id,
            "sla_scale": scale,
            "waits": {
                "wait1_seconds": max(1, int(180 * scale)),
                "wait2_seconds": max(1, int(240 * scale)),
                "wait3_seconds": max(1, int(180 * scale)),
                "arranged_wait_seconds": max(1, int(1200 * scale)),
            },
        }

    if action == "check_claim":
        item = tbl.get_item(Key={"ticket_id": ticket_id}).get("Item") or {}
        claimed = bool(item.get("claimed_by_party_id"))
        return {"claimed": claimed}

    if action == "operator_alert":
        tbl.update_item(
            Key={"ticket_id": ticket_id},
            UpdateExpression="SET operator_alert = :oa, updated_at = :u",
            ExpressionAttributeValues={":oa": True, ":u": now},
        )
        append_event(ticket_id, "OPERATOR_ALERTED", actor="system")
        log_event(logger, "Operator alerted for unclaimed ticket", ticket_id=ticket_id)
        return {"alerted": True}

    if action == "finalize_escalated":
        item = tbl.get_item(Key={"ticket_id": ticket_id}).get("Item") or {}
        if item.get("claimed_by_party_id"):
            return {"status": item.get("status")}
        tbl.update_item(
            Key={"ticket_id": ticket_id},
            UpdateExpression="SET #s = :s, operator_task = :ot, updated_at = :u",
            ExpressionAttributeNames={"#s": "status"},
            ExpressionAttributeValues={
                ":s": TicketStatus.ESCALATED.value,
                ":ot": "Call the person back: nothing found. Decide whether to contact local emergency services or authorities.",
                ":u": now,
            },
        )
        append_event(
            ticket_id,
            "ESCALATED",
            actor="system",
            from_status=item.get("status"),
            to_status=TicketStatus.ESCALATED.value,
        )
        return {"status": TicketStatus.ESCALATED.value}

    if action == "on_claimed":
        item = tbl.get_item(Key={"ticket_id": ticket_id}).get("Item") or {}
        channel = item.get("channel", "")
        if channel in ("MISSED_CALL", "CALLBACK_RECORDING"):
            party = parties_table().get_item(Key={"party_id": item.get("claimed_by_party_id", "")}).get("Item") or {}
            ngo_name = party.get("name", "An approved NGO")
            tbl.update_item(
                Key={"ticket_id": ticket_id},
                UpdateExpression="SET operator_task = :ot, updated_at = :u",
                ExpressionAttributeValues={":ot": f"Tell the caller: {ngo_name} will help.", ":u": now},
            )
        return {"notified_caller": True}

    if action == "check_arranged":
        item = tbl.get_item(Key={"ticket_id": ticket_id}).get("Item") or {}
        if item.get("status") == TicketStatus.CLAIMED.value:
            tbl.update_item(
                Key={"ticket_id": ticket_id},
                UpdateExpression="SET claimed_no_progress = :cnp, updated_at = :u",
                ExpressionAttributeValues={":cnp": True, ":u": now},
            )
            append_event(ticket_id, "CLAIMED_NO_PROGRESS", actor="system")
        return {"checked": True}

    if action == "lifecycle_error":
        tbl.update_item(
            Key={"ticket_id": ticket_id},
            UpdateExpression="SET #s = :s, updated_at = :u",
            ExpressionAttributeNames={"#s": "status"},
            ExpressionAttributeValues={":s": TicketStatus.ESCALATED.value, ":u": now},
        )
        append_event(ticket_id, "LIFECYCLE_ERROR", actor="system", to_status=TicketStatus.ESCALATED.value)
        return {"status": TicketStatus.ESCALATED.value}

    return {"ignored": True}
