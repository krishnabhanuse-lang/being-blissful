import type { NextConfig } from "next";

// Static export: `npm run build` writes plain HTML/CSS/JS to out/, which any web host can serve
// (cPanel/Hostinger, Netlify, Vercel, Firebase Hosting, S3…). All data access happens in the
// browser through Supabase, protected by Row Level Security and is_admin() checks.
const nextConfig: NextConfig = {
  output: "export",
  trailingSlash: true,
  images: { unoptimized: true },
};

export default nextConfig;
