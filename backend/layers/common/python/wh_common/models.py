"""Domain enums, state-transition guard, and HTTP response helpers."""

import json
from enum import Enum
from decimal import Decimal
from typing import Any


class TicketStatus(str, Enum):
    NEEDS_DETAILS = "NEEDS_DETAILS"
    EXTRACTING = "EXTRACTING"
    UNCLEAR = "UNCLEAR"
    TRIAGED = "TRIAGED"
    MATCHING = "MATCHING"
    NOTIFIED = "NOTIFIED"
    CLAIMED = "CLAIMED"
    ARRANGED = "ARRANGED"
    RESOLVED = "RESOLVED"
    ESCALATED = "ESCALATED"
    CLOSED_NO_MATCH = "CLOSED_NO_MATCH"
    CANCELLED = "CANCELLED"


class Channel(str, Enum):
    MISSED_CALL = "MISSED_CALL"
    CALLBACK_RECORDING = "CALLBACK_RECORDING"
    APP_VOICE = "APP_VOICE"
    APP_TEXT = "APP_TEXT"
    OPERATOR_ENTRY = "OPERATOR_ENTRY"
    DEV = "DEV"


class Intent(str, Enum):
    NEED = "NEED"
    OFFER = "OFFER"
    UNCLEAR = "UNCLEAR"
    OTHER = "OTHER"


class Urgency(str, Enum):
    LOW = "LOW"
    MEDIUM = "MEDIUM"
    HIGH = "HIGH"
    LIFE_THREATENING = "LIFE_THREATENING"


OPEN_STATUSES = {
    TicketStatus.NEEDS_DETAILS.value,
    TicketStatus.EXTRACTING.value,
    TicketStatus.UNCLEAR.value,
    TicketStatus.TRIAGED.value,
    TicketStatus.MATCHING.value,
    TicketStatus.NOTIFIED.value,
    TicketStatus.CLAIMED.value,
    TicketStatus.ARRANGED.value,
    TicketStatus.ESCALATED.value,
}

ALLOWED_TRANSITIONS: dict[str, set[str]] = {
    TicketStatus.NEEDS_DETAILS.value: {
        TicketStatus.EXTRACTING.value,
        TicketStatus.TRIAGED.value,
        TicketStatus.CANCELLED.value,
    },
    TicketStatus.EXTRACTING.value: {
        TicketStatus.TRIAGED.value,
        TicketStatus.UNCLEAR.value,
        TicketStatus.CANCELLED.value,
    },
    TicketStatus.UNCLEAR.value: {
        TicketStatus.TRIAGED.value,
        TicketStatus.CANCELLED.value,
    },
    TicketStatus.TRIAGED.value: {
        TicketStatus.MATCHING.value,
        TicketStatus.CANCELLED.value,
    },
    TicketStatus.MATCHING.value: {
        TicketStatus.NOTIFIED.value,
        TicketStatus.CLAIMED.value,
        TicketStatus.ESCALATED.value,
        TicketStatus.CANCELLED.value,
    },
    TicketStatus.NOTIFIED.value: {
        TicketStatus.CLAIMED.value,
        TicketStatus.ESCALATED.value,
        TicketStatus.CANCELLED.value,
    },
    TicketStatus.CLAIMED.value: {
        TicketStatus.ARRANGED.value,
        TicketStatus.RESOLVED.value,
        TicketStatus.ESCALATED.value,
        TicketStatus.CANCELLED.value,
    },
    TicketStatus.ARRANGED.value: {
        TicketStatus.RESOLVED.value,
        TicketStatus.CANCELLED.value,
    },
    TicketStatus.ESCALATED.value: {
        TicketStatus.CLAIMED.value,
        TicketStatus.CLOSED_NO_MATCH.value,
        TicketStatus.CANCELLED.value,
    },
    TicketStatus.RESOLVED.value: set(),
    TicketStatus.CLOSED_NO_MATCH.value: set(),
    TicketStatus.CANCELLED.value: set(),
}


def is_valid_transition(from_status: str, to_status: str) -> bool:
    return to_status in ALLOWED_TRANSITIONS.get(from_status, set())


class _DecimalEncoder(json.JSONEncoder):
    def default(self, o: Any) -> Any:
        if isinstance(o, Decimal):
            return int(o) if o % 1 == 0 else float(o)
        return super().default(o)


def json_response(status_code: int, body: dict[str, Any]) -> dict[str, Any]:
    return {
        "statusCode": status_code,
        "headers": {"Content-Type": "application/json"},
        "body": json.dumps(body, cls=_DecimalEncoder),
    }


def error_response(status_code: int, code: str, message: str) -> dict[str, Any]:
    return json_response(status_code, {"error": {"code": code, "message": message}})
