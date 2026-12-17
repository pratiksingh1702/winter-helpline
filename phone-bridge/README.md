# Android Phone Bridge Setup (Prototype Helpline Line)

In the prototype, a spare Android phone acts as the helpline phone number. In production, this sits behind a toll-free number from a telecom partner or an NGO's existing helpline.

## 1. Missed-Call Webhook (Tasker or MacroDroid)
1. **Trigger:** Phone → **Missed Call** (Any number).
2. **Action:** HTTP Request (`POST`):
   - **URL:** `https://8eho8qstr7.execute-api.ap-south-1.amazonaws.com/v1/intake/missed-call`
   - **Headers:**
     - `Content-Type: application/json`
     - `x-api-key: <value from SSM /winter-helpline/dev/phone-bridge-api-key>`
   - **Body:**
     ```json
     {
       "caller_number": "%CNUM",
       "occurred_at": "%DATE",
       "device_id": "android-bridge-01"
     }
     ```
     *(In MacroDroid, use `[call_number]` and `[datetime_iso]`.)*

## 2. Callback Recording Sync (FolderSync -> S3)
1. Create a dedicated least-privilege IAM user with **`s3:PutObject` ONLY** on `arn:aws:s3:::wh-audio-dev-804047848264/inbox/recordings/*` (rotate keys after the hackathon).
2. Install **FolderSync** on the Android phone and add an Amazon S3 account pointing to `wh-audio-dev-804047848264`, remote folder `/inbox/recordings/`.
3. Point FolderSync's local folder to your phone's call-recording output directory (enable instant sync).
4. **Operator Consent Script:** Before recording any callback, the operator must read: *"This call may be recorded to help arrange assistance."*

## 3. Manual Fallback
If a phone's OS restricts call recording, use the **Operator Console** to enter details manually or upload audio directly.

## 4. Device Test Checklist (Mark Before Demo)
- [ ] Phone OS supports two-way call recording (untested on target device)
- [ ] Filename format verified
- [ ] Tasker/MacroDroid missed-call trigger fires reliably on screen lock
- [ ] FolderSync uploads within 30 seconds of call end
