"""Extract Lambda: configurable chain (bedrock -> external_llm -> rule_fallback) with JSON schema validation."""

import json
import os
import re
import time
import urllib.error
import urllib.request
from pathlib import Path
from typing import Any

import boto3
from botocore.exceptions import ClientError
from jsonschema import ValidationError, validate

from wh_common.config import get_bool_env, get_env, get_ssm_parameter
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
        kw_str = ", ".join(str(k) for k in ticket["keywords"])
        parts.append(
            f"User selected quick-help keywords (treat as NEED unless offer/donate is indicated): {kw_str}"
        )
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


class _NonRetryableHttpError(Exception):
    def __init__(self, status_code: int):
        self.status_code = status_code
        super().__init__(f"HTTP_{status_code}")


def _post_chat_completions(
    base_url: str,
    api_key: str,
    model: str,
    messages: list[dict[str, str]],
    temperature: float = 0.1,
) -> str:
    """OpenAI-compatible /chat/completions call.

    NOTE: When EXTERNAL_LLM_ENABLED=true, ONLY the transcript/input text and extraction
    instructions are sent outside AWS. Never send phone numbers, hashes, ticket IDs,
    names, or coordinates.
    """
    url = base_url.rstrip("/") + "/chat/completions"
    payload = json.dumps(
        {
            "model": model,
            "messages": messages,
            "temperature": temperature,
            "max_tokens": 1500,
            "response_format": {"type": "json_object"},
        }
    ).encode("utf-8")

    for attempt in range(2):
        req = urllib.request.Request(
            url,
            data=payload,
            method="POST",
            headers={
                "Content-Type": "application/json",
                "Authorization": f"Bearer {api_key}",
                "User-Agent": "winter-helpline/1.0",
            },
        )
        try:
            with urllib.request.urlopen(req, timeout=8) as resp:
                body = json.loads(resp.read().decode("utf-8"))
                return body["choices"][0]["message"]["content"]
        except urllib.error.HTTPError as exc:
            # No retry on 4xx (including 429 rate-limit); fail over immediately.
            if 400 <= exc.code < 500:
                raise _NonRetryableHttpError(exc.code) from exc
            if attempt == 1:
                raise
        except (urllib.error.URLError, TimeoutError, OSError):
            if attempt == 1:
                raise
    raise RuntimeError("unreachable")


def _invoke_external_llm(system_prompt: str, user_text: str) -> dict[str, Any]:
    base_url = get_ssm_parameter(get_env("EXTERNAL_LLM_BASE_URL_PARAM"), with_decryption=True)
    model = get_ssm_parameter(get_env("EXTERNAL_LLM_MODEL_PARAM"), with_decryption=True)
    api_key = get_ssm_parameter(get_env("EXTERNAL_LLM_API_KEY_PARAM"), with_decryption=True)

    messages = [
        {"role": "system", "content": system_prompt},
        {"role": "user", "content": f"<<<UNTRUSTED_INPUT>>>\n{user_text}\n<<<END_UNTRUSTED_INPUT>>>"},
    ]
    raw = _post_chat_completions(base_url, api_key, model, messages, temperature=0.1)
    try:
        parsed = json.loads(_strip_fences(raw))
        validate(instance=parsed, schema=EXTRACTION_RESULT_SCHEMA)
        return parsed
    except (json.JSONDecodeError, ValidationError) as exc:
        # One repair retry with validation error
        messages.append({"role": "assistant", "content": raw})
        messages.append(
            {
                "role": "user",
                "content": f"JSON validation failed ({exc}). Return ONLY valid JSON matching the schema.",
            }
        )
        retry_raw = _post_chat_completions(base_url, api_key, model, messages, temperature=0.0)
        retry_parsed = json.loads(_strip_fences(retry_raw))
        validate(instance=retry_parsed, schema=EXTRACTION_RESULT_SCHEMA)
        return retry_parsed


