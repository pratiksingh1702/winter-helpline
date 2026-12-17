# Demo Video Storyboard (< 3 Minutes)

1. **0:00 – 0:20 (Problem):** Freezing winter night in Ludhiana; someone without a smartphone or data needs a blanket or shelter.
2. **0:20 – 0:50 (Missed Call Door):** Basic phone gives a missed call → `POST /v1/intake/missed-call` → `NEEDS_DETAILS` ticket appears in Operator Console.
3. **0:50 – 1:20 (Callback & Understanding):** Operator reads consent script, audio uploads to S3 → Transcribe → Extract + Triage → `TRIAGED`.
4. **1:20 – 1:50 (Dispatch & Atomic Claim Race):** Step Functions starts → NGO dashboard shows nearby need → NGO 1 taps **Claim** (`200`) → NGO 2 taps **Claim** (`409 Already Claimed`).
5. **1:50 – 2:20 (Closing the Loop):** Caller status updates with NGO name → NGO marks `ARRANGED` / `RESOLVED` → recipient confirms → NGO Transparency profile updates.
6. **2:20 – 2:45 (Donor Offer & Escalation):** Donor offers 5 blankets routed through NGO; unclaimed ticket escalates cleanly (`sla_scale=0.03`) to operator task.
7. **2:45 – 3:00 (AWS Architecture & Honesty):** Show AWS architecture diagram and state honest prototype limitations (spare Android phone, fictional demo NGOs, Free Plan `rule_fallback` when Bedrock is unauthorized).
