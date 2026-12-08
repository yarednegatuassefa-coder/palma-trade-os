"use client";
import { useState } from "react";
const en = {
 nav:["Company","Capabilities","Portfolio","News","Careers","Contact"],
 eyebrow:"PALMA TECH SOLUTIONS, TRADING & VENTURES P.L.C.",
 title:"Building businesses. Connecting opportunity.",
 intro:"An Ethiopian company developing a diversified portfolio across trade, manufacturing, technology and other ventures — with disciplined execution and long-term ambition.",
 company:"A diversified company, built with discipline",
 companyText:"Palma is being developed as a long-term enterprise platform. Our direction is to build practical businesses, strengthen operating capability and expand into adjacent sectors when evidence, capital and the right approvals support it.",
 vision:"Vision", visionText:"Build a resilient Ethiopian enterprise capable of creating, operating and growing businesses across multiple sectors.",
 mission:"Mission", missionText:"Turn opportunities into sustainable operations through disciplined management, technology, trusted partnerships and accountable execution.",
 strategy:"Strategy", strategyText:"Start with focused commercial activity, build strong operating systems, reinvest responsibly and expand in stages.",
 capabilities:"What Palma is building", capIntro:"Our corporate scope is intentionally broader than any single product or business line.",
 cap:["Trade & distribution","Manufacturing & processing","Technology & digital services","Logistics & supply chain","Agriculture & agribusiness","Hospitality & consumer services","Construction & real estate","Investment & business services"],
 portfolio:"Business portfolio", portfolioText:"These are strategic business areas in Palma’s corporate scope. A planned venture is not represented as an active subsidiary, licensed operation or currently available service unless formally confirmed.",
 divisions:["Trade, import, export & distribution","Industrial production & agro-processing","Software, AI & digital solutions","Transport, logistics & warehousing","Agriculture & agribusiness","Hospitality & restaurants","Construction & real estate","Investments & ventures"],
 status:"STRATEGIC SCOPE",
 news:"Corporate news & announcements", newsText:"Official announcements, milestones and company updates will be published here after internal approval. No unverified announcements are displayed.",
 work:"Work with Palma", workText:"We welcome serious enquiries from potential suppliers, customers, strategic partners and investors. Please describe your organisation and the opportunity.",
 careers:"Careers", careersText:"Verified vacancies and application instructions will be published here as teams develop. Do not send sensitive personal documents until a role and secure submission channel are confirmed.",
 contact:"Contact Palma", contactText:"Official telephone numbers, email addresses and office locations will be published once verified.",
 form:"Send an enquiry", name:"Your name", email:"Email address", org:"Organisation (optional)", type:"Enquiry type", message:"How can we help?", send:"Submit enquiry", note:"The enquiry channel is being configured. Do not include confidential, financial or identity information.",
 legal:"Corporate information is published for general information. Regulated activities are undertaken only where appropriately authorised."
};
const am = {
 nav:["ኩባንያው","አቅሞች","የንግድ ዘርፎች","ዜና","ሥራ","ያግኙን"],
 eyebrow:"PALMA TECH SOLUTIONS, TRADING & VENTURES P.L.C.",
 title:"ንግዶችን መገንባት። ዕድሎችን ማገናኘት።",
 intro:"በንግድ፣ በማምረቻ፣ በቴክኖሎጂ እና በሌሎች የንግድ ዘርፎች የተለያዩ አቅሞችን እያዳበረ ያለ የኢትዮጵያ ኩባንያ።",
 company:"በተግባራዊ ሥነ-ሥርዓት የሚገነባ ባለብዙ ዘርፍ ኩባንያ",
 companyText:"ፓልማ የረጅም ጊዜ የድርጅት መዋቅር እየገነባ ነው። ዓላማችን ተግባራዊ ንግዶችን መገንባት፣ የአሠራር አቅምን ማጠናከር እና በቂ ማስረጃ፣ ካፒታል እና ፈቃዶች ሲኖሩ በደረጃ ማስፋፋት ነው።",
 vision:"ራዕይ", visionText:"በብዙ ዘርፎች ንግዶችን መፍጠር፣ ማስተዳደር እና ማሳደግ የሚችል ጠንካራ የኢትዮጵያ ድርጅት መገንባት።",
 mission:"ተልዕኮ", missionText:"ዕድሎችን በተግባራዊ አስተዳደር፣ በቴክኖሎጂ፣ በታማኝ አጋርነት እና በተጠያቂነት ወደ ዘላቂ ሥራ መቀየር።",
 strategy:"ስትራቴጂ", strategyText:"በተመረጠ የንግድ እንቅስቃሴ መጀመር፣ ጠንካራ የአሠራር ሥርዓት መገንባት፣ በኃላፊነት እንደገና ኢንቨስት ማድረግ እና በደረጃ ማደግ።",
 capabilities:"ፓልማ እያዳበረ ያለው አቅም", capIntro:"የኩባንያው ዓላማ ከአንድ ምርት ወይም የንግድ መስመር የበለጠ ሰፊ ነው።",
 cap:["ንግድና ስርጭት","ማምረቻና ማቀነባበር","ቴክኖሎጂና ዲጂታል አገልግሎቶች","ሎጂስቲክስና አቅርቦት ሰንሰለት","ግብርናና አግሪቢዝነስ","ሆቴልና መስተንግዶ","ግንባታና ሪል እስቴት","ኢንቨስትመንትና የንግድ አገልግሎቶች"],
 portfolio:"የንግድ ዘርፎች", portfolioText:"ከታች የተዘረዘሩት በፓልማ የድርጅት ዓላማ ውስጥ ያሉ ስትራቴጂያዊ ዘርፎች ናቸው። በሕጋዊ ሁኔታ ካልተረጋገጠ በስተቀር ንቁ ንዑስ ኩባንያ ወይም ፈቃድ ያለው አገልግሎት እንደሆነ አይቀርብም።",
 divisions:["ንግድ፣ አስመጪ፣ ላኪና ስርጭት","ኢንዱስትሪያዊ ምርትና አግሮ-ፕሮሰሲንግ","ሶፍትዌር፣ AIና ዲጂታል መፍትሄዎች","ትራንስፖርት፣ ሎጂስቲክስና መጋዘን","ግብርናና አግሪቢዝነስ","ሆቴልና ምግብ ቤቶች","ግንባታና ሪል እስቴት","ኢንቨስትመንትና ቬንቸርስ"],
 status:"ስትራቴጂያዊ ወሰን",
 news:"የኩባንያ ዜናና ማስታወቂያዎች", newsText:"ይፋዊ ማስታወቂያዎች፣ ስኬቶች እና የኩባንያ ዝመናዎች ከውስጥ ፈቃድ በኋላ እዚህ ይታተማሉ።",
 work:"ከፓልማ ጋር ይስሩ", workText:"ከአቅራቢዎች፣ ደንበኞች፣ ስትራቴጂያዊ አጋሮች እና ኢንቨስተሮች የሚመጡ ተገቢ ጥያቄዎችን እንቀበላለን።",
 careers:"የሥራ ዕድሎች", careersText:"የተረጋገጡ የሥራ ክፍት ቦታዎችና የማመልከቻ መመሪያዎች እዚህ ይታተማሉ። የሥራ ቦታና ደህንነቱ የተጠበቀ የማስገቢያ መንገድ እስኪረጋገጥ ድረስ ሚስጥራዊ ሰነዶችን አይላኩ።",
 contact:"ፓልማን ያግኙ", contactText:"ይፋዊ ስልክ፣ ኢሜይል እና የቢሮ አድራሻዎች ከተረጋገጡ በኋላ ይታተማሉ።",
 form:"ጥያቄ ያቅርቡ", name:"ሙሉ ስም", email:"ኢሜይል", org:"ድርጅት (አማራጭ)", type:"የጥያቄ ዓይነት", message:"መልዕክት", send:"ጥያቄ ላክ", note:"የጥያቄ ማስተላለፊያው እየተዘጋጀ ነው። ሚስጥራዊ መረጃ አያስገቡ።",
 legal:"ይህ ድረ-ገጽ ለአጠቃላይ መረጃ ነው። ፈቃድ የሚያስፈልጋቸው ሥራዎች ተገቢው ፈቃድ ሲኖር ብቻ ይከናወናሉ။"
};
export default function Home(){
 const [lang,setLang]=useState<"en"|"am">("en"), [sent,setSent]=useState(false), [busy,setBusy]=useState(false);
 const t=lang==="en"?en:am;
 async function submit(e:React.FormEvent<HTMLFormElement>){e.preventDefault();setBusy(true);setSent(false);const f=new FormData(e.currentTarget);try{const r=await fetch("/api/enquiries",{method:"POST",headers:{"content-type":"application/json"},body:JSON.stringify(Object.fromEntries(f.entries()))});if(!r.ok)throw new Error();setSent(true);e.currentTarget.reset();}catch{setSent(false);alert(lang==="en"?"Enquiry service is not configured yet. Please try again later.":"የጥያቄ አገልግሎቱ ገና አልተዘጋጀም።");}finally{setBusy(false);}}
 const ids=["company","capabilities","portfolio","news","careers","contact"];
 const opts=lang==="en"?["General","Supplier","Partnership","Investment","Careers"]:["አጠቃላይ","አቅራቢ","አጋርነት","ኢንቨስትመንት","ሥራ"];
 return <main lang={lang}>
 <header className="header"><a className="brand" href="#"><i>P</i><b>PALMA<small>TECHNOLOGY · TRADE · VENTURES</small></b></a><nav>{t.nav.map((n,i)=><a key={ids[i]} href={"#"+ids[i]}>{n}</a>)}</nav><div className="language"><button onClick={()=>setLang("en")} aria-pressed={lang==="en"}>EN</button><span>/</span><button onClick={()=>setLang("am")} aria-pressed={lang==="am"}>አማ</button></div></header>
 <section className="hero"><div className="hero-inner"><p className="eyebrow">{t.eyebrow}</p><h1>{t.title}</h1><p className="intro">{t.intro}</p><div className="actions"><a className="gold-button" href="#company">{lang==="en"?"Explore our company":"ስለ ኩባንያው"} ↗</a><a className="outline-button" href="#contact">{lang==="en"?"Start an enquiry":"ጥያቄ ያቅርቡ"}</a></div><p className="hero-foot">ETHIOPIA <span>·</span> BUILT FOR THE LONG TERM</p></div><div className="orbit" aria-hidden="true"><div className="ring r1"></div><div className="ring r2"></div><div className="core">P</div><span className="tag t1">TRADE</span><span className="tag t2">INDUSTRY</span><span className="tag t3">TECH</span><span className="tag t4">VENTURES</span></div></section>
 <section id="company" className="section light"><p className="eyebrow dark">01 / THE COMPANY</p><h2>{t.company}</h2><p className="lead">{t.companyText}</p><div className="principles">{[[t.vision,t.visionText],[t.mission,t.missionText],[t.strategy,t.strategyText]].map((v,i)=><article key={i}><small>0{i+1}</small><h3>{v[0]}</h3><p>{v[1]}</p></article>)}</div></section>
 <section id="capabilities" className="section dark"><p className="eyebrow">02 / CAPABILITIES</p><h2>{t.capabilities}</h2><p className="lead">{t.capIntro}</p><div className="cap-grid">{t.cap.map((v,i)=><article key={v}><small>0{i+1}</small><h3>{v}</h3><b>↗</b></article>)}</div></section>
 <section id="portfolio" className="section paper"><p className="eyebrow dark">03 / PORTFOLIO</p><h2>{t.portfolio}</h2><p className="lead">{t.portfolioText}</p><div className="division-grid">{t.divisions.map((v,i)=><article key={v}><small>0{i+1}</small><h3>{v}</h3><span>{t.status}</span></article>)}</div></section>
 <section id="news" className="news"><div><p className="eyebrow dark">04 / NEWSROOM</p><h2>{t.news}</h2><p>{t.newsText}</p></div><strong>P.</strong></section>
 <section id="careers" className="section light split"><div><p className="eyebrow dark">05 / PEOPLE</p><h2>{t.careers}</h2><p className="lead">{t.careersText}</p></div><aside><small>CAREERS AT PALMA</small><h3>{lang==="en"?"Build what comes next.":"የሚቀጥለውን ይገንቡ።"}</h3><p>{lang==="en"?"Vacancies will appear here when formally approved.":"በይፋ የተፈቀዱ የሥራ ቦታዎች እዚህ ይታያሉ።"}</p><a href="#contact"> {lang==="en"?"Contact Palma":"ፓልማን ያግኙ"} ↗</a></aside></section>
 <section id="contact" className="section paper split"><div><p className="eyebrow dark">06 / CONNECT</p><h2>{t.work}</h2><p className="lead">{t.workText}</p><h3>{t.contact}</h3><p>{t.contactText}</p><div className="contact-tags"><span>SUPPLIERS</span><span>PARTNERS</span><span>INVESTORS</span><span>CUSTOMERS</span></div></div><div className="form-card"><h3>{t.form}</h3><form onSubmit={submit}><label>{t.name}<input name="name" required minLength={2} maxLength={100}/></label><label>{t.email}<input name="email" type="email" required maxLength={254}/></label><label>{t.org}<input name="organisation" maxLength={160}/></label><label>{t.type}<select name="type">{["general","supplier","partnership","investment","careers"].map((v,i)=><option key={v} value={v}>{opts[i]}</option>)}</select></label><label>{t.message}<textarea name="message" required minLength={10} maxLength={3000} rows={4}/></label><input name="website" className="trap" tabIndex={-1}/><button className="submit" disabled={busy}>{busy?"…":t.send} ↗</button><p className="note">{t.note}</p>{sent&&<p role="status">✓</p>}</form></div></section>
 <footer><div><a className="brand foot-brand" href="#"><i>P</i><b>PALMA<small>TECHNOLOGY · TRADE · VENTURES</small></b></a><p>PALMA TECH SOLUTIONS, TRADING & VENTURES P.L.C. · ETHIOPIA</p></div><small>© {new Date().getFullYear()} PALMA · {t.legal}</small></footer>
 </main>;
}
