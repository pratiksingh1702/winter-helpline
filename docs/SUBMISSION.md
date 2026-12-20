# Hackathon Submission Write-Up

## Standard Form Write-Up (300–400 Words)

### Problem
During cold winter nights in North India, unhoused residents, stranded travelers, and daily-wage workers often need blankets, hot food, or shelter urgently. Many use basic feature phones or have no mobile data, so smartphone-only apps cannot reach them. Meanwhile, NGOs rely on unstructured messages that duplicate effort and leave callers without status updates.

### Solution
Winter Helpline is a voice-first and app-assisted dispatch system built on AWS. A person without a smartphone calls `0141-4946081` (an Exotel trial virtual landline) and speaks their need and location to the operator. An AWS pipeline downloads the recording to S3, runs Amazon Transcribe (`hi-IN`/`en-IN`), extracts structured JSON (`need_type`, `urgency`, `location_text`, `people_count`), and applies deterministic safety and location rules so clear requests appear in nearby approved NGOs' lists over a 10-minute Step Functions window. Smartphone users and volunteers use the Flutter mobile/web app—featuring a map-first OpenStreetMap view, drag-and-tap `NEED`/`HELP` community pins, voice/GPS requests, and 8-second status tracking—while NGOs and operators manage claims and unclear calls on a React web dashboard.

### How AWS Is Used
AWS runs the entire backend (`backend/template.yaml`) and web hosting: API Gateway HTTP API (`WinterHttpApi`), Amazon Cognito (RBAC groups for `user`, `ngo`, `operator`, `admin`), 17 Python 3.12 Lambda functions, 7 on-demand DynamoDB tables (including atomic conditional claims and TTL map pins), S3 (7-day lifecycle), Amazon Transcribe + EventBridge, Amazon Location (`geo-places`), SSM Parameter Store, CloudWatch Logs (phone-masked), AWS Amplify Hosting (`https://winter-helpline-dashboard.amplify.app`), and two Step Functions workflows (`TicketLifecycleStateMachine` and `PurgeTicketStateMachine` for post-closure PII deletion).

### Key Design Choices
AI proposes; deterministic code and humans decide. `112` emergency detection, city-only location holding, and the 35 km Ludhiana geofence run in deterministic Python code—never delegated to an LLM. Before an NGO claims a ticket, only masked contact and 2-decimal approximate coordinates are shown; claiming atomically unlocks full details for that NGO alone, and PII is purged after closure (`PURGE_DELAY_SECONDS=30` in dev).

### Honest Limits & Next Steps
Components outside AWS: Exotel trial telephony (`0141-4946081`), OpenStreetMap tiles, and Groq (`external_llm`, text-only) as a temporary fallback because Amazon Bedrock (`amazon.nova-lite-v1:0`) is blocked on this Free Plan account (support case opened). Push/SMS notifications are not active yet (`NOTIFIER_MODE=log`), calls unanswered before operator pickup do not create tickets, and all 6 seeded NGOs are fictional demo data. Next steps are a real Ludhiana NGO pilot, Exotel `No Answer` webhook wiring, TRAI DLT SMS approval, and Bedrock unblock.

---

## Short Version (~100 Words)

Winter Helpline connects people in winter distress—including callers without smartphones or mobile data—to nearby verified NGOs. A caller dials `0141-4946081` (or uses the Flutter app), and an AWS pipeline (API Gateway, S3, Amazon Transcribe, Lambda, Amazon Location, Step Functions, AWS Amplify, and 7 DynamoDB tables) transcribes, extracts, and triages the request using deterministic `112` and 35 km geofence rules. Approved NGOs claim requests atomically on the React/Cognito dashboard (`409` on concurrent claims), unlocking caller details only for the claiming NGO before post-closure PII purge. Bedrock is integrated but blocked on this account, so Groq (text-only) and rule-based extraction act as fallbacks.
