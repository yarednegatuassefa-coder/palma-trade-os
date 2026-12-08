import test from "node:test";
import assert from "node:assert/strict";
import { extractPublicationLinks } from "./regulatory-monitor.mjs";

const source = {
  id: "moj-laws",
  name: "Ministry of Justice",
  jurisdiction: "ET-FED",
  topics: ["law"],
  allowedHosts: ["justice.gov.et"],
};

test("extracts official law links and preserves provenance", () => {
  const html = '<a href="/en/law/example-proclamation-1450-2026/">Proclamation No. 1450/2026</a>';
  const links = extractPublicationLinks(html, "https://justice.gov.et/en/laws/", source);
  assert.equal(links.length, 1);
  assert.equal(links[0].url, "https://justice.gov.et/en/law/example-proclamation-1450-2026/");
  assert.equal(links[0].sourceId, "moj-laws");
  assert.equal(links[0].jurisdiction, "ET-FED");
});

test("ignores off-domain, non-HTTPS and irrelevant links", () => {
  const html = [
    '<a href="https://example.com/law">Proclamation</a>',
    '<a href="http://justice.gov.et/law">Regulation</a>',
    '<a href="/about/">About our ministry</a>',
    '<a href="javascript:alert(1)">Tax proclamation</a>',
  ].join("");
  assert.equal(extractPublicationLinks(html, "https://justice.gov.et/en/laws/", source).length, 0);
});

test("deduplicates repeated links", () => {
  const html = '<a href="/en/law/vat-regulation/">VAT Regulation</a><a href="/en/law/vat-regulation/">VAT Regulation</a>';
  assert.equal(extractPublicationLinks(html, "https://justice.gov.et/en/laws/", source).length, 1);
});

test("accepts Amharic legal instrument titles", () => {
  const html = '<a href="/am/law/notice/">ደንብ ቁጥር 600/2019</a>';
  assert.equal(extractPublicationLinks(html, "https://justice.gov.et/am/laws/", source).length, 1);
});
