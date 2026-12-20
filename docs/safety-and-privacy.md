# Safety and Privacy

## 1. Not an Emergency Service (112 Rule)
Winter Helpline is **not an emergency medical or police dispatch service**. Deterministic Python code in `TriageFunction` (`check_emergency`) scans for life-threatening keywords (medical emergency, severe hypothermia, violence, self-harm, `112`). When triggered:
- `urgency` is set to `LIFE_THREATENING` and `show_112_notice: true`.
- The app displays `"Please call 112 now"`.
- The ticket is pinned to the `life_threatening` bucket in the Operator Console. Escalating to emergency services is always a human decision.

## 2. Consent for Recording
- **Phone callers:** The Exotel `Greeting` applet plays a spoken notice before connecting the call: *"Namaste. Winter Helpline. Please speak what help you need and your location after the beep."*
- **Operator callbacks:** Operators follow the console consent script (*"This call may be recorded to help arrange assistance."*) and toggle `POST /v1/operator/tickets/{id}/consent`.

## 3. Masked Contact Before Claim
- **Before an NGO claims:** `GET /v1/ngo/tickets?scope=nearby` and `GET /v1/ngo/tickets/{id}` return only `caller_phone_masked`, `approx_lat` / `approx_lon` (rounded to 2 decimal places), `location_text`, `need_type`, and `urgency`.
- **After one NGO claims:** `caller_phone`, `caller_display_name`, and exact `lat` / `lon` unlock **only** for the claiming NGO (`claimed_by_party_id`). Individual donors never receive caller PII; donor offers are routed through verified NGOs.

## 4. What Is Stored and the Purge Flow
- **Stored during active dispatch (`TicketsTable`):** `caller_phone`, `caller_phone_hash` (salted SHA-256), `location_text`, `lat`, `lon`, `geohash7`, `raw_text`, `audio_key`, `transcript_key`, `tracking_token_hash`. CloudWatch logs mask phone numbers (`+91******210`) and omit transcripts and tokens.
- **Purge flow (`PurgeTicketStateMachine` -> `PurgeFunction`):** Triggered after `RESOLVED`, `CLOSED_NO_MATCH`, or `CANCELLED`.
  - **Before purge:** Ticket holds `caller_phone`, `location_text`, `lat`/`lon`, `raw_text`, `audio_key`, `transcript_key`, `tracking_token_hash`.
  - **After purge:** `PurgeFunction` removes `_PII_ATTRIBUTES` from `TicketsTable` and deletes `audio_key` and `transcript_key` from `AudioBucket` (verified in `wh-events-dev` with `deleted_s3_count: 2` on `01MA2NSFY52W37PNAPDHVD6QMM`), leaving only non-PII fields (`ticket_id`, timestamps, `status`, `need_type`, `geohash5`, `claimed_by_party_id`) plus the audit log. S3 also enforces a 7-day lifecycle expiration backstop.

## 5. What Leaves AWS (Groq Boundary)
Because Amazon Bedrock (`amazon.nova-lite-v1:0`) is currently blocked on this account (`ValidationException`), `ExtractFunction` calls Groq (`external_llm`) as a fallback. **Only** the transcript/input text and extraction prompt leave AWS. Phone numbers, caller hashes, and ticket IDs are never sent to Groq (though spoken transcripts themselves may contain names or places mentioned by the caller).

## 6. What Is NOT Protected Yet (Honest Gaps)
- `GET/POST /v1/hooks/exotel` does not yet verify Exotel webhook signatures or an IP allowlist.
- `POST /v1/public/pins` and `POST /v1/public/pins/{id}/resolve` are unauthenticated public endpoints (mitigated only by 1–24h DynamoDB TTL auto-expiry).
- Automated outbound SMS to non-smartphone callers is not implemented yet (`NOTIFIER_MODE=log`; requires Indian TRAI DLT approval).
- `TranscribeDoneFunction` only handles `COMPLETED` Transcribe events; failed Transcribe jobs require manual operator review.
