# Winter Helpline — Judge Q&A Evidence Sheet

> Verified against the deployed `winter-helpline-dev` stack (`ap-south-1`) and repository on **2026-12-20**. No code was changed or deployed during this verification.

---

## Q1. Does every phone call show up on the NGO's map?

### Spoken Answer (for video)
No. Only requests that are in-area, have a clear aid need, and have a specific dispatchable location inside Ludhiana's 35 km zone reach the NGOs' **Nearby** list. City-only locations, out-of-area locations, unrelated calls, missed calls with no recording, and 112 emergencies that fail geocoding stay in the **Operator Console** first so a human confirms the spot. Also, the NGO Dashboard currently shows a **list**, not a map—only the public Home screen has a map. Before claiming, an NGO sees masked contact and 2-decimal approximate coordinates; full phone and exact coordinates unlock only for the claiming NGO.

### Evidence
- **NGO Dashboard UI is a list, not a map** — **VERIFIED** (`app/lib/presentation/ngo/ngo_dashboard_screen.dart` renders `TabBarView` lists for `Nearby`, `Claimed`, and `Offers`; only `app/lib/presentation/onboarding/onboarding_screen.dart` renders `FlutterMap`).
- **Live Q1 Cases (run 2026-12-20 against `POST /v1/public/tickets` & `GET /v1/ngo/tickets?scope=nearby` as `ngo1-demo@winterhelpline.example`)** — **VERIFIED**:
  - **(a) Exact place (`Ludhiana Bus Stand`):** Ticket `01MA95QFK25PA4BYP065RBK8KQ` → `status: NOTIFIED`, `notified_party_ids: ["DEMO_NGO_SEVA_BUSSTAND", "DEMO_NGO_MODELTOWN", "DEMO_NGO_RAHAT_CLOCKTOWER"]`, `in_ngo_nearby: true`.
  - **(b) City-level place (`Ludhiana City`):**
    - Synthetic: `01MA95QG8TTDZ913EVSTRAMX2X` → `status: UNCLEAR`, `operator_note: "approximate location: confirm exact spot with caller"`, `notified_party_ids: []`, `in_ngo_nearby: false`.
    - Real Exotel call: `01MA7F299161NGBM56CVRHDYVB` → `status: UNCLEAR`, `location_confidence: 0.2`, `operator_note: "approximate location: confirm exact spot with caller"`.
  - **(c) Outside service area (`Jalandhar`):** `01MA95QGXFW77X1KHY51HJN04Y` → `status: UNCLEAR`, `operator_note: "location outside service area"`, `notified_party_ids: []`, `in_ngo_nearby: false`.
  - **(d) Unrelated call:**
    - Synthetic: `01MA95QHT6D0BGWZ8M3ZCQHAN1` → `status: UNCLEAR`, `in_ngo_nearby: false`.
    - Real Exotel call: `01MA7CRK5XEPSQ4GGJ4HRF1MRR` → `status: UNCLEAR`, `in_ngo_nearby: false`.
  - **(e) Caller hangs up before operator answers:** On Exotel, if `Connect` has nothing wired to `No Answer` / `No Dial`, **no ticket is created** (observed in Exotel Inbox: `"Client hung-up during call"` with zero `/aws/lambda/wh-intake-dev` invocations). Only calls reaching `Passthru` create a ticket.
  - **(f) Emergency wording (112 case):** `01MA95QJEWT9JCT5BP9EJG1DBB` → `urgency: LIFE_THREATENING`, `show_112_notice: true`, `status: UNCLEAR` (Groq returned `HTTP_429` during burst and `rule_fallback` did not parse `"Clock Tower, Ludhiana"` with comma), `in_ngo_nearby: false`; placed in Operator `life_threatening` bucket (`backend/functions/admin/app.py:49-50`).
  - **(g) Call with no recording:** Real Exotel calls `01MA788QZ657ZMPD4YDRG26T6P`, `01MA78GSEBN166CG08QYQZNN2F`, `01MA78HEK9RJ90GXABZH3HP2X7` → `status: NEEDS_DETAILS`, `has_recording: false`, `in_ngo_nearby: false`; routed to Operator `needs_details` bucket.
