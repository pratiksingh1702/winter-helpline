# Architecture & Engineering Decisions

Log every non-trivial decision here with date and rationale.

| Date | Decision | Rationale |
|---|---|---|
| 2026-12-17 | Default backend runtime: Python 3.12 (`wh_common` layer + Lambdas) | Matches `AGENT_BRIEF.md` default; fast iteration with `boto3` and `jsonschema`. |
| 2026-12-17 | Default AWS region: `ap-south-1` (Mumbai), subject to Phase 0 verification | Closest region to Ludhiana, India; Bedrock/Transcribe/Location availability to be verified in Phase 0. |
