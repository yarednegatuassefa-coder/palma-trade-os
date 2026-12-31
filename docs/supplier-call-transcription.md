# Supplier-call transcription and quotation drafts

## Objective

Capture a supplier quotation accurately without turning speech recognition into a procurement decision. The workflow is designed for staff-recorded calls or manually entered notes, then produces an unverified quotation draft tied to an already selected supplier and product.

## Local-first model evaluation

TinyASR is now the preferred local-first candidate for evaluation before any cloud transcription provider. See [TinyASR adoption and evaluation](tinyasr-adoption.md). Its Amharic pack is available upstream; local domain accuracy, critical-entity accuracy, Android performance, offline behaviour and exact license provenance remain unverified. The evaluation harness calculates WER/CER from paired text only; it does not perform inference. No audio capture, model runtime, cloud provider, persistence or procurement integration is enabled.

## Google model mapping

For prerecorded supplier calls, the relevant Google model identifier is `gemini-transcribe-1` (Gemini Transcribe 1). Google documents automatic language detection, word-level timestamps, speaker diarization, and custom vocabulary biasing, with long-form audio support up to eight hours. For live incremental captions during a call, the separate identifier is `gemini-transcribe-live-1` (Gemini Transcribe Live 1), which returns interim/final text and utterance-level timestamps. These are different workflows and should not be treated as interchangeable.

Official references:
- [Gemini Transcribe 1 model/API guide](https://docs.cloud.google.com/gemini/platform/models/gemini/transcribe-1)
- [Gemini Live API overview](https://docs.cloud.google.com/gemini/platform/models/live-api)

Initial Palma use case: batch transcription after an explicitly consented supplier call. Live transcription is not required for the first pilot.

## Current implementation in this branch

- `src/lib/finance/supplier-call-transcript.mjs` validates timestamped transcript segments and trusted provenance.
- Recorded supplier calls require a consent reference. Manual staff notes do not require recording consent.
- Transcript payloads are bounded and reject obvious phone numbers, emails, credentials and bank/card identifiers.
- Quote extraction output must match the supplier and source selected by the operator.
- Product IDs must come from the operator-selected catalogue context; a model cannot invent a product or supplier.
- Monetary amounts are integer ETB santim and quantities are integer milli-units.
- Every quote remains `unverified_evidence`, with `verified=false` and mandatory human review.

## Explicit non-capabilities

This branch does not record calls, upload audio, call Google, install a provider SDK, store audio/transcripts, write supplier quotations to Supabase, verify suppliers, create purchase orders, approve spending, receive goods, or make payments. It uses synthetic fixtures only.

## Required release gates before any provider integration

For TinyASR, additionally pin the exact source/model revision, verify the model license and checksums, implement the isolated WASM/native adapter, and pass the benchmark and offline-network gates in `tinyasr-adoption.md` before enabling any user-facing feature.

## Required release gates before provider integration

1. Confirm applicable Ethiopian recording/privacy requirements and obtain clear consent from all relevant call participants.
2. Approve the audio/transcript retention schedule and deletion process.
3. Verify current Google model/API availability, regional processing, contractual data terms, security controls and price for the intended account and region.
4. Decide whether audio is processed through Gemini API or Vertex AI; do not mix their endpoints, auth or data terms.
5. Add an explicit staff-triggered upload/transcribe action with file type, duration, size and cost limits.
6. Store provider/source metadata and transcript segments only in an approved tenant-scoped schema with RLS.
7. Show the source transcript beside extracted quote fields and let staff edit, reject or save as unverified evidence.
8. Keep purchase-request, PO, approval, goods-receipt, accounting and payment authority completely separate.

No external provider use, paid API call, audio upload or production data flow is authorized by this policy.
