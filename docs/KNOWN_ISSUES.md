# Known Issues & Honest Limitations

Record bugs, service restrictions, and real-world accuracy observations here honestly.

- **2026-12-17 (Phase 0 — Bedrock):** `aws bedrock-runtime converse` in `ap-south-1` returned `AccessDeniedException: Your account is currently being verified. Verification normally takes less than 2 hours.` Re-test required before Phase 2 extraction.
- **2026-12-17 (Phase 0 — Shell PATH):** In the agent's current shell session, `aws` and `sam` are invoked via full paths (`C:\Program Files\Amazon\AWSCLIV2\aws.exe` and `C:\Program Files\Amazon\AWSSAMCLI\bin\sam.cmd`) because the parent process has not reloaded the updated Machine `PATH`.
- **2026-12-17 (Real Audio Test 1 — 1 sample):** Amazon Transcribe (`hi-IN`) transcribed Hinglish WhatsApp `.ogg` audio cleanly, but wrote English loanwords in Devanagari (`ब्लैंकेट्स`, `फूड`, `नीड`, `हेल्प`). Because Bedrock is `NOT_AUTHORIZED` on Free Plan, `rule_fallback` missed those Devanagari-transliterated words and `जालंधर स्टेशन`, routing ticket `01MA1X4HC7R2SW2ZTG313K9AK7` to `UNCLEAR` (operator queue) instead of `TRIAGED`.
- **2026-12-17 (Geocoding City Bias):** `triage/app.py` appends `", Ludhiana, Punjab"` to `geo-places` queries, which caused `"जालंधर Station"` to geocode to Ludhiana (`30.91118, 75.84684`, `ttmzv`) instead of Jalandhar.
