import { NextRequest,NextResponse } from "next/server";
import { createSupabaseServerClient } from "../../../../lib/supabase/server";
export async function POST(request:NextRequest){
 const body=await request.json().catch(()=>null);
 const email=typeof body?.email==="string"?body.email.trim().toLowerCase():"";
 if(!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)||email.length>254)return NextResponse.json({error:"Enter a valid email address."},{status:400});
 const supabase=await createSupabaseServerClient();
 if(!supabase)return NextResponse.json({error:"Portal authentication is not configured yet."},{status:503});
 const {error}=await supabase.auth.signInWithOtp({email,options:{shouldCreateUser:false,emailRedirectTo:new URL("/auth/callback?next=%2Fportal",request.url).toString()}});
 if(error)return NextResponse.json({error:"Sign-in email could not be sent. Check that the account exists and company email delivery is configured."},{status:503});
 return NextResponse.json({ok:true});
}
