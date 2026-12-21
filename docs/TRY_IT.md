# Judge Try-It Guide

> **No smartphone? Call 0141-4946081** (dial `01414946081` from mobile; demo line, answered by an operator during judging; normal call charges may apply). If nobody answers, no ticket is created. In an emergency, call **112** first.

- **Demo Video (< 3 min):** [https://youtu.be/tLDU-DHqz8I](https://youtu.be/tLDU-DHqz8I)

## 1. Try the Phone Line (`0141-4946081`)
1. Dial `01414946081` from any phone.
2. When the operator answers, state a sample winter aid need (e.g., *"I need a blanket near Ludhiana Bus Stand"*)—**please do not share real personal details while testing**.
3. Hang up. Exotel sends the call recording to `GET/POST /v1/hooks/exotel`.
4. **What to expect & timing:** Amazon Transcribe takes ~**8–11s** (`n = 5`, `docs/JUDGE_QA.md`), Groq extraction takes ~**1.8s** (`n = 15`), and clear in-area tickets appear in the NGO dashboard after the **10s** poll. If you only name a city (e.g., `"Ludhiana"`), it goes to the **Operator Console (`Unclear / Review`)** first.

## 2. Try the Flutter App (Android APK or Source)
1. **Fastest (Android `arm64-v8a`):** Download `app-arm64-v8a-release.apk` (18.3 MB) from [GitHub Releases (`v1.0-submission`)](https://github.com/pratiksingh1702/winter-helpline/releases/tag/v1.0-submission), install it on an Android phone (allow *Install unknown apps* if prompted), and open **Winter Helpline**.
   - *(Or run from source in [app/](../app/) with `flutter pub get && flutter run`.)*
2. **Or use the Web Request Form:** Open [https://winter-helpline-dashboard.amplify.app/request](https://winter-helpline-dashboard.amplify.app/request) in any browser.
2. Tap **I Need Help**, pick a Ludhiana landmark (or use text/voice), and submit.
3. The tracking screen polls every **8 seconds** and displays status updates plus the assigned helper's mobile number once an NGO marks `ARRANGED` or `RESOLVED`.

## 3. Try the NGO & Operator Dashboard (AWS Amplify)
- **GitHub Repository:** [https://github.com/pratiksingh1702/winter-helpline](https://github.com/pratiksingh1702/winter-helpline)
- **Live AWS URL:** [https://winter-helpline-dashboard.amplify.app](https://winter-helpline-dashboard.amplify.app)
- **Credentials:** Use the judge/demo credentials provided in the hackathon submission form (not stored in this repository).
- **Operator flow (`/operator`):** Review `Unclear / Review` or `Escalated` tickets, edit **Location Text** to a Ludhiana landmark (e.g., `Ludhiana Bus Stand`), click **Save Edits**, then **Start Matching**.
- **NGO flow (`/ngo`):** View **Nearby requests** (masked phone + 2-decimal map marker), click **Claim Request** (`200 OK`, unlocking full phone), enter a helper mobile number, and click **Mark ARRANGED** / **Mark RESOLVED**. After **30s** (`PURGE_DELAY_SECONDS=30` in dev), `PurgeTicketStateMachine` removes caller PII from DynamoDB and deletes the S3 audio/transcript.

## 4. What the Demo Does NOT Do
- **One operator answers the trial phone line:** It is an Exotel trial virtual landline, not a 24/7 call center.
- **Unanswered calls create no ticket:** If nobody answers before you hang up, no ticket is created.
- **No push notifications or automated SMS:** `NOTIFIER_MODE=log` is active; the dashboard polls every **10s** and the Flutter tracking screen polls every **8s**. Phone callers are called back by a human.
- **NGOs are fictional demo data:** All 6 seeded NGOs are `DEMO DATA` entries; **0** real-world NGOs are connected.
