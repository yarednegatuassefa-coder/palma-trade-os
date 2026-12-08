import { createServerClient } from "@supabase/ssr";
import { cookies } from "next/headers";

export async function createClient() {
  const store = await cookies();
  type CookieUpdate = { name: string; value: string; options?: Parameters<typeof store.set>[2] };
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const key = process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY || process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY;
  if (!url || !key) throw new Error("Supabase configuration is missing.");
  return createServerClient(url, key, {
    cookies: {
      getAll: () => store.getAll(),
      setAll: (values: CookieUpdate[]) => {
        try { values.forEach(({ name, value, options }) => store.set(name, value, options)); }
        catch { /* Middleware refreshes cookies when Server Components cannot write them. */ }
      },
    },
  });
}