import { createHash } from "node:crypto";

export function stripHtmlToText(html) {
  if (typeof html !== "string") throw new TypeError("HTML must be a string");
  return html
    .replace(/<script\b[^>]*>[\s\S]*?<\/script>/gi, " ")
    .replace(/<style\b[^>]*>[\s\S]*?<\/style>/gi, " ")
    .replace(/<noscript\b[^>]*>[\s\S]*?<\/noscript>/gi, " ")
    .replace(/<\/(?:p|div|section|article|h[1-6]|li|tr|br|td|th)>/gi, "\n")
    .replace(/<[^>]+>/g, " ")
    .replace(/&nbsp;/gi, " ")
    .replace(/&amp;/gi, "&")
    .replace(/&quot;/gi, '"')
    .replace(/&#39;/gi, "'")
    .replace(/&lt;/gi, "<")
    .replace(/&gt;/gi, ">")
    .replace(/&#(\d+);/g, (_, value) => String.fromCodePoint(Number(value)))
    .replace(/&#x([\da-f]+);/gi, (_, value) => String.fromCodePoint(parseInt(value, 16)))
    .replace(/[ \t]+/g, " ")
    .replace(/\n[ \t]+/g, "\n")
    .replace(/\n{3,}/g, "\n\n")
    .trim();
}

export function classifyDocument(contentType, bytes) {
  const prefix = Buffer.from(bytes).subarray(0, 8).toString("latin1");
  if (/pdf/i.test(contentType) || prefix.startsWith("%PDF-")) return "pdf";
  if (/html|xml|text\//i.test(contentType) || /<html|<!doctype|<article/i.test(Buffer.from(bytes).subarray(0, 500).toString("utf8"))) return "html";
  return "unsupported";
}

export function stableDocumentKey(url) {
  return createHash("sha256").update(url).digest("hex").slice(0, 20);
}
