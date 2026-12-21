import { NextRequest, NextResponse } from "next/server";

const allowed = new Set(["general", "supplier", "partnership", "investment", "careers"]);
const MAX_BODY_BYTES = 8 * 1024;

export async function POST(req: NextRequest) {
  const declaredLength = Number(req.headers.get("content-length") ?? "0");
  if (declaredLength > MAX_BODY_BYTES) {
    return NextResponse.json({ error: "Request too large" }, { status: 413 });
  }

  let rawBody: string;
  try {
    rawBody = await req.text();
  } catch {
    return NextResponse.json({ error: "Invalid request" }, { status: 400 });
  }
  if (new TextEncoder().encode(rawBody).byteLength > MAX_BODY_BYTES) {
    return NextResponse.json({ error: "Request too large" }, { status: 413 });
  }

  let body: unknown;
  try {
    body = JSON.parse(rawBody);
  } catch {
    return NextResponse.json({ error: "Invalid request" }, { status: 400 });
  }
  if (!body || typeof body !== "object" || Array.isArray(body)) {
    return NextResponse.json({ error: "Invalid request" }, { status: 400 });
  }

  if (typeof (body as Record<string, unknown>).website === "string"
    && ((body as Record<string, unknown>).website as string).length) {
    return NextResponse.json({ ok: true });
  }

  const { name, email, organisation, type, message } = body as Record<string, unknown>;
  if (
    typeof name !== "string" || name.trim().length < 2 || name.length > 100
    || typeof email !== "string" || email.length > 254
    || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email.trim())
    || typeof type !== "string" || !allowed.has(type)
    || typeof message !== "string" || message.trim().length < 10 || message.length > 3000
    || (organisation !== undefined && (typeof organisation !== "string" || organisation.length > 160))
  ) {
    return NextResponse.json({ error: "Invalid fields" }, { status: 400 });
  }

  const endpoint = process.env.PALMA_ENQUIRY_WEBHOOK_URL;
  const token = process.env.PALMA_ENQUIRY_WEBHOOK_TOKEN;
  if (!endpoint || !token) {
    return NextResponse.json({ error: "Enquiry service not configured" }, { status: 503 });
  }

  let url: URL;
  try {
    url = new URL(endpoint);
  } catch {
    return NextResponse.json({ error: "Invalid service configuration" }, { status: 503 });
  }
  if (url.protocol !== "https:") {
    return NextResponse.json({ error: "Invalid service configuration" }, { status: 503 });
  }

  try {
    const response = await fetch(url, {
      method: "POST",
      headers: {
        "content-type": "application/json",
        authorization: "Bearer " + token,
      },
      body: JSON.stringify({
        name: name.trim(),
        email: email.trim(),
        organisation: typeof organisation === "string" ? organisation.trim() : "",
        type,
        message: message.trim(),
        receivedAt: new Date().toISOString(),
        source: "palma-corporate-website",
      }),
      signal: AbortSignal.timeout(8000),
    });
    if (!response.ok) {
      return NextResponse.json({ error: "Delivery failed" }, { status: 502 });
    }
    return NextResponse.json({ ok: true });
  } catch {
    return NextResponse.json({ error: "Delivery failed" }, { status: 502 });
  }
}
