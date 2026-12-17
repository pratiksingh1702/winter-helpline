"""Authentication and authorization helpers."""

import hmac
from typing import Any
from wh_common.config import get_env, get_ssm_parameter


def verify_phone_bridge_api_key(headers: dict[str, str] | None) -> bool:
    """Validate x-api-key header against SSM SecureString parameter."""
    if not headers:
        return False
    provided = None
    for k, v in headers.items():
        if k.lower() == "x-api-key":
            provided = v
            break
    if not provided:
        return False
    param_name = get_env("PHONE_BRIDGE_API_KEY_PARAM")
    expected = get_ssm_parameter(param_name, with_decryption=True)
    return hmac.compare_digest(provided, expected)


def get_jwt_claims(event: dict[str, Any]) -> dict[str, Any]:
    return (
        event.get("requestContext", {})
        .get("authorizer", {})
        .get("jwt", {})
        .get("claims", {})
    )


def get_user_groups(claims: dict[str, Any]) -> set[str]:
    raw = claims.get("cognito:groups", "")
    if isinstance(raw, list):
        return set(raw)
    if isinstance(raw, str):
        cleaned = raw.strip("[]")
        return {g.strip() for g in cleaned.replace(",", " ").split() if g.strip()}
    return set()
