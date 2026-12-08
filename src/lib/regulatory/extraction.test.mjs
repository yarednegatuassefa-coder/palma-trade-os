import test from "node:test";
import assert from "node:assert/strict";
import { classifyDocument, stripHtmlToText, stableDocumentKey } from "./extraction.mjs";

test("extracts readable HTML while excluding scripts and styles", () => {
  const text = stripHtmlToText("<html><style>hidden</style><body><h1>Proclamation</h1><p>Article 1 &amp; scope.</p><script>ignore()</script></body></html>");
  assert.match(text, /Proclamation/);
  assert.match(text, /Article 1 & scope/);
  assert.doesNotMatch(text, /hidden|ignore/);
});

test("recognises PDF signatures and HTML content", () => {
  assert.equal(classifyDocument("application/octet-stream", Buffer.from("%PDF-1.7")), "pdf");
  assert.equal(classifyDocument("text/html", Buffer.from("<html></html>")), "html");
  assert.equal(classifyDocument("application/zip", Buffer.from("PK")), "unsupported");
});

test("stable document key is deterministic and URL-specific", () => {
  assert.equal(stableDocumentKey("https://justice.gov.et/a"), stableDocumentKey("https://justice.gov.et/a"));
  assert.notEqual(stableDocumentKey("https://justice.gov.et/a"), stableDocumentKey("https://justice.gov.et/b"));
});
