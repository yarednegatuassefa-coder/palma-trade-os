import { NextRequest, NextResponse } from "next/server";
const allowed = new Set(["general","supplier","partnership","investment","careers"]);
export async function POST(req:NextRequest){
 const body=await req.json().catch(()=>null); if(!body||typeof body!=="object")return NextResponse.json({error:"Invalid request"},{status:400});
 if(typeof body.website==="string"&&body.website.length)return NextResponse.json({ok:true});
 const {name,email,organisation,type,message}=body as Record<string,unknown>;
 if(typeof name!=="string"||name.trim().length<2||name.length>100||typeof email!=="string"||email.length>254||!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)||typeof type!=="string"||!allowed.has(type)||typeof message!=="string"||message.trim().length<10||message.length>3000||(organisation!==undefined&&(typeof organisation!=="string"||organisation.length>160)))return NextResponse.json({error:"Invalid fields"},{status:400});
 const endpoint=process.env.PALMA_ENQUIRY_WEBHOOK_URL,token=process.env.PALMA_ENQUIRY_WEBHOOK_TOKEN;
 if(!endpoint||!token)return NextResponse.json({error:"Enquiry service not configured"},{status:503});
 let url:URL;try{url=new URL(endpoint)}catch{return NextResponse.json({error:"Invalid service configuration"},{status:503})}if(url.protocol!=="https:")return NextResponse.json({error:"Invalid service configuration"},{status:503});
 try{const r=await fetch(url,{method:"POST",headers:{"content-type":"application/json",authorization:"Bearer "+token},body:JSON.stringify({name:name.trim(),email:email.trim(),organisation:typeof organisation==="string"?organisation.trim():"",type,message:message.trim(),receivedAt:new Date().toISOString(),source:"palma-corporate-website"}),signal:AbortSignal.timeout(8000)});if(!r.ok)return NextResponse.json({error:"Delivery failed"},{status:502});return NextResponse.json({ok:true})}catch{return NextResponse.json({error:"Delivery failed"},{status:502})}
}