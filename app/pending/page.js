import Link from "next/link";
import { getWorkspace } from "@/lib/workspace";

export const dynamic = "force-dynamic";

export default async function PendingPage() {
  const { membership } = await getWorkspace({ allowNoMembership: true });
  if (membership) {
    const { redirect } = await import("next/navigation");
    redirect("/dashboard");
  }
  return (
    <main className="pending-screen">
      <div className="brand-mark">P</div>
      <p className="eyebrow">PALMA WORKSPACE</p>
      <h1>Account verified.<br /><span>Access not yet assigned.</span></h1>
      <p className="muted">Your sign-in succeeded, but no active Palma company membership is attached to this account. A Founder A administrator must provision your role before business data becomes visible.</p>
      <form action="/auth/signout" method="post"><button className="secondary-button">Sign out</button></form>
      <Link href="/login" className="text-link">Return to sign in</Link>
    </main>
  );
}