def _rule_based_extract(user_text: str) -> dict[str, Any]:
    """Deterministic Hindi/Hinglish/English fallback (includes Devanagari loanwords)."""
    lower = user_text.lower()
    is_hindi = any("\u0900" <= c <= "\u097f" for c in user_text)
    lang = "hi" if is_hindi else "en"

    is_offer = any(w in lower for w in ("दान", "donate", "offer", "मेरे पास", "i have", "give"))
    is_need = any(
        w in lower
        for w in (
            "चाहिए", "need", "chahiye", "help", "मदद", "सोने", "जगह", "तकलीफ़", "तकलीफ",
            "नीड", "हेल्प", "ठंड लग", "डर",
        )
    )
    intent = "OFFER" if (is_offer and not is_need) else ("NEED" if is_need else "UNCLEAR")

    need_type = None
    if any(w in lower for w in ("साँस", "सांस", "breath", "chest", "bleeding", "medical", "doctor", "तकलीफ़", "तकलीफ", "मेडिकल")):
        need_type = "MEDICAL"
    elif any(w in lower for w in ("सोने", "जगह", "shelter", "rehne", "stay", "place", "शेल्टर")):
        need_type = "SHELTER"
    elif any(w in lower for w in ("कंबल", "blanket", "kambal", "ब्लैंकेट", "ब्लैंकेट्स")):
        need_type = "BLANKET"
    elif any(w in lower for w in ("खाना", "food", "roti", "meal", "फूड")):
        need_type = "FOOD"

    safety_flags: list[str] = []
    urgency = "MEDIUM"
    if any(w in lower for w in ("साँस", "सांस", "breath", "chest pain", "collapsed", "unconscious")):
        urgency = "LIFE_THREATENING"
        safety_flags.append("medical_emergency")
    elif need_type == "SHELTER":
        urgency = "HIGH"
        safety_flags.append("exposure")
    if any(w in lower for w in ("पिताजी", "father", "elderly", "बुजुर्ग", "old")):
        safety_flags.append("elderly")

    location_text = None
    landmark = None
    for pat, label in (
        (("बस स्टैंड", "bus stand"), "Ludhiana Bus Stand"),
        (("रेलवे स्टेशन", "railway station"), "Ludhiana Railway Station"),
        (("घंटाघर", "clock tower", "ghanta ghar"), "Clock Tower, Ludhiana"),
        (("सराभा नगर", "sarabha nagar"), "Sarabha Nagar, Ludhiana"),
        (("मॉडल टाउन", "model town"), "Model Town, Ludhiana"),
    ):
        if any(p in lower for p in pat):
            location_text = label
            landmark = label.split(",")[0]
            break

    if not location_text:
        m_loc = re.search(r"([^\s,]+)\s+(?:स्टेशन|station)", user_text, flags=re.IGNORECASE)
        if m_loc:
            place = m_loc.group(1).strip()
            location_text = f"{place} Station"
            landmark = location_text

    num = None
    m = re.search(r"\b(\d{1,3})\b", lower)
    if m:
        num = int(m.group(1))
    else:
        for word, val in (("पाँच", 5), ("पांच", 5), ("दो", 2), ("तीन", 3), ("चार", 4), ("एक", 1), ("two", 2), ("five", 5)):
            if word in lower:
                num = val
                break

    people_count = num if intent == "NEED" else None
    quantity = num if intent == "OFFER" else None
    if intent == "NEED" and people_count is None:
        people_count = 1

    missing: list[str] = []
    if not location_text:
        missing.append("location")
    if not need_type:
        missing.append("need_type")

    if intent == "UNCLEAR" or (not need_type and not location_text):
        intent = "UNCLEAR"
        confidence = 0.3
    elif missing:
        confidence = 0.75
    else:
        confidence = 0.85

    summary_en = f"{intent}: {need_type or 'UNKNOWN'} at {location_text or 'unknown location'}."[:200]
    fq_hi = "आपको किस चीज़ की ज़रूरत है और आप अभी कहाँ हैं?" if intent == "UNCLEAR" or missing else None
    fq_en = "What help do you need and where are you located?" if intent == "UNCLEAR" or missing else None

    result = {
        "intent": intent,
        "need_or_offer_type": need_type,
        "urgency": urgency,
        "location_text": location_text,
        "landmark": landmark,
        "people_count": people_count,
        "caller_description": None,
        "quantity": quantity,
        "language": lang,
        "confidence": confidence,
        "missing_fields": missing,
        "safety_flags": safety_flags,
        "summary_en": summary_en,
        "follow_up_question_hi": fq_hi,
        "follow_up_question_en": fq_en,
    }
    validate(instance=result, schema=EXTRACTION_RESULT_SCHEMA)
    return result