- **One-sentence rule:** Only tickets in `TRIAGED` / `MATCHING` / `NOTIFIED` / `ESCALATED` with a valid in-area geohash within `geohash_neighbors(..., rings=2)` reach the NGOs' `Nearby` list (`backend/functions/claim/app.py:157-170`); `UNCLEAR`, `NEEDS_DETAILS`, and un-geocoded `LIFE_THREATENING` tickets go to the Operator Console first (`backend/functions/admin/app.py:47-60`).
- **Before vs. After Claim (`backend/functions/claim/app.py:50-76`):** — **VERIFIED**:
  - **Before claim:** `caller_phone_masked` (observed `""` when no phone supplied), `approx_lat: 30.9`, `approx_lon: 75.84` (2 decimals), `location_text`, `need_type`, `urgency`.
  - **After claim:** `caller_phone`, `caller_display_name`, exact `lat`, `lon`.

---

## Q2. How is a person WITHOUT a smartphone told about the help?

### Spoken Answer (for video)
For a phone caller without a smartphone, automated SMS and automated outbound callback are **not implemented yet** due to Indian TRAI DLT template rules. Instead, when an NGO claims the request in the NGO Dashboard, the caller's full phone number unlocks in the NGO's **Claimed** tab, and the NGO volunteer or operator calls the caller back directly on their phone. If no NGO claims within the 10-minute window, the ticket moves to **Escalated** in the Operator Console for a human callback. By contrast, a smartphone user in the app sees live updates every 8 seconds: a 4-stage timeline, map route, NGO name, and the helper's mobile number when marked Arranged or Resolved.

### Evidence
- **Caller phone unlock on claim:** `backend/functions/claim/app.py:66-70` (`_sanitize_ticket_for_ngo(..., is_claimer=True)` exposes `caller_phone`), displayed in `app/lib/presentation/ngo/ngo_dashboard_screen.dart` (`Caller Phone: ...`). — **VERIFIED**
- **Helper mobile number storage & display:**
  - Stored on `wh-tickets-dev` as `helper_phone` in `POST /v1/ngo/tickets/{id}/status` (`backend/functions/claim/app.py:251-254`). — **VERIFIED**
  - Returned by `GET /v1/public/tickets/{id}?token=...` (`backend/functions/intake/app.py:244-262`). — **VERIFIED**
  - Displayed on `TicketStatusScreen` (`app/lib/presentation/need_help/need_help_screen.dart`) when `helper_phone` is non-empty, polling every 8 seconds (`Timer.periodic(const Duration(seconds: 8), ...)`). — **VERIFIED**
- **Automated SMS / outbound voice call to phone caller:** **NOT IMPLEMENTED** (`NOTIFIER_MODE=log` in `backend/template.yaml`; no Exotel SMS or outbound call code in `claim/app.py` or `intake/app.py`). — **VERIFIED**
- **Human vs. Automatic split:** Automatic = Exotel recording → S3 → Transcribe → Extract → Triage → Wave dispatch → NGO claim lock. Human relay = NGO/operator calling the phone caller back directly. — **VERIFIED**

---

## Q3. Why is a human in the loop the better approach?

### Spoken Answer (for video)
In cold-weather aid, guessing wrong wastes a volunteer trip or misses an emergency. In our own real tests, an unrelated phone call (`01MA7CRK5XEPSQ4GGJ4HRF1MRR`) was correctly stopped as `UNCLEAR`, a city-only call (`Ludhiana City`, `01MA7F299161NGBM56CVRHDYVB`) was held for the operator to confirm the exact spot, and an out-of-area request (`Jalandhar`) was blocked from dispatching Ludhiana NGOs. Safety rules like 112 detection and the 35 km geofence are deterministic Python code, not AI. The tradeoff is real: an operator is a single point of failure, adds callback delay, and if no operator is online, `UNCLEAR`, `NEEDS_DETAILS`, and `ESCALATED` tickets wait until someone logs in.

