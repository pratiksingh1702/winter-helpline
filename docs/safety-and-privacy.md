# Safety, Privacy, and Honesty Guardrails

1. **112 Emergency Rule:** Any life-threatening keyword or safety flag (`medical_emergency`, `violence`, `self_harm`) sets `urgency=LIFE_THREATENING`, pins the ticket to the top of the operator queue, and displays `"Please call 112 now"` on the caller status screen. Escalation to authorities is never automatic.
2. **No AI Identity Verification:** AI extracts structured fields only. Trust comes from manual operator approval of NGOs (`verification_status=APPROVED`) and human confirmation.
3. **No Direct Donor-to-Caller Contact:** Callers' phone numbers and exact coordinates are visible only to the operator and to the **claiming NGO**. Individual donors/volunteers never see caller PII; offers are routed through verified NGOs.
4. **Data Minimization:**
   - Phone numbers are normalized to E.164 and salted+hashed (`SHA-256`) for rate limiting and deduplication.
   - CloudWatch logs mask phone numbers (`+91******210`) and never log transcripts or tracking tokens.
   - S3 audio and transcripts expire automatically after **7 days**.
5. **Prompt Injection Defense:** User text and transcripts are wrapped in `<<<UNTRUSTED_INPUT>>>` delimiters and validated against a strict JSON schema.
6. **Extractor Chain & External LLM Boundary:** Amazon Bedrock is the primary extractor, but is currently blocked (`NOT_AUTHORIZED`) on this Free Plan account (support case opened). When `EXTERNAL_LLM_ENABLED=true`, an OpenAI-compatible external LLM acts as fallback; **only** the raw text/transcript and extraction instructions leave AWS (never phone numbers, hashes, ticket IDs, names, or coordinates). Deterministic `rule_fallback`, `112` rules in `TriageFunction`, and the human operator remain the safety net.
7. **Demo Data & Honesty:** All seeded records carry `demo=true` and display a `DEMO DATA` badge in the UI.
