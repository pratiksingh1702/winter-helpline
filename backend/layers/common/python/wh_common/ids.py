"""ULID generation, phone normalization/hashing, and tracking token helpers."""

import hashlib
import hmac
import os
import re
import secrets
import time

_CROCKFORD = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"


def generate_ulid(ts_ms: int | None = None) -> str:
    """Generate a 26-char time-sortable Crockford Base32 ULID."""
    if ts_ms is None:
        ts_ms = int(time.time() * 1000)
    rand_bytes = os.urandom(10)
    val = (ts_ms << 80) | int.from_bytes(rand_bytes, "big")
    chars = ["0"] * 26
    for i in range(25, -1, -1):
        chars[i] = _CROCKFORD[val & 0x1F]
        val >>= 5
    return "".join(chars)


def normalize_phone_e164(raw: str, default_country_code: str = "+91") -> str:
    """Normalize an Indian or international phone number to E.164 format."""
    if not raw or not isinstance(raw, str):
        raise ValueError("Phone number is required")
    cleaned = re.sub(r"[\s\-\(\)\.]+", "", raw.strip())
    if cleaned.startswith("00"):
        cleaned = "+" + cleaned[2:]
    if cleaned.startswith("+"):
        digits = cleaned[1:]
        if not digits.isdigit() or not (8 <= len(digits) <= 15):
            raise ValueError("Invalid E.164 phone number")
        return "+" + digits
    if not cleaned.isdigit():
        raise ValueError("Phone number contains invalid characters")
    # Strip leading 0 for local Indian numbers (e.g. 09876543210 -> 9876543210)
    if cleaned.startswith("0") and len(cleaned) == 11:
        cleaned = cleaned[1:]
    if len(cleaned) == 10:
        return f"{default_country_code}{cleaned}"
    if len(cleaned) == 12 and cleaned.startswith("91"):
        return "+" + cleaned
    raise ValueError("Unsupported phone number length")


def hash_phone(e164_phone: str, salt: str) -> str:
    """Compute salted SHA-256 hex digest of a normalized phone number."""
    return hashlib.sha256(f"{salt}:{e164_phone}".encode("utf-8")).hexdigest()


def generate_tracking_token() -> tuple[str, str]:
    """Return (raw_url_safe_token, sha256_hex_hash)."""
    token = secrets.token_urlsafe(32)
    return token, hash_token(token)


def hash_token(token: str) -> str:
    return hashlib.sha256(token.encode("utf-8")).hexdigest()


def verify_token(provided_token: str, expected_hash: str) -> bool:
    """Constant-time verification of a tracking token against its stored hash."""
    if not provided_token or not expected_hash:
        return False
    actual_hash = hash_token(provided_token)
    return hmac.compare_digest(actual_hash, expected_hash)