### Evidence
- **Real examples from testing:** — **VERIFIED**
  - Unrelated Exotel call: `01MA7CRK5XEPSQ4GGJ4HRF1MRR` → `status: UNCLEAR`, `summary_en: "Caller mentions an internship offer with no clear need or location."`
  - City-level Exotel call: `01MA7F299161NGBM56CVRHDYVB` (`"Ludhiana City"`) → `status: UNCLEAR`, `location_confidence: 0.2`, `operator_note: "approximate location: confirm exact spot with caller"`, `need_type: BLANKET` preserved.
  - Out-of-area case: `01MA95QGXFW77X1KHY51HJN04Y` (`"Jalandhar"`) → `status: UNCLEAR`, `operator_note: "location outside service area"`.
  - Emergency flag under Groq rate limit: `01MA95QJEWT9JCT5BP9EJG1DBB` → Groq returned `HTTP_429`, `rule_fallback` ran, and deterministic `check_emergency()` still set `urgency: LIFE_THREATENING` + `show_112_notice: true`.
  - Prompt-injection unit test: `test_external_llm_injection_and_emergency_override` in `backend/tests/unit/test_extractor_chain.py` (`21 passed` in `pytest tests/unit`).
- **Decision split (`backend/functions/triage/app.py`, `extract/app.py`, `admin/app.py`):** — **VERIFIED**
  - **Deterministic code:** 112 keyword/flag check (`check_emergency`), 35 km Haversine geofence (`SERVICE_AREA_RADIUS_KM=35`), city-only check (`_is_city_level_only`), JSON schema validation (`EXTRACTION_RESULT_SCHEMA`), atomic claim lock.
  - **Model (Groq `external_llm` / Bedrock):** `intent`, `need_or_offer_type`, `urgency` suggestion, `location_text`, `people_count`, `summary_en`.
  - **Human (Operator / NGO):** Approving NGOs, editing `UNCLEAR` locations + clicking `Start Matching`, calling back `NEEDS_DETAILS` / `ESCALATED` callers, closing no-match tickets.
- **Honest tradeoffs:** Single operator queue (`wh-admin-dev`), manual NGO approval bottleneck, and if no operator is signed in to `/operator`, `UNCLEAR`/`NEEDS_DETAILS`/`ESCALATED` tickets remain queued with no automatic fallback beyond the 112 banner shown to app callers. — **VERIFIED**

---

## Q4. How stable and fast is the system?

### Spoken Answer (for video)
On our measured sample—which is small (`n = 28` triaged tickets, `n = 17` notified tickets, `n = 5` Transcribe jobs)—text tickets reach NGO notification in a median of **5 seconds** (worst case **11 seconds**), plus up to **8 seconds** of app polling delay. Voice transcription takes a median of **9 seconds**, and Groq extraction takes **1.79 seconds** median. In a 20-ticket burst sent in 3.88 seconds from one IP, **13 succeeded** and **7 were blocked by our own IP rate limiter** (`429`), while Groq rate-limited concurrent calls and failed over cleanly to `rule_fallback` in **57 ms** median. Zero Lambda errors or throttles occurred in CloudWatch over the last 24 hours.

### Evidence
- **End-to-end & per-stage timings (measured from `wh-tickets-dev` + `wh-events-dev`, 2026-12-20; `n` is small):** — **VERIFIED**
  - `created -> TRIAGED` (`n = 28`): median **4.0s**, min **1.0s**, max **1560.0s** (max reflects manual re-triage of an earlier call).
  - `created -> WAVE_NOTIFIED` (`n = 17`): median **5.0s**, max **11.0s**.
  - App visibility polling delay (`app/lib/presentation/need_help/need_help_screen.dart`): **8.0s** fixed interval on `TicketStatusScreen`; manual refresh on `NgoDashboardScreen`.
  - Amazon Transcribe (`TRANSCRIBE_STARTED -> TRANSCRIBED`, `n = 5`): median **9.0s**, min **8.0s**, max **11.0s**.
  - Extraction latency (`EXTRACTED` events):
    - `external_llm` (Groq, `n = 15`): median **1794 ms**, min **841 ms**, max **2600 ms**.
    - `rule_fallback` (`n = 15`): median **57 ms**, min **39 ms**, max **68 ms**.
    - Failover events from Bedrock (`ValidationException`): **30** recorded in `wh-events-dev`.
