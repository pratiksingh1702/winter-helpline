"""Safe structured logging that masks phone numbers and avoids PII."""

import json
import logging
import re
from typing import Any

_PHONE_RE = re.compile(r"(\+?\d[\d\-\s]{6,}\d)")


def mask_phone(phone: str | None) -> str:
    if not phone:
        return ""
    digits = re.sub(r"\D", "", phone)
    if len(digits) <= 4:
        return "****"
    prefix = "+91" if phone.startswith("+91") else ("+" if phone.startswith("+") else "")
    return f"{prefix}******{digits[-3:]}"


def redact_text(value: str) -> str:
    return _PHONE_RE.sub(lambda m: mask_phone(m.group(0)), value)


def get_logger(name: str) -> logging.Logger:
    logger = logging.getLogger(name)
    if not logger.handlers:
        handler = logging.StreamHandler()
        logger.addHandler(handler)
    logger.setLevel(logging.INFO)
    return logger


def log_event(logger: logging.Logger, message: str, **fields: Any) -> None:
    """Log structured JSON with phone numbers masked and forbidden keys stripped."""
    safe: dict[str, Any] = {"message": redact_text(message)}
    forbidden = {"transcript", "transcript_text", "caller_phone", "phone", "tracking_token"}
    for k, v in fields.items():
        if k.lower() in forbidden:
            safe[k] = "[REDACTED]"
        elif isinstance(v, str):
            safe[k] = redact_text(v)
        else:
            safe[k] = v
    logger.info(json.dumps(safe, default=str))