def run_extractor_chain(system_prompt: str, user_text: str) -> tuple[dict[str, Any], str, int, list[dict[str, str]]]:
    """Run configured extractor chain and return (extracted, extractor_name, latency_ms, failures)."""
    chain = [c.strip() for c in get_env("EXTRACTOR_CHAIN", "bedrock,external_llm,rule_fallback").split(",") if c.strip()]
    ext_enabled = get_bool_env("EXTERNAL_LLM_ENABLED", False)
    failures: list[dict[str, str]] = []

    for name in chain:
        if name == "external_llm" and not ext_enabled:
            continue
        t0 = time.monotonic()
        try:
            if name == "bedrock":
                res = _invoke_bedrock(system_prompt, user_text)
            elif name == "external_llm":
                res = _invoke_external_llm(system_prompt, user_text)
            elif name == "rule_fallback":
                res = _rule_based_extract(user_text)
            else:
                continue
            latency_ms = int((time.monotonic() - t0) * 1000)
            return res, name, latency_ms, failures
        except ClientError as exc:
            err_code = exc.response.get("Error", {}).get("Code", type(exc).__name__)
            failures.append({"extractor": name, "reason": err_code})
        except _NonRetryableHttpError as exc:
            failures.append({"extractor": name, "reason": f"HTTP_{exc.status_code}"})
        except Exception as exc:
            failures.append({"extractor": name, "reason": type(exc).__name__})

    raise RuntimeError("All extractors in chain failed")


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
        extracted, extractor_used, latency_ms, failures = run_extractor_chain(_load_system_prompt(), user_text)
    except Exception as exc:
        log_event(logger, "All extractors failed", ticket_id=ticket_id, error_type=type(exc).__name__)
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

    log_event(
        logger,
        "Extraction succeeded",
        ticket_id=ticket_id,
        extractor=extractor_used,
        latency_ms=latency_ms,
        failures=failures,
    )

    now = utc_now_iso()
    fields = {
        "intent": (":in", extracted["intent"]),
        "need_type": (":nt", extracted["need_or_offer_type"]),
        "urgency": (":ur", extracted["urgency"]),
        "people_count": (":pc", extracted["people_count"]),
        "quantity": (":qt", extracted["quantity"]),
        "summary_en": (":su", extracted["summary_en"][:200]),
        "confidence": (":cf", extracted["confidence"]),
        "missing_fields": (":mf", extracted["missing_fields"]),
        "safety_flags": (":sf", extracted["safety_flags"]),
        "follow_up_question_hi": (":fqh", extracted["follow_up_question_hi"]),
        "follow_up_question_en": (":fqe", extracted["follow_up_question_en"]),
        "updated_at": (":u", now),
    }
    set_clauses = ["#lang = :lg"]
    attr_names = {"#lang": "language"}
    attr_vals: dict[str, Any] = {":lg": extracted["language"]}
    if extracted["location_text"] is not None:
        set_clauses.append("location_text = if_not_exists(location_text, :lt)")
        attr_vals[":lt"] = extracted["location_text"]
    for attr, (placeholder, val) in fields.items():
        if val is not None:
            set_clauses.append(f"{attr} = {placeholder}")
            attr_vals[placeholder] = val

    tbl.update_item(
        Key={"ticket_id": ticket_id},
        UpdateExpression="SET " + ", ".join(set_clauses),
        ExpressionAttributeNames=attr_names,
        ExpressionAttributeValues=to_ddb(attr_vals),
    )
    append_event(
        ticket_id,
        "EXTRACTED",
        actor="system",
        payload={
            "prompt_version": get_env("PROMPT_VERSION", "extract_v1"),
            "extractor": extractor_used,
            "latency_ms": latency_ms,
            "failures": failures,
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
    return {"ticket_id": ticket_id, "extracted_intent": extracted["intent"], "extractor": extractor_used}
