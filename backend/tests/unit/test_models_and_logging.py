import io
import logging
from wh_common.logging_utils import log_event, mask_phone, redact_text
from wh_common.models import TicketStatus, is_valid_transition


def test_state_transitions():
    assert is_valid_transition(TicketStatus.NEEDS_DETAILS.value, TicketStatus.EXTRACTING.value)
    assert is_valid_transition(TicketStatus.NOTIFIED.value, TicketStatus.CLAIMED.value)
    assert is_valid_transition(TicketStatus.ESCALATED.value, TicketStatus.CLAIMED.value)
    assert not is_valid_transition(TicketStatus.RESOLVED.value, TicketStatus.CLAIMED.value)
    assert not is_valid_transition(TicketStatus.CANCELLED.value, TicketStatus.MATCHING.value)


def test_phone_masking_and_log_redaction():
    assert mask_phone("+919876543210") == "+91******210"
    assert "+919876543210" not in redact_text("Caller +919876543210 needs blanket")

    stream = io.StringIO()
    logger = logging.getLogger("test_redaction")
    logger.handlers = [logging.StreamHandler(stream)]
    logger.setLevel(logging.INFO)
    log_event(logger, "Ticket created for +919876543210", transcript="secret text", phone="+919876543210")
    output = stream.getvalue()
    assert "9876543210" not in output
    assert "secret text" not in output
    assert "[REDACTED]" in output
