# Winter Helpline Architecture

## End-to-End Loop
```text
Caller (basic phone) ---> Android Phone Bridge ---> API Gateway (HTTP API /v1)
App User / NGO / Op  ---------------------------> API Gateway + Cognito JWT
                                                        |
                                                 Intake Lambda
                                                  |          |
                                    (audio) S3 uploads/    (text)
                                                  |          |
                                     Transcribe (hi-IN/en-IN) |
                                                  |          |
                                       EventBridge ---------> Extract Lambda (Bedrock / rule_fallback)
                                                                     |
                                                              Triage Lambda (112 rules + geo-places + geohash)
                                                                     |
                                                        Step Functions (10-min SLA, sla_scale)
                                                         |        |          |            |
                                                       Wave1   Wait/Check  Wave2    Escalate
                                                                 |
                                                        Atomic Claim (DynamoDB)
```

## AWS Services Used
- **API Gateway (HTTP API):** Single `/v1` front door with Cognito JWT authorizer and throttling.
- **Amazon Cognito:** Email-based sign-in with groups (`user`, `ngo`, `operator`, `admin`).
- **AWS Lambda (Python 3.12):** Serverless handlers sharing `wh_common` layer.
- **Amazon S3:** Audio (`inbox/`, `uploads/`) and transcripts (`transcripts/`) with 7-day lifecycle expiration.
- **Amazon Transcribe (Batch):** `hi-IN` / `en-IN` speech-to-text, orchestrated via **EventBridge**.
- **Amazon Bedrock (Converse API):** Primary structured JSON extractor (with transparent `rule_fallback` on Free Plan accounts).
- **Amazon Location (`geo-places`):** Geocoding biased around Ludhiana, plus built-in landmark fallback.
- **Amazon DynamoDB (6 on-demand KMS tables):** `wh-tickets`, `wh-parties`, `wh-offers`, `wh-events` (append-only audit log), `wh-campaigns`, `wh-pledges`.
- **AWS Step Functions (Standard):** 10-minute SLA lifecycle (`Wave1` → `Wave2` → `OperatorAlert` → `ESCALATED`), scaled by `sla_scale` for demos.
- **Amazon SNS / FCM:** Push notification abstraction (`LogNotifier` / `FcmNotifier`).
- **SSM Parameter Store & CloudWatch:** `SecureString` secrets and 7-day log retention.
