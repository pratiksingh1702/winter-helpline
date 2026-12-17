# Winter Helpline

A **missed-call and app-based winter helpline** built on **AWS** and **Flutter** for WinterHacks (Dec 17–20, 2026), connecting people in winter distress (often with no smartphone and no data) to manually verified NGOs and willing donors.

---

## The End-to-End Loop
1. **Two Entry Doors:**
   - **Phone (no smartphone/data):** Missed call → Android phone bridge (`POST /v1/intake/missed-call`) → `NEEDS_DETAILS` ticket → Operator calls back with consent → recording uploaded to S3.
   - **App / Web (Flutter):** Guest taps **"I need help"** (voice, text, or quick keywords + GPS/landmark) → receives a private tracking token.
2. **Understand & Triage:** S3 → **Amazon Transcribe** (`hi-IN` / `en-IN`) → **EventBridge** → **Extract** (Bedrock Converse primary, transparent `rule_fallback` on Free Plan) → **Triage** (112 emergency rules, **Amazon Location `geo-places`** geocoding, geohash).
3. **10-Minute Dispatch Lifecycle:** **AWS Step Functions** runs Wave 1 (top 3 NGOs) and Wave 2 (top 5 NGOs) using geohash neighbor scoring (`600s` at `sla_scale=1.0`, tested to NGO claim at `+2m04s` under `sla_scale=1.0` and full escalation in `66s`–`67s` at `sla_scale=0.1`).
4. **Atomic Claim & Close:** First approved NGO to claim wins atomically (`DynamoDB` conditional write; concurrent second claim gets `409 CONFLICT`). Caller sees helper NGO name and confirms outcome. Unclaimed tickets escalate to a human operator.

## AWS Services Used
- **API Gateway (HTTP API)** & **Amazon Cognito** (`user`, `ngo`, `operator`, `admin`)
- **AWS Lambda (Python 3.12)** + shared `wh_common` layer
- **Amazon S3** (7-day lifecycle for audio & transcripts)
- **Amazon Transcribe** & **Amazon EventBridge**
- **Amazon Bedrock (Converse API)** & **Amazon Polly** (test audio synthesis only)
- **Amazon Location (`geo-places`)**
- **Amazon DynamoDB** (6 on-demand, KMS-encrypted tables)
- **AWS Step Functions (Standard)**
- **Amazon SNS**, **SSM Parameter Store**, **CloudWatch** (7-day log retention)

## Deploy & Test
### Backend (AWS SAM)
```bash
cd backend
sam build
sam deploy --no-confirm-changeset
```
### Unit & E2E Tests
```bash
pytest backend/tests/unit -v
python scripts/seed_demo_data.py --user-pool-id <UserPoolId>
python scripts/run_e2e.py
```
### Flutter App
```bash
cd app
flutter pub get
flutter test
flutter build web
```

## Honest Limitations
- **Phone Line:** Prototype uses a spare Android phone (Tasker/MacroDroid + FolderSync), not a telecom toll-free number.
- **Demo Data:** Seeded NGOs, campaigns, and sample tickets are fictional and tagged `demo=true` with a `DEMO DATA` badge.
- **Bedrock on Free Plan & External LLM Fallback:** `bedrock-runtime converse` is the primary extractor, but is currently `NOT_AUTHORIZED` on our AWS Free Plan account (support case opened). When `EXTERNAL_LLM_ENABLED=true`, an OpenAI-compatible external LLM runs as a fallback (using SSM `SecureString` config). **Note:** When enabled, **only** the transcript/input text and extraction instructions leave AWS—never phone numbers, caller hashes, ticket IDs, names, or coordinates. The deterministic `rule_fallback` and human operator remain the safety net.
- **AI & Verification:** AI never verifies identity; NGOs require manual operator approval.
- **No Payments:** Donations are item/time pledges routed through verified NGOs; no money is handled.
- **Escalation:** Escalating unclaimed tickets to emergency services/authorities is always a human operator decision.

## Docs
- [Architecture](docs/architecture.md)
- [Safety & Privacy](docs/safety-and-privacy.md)
- [OpenAPI Spec](docs/openapi.yaml)
- [Demo Script](docs/demo-script.md)
- [Manual Steps](docs/MANUAL_STEPS.md)
- [Checkpoint Reports](docs/CHECKPOINT_REPORTS/)
