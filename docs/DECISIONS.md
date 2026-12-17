# Architecture & Engineering Decisions

Log every non-trivial decision here with date and rationale.

| Date | Decision | Rationale |
|---|---|---|
| 2026-12-17 | Default backend runtime: Python 3.12 (`wh_common` layer + Lambdas) | Matches `AGENT_BRIEF.md` default; fast iteration with `boto3` and `jsonschema`. |
| 2026-12-17 | Default AWS region: `ap-south-1` (Mumbai) | Verified DynamoDB, Step Functions, Transcribe, SNS, and Polly (`Aditi` standard + `Kajal` neural supporting `en-IN` and `hi-IN`) in `ap-south-1`. |
| 2026-12-17 | Bedrock model choice: `amazon.nova-lite-v1:0` with `rule_fallback` on Free Plan | Bedrock `Converse` is `NOT_AUTHORIZED` on the AWS Free Plan (`ValidationException: Operation not allowed`). `ExtractFunction` tries Bedrock first and falls back to deterministic Hindi/Hinglish/English extraction (`extractor=rule_fallback` in `wh-events`) so the pipeline runs end-to-end without silent fakery. |
| 2026-12-17 | Flutter SDK already present on Machine PATH (`3.35.3-stable`) | Found at `C:\Users\Dell\Downloads\flutter_windows_3.35.3-stable\flutter\bin`. |
