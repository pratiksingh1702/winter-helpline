import pytest
from wh_common.ids import (
    generate_tracking_token,
    generate_ulid,
    hash_phone,
    normalize_phone_e164,
    verify_token,
)


def test_ulid_sortable():
    u1 = generate_ulid(1700000000000)
    u2 = generate_ulid(1700000001000)
    assert len(u1) == 26
    assert len(u2) == 26
    assert u1 < u2


def test_normalize_phone_e164():
    assert normalize_phone_e164("9876543210") == "+919876543210"
    assert normalize_phone_e164("09876543210") == "+919876543210"
    assert normalize_phone_e164("919876543210") == "+919876543210"
    assert normalize_phone_e164("+91 98765-43210") == "+919876543210"
    with pytest.raises(ValueError):
        normalize_phone_e164("12345")


def test_hash_phone_deterministic():
    h1 = hash_phone("+919876543210", "salt-a")
    h2 = hash_phone("+919876543210", "salt-a")
    h3 = hash_phone("+919876543210", "salt-b")
    assert h1 == h2
    assert h1 != h3


def test_tracking_token_verify():
    token, token_hash = generate_tracking_token()
    assert verify_token(token, token_hash) is True
    assert verify_token(token + "x", token_hash) is False
    assert verify_token("", token_hash) is False