- **20-Ticket Burst Test (sent over `3.876s` with 5 concurrent threads to `POST /v1/public/tickets`):** — **VERIFIED**
  - Sent: **20** | `HTTP 201`: **13 (65%)** | Rejected (`429 RATE_LIMITED` from same-IP/caller rate limiter): **7 (35%)**.
  - `POST` latency: median **0.69s**, max **2.774s**.
  - Of the 13 accepted: **13/13** triaged within 8s, **12/13** reached `MATCHING`/`NOTIFIED`, end-to-end median **2.0s**, max **5.0s**.
- **CloudWatch Last 24 Hours (`AWS/Lambda` metrics + `/aws/lambda/wh-extract-dev` logs):** — **VERIFIED**
  - `Errors = 0` and `Throttles = 0` across all 9 checked functions (`wh-intake-dev`, `wh-transcribe-start-dev`, `wh-transcribe-done-dev`, `wh-extract-dev`, `wh-triage-dev`, `wh-match-dev`, `wh-claim-dev`, `wh-admin-dev`, `wh-map-pins-dev`).
  - `/aws/lambda/wh-extract-dev` logs: **5** cold starts (`Init Duration`), **12** Bedrock `ValidationException` entries, **0** `429` strings in the sampled log window (note: `HTTP_429` from Groq was recorded in DynamoDB `wh-events-dev` payload on `01MA95QJEWT9JCT5BP9EJG1DBB`).
- **Automated Test Suites (run 2026-12-20):** — **VERIFIED**
  - Backend: `pytest tests/unit -q` → **21 passed in 3.26s** (covers extractor chain failover/429/timeout/injection, geohash/haversine, ULID/phone hashing, state transitions/log redaction, emergency keywords, schema validation, and 5 triage location granularity cases).
  - Flutter: `flutter test` → **1 passed** (`widget_test.dart` renders `Winter Helpline`, `I Need Help`, `I Want to Help`).
- **Known bottlenecks & SPOFs:** Groq free-tier rate limits (`HTTP_429` under burst), Amazon Transcribe ~9s job latency, single Exotel trial number + PIN/whitelisting limits, and single human operator queue. — **VERIFIED**

---

## Q5. How is AWS the main backend?

### Spoken Answer (for video)
AWS runs the entire application backend: API Gateway, 16 Python Lambda functions, 7 DynamoDB tables, S3 audio storage, Amazon Transcribe, Amazon Location geocoding, Amazon Cognito auth, and two AWS Step Functions state machines for the 10-minute dispatch lifecycle and delayed PII purge. Three things sit outside AWS: **Exotel** for phone calls, **Groq** as the temporary external LLM fallback, and **OpenStreetMap** for map tiles. Amazon Bedrock (`amazon.nova-lite-v1:0`) is integrated as the primary extractor in code, but invocation is currently blocked on this Free Plan account (`ValidationException` / Marketplace subscription check), so requests fail over to Groq and `rule_fallback`.

### Evidence
- **AWS Resources in `backend/template.yaml` (VERIFIED):**

