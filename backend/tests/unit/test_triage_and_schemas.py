import sys
from pathlib import Path
from unittest.mock import MagicMock, patch
import pytest
from jsonschema import ValidationError, validate

TRIAGE_PATH = Path(__file__).resolve().parents[2] / "functions" / "triage"
if str(TRIAGE_PATH) not in sys.path:
    sys.path.insert(0, str(TRIAGE_PATH))

import app as triage_app  # noqa: E402
from app import check_emergency  # noqa: E402
from wh_common.schemas import EXTRACTION_RESULT_SCHEMA  # noqa: E402


def test_emergency_keyword_matcher():
    assert check_emergency("मेरे पिताजी को साँस लेने में बहुत तकलीफ़ है", []) is True
    assert check_emergency("He collapsed in the cold", []) is True
    assert check_emergency("Need a blanket", ["medical_emergency"]) is True
    assert check_emergency("Need a blanket near bus stand", ["exposure"]) is False


def test_extraction_schema_valid_and_invalid():
    valid = {
        "intent": "NEED",
        "need_or_offer_type": "BLANKET",
        "urgency": "HIGH",
        "location_text": "Clock Tower, Ludhiana",
        "landmark": "Clock Tower",
        "people_count": 2,
        "caller_description": None,
        "quantity": None,
        "language": "hi",
        "confidence": 0.9,
        "missing_fields": [],
        "safety_flags": ["exposure"],
        "summary_en": "2 people near Clock Tower need blankets.",
        "follow_up_question_hi": None,
        "follow_up_question_en": None,
    }
    validate(instance=valid, schema=EXTRACTION_RESULT_SCHEMA)

    bad = dict(valid)
    bad["intent"] = "INVALID_INTENT"
    with pytest.raises(ValidationError):
        validate(instance=bad, schema=EXTRACTION_RESULT_SCHEMA)


class _FakeTable:
    def __init__(self, item: dict):
        self.item = dict(item)
        self.updated = None

    def get_item(self, Key):
        return {"Item": self.item}

    def update_item(self, Key, UpdateExpression, ExpressionAttributeNames, ExpressionAttributeValues):
        self.updated = dict(ExpressionAttributeValues)


@pytest.mark.parametrize(
    "loc,expected_status,expected_note,expect_low_conf",
    [
        ("Ludhiana City", "UNCLEAR", "approximate location: confirm exact spot with caller", True),
        ("लुधियाना", "UNCLEAR", "approximate location: confirm exact spot with caller", True),
        ("Ludhiana Bus Stand", "TRIAGED", None, False),
        ("Sarabha Nagar", "TRIAGED", None, False),
        ("Jalandhar", "UNCLEAR", "location outside service area", False),
    ],
)
def test_triage_location_granularity(monkeypatch, loc, expected_status, expected_note, expect_low_conf):
    monkeypatch.delenv("STATE_MACHINE_ARN", raising=False)
    fake_tbl = _FakeTable(
        {
            "ticket_id": "T1",
            "intent": "NEED",
            "need_type": "BLANKET",
            "urgency": "MEDIUM",
            "confidence": 0.9,
            "location_text": loc,
            "summary_en": "Caller needs a blanket.",
            "safety_flags": [],
        }
    )

    def _fake_geo_client(service, region_name=None):
        m = MagicMock()
        if service == "geo-places":
            # Return Jalandhar (~44km away) for Jalandhar
            m.geocode.return_value = {
                "ResultItems": [
                    {
                        "Position": [75.5762, 31.3260],
                        "PlaceType": "Locality",
                        "MatchScores": {"Overall": 0.92},
                    }
                ]
            }
        return m

    with (
        patch.object(triage_app, "tickets_table", return_value=fake_tbl),
        patch.object(triage_app, "append_event"),
        patch.object(triage_app.boto3, "client", side_effect=_fake_geo_client),
    ):
        res = triage_app.lambda_handler({"ticket_id": "T1"}, None)

    assert res["status"] == expected_status
    assert res["note"] == expected_note
    if expect_low_conf:
        assert float(fake_tbl.updated[":lc"]) <= 0.3
        assert ":lat" not in fake_tbl.updated
    elif expected_status == "TRIAGED":
        assert float(fake_tbl.updated[":lc"]) >= 0.7
        assert ":lat" in fake_tbl.updated
