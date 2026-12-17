"""Extract Lambda: uses Bedrock Converse with prompt v1 and strict JSON schema validation."""

import json
import os
import re
from pathlib import Path
from typing import Any

import boto3
from jsonschema import ValidationError, validate

from wh_common.config import get_env
from wh_common.db import tickets_table, to_ddb
from wh_common.events import append_event, utc_now_iso
from wh_common.logging_utils import get_logger, log_event
from wh_common.models import TicketStatus
from wh_common.schemas import EXTRACTION_RESULT_SCHEMA

logger = get_logger(__name__)
_PROMPT_PATH = Path(__file__).resolve().parent / "extract_v1.txt"


def _load_system_prompt() -> str:
    return _PROMPT_PATH.read_text(encoding="utf-8")


def _strip_fences(raw: str) -> str:
    cleaned = raw.strip()
    cleaned = re.sub(r"^```(?:json)?\s*", "", cleaned)
    cleaned = re.sub(r"\s*```$", "", cleaned)
    return cleaned.strip()


def _read_input_text(ticket: dict[str, Any]) -> str:
    parts = []
    if ticket.get("raw_text"):
        parts.append(str(ticket["raw_text"]))
    if ticket.get("keywords"):
        parts.append("Keywords: " + ", ".join(str(k) for k in ticket["keywords"]))
    if ticket.get("location_text"):
        parts.append("Location hint: " + str(ticket["location_text"]))
    if ticket.get("transcript_key"):
        s3 = boto3.client("s3", region_name=get_env("AWS_REGION", "ap-south-1"))
        obj = s3.get_object(Bucket=get_env("AUDIO_BUCKET"), Key=ticket["transcript_key"])
        data = json.loads(obj["Body"].read().decode("utf-8"))
        transcripts = data.get("results", {}).get("transcripts", [])
        if transcripts:
            parts.append(transcripts[0].get("transcript", ""))
    return "\n".join(p for p in parts if p).strip()


def _invoke_bedrock(system_prompt: str, user_text: str) -> dict[str, Any]:
    region = get_env("BEDROCK_REGION", "ap-south-1")
    model_id = get_env("BEDROCK_MODEL_ID", "amazon.nova-lite-v1:0")
    client = boto3.client("bedrock-runtime", region_name=region)

    messages = [
        {
            "role": "user",
            "content": [{"text": f"<<<UNTRUSTED_INPUT>>>\n{user_text}\n<<<END_UNTRUSTED_INPUT>>>"}],
        }
    ]
    resp = client.converse(
        modelId=model_id,
        system=[{"text": system_prompt}],
        messages=messages,
        inferenceConfig={"temperature": 0.1, "maxTokens": 500},
    )
    raw = resp["output"]["message"]["content"][0]["text"]
    parsed = json.loads(_strip_fences(raw))
    try:
        validate(instance=parsed, schema=EXTRACTION_RESULT_SCHEMA)
        return parsed
    except ValidationError as exc:
        # Retry once with the validation error appended
        messages.append({"role": "assistant", "content": [{"text": raw}]})
        messages.append(
            {
                "role": "user",
                "content": [{"text": f"JSON schema validation failed: {exc.message}. Return ONLY valid JSON matching the schema."}],
            }
        )
        retry_resp = client.converse(
            modelId=model_id,
            system=[{"text": system_prompt}],
            messages=messages,
            inferenceConfig={"temperature": 0.0, "maxTokens": 500},
        )
        retry_raw = retry_resp["output"]["message"]["content"][0]["text"]
        retry_parsed = json.loads(_strip_fences(retry_raw))
        validate(instance=retry_parsed, schema=EXTRACTION_RESULT_SCHEMA)
        return retry_parsed


def lambda_handler(event: dict[str, Any], context: Any) -> dict[str, Any]:
    ticket_id = event.get("ticket_id")
    if not ticket_id:
        return {"error": "missing ticket_id"}

    tbl = tickets_table()
    ticket = tbl.get_item(Key={"ticket_id": ticket_id}).get("Item")
    if not ticket:
        return {"error": "ticket_not_found"}

    user_text = _read_input_text(ticket)
    if not user_text:
        tbl.update_item(
            Key={"ticket_id": ticket_id},
            UpdateExpression="SET #s = :s, updated_at = :u",
            ExpressionAttributeNames={"#s": "status"},
            ExpressionAttributeValues={":s": TicketStatus.UNCLEAR.value, ":u": utc_now_iso()},
        )
        append_event(ticket_id, "EXTRACTION_EMPTY_INPUT", actor="system", to_status=TicketStatus.UNCLEAR.value)
        return {"ticket_id": ticket_id, "status": TicketStatus.UNCLEAR.value}

    try:
        extracted = _invoke_bedrock(_load_system_prompt(), user_text)
    except Exception as exc:
        log_event(logger, "Extraction failed", ticket_id=ticket_id, error_type=type(exc).__name__)
        tbl.update_item(
            Key={"ticket_id": ticket_id},
            UpdateExpression="SET #s = :s, updated_at = :u",
            ExpressionAttributeNames={"#s": "status"},
            ExpressionAttributeValues={":s": TicketStatus.UNCLEAR.value, ":u": utc_now_iso()},
        )
        append_event(
            ticket_id,
            "EXTRACTION_FAILED",
            actor="system",
            to_status=TicketStatus.UNCLEAR.value,
            payload={"error": type(exc).__name__},
        )
        return {"ticket_id": ticket_id, "status": TicketStatus.UNCLEAR.value}

    now = utc_now_iso()
    tbl.update_item(
        Key={"ticket_id": ticket_id},
        UpdateExpression=(
            "SET intent = :in, need_type = :nt, urgency = :ur, "
            "location_text = if_not_exists(location_text, :lt), "
            "people_count = :pc, summary_en = :su, confidence = :cf, "
            "missing_fields = :mf, safety_flags = :sf, #lang = :lg, "
            "follow_up_question_hi = :fqh, follow_up_question_en = :fqe, updated_at = :u"
        ),
        ExpressionAttributeNames={"#lang": "language"},
        ExpressionAttributeValues=to_ddb(
            {
                ":in": extracted["intent"],
                ":nt": extracted["need_or_offer_type"],
                ":ur": extracted["urgency"],
                ":lt": extracted["location_text"],
                ":pc": extracted["people_count"],
                ":su": extracted["summary_en"][:200],
                ":cf": extracted["confidence"],
                ":mf": extracted["missing_fields"],
                ":sf": extracted["safety_flags"],
                ":lg": extracted["language"],
                ":fqh": extracted["follow_up_question_hi"],
                ":fqe": extracted["follow_up_question_en"],
                ":u": now,
            }
        ),
    )
    append_event(
        ticket_id,
        "EXTRACTED",
        actor="system",
        payload={
            "prompt_version": get_env("PROMPT_VERSION", "extract_v1"),
            "intent": extracted["intent"],
            "confidence": str(extracted["confidence"]),
        },
    )

    triage_fn = os.environ.get("TRIAGE_FUNCTION_NAME", "")
    if triage_fn:
        boto3.client("lambda").invoke(
            FunctionName=triage_fn,
            InvocationType="Event",
            Payload=json.dumps({"ticket_id": ticket_id, "input_text": user_text}).encode("utf-8"),
        )
    return {"ticket_id": ticket_id, "extracted_intent": extracted["intent"]}
