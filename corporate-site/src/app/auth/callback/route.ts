import { NextRequest,NextResponse } from "next/server";
import { createSupabaseServerClient } from "../../../../lib/supabase/server";
export async function GET(request:NextRequest){
 const code=request.nextUrl.searchParams.get("code"),rawNext=request.nextUrl.searchParams.get("next")||"/portal";
 const next=rawNext.startsWith("/")&&!rawNext.startsWith("//")?rawNext:"/portal";
 const supabase=await createSupabaseServerClient();
 if(code&&supabase){const {error}=await supabase.auth.exchangeCodeForSession(code);if(!error)return NextResponse.redirect(new URL(next,request.url));}
 return NextResponse.redirect(new URL("/login?reason=link",request.url));
}
