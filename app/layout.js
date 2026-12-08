import "./globals.css";

export const metadata = {
  title: "Palma ERP",
  description: "Palma business operating system",
  robots: { index: false, follow: false },
};

export default function RootLayout({ children }) {
  return (
    <html lang="en">
      <body>{children}</body>
    </html>
  );
}
