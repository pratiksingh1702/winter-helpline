"""Recording Ingest Lambda: matches S3 inbox/recordings/* to NEEDS_DETAILS tickets and starts Transcribe."""

import os
import re
from datetime import datetime, timedelta, timezone
from typing import Any
from urllib.parse import unquote_plus

import boto3
from boto3.dynamodb.conditions import Key

from wh_common.config import get_env, get_ssm_parameter
from wh_common.db import tickets_table, to_ddb
from wh_common.events import append_event, utc_now_iso
from wh_common.ids import generate_ulid, hash_phone, normalize_phone_e164
from wh_common.logging_utils import get_logger, log_event
from wh_common.models import Channel, TicketStatus

logger = get_logger(__name__)

_EXT_TO_FORMAT = {
    ".mp3": "mp3",
    ".wav": "wav",
    ".mp4": "mp4",
    ".m4a": "m4a",
    ".ogg": "ogg",
    ".webm": "webm",
    ".amr": "amr",
    ".flac": "flac",
}


def _extract_phone_from_filename(key: str) -> str | None:
    for m in re.findall(r"(\+?\d{10,13})", key):
        try:
            return normalize_phone_e164(m)
        except ValueError:
            continue
    return None


def _start_transcribe(bucket: str, key: str, ticket_id: str) -> str:
    transcribe = boto3.client("transcribe", region_name=get_env("AWS_REGION", "ap-south-1"))
    _, ext = os.path.splitext(key.lower())
    media_format = _EXT_TO_FORMAT.get(ext, "mp3")
    job_name = f"wh-{ticket_id}-{generate_ulid()[-8:]}"
    try:
        transcribe.start_transcription_job(
            TranscriptionJobName=job_name,
            Media={"MediaFileUri": f"s3://{bucket}/{key}"},
            MediaFormat=media_format,
            IdentifyLanguage=True,
            LanguageOptions=["hi-IN", "en-IN"],
            OutputBucketName=bucket,
            OutputKey=f"transcripts/{ticket_id}.json",
        )
    except transcribe.exceptions.BadRequestException:
        transcribe.start_transcription_job(
            TranscriptionJobName=job_name,
            Media={"MediaFileUri": f"s3://{bucket}/{key}"},
            MediaFormat=media_format,
            LanguageCode="hi-IN",
            OutputBucketName=bucket,
            OutputKey=f"transcripts/{ticket_id}.json",
        )
    return job_name


def lambda_handler(event: dict[str, Any], context: Any) -> dict[str, Any]:
    tbl = tickets_table()
    bucket_default = get_env("AUDIO_BUCKET")
    processed = []

    for record in event.get("Records", []):
        bucket = record["s3"]["bucket"]["name"] or bucket_default
        key = unquote_plus(record["s3"]["object"]["key"])
        if not key.startswith("inbox/recordings/"):
            continue

        cutoff_2h = (datetime.now(timezone.utc) - timedelta(hours=2)).strftime("%Y-%m-%dT%H:%M:%SZ")
        matched_ticket = None

        phone = _extract_phone_from_filename(key)
        if phone:
            salt = get_ssm_parameter(get_env("PHONE_HASH_SALT_PARAM"), with_decryption=True)
            c_hash = hash_phone(phone, salt)
            items = tbl.query(
                IndexName="caller-created",
                KeyConditionExpression=Key("caller_hash").eq(c_hash) & Key("created_at").gte(cutoff_2h),
                ScanIndexForward=False,
                Limit=5,
            ).get("Items", [])
            for it in items:
                if it.get("status") == TicketStatus.NEEDS_DETAILS.value:
                    matched_ticket = it
                    break

        if not matched_ticket:
            recent = tbl.query(
                IndexName="status-created",
                KeyConditionExpression=Key("status").eq(TicketStatus.NEEDS_DETAILS.value) & Key("created_at").gte(cutoff_2h),
                ScanIndexForward=False,
                Limit=1,
            ).get("Items", [])
            if recent:
                matched_ticket = recent[0]

        now = utc_now_iso()
        if not matched_ticket:
            tid = generate_ulid()
            tbl.put_item(
                Item=to_ddb(
                    {
                        "ticket_id": tid,
                        "status": TicketStatus.UNCLEAR.value,
                        "channel": Channel.CALLBACK_RECORDING.value,
                        "audio_key": key,
                        "unmatched_recording": True,
                        "consent_recorded": False,
                        "created_at": now,
                        "updated_at": now,
                        "demo": False,
                    }
                )
            )
            append_event(tid, "UNMATCHED_RECORDING", actor="phone_bridge", to_status=TicketStatus.UNCLEAR.value)
            log_event(logger, "Unmatched recording queued for operator", ticket_id=tid)
            processed.append({"ticket_id": tid, "matched": False})
            continue

        tid = matched_ticket["ticket_id"]
        tbl.update_item(
            Key={"ticket_id": tid},
            UpdateExpression="SET #s = :s, audio_key = :ak, channel = :ch, updated_at = :u",
            ExpressionAttributeNames={"#s": "status"},
            ExpressionAttributeValues={
                ":s": TicketStatus.EXTRACTING.value,
                ":ak": key,
                ":ch": Channel.CALLBACK_RECORDING.value,
                ":u": now,
            },
        )
        job_name = _start_transcribe(bucket, key, tid)
        append_event(tid, "RECORDING_ATTACHED", actor="phone_bridge", to_status=TicketStatus.EXTRACTING.value, payload={"job_name": job_name})
        log_event(logger, "Recording matched and Transcribe started", ticket_id=tid, job_name=job_name)
        processed.append({"ticket_id": tid, "matched": True, "job_name": job_name})

    return {"processed": processed}
