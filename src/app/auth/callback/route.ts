import { NextResponse } from "next/server";
import { createClient } from "../../../lib/supabase/server";

export async function GET(request: Request) {
  const { searchParams, origin } = new URL(request.url);
  const code = searchParams.get("code");
  const requested = searchParams.get("next") ?? "/";
  let safeNext = new URL("/", origin);
  if (requested.startsWith("/") && !requested.startsWith("//") && !requested.includes("\\\\")) {
    try {
      const candidate = new URL(requested, origin);
      if (candidate.origin === origin) safeNext = candidate;
    } catch { /* Fall back to the workspace root for malformed destinations. */ }
  }
  if (code) {
    const supabase = await createClient();
    const { error } = await supabase.auth.exchangeCodeForSession(code);
    if (!error) return NextResponse.redirect(safeNext);
  }
  return NextResponse.redirect(new URL("/login?error=link", origin));
}