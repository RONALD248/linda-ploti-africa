"use client";
import { useState } from "react";
import { useRouter } from "next/navigation";
import { supabaseBrowser } from "@/lib/supabase/client";
export default function Login() {
  const [mode, setMode] = useState<"in" | "up">("up");
  const [err, setErr] = useState(""); const [info, setInfo] = useState(""); const router = useRouter();
  async function submit(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault(); setErr(""); setInfo("");
    const f = new FormData(e.currentTarget); const email = String(f.get("email")); const password = String(f.get("password"));
    const sb = supabaseBrowser();
    const { data, error } = mode === "up"
      ? await sb.auth.signUp({ email, password, options: { data: { full_name: f.get("name") } } })
      : await sb.auth.signInWithPassword({ email, password });
    if (error) return setErr(error.message);
    if (mode === "up" && !data.session) return setInfo("Check your email to verify your account, then sign in.");
    router.push("/"); router.refresh();
  }
  return (<main><h1>Linda Ploti Africa</h1><p>Protect. Manage. Grow.</p>
    <form onSubmit={submit}>
      {mode === "up" && (<><label htmlFor="name">Full name</label><input id="name" name="name" required /></>)}
      <label htmlFor="email">Email</label><input id="email" name="email" type="email" required />
      <label htmlFor="password">Password</label><input id="password" name="password" type="password" minLength={10} required />
      {err && <p className="err" role="alert">{err}</p>}{info && <p role="status">{info}</p>}
      <button type="submit">{mode === "up" ? "Create account" : "Sign in"}</button>
    </form>
    <p><button className="link" onClick={() => setMode(mode === "up" ? "in" : "up")}>
      {mode === "up" ? "I already have an account" : "Create a new account"}</button></p></main>);
}
