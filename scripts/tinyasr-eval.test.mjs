import test from "node:test";
import assert from "node:assert/strict";
import { evaluatePairs } from "./tinyasr-eval.mjs";

test("scores exact transcripts at zero WER and CER", () => {
  const r = evaluatePairs([{ language: "en", reference: "Hello, world!", hypothesis: "hello world" }]);
  assert.equal(r.en.wer, 0); assert.equal(r.en.cer, 0); assert.equal(r.en.samples, 1);
});
test("aggregates errors by language using corpus-level denominators", () => {
  const r = evaluatePairs([
    { language: "am", reference: "እንዴት ነህ", hypothesis: "እንዴት ነህ" },
    { language: "am", reference: "ደህና ነኝ", hypothesis: "ደህና" },
    { language: "en", reference: "one two", hypothesis: "one too" },
  ]);
  assert.equal(r.am.samples, 2); assert.equal(r.am.referenceWords, 4);
  assert.equal(r.am.wordErrors, 1); assert.equal(r.am.wer, 0.25); assert.equal(r.en.wer, 0.5);
});
test("normalizes Unicode canonically and ignores punctuation/case", () => {
  const r = evaluatePairs([{ language: "am", reference: "Cafe\u0301!", hypothesis: "CAFÉ" }]);
  assert.equal(r.am.wer, 0); assert.equal(r.am.cer, 0);
});
test("rejects empty datasets and malformed rows", () => {
  assert.throws(() => evaluatePairs([]), { message: "evaluation_rows_required" });
  assert.throws(() => evaluatePairs([{ language: "am", reference: "x" }]), /invalid_evaluation_row_0/);
});
test("returns null rates for empty reference text rather than NaN", () => {
  const r = evaluatePairs([{ language: "am", reference: "", hypothesis: "transcribed words" }]);
  assert.equal(r.am.wer, null); assert.equal(r.am.cer, null);
});
