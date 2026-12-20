# Known Issues & Honest Limitations

Verified against `winter-helpline-dev` (`ap-south-1`) on **2026-12-20**.

1. **Amazon Bedrock Blocked on Account:** `ExtractFunction` integrates `amazon.nova-lite-v1:0` as the primary extractor, but invocation fails with `ValidationException` / Marketplace subscription check on this Free Plan account (AWS support case opened). Requests fail over to Groq (`external_llm`, text-only) and deterministic `rule_fallback` (57 ms median).
2. **Groq Free-Tier Rate Limits Under Burst:** During a 20-ticket burst in 3.876s, Groq returned `HTTP 429` on concurrent calls and failed over to `rule_fallback`. `rule_fallback` does not parse all comma-separated or Devanagari-transliterated phrases (e.g., `"Clock Tower, Ludhiana"` fell back to `UNCLEAR` while preserving `LIFE_THREATENING` from `check_emergency()`).
3. **Exotel Trial Virtual Landline Limits:** Uses an Exotel Free Trial virtual landline (`0141-4946081`) with trial PIN/whitelisting limits. If a caller hangs up before the operator answers, `Connect` `No Answer` / `No Dial` is not wired to `Passthru`, so no ticket is created.
4. **No Automated SMS or Push Notifications:** `NOTIFIER_MODE=log` is active. NGOs see requests by polling every 10s (web) or manual refresh (Flutter); app callers poll every 8s. Phone callers are contacted by a human callback; automated SMS requires Indian TRAI DLT registration.
5. **Failed Transcribe Jobs Not Auto-Routed:** `TranscribeDoneFunction` only handles `COMPLETED` EventBridge events; `FAILED` Transcribe jobs do not automatically transition tickets.
6. **Public Endpoint Hardening Needed:** `GET/POST /v1/hooks/exotel` has no secret token and does not restrict recording downloads to Exotel HTTPS hosts or enforce a byte-size limit (only a 10s HTTP timeout). `POST /v1/public/pins` and `POST /v1/public/pins/{id}/resolve` are unauthenticated with no rate limit, and `NEED_HELP` pins currently return exact `lat`/`lon` in public responses (`backend/functions/map_pins/app.py`).
7. **DynamoDB `scan()` in List Endpoints:** `admin/app.py`, `public_api/app.py`, and `map_pins/app.py` use `scan()` for queue/catalog listing, which will not scale to 100x load without GSI pagination.
8. **Zero Real NGOs Onboarded Yet:** All 6 NGOs in `wh-parties-dev` are seeded fictional `DEMO_NGO_*` accounts (`demo=true`).
