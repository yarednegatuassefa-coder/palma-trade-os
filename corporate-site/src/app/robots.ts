import type { MetadataRoute } from "next";
const base=process.env.NEXT_PUBLIC_SITE_URL||"https://palma-corporate-website.vercel.app";
export default function robots():MetadataRoute.Robots {return {rules:[{userAgent:"*",allow:["/","/channels"],disallow:["/api/","/admin/","/account/","/portal/","/login/","/auth/","/customer-portal/","/supplier-portal/","/b2b/","/store/","/careers/apply/"]}],sitemap:base+"/sitemap.xml"};}
