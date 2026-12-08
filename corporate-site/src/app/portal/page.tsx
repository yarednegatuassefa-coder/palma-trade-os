import Link from "next/link";import {redirect} from "next/navigation";import {createSupabaseServerClient} from "../../lib/supabase/server";
export default async function PortalHome(){
 const supabase=await createSupabaseServerClient();if(!supabase)redirect("/login?reason=setup");
 const {data:{user}}=await supabase.auth.getUser();if(!user)redirect("/login");
 const {data:profile}=await supabase.from("portal_profiles").select("display_name,preferred_locale").eq("user_id",user.id).maybeSingle();
 const greeting=profile?.display_name?("Welcome, "+profile.display_name+"."):"Welcome.";
 return <main className="channel-shell"><header className="channel-header"><Link href="/" className="channel-brand">PALMA <span>TECH · TRADE · VENTURES</span></Link><form action="/api/auth/sign-out" method="post"><button className="auth-signout">Sign out</button></form></header><section className="channel-hero"><p>AUTHENTICATED WORKSPACE</p><h1>{greeting}</h1><p className="channel-intro">Signed in as {user.email}. Your organisation-specific services will appear here after your account and membership have been verified.</p></section><section className="channel-content"><h2>Account access</h2><p>This account is authenticated, but no customer, supplier, financial or order records are available until an approved organisation membership and the corresponding channel permissions are provisioned.</p><p className="channel-security">Access is isolated from Palma ERP. No ERP database credentials are present in this portal application.</p></section></main>;
}
