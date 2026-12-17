"""Transcribe Start Lambda: triggered on S3 audio upload, starts batch Transcribe job."""

import os
from typing import Any
from urllib.parse import unquote_plus

import boto3

from wh_common.config import get_env
from wh_common.db import tickets_table
from wh_common.events import append_event, utc_now_iso
from wh_common.ids import generate_ulid
from wh_common.logging_utils import get_logger, log_event
from wh_common.models import TicketStatus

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


def lambda_handler(event: dict[str, Any], context: Any) -> dict[str, Any]:
    transcribe = boto3.client("transcribe", region_name=get_env("AWS_REGION", "ap-south-1"))
    bucket_default = get_env("AUDIO_BUCKET")
    started = []

    for record in event.get("Records", []):
        bucket = record["s3"]["bucket"]["name"] or bucket_default
        key = unquote_plus(record["s3"]["object"]["key"])
        if not key.startswith("uploads/"):
            continue
        parts = key.split("/")
        if len(parts) < 3:
            continue
        ticket_id = parts[1]
        _, ext = os.path.splitext(key.lower())
        media_format = _EXT_TO_FORMAT.get(ext, "mp3")
        job_name = f"wh-{ticket_id}-{generate_ulid()[-8:]}"
        media_uri = f"s3://{bucket}/{key}"
        output_key = f"transcripts/{ticket_id}.json"

        try:
            transcribe.start_transcription_job(
                TranscriptionJobName=job_name,
                Media={"MediaFileUri": media_uri},
                MediaFormat=media_format,
                IdentifyLanguage=True,
                LanguageOptions=["hi-IN", "en-IN"],
                OutputBucketName=bucket,
                OutputKey=output_key,
            )
        except transcribe.exceptions.BadRequestException:
            # Fallback to forced hi-IN if IdentifyLanguage fails on format/region
            transcribe.start_transcription_job(
                TranscriptionJobName=job_name,
                Media={"MediaFileUri": media_uri},
                MediaFormat=media_format,
                LanguageCode="hi-IN",
                OutputBucketName=bucket,
                OutputKey=output_key,
            )

        tickets_table().update_item(
            Key={"ticket_id": ticket_id},
            UpdateExpression="SET #s = :s, audio_key = :ak, updated_at = :u",
            ExpressionAttributeNames={"#s": "status"},
            ExpressionAttributeValues={
                ":s": TicketStatus.EXTRACTING.value,
                ":ak": key,
                ":u": utc_now_iso(),
            },
        )
        append_event(
            ticket_id,
            "TRANSCRIBE_STARTED",
            actor="system",
            payload={"job_name": job_name, "media_format": media_format},
        )
        log_event(logger, "Transcribe job started", ticket_id=ticket_id, job_name=job_name)
        started.append(job_name)

    return {"started": started}
