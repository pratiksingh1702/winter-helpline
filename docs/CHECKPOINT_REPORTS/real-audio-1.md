# Real Audio Test 1 (`WhatsApp Ptt 2026-12-17 at 17.14.11.ogg`)

**Sample count:** 1 sample (do not extrapolate accuracy percentages from 1 sample).

## 1. Input & Upload
- **Original file:** `WhatsApp Ptt 2026-12-17 at 17.14.11.ogg` (staged in `backend/tests/samples/audio/real/`, gitignored)
- **Extension / Size:** `.ogg` (Opus), `36,428` bytes (`ffprobe` not installed locally; no conversion needed as Transcribe supports `ogg`)
- **Ticket ID:** `01MA1X4HC7R2SW2ZTG313K9AK7`
- **S3 Key:** `uploads/01MA1X4HC7R2SW2ZTG313K9AK7/audio.ogg` (`PUT` `200`)

## 2. Transcribe Output
- **Job Name:** `wh-01MA1X4HC7R2SW2ZTG313K9AK7-0Q33SHFK`
- **Status:** `COMPLETED` (10s: `11:45:29Z` -> `11:45:39Z`)
- **Language Detected:** `hi-IN` (score `0.9988`)
- **What You Said:** *(User to confirm exact spoken words; appears to be Hinglish asking for blankets and food near Jalandhar Station because of cold and fear)*
- **What Transcribe Heard:**
  `मैं जालंधर स्टेशन पर खड़ा हूँ मुझे बहुत ठंड लग गई है मुझे ब्लैंकेट्स एंड फूड की नीड है सो कोई हेल्प कर सकता है मुझे बहुत थोड़ा डर भी लग रहा है`
- **Word-Level Observations:** Transcribe captured the Hinglish speech cleanly, but rendered English loanwords in **Devanagari script** (`ब्लैंकेट्स`, `फूड`, `नीड`, `हेल्प`, `स्टेशन`) rather than Latin script.

## 3. Extraction Result (`rule_fallback`)
- **Bedrock Status:** Still `NOT_AUTHORIZED` on Free Plan (`ValidationException: Operation not allowed`), so **`rule_fallback`** ran (`prompt_version: extract_v1`). *(This is deterministic code, not AI.)*
- **Raw Extracted JSON / Fields:**
  - `intent`: `UNCLEAR` *(Wrong — should be `NEED`)*
  - `need_type`: `null` *(Wrong — should be `BLANKET` / `FOOD`)*
  - `urgency`: `MEDIUM` *(Partly correct — caller expressed cold + fear)*
  - `location_text`: `null` *(Wrong — missed `जालंधर स्टेशन`)*
  - `confidence`: `0.3`
  - `missing_fields`: `["location", "need_type"]`
  - `safety_flags`: `[]`
  - `summary_en`: `"UNCLEAR: UNKNOWN at unknown location."`

## 4. Triage, Trace, Guest & Operator Views
- **Final Ticket Status:** `UNCLEAR` (`show_112_notice: false`)
- **Event Trail (`GET /v1/dev/ticket/01MA1X4HC7R2SW2ZTG313K9AK7/trace`):**
  1. `11:45:25Z` `TICKET_CREATED` -> `EXTRACTING`
  2. `11:45:29Z` `TRANSCRIBE_STARTED` (`ogg`)
  3. `11:45:39Z` `TRANSCRIBED`
  4. `11:45:42Z` `EXTRACTED` (`extractor=rule_fallback`, `intent=UNCLEAR`, `confidence=0.3`)
  5. `11:45:44Z` `TRIAGED` -> `UNCLEAR`
- **Guest View:** `{"status": "UNCLEAR", "message": "An operator is reviewing your request and may contact you for details.", "show_112_notice": false}`
- **Operator Queue:** Landed in the **`unclear`** bucket.

## 5. Honest Verdict & Proposed Fix
- **Would this have helped a real person?** Partially: it did **not** auto-dispatch to NGOs because `rule_fallback` failed to recognize Devanagari-transliterated English (`ब्लैंकेट्स`, `फूड`, `नीड`, `हेल्प`) and Jalandhar Station. However, the human-in-the-loop safety net worked—it routed the ticket to the Operator's `unclear` queue instead of dropping it.
- **Proposed Improvement (waiting for your OK):**
  1. Add Devanagari-transliterated Hinglish keywords (`ब्लैंकेट`, `फूड`, `नीड`, `हेल्प`, `शेल्टर`, `स्टेशन`) to `rule_fallback` in `backend/functions/extract/app.py`.
  2. Extract general `<place> स्टेशन` / `station` phrases into `location_text` so `geo-places` can geocode cities beyond Ludhiana (like Jalandhar).
