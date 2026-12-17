# Known Issues & Honest Limitations

Record bugs, service restrictions, and real-world accuracy observations here honestly.

- **2026-12-17 (Phase 0 — Bedrock):** `aws bedrock-runtime converse` in `ap-south-1` returned `AccessDeniedException: Your account is currently being verified. Verification normally takes less than 2 hours.` Re-test required before Phase 2 extraction.
- **2026-12-17 (Phase 0 — Shell PATH):** In the agent's current shell session, `aws` and `sam` are invoked via full paths (`C:\Program Files\Amazon\AWSCLIV2\aws.exe` and `C:\Program Files\Amazon\AWSSAMCLI\bin\sam.cmd`) because the parent process has not reloaded the updated Machine `PATH`.
