import sys
from pathlib import Path
import pytest
from jsonschema import ValidationError, validate

TRIAGE_PATH = Path(__file__).resolve().parents[2] / "functions" / "triage"
if str(TRIAGE_PATH) not in sys.path:
    sys.path.insert(0, str(TRIAGE_PATH))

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
