"""JSON schemas for API inputs and Bedrock extraction validation."""

PUBLIC_TICKET_CREATE_SCHEMA = {
    "type": "object",
    "additionalProperties": False,
    "properties": {
        "intent_hint": {"type": ["string", "null"], "enum": ["NEED", "OFFER", None]},
        "text": {"type": ["string", "null"], "maxLength": 2000},
        "keywords": {
            "type": ["array", "null"],
            "items": {"type": "string", "maxLength": 64},
            "maxItems": 15,
        },
        "lat": {"type": ["number", "null"], "minimum": -90, "maximum": 90},
        "lon": {"type": ["number", "null"], "minimum": -180, "maximum": 180},
        "location_text": {"type": ["string", "null"], "maxLength": 300},
        "phone": {"type": ["string", "null"], "maxLength": 24},
        "display_name": {"type": ["string", "null"], "maxLength": 80},
        "language": {"type": ["string", "null"], "maxLength": 16},
    },
}

MISSED_CALL_SCHEMA = {
    "type": "object",
    "additionalProperties": False,
    "required": ["caller_number", "occurred_at", "device_id"],
    "properties": {
        "caller_number": {"type": "string", "minLength": 7, "maxLength": 24},
        "occurred_at": {"type": "string", "minLength": 10, "maxLength": 40},
        "device_id": {"type": "string", "minLength": 1, "maxLength": 64},
    },
}

CONFIRM_TICKET_SCHEMA = {
    "type": "object",
    "additionalProperties": False,
    "required": ["tracking_token", "helped"],
    "properties": {
        "tracking_token": {"type": "string", "minLength": 16, "maxLength": 128},
        "helped": {"type": "boolean"},
    },
}

CANCEL_TICKET_SCHEMA = {
    "type": "object",
    "additionalProperties": False,
    "required": ["tracking_token"],
    "properties": {
        "tracking_token": {"type": "string", "minLength": 16, "maxLength": 128},
    },
}
