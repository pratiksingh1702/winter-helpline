# Winter Helpline

**People who cannot open an app—or have no smartphone or mobile data—can still ask for winter aid by calling `0141-4946081`, while app users and verified NGOs coordinate on an AWS backend.**

## Try It
> No smartphone? Call **0141-4946081** (dial `01414946081` from mobile; demo line, answered by an operator during judging; normal call charges may apply). If nobody answers, no ticket is created. In an emergency, call **112** first.

- **GitHub Repository:** [https://github.com/pratiksingh1702/winter-helpline](https://github.com/pratiksingh1702/winter-helpline)
- **NGO & Operator Dashboard + Web Help Request (AWS Amplify):** [https://winter-helpline-dashboard.amplify.app](https://winter-helpline-dashboard.amplify.app) ([Request Help Form](https://winter-helpline-dashboard.amplify.app/request)) *(demo credentials are in the hackathon submission form, not in this repo)*
- **Demo Video (< 3 min):** [https://youtu.be/tLDU-DHqz8I](https://youtu.be/tLDU-DHqz8I)
- **Android APK (`arm64-v8a`, 18.3 MB):** [GitHub Release v1.0-submission](https://github.com/pratiksingh1702/winter-helpline/releases/tag/v1.0-submission) | Source: [app/](app/)
- **Judge Quick Guide:** [docs/TRY_IT.md](docs/TRY_IT.md)

---

## 1. The Problem

During cold winter nights in North Indian cities, unhoused residents, stranded travelers, and daily-wage workers often need blankets, hot food, or shelter urgently. Many of the people most in need use basic feature phones or have no mobile data, so smartphone-only apps cannot reach them. Meanwhile, local NGOs and volunteers want to help, but informal messages lack structured location data, duplicate effort, and leave no clear way to know whether someone was already assisted. Winter Helpline bridges basic phone calls and a web/mobile coordination system without requiring the caller to install anything.

---

## 2. What It Does (6-Step End-to-End Loop)

1. **Call or Submit:** A person without a smartphone dials `0141-4946081` (`01414946081` from mobile, an Exotel trial virtual landline) and speaks their need and location to the operator. Smartphone users can instead submit text, voice, or a map pin in the Flutter app.
2. **Recording and Transcription:** After an answered call ends, Exotel sends a webhook to `GET/POST /v1/hooks/exotel`. AWS downloads the MP3 recording to Amazon S3 (`AudioBucket`) and runs Amazon Transcribe (`hi-IN` / `en-IN`).
3. **AI Extraction with Deterministic Rules:** An EventBridge rule triggers extraction. Amazon Bedrock (`amazon.nova-lite-v1:0`) is integrated as the primary extractor (currently blocked on this account; see Section 6), so Groq (`external_llm`, text-only payload) extracts structured JSON (`need_type`, `urgency`, `location_text`, `people_count`, `summary_en`), with a deterministic `rule_fallback` if rate-limited. Deterministic code then runs `112` emergency detection, city-only location checks, and a 35 km service-area geofence around Ludhiana.
4. **Ticket Creation & Dispatch:** Clear, in-area requests become `TRIAGED` tickets in DynamoDB and enter an AWS Step Functions workflow (`TicketLifecycleStateMachine`) so nearby approved NGOs see them in Wave 1 and Wave 2 over a 10-minute dispatch window. Unclear, city-only, out-of-area, or calls without recordings go to the **Operator Console** first.
5. **Atomic NGO Claim:** Approved NGOs see nearby requests (with masked phone numbers and 2-decimal approximate coordinates) in the React NGO Dashboard or Flutter app. The first NGO to click **Claim** wins atomically via a DynamoDB conditional write; any concurrent second claim receives `409 CONFLICT`.
6. **Caller Told & PII Purged:** Claiming unlocks the caller's full phone number and exact coordinates for that NGO only. The NGO volunteer or operator calls the phone caller back directly (app users see status updates and the assigned helper's mobile number by polling every 8 seconds). Once `RESOLVED` or `CLOSED_NO_MATCH`, `PurgeTicketStateMachine` removes caller PII from DynamoDB and deletes the S3 audio and transcript.

### Three Client Interfaces
- **Basic Phone Line (`0141-4946081`):** Zero-app voice intake via Exotel trial virtual landline for callers without smartphones or mobile data.
- **Flutter Mobile & Web App (`app/`):** Map-first home screen (`flutter_map` + OpenStreetMap) with nearby NGOs, interactive drag-and-tap `NEED`/`HELP` community pins (`1–24h` TTL), voice/text/GPS help requests, 8-second status tracking with helper mobile number, donor offers, and NGO mobile tabs.
- **React NGO & Operator Web Dashboard (`dashboard/`):** Hosted on **AWS Amplify** (`https://winter-helpline-dashboard.amplify.app`) for NGOs (Nearby list + Leaflet map, atomic claim, status updates, availability toggle, donor offers) and Operators (queue buckets, location/consent editing, NGO approvals).

---

## 3. Demo Credentials Note

All demo accounts are fictional seed data tagged `demo=true` (`DEMO DATA` badge in the UI). Passwords are never stored in the repository; set them in your shell environment when running `scripts/seed_demo_data.py`:

- **Operator Console (`/operator`):** `operator-demo@winterhelpline.example` (password from `$DEMO_OP_PASSWORD`)
- **NGO 1 Dashboard (`/ngo`):** `ngo1-demo@winterhelpline.example` (password from `$DEMO_NGO_PASSWORD`)
- **NGO 2 Dashboard (`/ngo`, for claim-race demo):** `ngo2-demo@winterhelpline.example` (password from `$DEMO_NGO_PASSWORD`)
- **Donor / App User:** `donor-demo@winterhelpline.example` (password from `$DEMO_USER_PASSWORD`)

*(For judges, working demo credentials are provided in the hackathon submission form.)*

---

## 4. Architecture

![Winter Helpline Architecture](docs/architecture.png)

```mermaid
flowchart LR
  Caller["Basic Phone Caller\n(0141-4946081 / Exotel)"] -->|"/v1/hooks/exotel"| APIGW["API Gateway HTTP API\n(WinterHttpApi)"]
  App["Flutter Mobile/Web App\n(OSM Tiles)"] -->|"HTTPS /v1"| APIGW
  Dash["React NGO & Operator Portal\n(AWS Amplify + Cognito JWT)"] -->|"JWT /v1"| APIGW

  APIGW --> Intake["IntakeFunction /\nRecordingIngestFunction"]
  APIGW --> Claim["ClaimFunction & AdminFunction"]
  Cognito["Amazon Cognito\n(user/ngo/operator/admin)"] --> APIGW

  Intake -->|"MP3"| S3["Amazon S3 (AudioBucket)\n7-day lifecycle"]
  S3 -->|"S3 Event"| TStart["TranscribeStartFunction"] --> Transcribe["Amazon Transcribe\nhi-IN / en-IN"]
  Transcribe -->|"EventBridge"| TDone["TranscribeDoneFunction"] --> Extract["ExtractFunction\n(Bedrock / Groq / rule_fallback)"]
  Intake -->|"Text input"| Extract
  Extract -->|"Text-only"| Groq["Groq API\n(Outside AWS)"]
  Extract --> Triage["TriageFunction\n(112 rules + geo-places)"]
  Triage --> SFN["Step Functions\nTicketLifecycleStateMachine"]
  SFN -->|"Wave 1 / Wave 2 / Escalate"| DDB["Amazon DynamoDB\n(7 On-Demand Tables)"]
  Claim --> DDB
  Claim -->|"RESOLVED / CLOSED"| PurgeSFN["Step Functions\nPurgeTicketStateMachine"] --> Purge["PurgeFunction"] --> DDB
```

### AWS Services Used (`backend/template.yaml`)

| AWS Service | Role in System | Resource Name(s) in `backend/template.yaml` |
| :--- | :--- | :--- |
| **API Gateway (HTTP API)** | Public, NGO, Operator, Map Pin, and Exotel routes | `WinterHttpApi` |
| **Amazon Cognito** | Email/password auth and RBAC groups (`user`, `ngo`, `operator`, `admin`) | `UserPool`, `UserPoolClient`, `UserGroupUser`, `UserGroupNgo`, `UserGroupOperator`, `UserGroupAdmin` |
| **AWS Lambda (Python 3.12)** | 17 serverless handlers + shared `wh_common` layer | `IntakeFunction`, `TranscribeStartFunction`, `TranscribeDoneFunction`, `ExtractFunction`, `TriageFunction`, `MatchFunction`, `LifecycleStepsFunction`, `ClaimFunction`, `AdminFunction`, `DevFunction`, `OffersFunction`, `CampaignsFunction`, `ScoresFunction`, `PublicApiFunction`, `MapPinsFunction`, `PurgeFunction`, `RecordingIngestFunction`, `WhCommonLayer` |
| **Amazon DynamoDB** | 7 on-demand tables with server-side encryption (atomic claims, TTL pins, audit events) | `TicketsTable`, `PinsTable`, `PartiesTable`, `OffersTable`, `EventsTable`, `CampaignsTable`, `PledgesTable` |
| **Amazon S3** | Call recordings, app audio uploads, and Transcribe JSON (7-day expiration) | `AudioBucket` |
| **Amazon Transcribe** | `hi-IN` and `en-IN` batch speech-to-text | Invoked by `TranscribeStartFunction` and `RecordingIngestFunction` |
| **Amazon Location (`geo-places`)** | Geocoding Ludhiana landmarks and coordinates | Invoked by `TriageFunction` |
| **AWS Step Functions** | 10-minute dispatch lifecycle waves and delayed PII purge | `TicketLifecycleStateMachine`, `PurgeTicketStateMachine` |
| **AWS Amplify Hosting** | Static React NGO & Operator dashboard hosting (`amplifyapp.com`) | `winter-helpline-dashboard` (`dashboard/amplify.jsonc`) |
| **Amazon Bedrock** | Primary structured extractor (`amazon.nova-lite-v1:0`, blocked on account) | Invoked by `ExtractFunction` |
| **CloudWatch Logs & SSM** | 7-day log retention (masked phone logs) and `SecureString` secrets | `*LogGroup`, `/winter-helpline/<stage>/*` |

---

## 5. Why a Human Stays in the Loop

AI proposes structured fields; deterministic Python rules and the human operator decide what dispatches. In live testing on `winter-helpline-dev`, this prevented wasted volunteer trips:

- **Unrelated call stopped (`01MA7CRK5XEPSQ4GGJ4HRF1MRR`):** A real Exotel test call about an unrelated topic was extracted with no winter aid need and held in `UNCLEAR` instead of reaching NGOs.
- **City-only location held (`01MA7F299161NGBM56CVRHDYVB` & `01MA9N2A61E35QVTDCG9S8E2Q6`):** Real Exotel calls that only gave `"Ludhiana City"` / `"Ludhiana"` were flagged `UNCLEAR` (`location_confidence: 0.2`) with `"approximate location: confirm exact spot with caller"`, preserving `need_type: BLANKET` until the operator confirms the exact street or landmark.
- **Out-of-area request blocked (`01MA95QGXFW77X1KHY51HJN04Y`):** A request for `"Jalandhar"` (outside Ludhiana's 35 km zone) was routed to `UNCLEAR` with `"location outside service area"` rather than dispatching Ludhiana NGOs.
- **Emergency rule under LLM rate limit (`01MA95QJEWT9JCT5BP9EJG1DBB`):** During a 20-request burst, Groq returned `HTTP_429`. Extraction failed over to `rule_fallback` in 57 ms median, and deterministic `check_emergency()` still set `urgency: LIFE_THREATENING` and `show_112_notice: true`.

---

## 6. What Is AWS and What Is Not

- **Runs on AWS:** API Gateway, Cognito, 17 Lambda functions, 7 DynamoDB tables, S3, Transcribe, EventBridge, Amazon Location (`geo-places`), Step Functions, SSM Parameter Store, CloudWatch, and **AWS Amplify Hosting** (`https://winter-helpline-dashboard.amplify.app`).
- **Outside AWS:**
  - **Exotel (Trial):** PSTN telephony (`0141-4946081`) and call recording (`GET/POST /v1/hooks/exotel`).
  - **Groq API (`external_llm`):** Temporary external LLM fallback while Bedrock is blocked on this account. Receives text-only transcript/input and instructions (never phone numbers or ticket IDs, though spoken transcripts may contain names or places).
  - **OpenStreetMap:** Raster map tiles (`tile.openstreetmap.org`) in Flutter and the React Leaflet map.
- **Amazon Bedrock Status:** Integrated as the primary extractor (`amazon.nova-lite-v1:0`) in `ExtractFunction`, but invocation is currently blocked on this Free Plan AWS account (`ValidationException` / Marketplace subscription check; AWS support case opened).

---

## 7. Honest Limitations and What's Next

- **Virtual Landline (Not Free/Dedicated):** The prototype uses an Exotel Free Trial virtual landline (`0141-4946081`; normal call charges may apply). Production requires a verified business account and dedicated national helpline number.
- **Unanswered Calls Create No Ticket:** A call answered by the operator becomes a ticket via Exotel's `Passthru` applet. A caller who hangs up before the operator answers does not create a ticket (`Connect` `No Answer` / `No Dial` webhooks are not wired in the trial flow).
- **No Automated SMS or Push Notifications Yet:** `NOTIFIER_MODE=log` is active in `template.yaml`. NGO visibility means the ticket appears in the NGO's list (the dashboard and app poll every 8–10 seconds). Phone callers are contacted by a human (NGO volunteer or operator); automated SMS requires Indian TRAI DLT registration.
- **10-Minute Dispatch Window:** The 10 minutes is a dispatch window—either an NGO claims, or the operator is alerted and the caller is told honestly that no NGO was found. It does not promise physical arrival in 10 minutes.
- **Fictional Demo Data:** All 6 seeded NGOs and demo accounts are fictional (`demo=true`). Real NGOs contacted so far: **0**.
- **Public Endpoint Hardening Needed:** `GET/POST /v1/hooks/exotel` has no secret token and does not restrict recording downloads by Exotel host or byte size (only a 10s HTTP timeout). `POST /v1/public/pins` and `/resolve` are unauthenticated, and `NEED_HELP` pins currently return exact coordinates in public responses.

**Next Steps & Future Scope (Planned):**
- **Real NGO Pilot & Onboarding:** Partner with verified Ludhiana shelters and winter-aid NGOs to replace fictional demo seed data.
- **Dedicated Helpline & Unanswered Call Capture:** Upgrade from the Exotel trial virtual landline and wire `No Answer` / `No Dial` webhooks so unanswered calls create `NEEDS_DETAILS` tickets.
- **Automated Caller SMS & Push Notifications:** Complete Indian TRAI DLT registration for automated SMS status updates to feature-phone callers, and configure Firebase/FCM (`NOTIFIER_MODE=fcm`) so NGOs receive push alerts instead of polling.
- **Bedrock Unblock:** Resolve the AWS Free Plan Bedrock `ValidationException` so `amazon.nova-lite-v1:0` runs inside AWS without needing the external Groq fallback.
- **Multi-City Expansion & Hardening:** Configurable city geofences, Exotel webhook token/host/size checks, authenticated/approximate public pins, GSI pagination instead of `scan()`, and failed Transcribe job alerting.

---

## 8. Safety and Privacy Summary

> **Privacy Notice:** Calling the demo line (`0141-4946081`) creates a ticket containing your number and a recording. Both are deleted after the request is resolved, with a 7-day backstop. Please don't share real personal details while testing.

- **Not an Emergency Service:** `112` detection is deterministic Python code and displays `"Please call 112 now"` to app users; escalation to authorities is always a human decision.
- **Masked Contact Until Claim:** NGOs only see masked phone numbers and 2-decimal coordinates on tickets until one NGO claims the ticket.
- **PII Purge (`PURGE_DELAY_SECONDS=30` in dev):** `PurgeTicketStateMachine` removes caller phone, coordinates, raw text, and tracking token hashes from DynamoDB and deletes S3 audio/transcripts after closure, backed by a 7-day S3/DynamoDB lifecycle.

Full details: [docs/safety-and-privacy.md](docs/safety-and-privacy.md).

---

## 9. How to Run

### Prerequisites *(untested on a clean checkout)*
- AWS CLI v2, AWS SAM CLI, Python 3.12, Node.js 18+, Flutter SDK.
- Export demo passwords in your shell before seeding or running E2E tests:
  ```bash
  export DEMO_OP_PASSWORD="<choose-operator-password>"
  export DEMO_NGO_PASSWORD="<choose-ngo-password>"
  export DEMO_USER_PASSWORD="<choose-user-password>"
  ```

### Deploy Backend (AWS SAM) *(untested on a clean checkout)*
```bash
cd backend
sam build
sam deploy --no-confirm-changeset
```

### Seed Demo Data *(untested on a clean checkout)*
```bash
python scripts/seed_demo_data.py --user-pool-id <UserPoolId>
```

### Run React NGO & Operator Dashboard *(build verified; clean-checkout clone untested)*
```bash
cd dashboard
cp .env.example .env   # Fill VITE_API_BASE_URL, VITE_AWS_REGION, VITE_COGNITO_USER_POOL_ID, VITE_COGNITO_CLIENT_ID
npm install
npm run dev            # Local dev server (or npm run build)
```

### Download & Use the Android APK (`arm64-v8a`)
1. Download `app-arm64-v8a-release.apk` (18.3 MB) from [GitHub Releases (`v1.0-submission`)](https://github.com/pratiksingh1702/winter-helpline/releases/tag/v1.0-submission).
2. On an `arm64-v8a` Android phone, open the downloaded `.apk` and allow **Install unknown apps** if prompted.
3. Open **Winter Helpline** on the map-first home screen:
   - Tap **I Need Help** to submit a text, voice, or GPS/pin-drop request and track status every 8 seconds.
   - Tap **I Want to Help** to submit donor offers or join NGO campaigns, or **Pin on Map** to drop a temporary `NEED` / `HELP` pin.
   - Tap **Track ID** to check an existing request, or **NGO Sign In** with the demo NGO credentials from the submission form.

### Run Flutter App from Source *(analyze/test verified; clean-checkout clone untested)*
```bash
cd app
flutter pub get
flutter run --dart-define=API_BASE_URL=<API_URL> --dart-define=COGNITO_USER_POOL_ID=<UserPoolId> --dart-define=COGNITO_CLIENT_ID=<UserPoolClientId>
```

### Run Tests *(verified locally 2026-12-20)*
```bash
pytest backend/tests/unit -q
cd app && flutter analyze --no-pub && flutter test --no-pub
cd ../dashboard && npm run build
python scripts/run_e2e.py --api-url <API_URL> --client-id <UserPoolClientId>
```

---

## 10. Test Evidence

All measurements below were recorded against `winter-helpline-dev` (`ap-south-1`) on **2026-12-20** (details in [docs/JUDGE_QA.md](docs/JUDGE_QA.md)). Sample sizes (`n`) are small prototype measurements:

- **Automated Unit & Build Checks (re-run 2026-12-20):**
  - Backend unit tests (`pytest backend/tests/unit -q`): **21 passed** in 1.42s.
  - React dashboard build (`npm run build`): **passed** (`dist/` built in 5.81s).
  - Flutter `flutter analyze` & `flutter test`: see current check results.
- **Automated E2E Suite (`scripts/run_e2e.py`):** 14 scenarios (`E1`–`E14`, including dedup, atomic `200`/`409` claim race, NGO approval gate, and `sla_scale=0.03` escalation).
- **Real & Synthetic Pipeline Measurements (`docs/JUDGE_QA.md`, 2026-12-20):**
  - Real Exotel phone calls recorded in `wh-tickets-dev` at audit time: **6**.
  - `created -> TRIAGED` (`n = 28`): median **4.0s**, min **1.0s**, max **1560.0s** (max from manual re-triage of an earlier call).
  - `created -> WAVE_NOTIFIED` (`n = 17`): median **5.0s**, max **11.0s**.
  - Amazon Transcribe (`n = 5`): median **9.0s**, min **8.0s**, max **11.0s**.
  - Groq `external_llm` extraction (`n = 15`): median **1794 ms**; `rule_fallback` (`n = 15`): median **57 ms**.
  - 20-ticket burst over 3.876s (5 threads): **13** `HTTP 201`, **7** `429 RATE_LIMITED`; **13/13** triaged within 8s.
  - NGO claim timing at `sla_scale=1.0`: **+2m04s**; full escalation timed at `sla_scale=0.1` (**66s–67s**).
  - CloudWatch Lambda errors & throttles (24h window across 9 functions): **0 errors, 0 throttles**.

---

## 11. Team and Credits

- **Builder:** Pratik Singh (solo builder, NIT Jalandhar)
- **Tools Used:** AWS SAM, AWS Amplify, Python 3.12, Flutter, React + Vite + Leaflet, Exotel Trial, Groq API, OpenStreetMap, and AI coding assistants for implementation and documentation support.
- **License:** [MIT License](LICENSE)

## Additional Documentation
- [Judge Try-It Guide](docs/TRY_IT.md)
- [Architecture Details](docs/architecture.md)
- [Safety and Privacy](docs/safety-and-privacy.md)
- [OpenAPI Specification](docs/openapi.yaml)
- [Demo Video Script](docs/demo-script.md)
- [Judge Q&A Evidence Sheet](docs/JUDGE_QA.md)
- [Judging Criteria Map](docs/JUDGING_MAP.md)
- [Known Issues](docs/KNOWN_ISSUES.md)
- [Hackathon Submission Write-Up](docs/SUBMISSION.md)
