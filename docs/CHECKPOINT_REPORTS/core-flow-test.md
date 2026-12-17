# Core Flow Test Report (`core-flow-test.md`)

**Date:** 2026-12-17 | **Stack:** `winter-helpline-dev` (`ap-south-1`) | **Flutter Web:** `http://localhost:8765/#/`

## 1. Results Table
| Test ID | Expected | Actual | Status | Evidence (IDs, Timestamps, Extractor) |
|---|---|---|---|---|
| **T1.1a (Text)** | Extracted NEED + notified NGOs | `NOTIFIED`, `NEED`/`BLANKET`/`HIGH`, `Ludhiana Bus Stand` | **PASS** | `01MA2058Q0MEYBGXVF33QKH8KT`, `external_llm` (`1,751 ms`) |
| **T1.1b (Keywords)** | Extracted NEED from keywords | `UNCLEAR` (`need=null`, `conf=0.3`, `loc=Clock Tower`) | **FAIL** | `01MA20599QV5D64YKDQEV26E9P`, `external_llm` (`1,991 ms`) |
| **T1.1c (Real Voice)** | Extracted NEED + notified NGOs | `NOTIFIED`, `NEED`/`BLANKET`/`HIGH`, `Jalandhar Station` | **PASS** *(city-bias in T1.6)* | `01MA2059TMECKDKDP52N8KPA1G`, `external_llm` (`1,623 ms`) |
| **T1.2 (Guest View)** | Status, message, helper_name, 112 only; no PII | `200`, clean fields only, zero phones/internal fields | **PASS** | `GET /v1/public/tickets/01MA2058Q0MEYBGXVF33QKH8KT` |
| **T1.3a (`sla_scale=1.0`)** | Claimed at ~2m; caller sees NGO name | Claimed at +2m02s; guest sees `"Demo Seva Trust (fictional)"` | **PASS** | `01MA205T8RC1VMNNQS5YXDXCRE`: created `12:38:33Z`, extracted `12:38:35Z`, notified `12:38:36Z`, claimed `12:40:35Z` |
| **T1.3b (`sla_scale=0.1`)** | Wave1 -> Wave2 -> OpAlert -> ESCALATED | Reached `ESCALATED` in 67s; guest sees honest fallback message | **PASS** | `01MA209K0D3WPGASB4GBR1PZQF`: `12:40:36Z` -> `12:40:40Z` -> `12:40:59Z` -> `12:41:24Z` -> `12:41:43Z` |
| **T1.4 (Confirm + Purge)** | Confirm works; PII purged after close | Confirm `200`, **but PII purge NOT implemented** (`raw_text`, `location_text`, `lat`, `lon`, `tracking_token_hash` still in DDB) | **FAIL** | `01MA205T8RC1VMNNQS5YXDXCRE` |
| **T1.5 (Emergency 112)** | `show_112_notice=true`, top of Op queue | `show_112_notice=true`, in `life_threatening` bucket | **PASS** | `01MA20BT6WSQMCTZ1VTN1ZX5H7` |
| **T1.6 (Out-of-area)** | Jalandhar routed to Operator, not dispatched | Geocoded to Ludhiana (`30.8975, 75.84463`) and `NOTIFIED` | **FAIL** | `01MA20C2HWEER8AMCQTAJ10974` |
| **T2.1 (Pending NGO)** | Pending NGO gets `403` on list/claim | `403 FORBIDDEN` | **PASS** | `GET /v1/ngo/tickets?scope=nearby` (`ngo-pending`) |
| **T2.2 (Masked vs Full)** | Unclaimed masked; winner full; loser masked | Unclaimed `has_phone=false`, Winner `has_phone=true`, Loser `has_phone=false` | **PASS** | `01MA20...` |
| **T2.3 (Claim Race)** | Concurrent claims -> `[200, 409]` | `[200, 409]` | **PASS** | `ThreadPoolExecutor` 2-way race |
| **T2.4 (Status Update)** | `ARRANGED` -> `RESOLVED` visible to guest | Guest view updated to `ARRANGED`, then `RESOLVED` | **PASS** | `GET /v1/public/tickets/{id}` |
| **T2.5 (NGO Offers)** | Nearby hides contact; accept reveals; fulfill | `nearby_has_contact=false`, `accept_has_contact=true`, `FULFILLED` | **PASS** | `01MA20CQ6FDXAAFKNB799TKYCM` |
| **T2.6 (Availability)** | NGO toggles availability off | `PATCH /v1/ngo/availability` returned `404 Not Found` | **FAIL** | Endpoint not implemented yet |
| **T3.1–T3.3 (Donor Offer)** | Offer created, routed to NGO, donor tracks status | `201`, `notified_ngo_id=DEMO_NGO_MODELTOWN`, `OPEN`->`MATCHED`->`FULFILLED` | **PASS** | `01MA20CQ6FDXAAFKNB799TKYCM` |
| **T3.4 (Transparency)** | `insufficient_data` for `n<5`, aggregates only | `n=1` & `n=3` `insufficient_data=true`; `n=6` full components | **PASS** | `GET /v1/public/ngos` |
| **T3.5 (Campaigns)** | Pledge + NGO confirm delivery updates bar | Pledge `201`; NGO confirm delivery returned `404 Not Found` | **FAIL** | `POST /v1/ngo/campaigns/.../confirm` not implemented |
| **Privacy Scan** | 0 phone/PII leaks in public responses | 0 leaks in `/v1/public/*` (only donor's own `donor_contact` in `/v1/offers/mine`) | **PASS** | Regex scan |
| **CloudWatch Scan** | 0 full phones, API keys, transcripts in logs | `full_phones=0 api_keys=0 transcript_leaks=0` across all 6 log groups | **PASS** | `aws logs filter-log-events` |
| **Flutter Web UI** | All 6 flows render cleanly | Onboarding, Campaigns, Operator Console, NGO Dashboard worked; **NGO Transparency button did not navigate**, Request Status had CanvasKit WebGL blank canvas until reload | **PARTIAL** | Browser subagent trace (`http://localhost:8765/#/`) |

**Groq Rate-Limit Note:** Zero `429` responses occurred during this entire core-flow pass (`external_llm` succeeded on all `T1.1` calls in `1,623`–`1,991 ms`).

---

## 2. Ranked Failures & Gaps (for Demo Readiness)

1. **[HIGH — Security/Privacy] T1.4 Ticket PII Purge Not Implemented:**
   - Resolved/closed tickets currently retain `raw_text`, `location_text`, `lat`, `lon`, `caller_phone`, and `tracking_token_hash` in DynamoDB.
   - **Proposed Smallest Design (waiting for your OK):** Add a `PurgeFunction` triggered via Step Functions `Wait` (`SecondsPath` = `PURGE_DELAY_SECONDS`, default `30` for demo / `3600` for prod) after `RESOLVED`/`CLOSED_NO_MATCH`/`CANCELLED` (or invoked on resolution/close). It `REMOVE`s `caller_phone`, `caller_display_name`, `location_text`, `lat`, `lon`, `geohash7`, `raw_text`, `audio_key`, `transcript_key`, `tracking_token_hash` from `wh-tickets`, deletes `audio_key` and `transcript_key` from S3, and leaves the anonymous record (`ticket_id`, timestamps, `status`, `need_type`, `geohash5`, `outcome`, `claimed_by_party_id`) + `wh-events` intact.
2. **[HIGH — UI] Flutter Web `NGO Transparency` Button & `Request Status` CanvasKit WebGL Glitch:**
   - Clicking `NGO Transparency` on `/` did not navigate; `Request Status` threw a CanvasKit WebGL error on transition until reload.
3. **[MEDIUM — Triage] T1.6 Out-of-Area City Bias:**
   - `triage/app.py` appends `", Ludhiana, Punjab"` to `geo-places`, causing `"Jalandhar Bus Stand"` to geocode to Ludhiana (`30.8975, 75.84463`). Fix: query `geo-places` with `location_text + ", India"` + `BiasPosition` only, and if distance from Ludhiana center > `50 km`, mark `OUT_OF_AREA` / `UNCLEAR` for Operator!
4. **[MEDIUM — Features] Missing `PATCH /v1/ngo/availability` (T2.6) and Campaign Delivery Confirm (T3.5).**
5. **[LOW — Extraction] T1.1b Bare Keyword List (`["blanket", "shelter", "Clock Tower"]`):**
   - Returned `UNCLEAR` (`0.3`) from `external_llm`; formatting keyword lists as `"Keywords: blanket, shelter, Clock Tower"` or a tiny prompt hint fixes it.