| AWS Service | Role in System | Resource Name(s) in `template.yaml` |
| :--- | :--- | :--- |
| **API Gateway (HTTP API)** | Public, NGO, Operator, Pin, and Exotel routes | `WinterHttpApi` |
| **Amazon Cognito** | Auth + RBAC groups (`user`, `ngo`, `operator`, `admin`) | `UserPool`, `UserPoolClient`, `UserGroup*` |
| **AWS Lambda (Python 3.12)** | 16 serverless handlers + shared layer | `IntakeFunction`, `TranscribeStartFunction`, `TranscribeDoneFunction`, `ExtractFunction`, `TriageFunction`, `MatchFunction`, `LifecycleStepsFunction`, `ClaimFunction`, `AdminFunction`, `DevFunction`, `OffersFunction`, `CampaignsFunction`, `ScoresFunction`, `PublicApiFunction`, `MapPinsFunction`, `PurgeFunction`, `RecordingIngestFunction`, `WhCommonLayer` |
| **Amazon DynamoDB** | 7 on-demand tables (atomic claims, TTL pins, events) | `TicketsTable`, `PinsTable`, `PartiesTable`, `OffersTable`, `EventsTable`, `CampaignsTable`, `PledgesTable` |
| **Amazon S3** | Audio uploads, Exotel MP3s, Transcribe JSON outputs | `AudioBucket` (`wh-audio-dev-<AWS_ACCOUNT_ID>`) |
| **Amazon Transcribe** | `hi-IN` / `en-IN` speech-to-text | Invoked by `TranscribeStartFunction` / `RecordingIngestFunction` |
| **Amazon Location** | Geocoding (`geo-places`) | Invoked by `TriageFunction` |
| **AWS Step Functions** | 10-min SLA waves & delayed PII purge | `TicketLifecycleStateMachine`, `PurgeTicketStateMachine` |
| **CloudWatch Logs & SSM** | 7-day log groups & `SecureString` secrets | `*LogGroup`, SSM `/winter-helpline/dev/*` |
| **Amazon Bedrock** | Primary extractor (`amazon.nova-lite-v1:0`) | Integrated in `ExtractFunction` (**blocked on account**: `ValidationException` in `wh-events-dev`; support case status not re-checked via CLI) |

- **Non-AWS components (VERIFIED):**
  1. **Exotel** (`my.exotel.com`, virtual landline `<DEMO_LINE>`): PSTN telephony & call recording → calls `GET/POST /v1/hooks/exotel`.
  2. **Groq API** (`external_llm`): Receives **only** transcript/input text + extraction prompt when Bedrock fails.
  3. **OpenStreetMap** (`tile.openstreetmap.org`): Map raster tiles rendered in Flutter (`flutter_map`).
  4. **Firebase / FCM:** **Not used** (`NOTIFIER_MODE=log` in `template.yaml`).

---

## Q6–Q10 (Extra Evidence)

### Q6. Data stored, retention, and PII purge
- **Stored (`backend/functions/intake/app.py`, `purge/app.py`):** `caller_phone`, `caller_phone_hash`, `location_text`, `lat`/`lon`, `raw_text`, `audio_key`, `transcript_key`, `tracking_token_hash`. **VERIFIED**
- **Erased on `RESOLVED` / `CLOSED_NO_MATCH` / `CANCELLED` (`PurgeFunction`):** Removes `_PII_ATTRIBUTES` from DynamoDB and deletes `audio_key` + `transcript_key` from S3 (`deleted_s3_count: 2` observed on `01MA2NSFY52W37PNAPDHVD6QMM`), plus daily 7-day backstop. **VERIFIED**
- **Leaves AWS:** Only text-only transcript/input (no phone number or ticket ID; transcripts may contain spoken names/places) + instructions sent to Groq (`backend/functions/extract/app.py`). **VERIFIED**

### Q7. Failure modes
- **No NGO in range / no claim:** Step Function reaches `FinalizeEscalated` (`ESCALATED`) → Operator queue (`escalated` bucket). **VERIFIED**
- **Operator doesn't answer:** Tickets remain in Operator queue; app callers see `112` notice when `LIFE_THREATENING`. **VERIFIED**
- **Groq rate-limited (`429`):** Fails over to `rule_fallback` in ~57ms (observed live on `01MA95QJEWT9JCT5BP9EJG1DBB`). **VERIFIED**
- **Transcribe fails:** `TranscribeDoneFunction` only handles `COMPLETED`; failed Transcribe jobs do not automatically transition the ticket (`NOT VERIFIED` / known gap).

