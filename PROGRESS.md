# Winter Helpline — Build Progress

## Phase 0: Access & Environment Verification
- [x] Initialize Git repository, `.gitignore`, `PROGRESS.md`, and `docs/` stubs
- [x] Confirm AWS CLI (`aws sts get-caller-identity`), SAM CLI, and Python/pytest
- [ ] Human sets AWS Budget alert and confirms Free Plan / \$100 credit status
- [x] Verify region (`ap-south-1`), Polly (`hi-IN`), DynamoDB, Step Functions, Transcribe, SNS (Bedrock `Converse` pending <2h AWS account verification)
- [x] Create repo skeleton and write **Checkpoint 0 Report** (`PARTIAL`)
- [x] Push to GitHub remote

## Phase 1: Foundations & Text Path
- [x] `backend/template.yaml` (DynamoDB tables, Cognito, HTTP API, `wh_common` layer)
- [x] `intake` Lambda (missed-call, public ticket create, status) + `events` + safe logging
- [x] `docs/openapi.yaml` (v1) + `scripts/simulate_missed_call.py`
- [x] Unit tests (`geo`, `ids`, `models`, `logging_utils`)
- [x] Pass **Checkpoint 1** and push to GitHub

## Phase 2: Voice & Understanding Pipeline
- [x] S3 audio bucket (7-day lifecycle) + presign endpoint
- [x] `transcribe_start` & `transcribe_done` (EventBridge)
- [x] `extract` Lambda (Bedrock Converse + `prompts/extract_v1.txt` + JSON schema validation)
- [x] `triage` Lambda (112 emergency rules, Amazon Location + landmark fallback, geohash)
- [x] `scripts/generate_test_audio.py` + `scripts/upload_sample_audio.py` (A1–A8)
- [x] Pass **Checkpoint 2** (A1–A8 verified end-to-end with documented Free Plan `rule_fallback`) and push to GitHub

## Phase 3: Lifecycle, Matching, Claim, Operator
- [x] Step Functions state machine (`ticket_lifecycle.asl.json`)
- [x] `match`, `notify` (`LogNotifier`), `claim` (atomic), `lifecycle_steps`, `outcome`
- [x] NGO application & operator approval + operator queue/edit/consent/escalate endpoints
- [x] `scripts/seed_demo_data.py` (core)
- [x] Pass **Checkpoint 3** and push to GitHub

## Phase 4: Donors, Campaigns, Scores, Transparency
- [x] Donor `offers` matching & NGO accept/fulfill flow
- [x] `campaigns` & `pledges`
- [x] `scores` Lambda + public NGO transparency endpoints
- [x] Pass **Checkpoint 4** and push to GitHub

## Phase 5: Hardening & Backend Freeze
- [x] Rate limits, CORS, IAM least-privilege review, dev endpoints gated
- [x] Full E2E suite (E1–E14) + `openapi.yaml` sync
- [ ] Test at least 3 real phone-quality Hindi recordings (pending human recordings)
- [x] `scripts/teardown.sh` verified
- [x] Pass **Checkpoint 5 (Backend Freeze)** and push to GitHub

## Phase 6: Flutter Application
- [x] **6A:** Project foundation (Riverpod, Dio, go_router) + guest Need Help text flow
- [x] **6B:** Voice upload + NGO dashboard & atomic claim
- [x] **6C:** Operator web console
- [ ] **6D:** Push notifications (SNS/FCM on Android — requires human Firebase setup)
- [x] **6E:** Offers, campaigns, transparency screens
- [x] Push to GitHub

## Phase 7: Phone Bridge, Docs, Demo, Submission
- [x] `phone-bridge/README.md` (Tasker/MacroDroid + FolderSync guide & test checklist)
- [x] `README.md`, `docs/architecture.md`, `docs/safety-and-privacy.md`, `docs/demo-script.md`
- [ ] Rehearse <3 min demo on physical Android phone + submit before Sunday midnight IST
