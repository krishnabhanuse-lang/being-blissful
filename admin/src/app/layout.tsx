import type { Metadata } from "next";
import "./globals.css";

export const metadata: Metadata = {
  title: "BEING BLISSFUL™ Admin",
  description: "Administration for the BEING BLISSFUL™ learning app",
  robots: { index: false, follow: false },
};

export default function RootLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  return (
    <html lang="en">
      <body>{children}</body>
    </html>
  );
}
