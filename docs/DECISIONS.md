# Architecture & Engineering Decisions

Log every non-trivial decision here with date and rationale.

| Date | Decision | Rationale |
|---|---|---|
| 2026-12-17 | Default backend runtime: Python 3.12 (`wh_common` layer + Lambdas) | Matches `AGENT_BRIEF.md` default; fast iteration with `boto3` and `jsonschema`. |
| 2026-12-17 | Default AWS region: `ap-south-1` (Mumbai) | Verified DynamoDB, Step Functions, Transcribe, SNS, and Polly (`Aditi` standard + `Kajal` neural supporting `en-IN` and `hi-IN`) in `ap-south-1`. |
| 2026-12-17 | Bedrock model choice: `amazon.nova-lite-v1:0` (or `anthropic.claude-haiku-4-5-20251001-v1:0`) | Both listed `ACTIVE` in `ap-south-1`; `Converse` currently blocked by new-account verification (<2 hours). Will re-test before Phase 2. |
| 2026-12-17 | Flutter SDK already present on Machine PATH (`3.35.3-stable`) | Found at `C:\Users\Dell\Downloads\flutter_windows_3.35.3-stable\flutter\bin`. |
