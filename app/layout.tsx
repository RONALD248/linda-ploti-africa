import "./globals.css";
export const metadata = { title: "Linda Ploti Africa", description: "Protect. Manage. Grow." };
export default function Root({ children }: { children: React.ReactNode }) {
  return <html lang="en"><body>{children}</body></html>;
}
