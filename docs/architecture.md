# Winter Helpline Architecture

![System Architecture](architecture.png)

## 1. Pipeline Stages

1. **Intake (`IntakeFunction` / `RecordingIngestFunction`):**
   - **Phone path:** Exotel answers with a greeting + recording notice, connects to the operator, and sends `GET/POST /v1/hooks/exotel`. `IntakeFunction` downloads the MP3 recording to `AudioBucket` (`inbox/recordings/...`) using Exotel credentials from SSM Parameter Store. Calls without a recording create a `NEEDS_DETAILS` ticket.
   - **App path:** `POST /v1/public/tickets` accepts text/need/location or issues a presigned S3 PUT URL (`POST /v1/public/tickets/{id}/audio-url`) for `uploads/`.
2. **Speech-to-Text (`TranscribeStartFunction` -> Amazon Transcribe -> `TranscribeDoneFunction`):**
   - S3 `ObjectCreated` triggers `TranscribeStartFunction`, which starts an Amazon Transcribe batch job (`hi-IN` / `en-IN`) writing JSON to `transcripts/`.
   - EventBridge (`Transcribe Job State Change` = `COMPLETED`) triggers `TranscribeDoneFunction`, which invokes `ExtractFunction`.
3. **Structured Extraction (`ExtractFunction`):**
   - Wraps user/transcript text in `<<<UNTRUSTED_INPUT>>>` delimiters and validates against `EXTRACTION_RESULT_SCHEMA`.
   - Chain: **Amazon Bedrock (`amazon.nova-lite-v1:0`)** primary (currently blocked with `ValidationException` on this account) -> **Groq API (`external_llm`)** fallback (text-only payload) -> deterministic **`rule_fallback`** if Groq fails or returns `HTTP 429`.
4. **Triage & Geofencing (`TriageFunction`):**
   - Deterministic `check_emergency()` flags `112` keywords (`LIFE_THREATENING`, `show_112_notice: true`).
   - `_is_city_level_only()` holds city-only names (e.g., `"Ludhiana City"`) as `UNCLEAR` with `"approximate location: confirm exact spot with caller"`.
   - Geocodes via **Amazon Location (`geo-places`)** + Ludhiana landmark table, checks the **35 km Haversine geofence** (`SERVICE_AREA_RADIUS_KM=35`), computes `geohash5` and `geohash7`, and starts `TicketLifecycleStateMachine` for clear in-area tickets.
5. **Matching & Dispatch (`MatchFunction` + `LifecycleStepsFunction`):**
   - Scores approved, available NGOs within `geohash_neighbors(..., rings=2)` by distance, service-type match, and reliability score.
   - `Wave 1` notifies top 3 NGOs; `Wave 2` notifies top 5 NGOs (by writing `notified_party_ids` so the ticket appears in `GET /v1/ngo/tickets?scope=nearby`).
6. **Atomic Claim & Closure (`ClaimFunction` + `PurgeFunction`):**
   - `POST /v1/ngo/tickets/{id}/claim` uses a DynamoDB conditional `UpdateItem` (`attribute_not_exists(claimed_by_party_id)`) so concurrent second claims return `409 CONFLICT`.
   - Marking `RESOLVED`, `CLOSED_NO_MATCH`, or `CANCELLED` starts `PurgeTicketStateMachine`.

## 2. Ticket Lifecycle

- **States:** `NEEDS_DETAILS`, `EXTRACTING`, `UNCLEAR`, `TRIAGED`, `MATCHING`, `NOTIFIED`, `CLAIMED`, `ARRANGED`, `RESOLVED`, `ESCALATED`, `CLOSED_NO_MATCH`, `CANCELLED`.
- **Main Transitions:**
  - Phone without recording -> `NEEDS_DETAILS` -> Operator edits & `start-matching` -> `TRIAGED` -> `MATCHING` -> `NOTIFIED`.
  - App text/audio or Exotel recording -> `EXTRACTING` -> `TRIAGED` (clear in-area) or `UNCLEAR` (ambiguous, city-only, out-of-area, or un-geocoded `112`).
  - `NOTIFIED` -> `CLAIMED` (NGO claim) -> `ARRANGED` -> `RESOLVED` -> `PurgeTicketStateMachine`.
  - `NOTIFIED` (no claim within dispatch window) -> `ESCALATED` -> Operator callback / `CLOSED_NO_MATCH`.

## 3. Data Model (7 DynamoDB Tables in `backend/template.yaml`)

| Table Resource | Physical Name Pattern | Primary Key | GSIs | Purpose |
| :--- | :--- | :--- | :--- | :--- |
| `TicketsTable` | `wh-tickets-<stage>` | `ticket_id` (S) | `gsi-status-created` (`status`, `created_at`), `gsi-geohash5-status` (`geohash5`, `status`), `gsi-caller-hash` (`caller_phone_hash`, `created_at`) | Aid requests, status, masked/full contact, coordinates |
| `PinsTable` | `wh-pins-<stage>` | `pin_id` (S) | `gsi-pin-status-created` (`status`, `created_at`) | Community map pins (`NEED` / `HELP`), TTL auto-expiry |
| `PartiesTable` | `wh-parties-<stage>` | `party_id` (S) | `gsi-role-status` (`role`, `verification_status`) | NGOs & operators, approval status, availability, radius |
| `OffersTable` | `wh-offers-<stage>` | `offer_id` (S) | `gsi-offer-status` (`status`, `created_at`) | Donor item offers routed to approved NGOs |
| `EventsTable` | `wh-events-<stage>` | `ticket_id` (S), `event_ts` (S) | — | Append-only audit trail (stage timings, extractor used) |
| `CampaignsTable` | `wh-campaigns-<stage>` | `campaign_id` (S) | `gsi-campaign-status` (`status`, `created_at`) | NGO seasonal campaigns |
| `PledgesTable` | `wh-pledges-<stage>` | `campaign_id` (S), `pledge_id` (S) | — | Volunteer/donor pledges under campaigns |

## 4. Two Step Functions Workflows

1. **`TicketLifecycleStateMachine`:** `WaitWave1` (`120s * sla_scale`) -> `CheckClaimed` -> if unclaimed, `TriggerWave2` -> `WaitWave2` (`480s * sla_scale`) -> `CheckClaimed` -> if still unclaimed, `AlertOperator` -> `FinalizeEscalated` (`ESCALATED`).
2. **`PurgeTicketStateMachine`:** `WaitBeforePurge` (`PURGE_DELAY_SECONDS`, default `30s` in dev) -> `PurgePII` (`PurgeFunction`) -> removes PII attributes from `TicketsTable` and deletes `audio_key` and `transcript_key` from `AudioBucket`.
