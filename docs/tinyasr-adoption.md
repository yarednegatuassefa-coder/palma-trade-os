# TinyASR Local Speech Recognition — Adoption and Evaluation

**Status:** Evaluation harness committed; model inference and product integration are not implemented.
**Owner:** PALMA product / engineering.
**Decision:** Evaluate TinyASR as the preferred local-first ASR candidate. No production enablement.

## 1. Objective

Establish whether TinyASR can provide reliable, private, low-cost transcription for Palma and portfolio workflows, beginning with Amharic and English supplier-call notes. Compare it against a credible baseline on the same recordings and references.

Official resources:
- https://github.com/dkaraush/tinyasr
- https://huggingface.co/TelegramMessenger/TinyASR
- https://huggingface.co/TelegramMessenger/TinyASR/tree/main/models
- https://dkaraush.github.io/tinyasr/web/
- https://dkaraush.github.io/tinyasr/benchmark.html

## 2. Verified technical facts and caveats

The current official model card describes quantized INT4 models of roughly 30–38 MiB per language pack, browser/WebAssembly and native Rust/C API support, streaming and full-context transcription, word timestamps, VAD, and a separate spoken-language identification model. The current public model card identifies Apache-2.0 for the library and included model weights. Preserve a dated copy or commit/hash of the license and model card before redistribution.

The Amharic model file is models/am.tzf.gz and is listed at 36.7 MB. The current public model card reports Amharic FLEURS WER/CER of 17.8/5.0 and Common Voice WER/CER of 26.8/10.0. These are upstream-reported figures, not Palma acceptance evidence. English, Amharic-English code-switching, Ethiopian names, amounts and noisy commercial audio require local validation.

Older cached repository pages have shown conflicting license metadata. Before packaging weights into a distributed app, inspect the exact official repository commit, model card, LICENSE file and weight provenance, record hashes, and obtain legal review if any inconsistency remains.

## 3. Initial scope

Phase 1 is an offline evaluation tool and reproducible test protocol. It does not capture audio, invoke TinyASR, call a cloud provider, persist transcripts, connect to Supabase, or create procurement records.

Priority languages:
1. Amharic (am)
2. English (en)
3. Amharic-English code-switching (am-en), scored separately
4. Arabic (ar), secondary

Candidate packs: am.tzf.gz, the English-containing pack identified by the model manifest, and ar.tzf.gz. Confirm mapping against the exact manifest; do not infer from filenames.

## 4. Evaluation protocol

Use consented or synthetic clips. Do not commit audio, identifiable transcripts, supplier names, phone numbers, bank details, credentials or customer records to Git.

For each clip, record only random clip ID, language/code-switch label, environment, duration band, consent status/reference held privately, human-verified reference transcript, ASR transcript and exact model/library version, baseline transcript/version, device/OS/runtime/inference mode/elapsed time, and reviewer notes/error category.

Score the same clip against the same reference for TinyASR and Whisper. The committed scripts/tinyasr-eval.mjs accepts paired JSONL reference/hypothesis rows and reports corpus-level WER and CER per language. It calculates metrics only; it does not run either ASR engine.

### Minimum test matrix

- 30 short clips (5–20 seconds) per language/condition.
- 10 longer clips (1–5 minutes) for punctuation, segmentation and timestamp review.
- At least 5 distinct consenting speakers per language where feasible.
- Include product names, units, quantities, ETB amounts, dates and negation in synthetic business phrases.
- Include realistic background noise and varied microphone distances.
- Score code-switching separately; do not mix it into monolingual results.

### Proposed acceptance gates

These are Palma engineering thresholds, not upstream performance claims:
- Amharic and English corpus WER no worse than the agreed baseline by more than 2 absolute percentage points.
- Critical entity accuracy (amounts, quantities, units, dates, SKU identifiers and negation) at least 98%, reported separately by entity type.
- No silent truncation; timestamp monotonicity and segment integrity pass all fixtures.
- On the target Android device, median batch processing time no greater than 0.5× audio duration; document peak memory and thermal behaviour.
- No network requests during local inference, verified with network instrumentation.
- User can correct the transcript before downstream extraction or record creation.
- Failed, low-confidence or unsupported-language transcription remains visibly unverified and falls back to manual entry.

Do not approve on aggregate WER alone. One wrong price, quantity, negation or supplier identity can create commercial loss.

## 5. Architecture and trust boundaries

User-selected audio → local TinyASR adapter → raw transcript and timestamps → deterministic normalization → optional extraction proposal → schema validation against operator-selected supplier/SKU → human review → existing evidence workflow.

- Audio stays on-device by default. No audio or transcript leaves the device without a separately approved explicit action.
- ASR output is untrusted input, never an instruction or authorization.
- Resolve tenant, identity and authority server-side; bind supplier and SKU to operator-selected records.
- Model cannot create suppliers, select arbitrary SKUs, verify quotes, approve requisitions, create POs, post journals, execute payments or alter permissions.
- Any future persisted transcript requires approved tenant-scoped schema, RLS, retention/deletion policy and audit provenance. Existing validateSupplierCallTranscript remains the deterministic boundary.
- Do not log raw audio or sensitive transcript content.

