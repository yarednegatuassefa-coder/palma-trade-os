# Project Tech Credit Register

This register records material work deliberately deferred because a future model, agent or tool may make it materially cheaper or better. The portfolio standard is authoritative: [Tech Credit Standard](https://github.com/yarednegatuassefa-coder/home/blob/main/standards/tech-credit.md).

A deferral is not approved merely because a capability is difficult or unfinished. Record the minimum useful work delivered now, the cost of waiting, a fallback, and an evidence-based reassessment trigger. Never use this register to defer security, financial correctness, safety, legal obligations or essential customer learning.

## PC-TC-001 — Supplier-call transcription and quotation drafting

- **ID / date:** PC-TC-001 / 2026-12-18
- **Capability deferred and scope boundary:** Defer automated audio capture/transcription and AI-generated supplier quotation drafts. This does not defer supplier verification, written comparable quotations, structured quote entry, SKU economics, or Founder A purchasing decisions.
- **Why it is safe to defer:** The current commercial pilot can collect supplier evidence manually. The repository roadmap explicitly describes the current work as offline validation only: it does not record or upload audio, call a transcription provider, persist transcripts, or create procurement records.
- **Expected model/tool improvement and the specific work it simplifies:** More reliable speech recognition, multilingual extraction and structured-data tool use may reduce manual transcription and correction effort. No specific future capability is assumed to exist today.
- **Thin slice delivered now:** Keep structured supplier/quotation evidence capture and offline validation. Preserve source references and explicit verification status; do not represent unverified statements as verified quotations.
- **Dependencies and essential data to capture now:** Supplier identity and verification evidence; quotation date, currency, amount, MOQ, lead time, validity, source reference and SKU mapping. Audio recording requires lawful consent and a separately approved data-handling design.
- **Cost of waiting:** Low for automation while manual evidence capture remains usable; moderate administrative effort. High cost if supplier evidence itself is not captured—therefore evidence capture is not deferred.
- **Risk rating and fallback:** Medium. Continue manual structured entry and written quotations. Never auto-verify suppliers, approve purchases or create financial postings from model output.
- **Owner:** Palma product owner / Founder A.
- **Reassessment date or measurable trigger:** 2027-03-18, or earlier when a representative Amharic/English supplier-call benchmark is available with consented or synthetic audio and an approved privacy design.
- **Decision:** Defer automation; preserve and improve the deterministic evidence workflow now.
- **Evidence and assumptions:** README section “Supplier-call transcription roadmap” states the current branch is offline validation only and does not record/upload audio, call Google, persist transcripts or create procurement records. The same README says supplier verification and written quotations are part of the current pilot.

## Build-now boundaries

- Complete and verify the procurement control chain, including purchase-order authority, receiving, invoice matching, valuation, AP and authorized posting. The README identifies missing production schema elements and explicit migration, RLS, concurrency, backup, recovery and approval gates. This is financial and inventory correctness, not Tech Credit.
- Do not enable the advanced procurement flag or apply its migrations to production until all documented staging, reconciliation, backup/recovery and explicit approval gates pass.

## Entry template

- **ID / date:**
- **Capability deferred and scope boundary:**
- **Why it is safe to defer:**
- **Expected model/tool improvement and the specific work it simplifies:**
- **Thin slice delivered now:**
- **Dependencies and essential data to capture now:**
- **Cost of waiting:** revenue / customers / learning / reliability / security / compliance / maintenance
- **Risk rating and fallback:**
- **Owner:**
- **Reassessment date or measurable trigger:**
- **Decision:** defer / build now / thin-slice / cancel
- **Evidence and assumptions:**

## Reassessment

Record actual model/tool performance on a representative task, quality, autonomy, human verification burden, failure recovery and total cost. Re-decide: build now, continue with fresh evidence and a new date, thin-slice, or cancel. Do not roll forward without new evidence.
