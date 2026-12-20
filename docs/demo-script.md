# Demo Video Storyboard (< 3 Minutes)

1. **0:00 – 0:25 (Problem & Two Doors):**
   - Explain the winter gap: people without smartphones or mobile data cannot use an app.
   - Show the Exotel virtual landline (`<DEMO_LINE>`) alongside the Flutter mobile/web app.
2. **0:25 – 0:55 (Phone Call -> AWS Pipeline):**
   - Place a call to `<DEMO_LINE>`, hear the Hindi/English consent greeting, and state a blanket need at a Ludhiana landmark.
   - Show the call reaching `GET/POST /v1/hooks/exotel`, downloading MP3 to S3, running Amazon Transcribe (`hi-IN`/`en-IN`), extracting JSON, and running deterministic `TriageFunction` rules.
3. **0:55 – 1:30 (Human-in-the-Loop Operator Console):**
   - Open `https://winter-helpline-dashboard.amplify.app/operator` as `operator-demo@winterhelpline.example`.
   - Show the `unclear` bucket (e.g., a city-only `"Ludhiana City"` call held with `"approximate location: confirm exact spot with caller"`), edit the exact landmark, and click **Start Matching**.
4. **1:30 – 2:10 (NGO Dashboard & Atomic Claim Race):**
   - Open two browser windows at `/ngo` (`ngo1-demo` and `ngo2-demo`).
   - Show the request appearing in **Nearby requests** (masked phone + 2-decimal map marker, polling every 10 seconds).
   - NGO 1 clicks **Claim Request** (`200 OK`, caller phone unlocks); NGO 2 clicks **Claim Request** (`409 Already claimed by another NGO`).
5. **2:10 – 2:35 (Closing the Loop & PII Purge):**
   - NGO 1 enters a helper mobile number and clicks **Mark ARRANGED** then **Mark RESOLVED**.
   - Show the Flutter app polling (`8s`) and displaying the helper's mobile number; note that phone callers are called back directly by the NGO/operator, and `PurgeTicketStateMachine` removes caller PII after closure.
6. **2:35 – 3:00 (AWS Architecture & Honest Limits):**
   - Show `docs/architecture.png` and state honest limits clearly: Exotel trial virtual landline (not a dedicated national number), Bedrock blocked on Free Plan (Groq text-only fallback + `rule_fallback`), polling instead of SMS/push, and fictional demo NGOs.
