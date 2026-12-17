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

AUDIO_URL_REQUEST_SCHEMA = {
    "type": "object",
    "additionalProperties": False,
    "required": ["tracking_token", "content_type"],
    "properties": {
        "tracking_token": {"type": "string", "minLength": 16, "maxLength": 128},
        "content_type": {
            "type": "string",
            "enum": ["audio/mp3", "audio/mpeg", "audio/wav", "audio/mp4", "audio/m4a", "audio/ogg", "audio/webm"],
        },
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

EXTRACTION_RESULT_SCHEMA = {
    "type": "object",
    "additionalProperties": False,
    "required": [
        "intent",
        "need_or_offer_type",
        "urgency",
        "location_text",
        "landmark",
        "people_count",
        "caller_description",
        "quantity",
        "language",
        "confidence",
        "missing_fields",
        "safety_flags",
        "summary_en",
        "follow_up_question_hi",
        "follow_up_question_en",
    ],
    "properties": {
        "intent": {"type": "string", "enum": ["NEED", "OFFER", "UNCLEAR", "OTHER"]},
        "need_or_offer_type": {
            "type": ["string", "null"],
            "enum": [
                "SHELTER",
                "BLANKET",
                "FOOD",
                "CLOTHING",
                "MEDICAL",
                "TRANSPORT",
                "HEATING_FUEL",
                "VOLUNTEER_TIME",
                "OTHER",
                None,
            ],
        },
        "urgency": {"type": "string", "enum": ["LOW", "MEDIUM", "HIGH", "LIFE_THREATENING"]},
        "location_text": {"type": ["string", "null"], "maxLength": 300},
        "landmark": {"type": ["string", "null"], "maxLength": 200},
        "people_count": {"type": ["integer", "null"], "minimum": 1, "maximum": 500},
        "caller_description": {"type": ["string", "null"], "maxLength": 200},
        "quantity": {"type": ["integer", "null"], "minimum": 1, "maximum": 10000},
        "language": {"type": "string", "enum": ["hi", "en", "pa", "other"]},
        "confidence": {"type": "number", "minimum": 0.0, "maximum": 1.0},
        "missing_fields": {"type": "array", "items": {"type": "string"}},
        "safety_flags": {
            "type": "array",
            "items": {
                "type": "string",
                "enum": ["medical_emergency", "child", "elderly", "violence", "self_harm", "exposure"],
            },
        },
        "summary_en": {"type": "string", "maxLength": 200},
        "follow_up_question_hi": {"type": ["string", "null"], "maxLength": 300},
        "follow_up_question_en": {"type": ["string", "null"], "maxLength": 300},
    },
}
