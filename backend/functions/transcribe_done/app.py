"""Transcribe Done Lambda: triggered by EventBridge on Transcribe job state change."""

import json
import os
from typing import Any

import boto3

from wh_common.config import get_env
from wh_common.db import tickets_table
from wh_common.events import append_event, utc_now_iso
from wh_common.logging_utils import get_logger, log_event
from wh_common.models import TicketStatus

logger = get_logger(__name__)


def lambda_handler(event: dict[str, Any], context: Any) -> dict[str, Any]:
    detail = event.get("detail", {})
    job_name = detail.get("TranscriptionJobName", "")
    job_status = detail.get("TranscriptionJobStatus", "")
    if not job_name.startswith("wh-"):
        return {"ignored": True}

    parts = job_name.split("-")
    if len(parts) < 3:
        return {"ignored": True}
    ticket_id = parts[1]
    bucket = get_env("AUDIO_BUCKET")
    transcript_key = f"transcripts/{ticket_id}.json"

    if job_status == "COMPLETED":
        tickets_table().update_item(
            Key={"ticket_id": ticket_id},
            UpdateExpression="SET transcript_key = :tk, updated_at = :u",
            ExpressionAttributeValues={":tk": transcript_key, ":u": utc_now_iso()},
        )
        append_event(
            ticket_id,
            "TRANSCRIBED",
            actor="system",
            payload={"job_name": job_name},
        )
        extract_fn = os.environ.get("EXTRACT_FUNCTION_NAME", "")
        if extract_fn:
            boto3.client("lambda").invoke(
                FunctionName=extract_fn,
                InvocationType="Event",
                Payload=json.dumps({"ticket_id": ticket_id}).encode("utf-8"),
            )
        log_event(logger, "Transcribe completed, extract invoked", ticket_id=ticket_id)
        return {"ticket_id": ticket_id, "status": "COMPLETED"}

    if job_status == "FAILED":
        tickets_table().update_item(
            Key={"ticket_id": ticket_id},
            UpdateExpression="SET #s = :s, updated_at = :u",
            ExpressionAttributeNames={"#s": "status"},
            ExpressionAttributeValues={":s": TicketStatus.UNCLEAR.value, ":u": utc_now_iso()},
        )
        append_event(
            ticket_id,
            "TRANSCRIPTION_FAILED",
            actor="system",
            to_status=TicketStatus.UNCLEAR.value,
            payload={"job_name": job_name},
        )
        log_event(logger, "Transcribe failed, moved to UNCLEAR", ticket_id=ticket_id)
        return {"ticket_id": ticket_id, "status": "FAILED"}

    return {"ticket_id": ticket_id, "status": job_status}