### Q8. Abuse & protections
- **Protected:** Public intake rate limiter (`429` triggered in burst test), Cognito JWT + group checks on NGO/Operator routes, atomic claim conditional write (`409`), prompt-injection delimiters (`<<<UNTRUSTED_INPUT>>>`) + deterministic safety overrides, TTL auto-expiry (`1–24h`) on `PinsTable`. **VERIFIED**
- **Not protected yet:** `GET/POST /v1/hooks/exotel` and `POST /v1/public/pins` + `/resolve` are unauthenticated public endpoints (Exotel webhook has no signature verification; any user can drop or resolve pins). **VERIFIED**

### Q9. Real vs. synthetic testing counts
- **Real Exotel phone calls:** **6** calls recorded in `wh-tickets-dev` (`01MA788QZ657ZMPD4YDRG26T6P`, `01MA78GSEBN166CG08QYQZNN2F`, `01MA78HEK9RJ90GXABZH3HP2X7`, `01MA7CK0VYCWY2EXPTKJE4N4NH`, `01MA7CRK5XEPSQ4GGJ4HRF1MRR`, `01MA7F299161NGBM56CVRHDYVB`). **VERIFIED**
- **Real NGOs contacted:** **0** real-world NGOs (all NGOs in `wh-parties-dev` are seeded fictional `DEMO_NGO_*` entries). **VERIFIED**
- **Automated tests:** 21 backend unit tests + 1 Flutter widget test + synthetic burst/E2E runs. **VERIFIED**

### Q10. Bottlenecks at 100x load
- **First to break:** Groq free-tier `429` rate limits (already observed during a 20-request burst), single-caller/IP DynamoDB rate limit, `tbl.scan()` calls in `admin/app.py`, `public_api/app.py`, and `map_pins/app.py`, and single human operator capacity. **VERIFIED**

---

## Final Section: Claims I Would NOT Repeat in the Video or README

| Location | Current Claim | Why It Overstates / Is Outdated | Suggested Honest Rewrite |
| :--- | :--- | :--- | :--- |
| `README.md:11` | `Extract (Bedrock Converse primary, transparent rule_fallback on Free Plan)` | Omits `external_llm` (Groq), which is enabled (`EXTERNAL_LLM_ENABLED=true`) and handles live extraction while Bedrock fails with `ValidationException`. | `Extract (Bedrock primary [blocked on Free Plan], Groq external_llm fallback with text-only payload, and deterministic rule_fallback)` |
| `README.md:12` | `10-Minute Dispatch Lifecycle ... (600s at sla_scale=1.0 ...)` | Sounds like full 10-minute escalation was verified end-to-end at `1.0`, whereas full escalation was timed at `sla_scale=0.1` (`66s-67s`) and `1.0` was timed to claim at `+2m04s`. | `Timed Dispatch Lifecycle: Step Functions runs Wave 1 and Wave 2 (timed to NGO claim at +2m04s with sla_scale=1.0; full escalation timed at 66s-67s with sla_scale=0.1).` |
| `README.md:22` | `Amazon DynamoDB (6 on-demand, KMS-encrypted tables)` | There are now **7** tables (including `wh-pins-dev`), and `template.yaml` uses `SSEEnabled: true` (AWS-owned default encryption, not customer-managed KMS). | `Amazon DynamoDB (7 on-demand tables with server-side encryption enabled)` |
| `README.md:24` | `Amazon SNS` | SNS push/SMS is not active in production (`NOTIFIER_MODE=log`; FCM tokens are unused). | `Amazon SNS (wired in IAM/template; currently running in NOTIFIER_MODE=log)` |
| `README.md:48` | `Prototype uses a spare Android phone (Tasker/MacroDroid + FolderSync)` | Outdated — live prototype uses Exotel Free Trial virtual landline (`<DEMO_LINE>`) calling `/v1/hooks/exotel`. | `Prototype uses an Exotel Free Trial virtual landline bridged to /v1/hooks/exotel (not a toll-free number; automated outbound SMS is not yet enabled due to DLT).` |
| `app/lib/presentation/onboarding/...` | `Live` / `Auto-updates` | App polls every 8s (tickets) and 5s (map pins) — not WebSocket push. | `Checks for updates every 8s` (already used on `TicketStatusScreen`; avoid saying "instant/real-time" in video). |