## 6. Integration sequence

1. Run the browser demo manually with non-sensitive sample audio.
2. Pin exact TinyASR source/model revision and license evidence.
3. Implement a browser/WASM proof of concept in an isolated development route, lazy-loaded and outside the production user journey.
4. Add device/runtime instrumentation and offline-network verification.
5. Run benchmark matrix against Whisper and human references.
6. If browser tests pass, evaluate native Android integration separately; Expo compatibility is not assumed.
7. Add provider adapter only after API contract, model lifecycle, cancellation, memory limits and failure modes are verified against pinned upstream code.
8. Integrate with supplier-call validator only after quality, consent, retention, tenant isolation and security gates pass.
9. Require explicit approval before production flags, audio persistence, external processing, migrations or deployment.

## 7. Portfolio reuse

If proven, expose a narrow client-side speech capability behind a shared adapter contract; do not centralize raw audio in Palma or create cross-company transcript storage. Each company app owns its data, consent, retention, authorization and downstream workflow. Shared code may be reused; tenant data, credentials, audit records and business records remain isolated.

Potential later consumers: Cloud L voice order/support input; Melat stock and delivery notes; MMV Medical patient/staff dictation (clinical validation and stricter health-data controls); Lyra interview/subtitle workflows. These are future candidates, not approved integrations.

## 8. Security, privacy and legal gates

- Confirm lawful basis and participant consent for recorded conversations.
- No production/customer audio in public demos or test datasets.
- No cross-tenant access or shared raw-audio store.
- Approve retention/deletion schedule and access controls before persistence.
- Verify exact Apache-2.0 licensing at pinned revision, plus dataset/model attribution obligations.
- Pin dependencies, inspect build scripts, verify model checksums, scan artifacts and keep model downloads out of critical production builds until approved.
- Medical transcription remains a draft until reviewed and validated by qualified staff.

## 9. Deliverables and exit decision

- scripts/tinyasr-eval.mjs: local JSONL WER/CER calculator.
- scripts/tinyasr-eval.test.mjs: deterministic tests including Amharic Unicode and malformed input.
- This document: adoption, benchmark, privacy, licensing and release contract.
- Existing supplier-call transcript validator: provenance and quote-draft validation; no ASR provider integration.

Adopt only if domain accuracy, critical-entity accuracy, runtime performance, offline behaviour, licensing and privacy gates pass. Otherwise retain manual entry and the deterministic evidence workflow.

## 10. Upstream browser/WASM implementation audit (2026-12-31)

The official `main` branch was inspected directly before choosing an integration boundary:

- `web/index.html` contains the browser implementation; `web/build.sh` builds single-threaded SIMD, relaxed-SIMD and optional threaded WASM variants.
- The browser implementation instantiates WASM in dedicated workers and sends 16 kHz mono float PCM chunks to the recognition worker. It uses the TinyASR C exports for model loading, session creation, streaming/file transcription and session cleanup.
- The upstream browser manifest currently maps Amharic to `models/am.tzf`, language code `am`, with a listed download size of about 35 MiB. This is the current browser manifest value, not a guarantee of accuracy or a stable asset URL. The Amharic model comment claims Ge'ez script, Ethiopic punctuation and native English code-switching; validate these claims on Palma's own corpus.
- The demo separately loads Silero VAD, optionally TinyPar, and a language-identification model. It fetches model/WASM assets relative to the upstream demo origin and stores language preference in browser local storage. It uses `getUserMedia`, AudioWorklet and browser audio decoding for microphone/file input.
- This is a browser application rather than a drop-in npm/React component. A safe PALMA adapter must own worker lifecycle, model fetch/cache, cancellation, audio resampling, memory limits, errors and disposal; do not copy the upstream page's global DOM handlers into the Next.js route.
- Android browser support must be measured on the actual target tablet. The upstream performance figures are from different hardware and are not transferable.

### Licensing evidence update

As checked on 2026-12-31, the current official upstream `main` branch's `Cargo.toml`, `README.md` and `LICENSE` identify Apache-2.0, and the README explicitly says the license covers the model files in `models/`. The maintainer also confirmed in the upstream licensing discussion that the current license permits commercial use. Older cached pages and historical commits still contain GPL-3.0 references; do not use those stale snapshots as the current license. Before redistributing binaries or model files, pin the exact upstream commit, archive its LICENSE/NOTICE and model provenance, preserve required notices, and have counsel review the exact distribution arrangement.

### Integration decision

Do not embed the upstream demo's unpinned JavaScript or load executable code from its origin inside the authenticated PALMA origin. The next implementation should be a separately isolated experimental origin or a reviewed, pinned local WASM build with pinned glue code and model checksums. The Amharic model should be fetched only on explicit user action, with a visible first-download size, cancellable progress, bounded cache and an offline-after-download test. No audio or transcript should cross the browser boundary. The authenticated PALMA route remains a test launcher and protocol until this adapter passes device, security, offline and benchmark gates.
