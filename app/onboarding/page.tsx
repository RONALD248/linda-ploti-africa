import { redirect } from "next/navigation";
import { cookies } from "next/headers";
import { supabaseServer } from "@/lib/supabase/server";
const ACTIVITIES = ["Landlord","Property manager","Real estate agent","Caretaker","Tenant","Property investor","Property developer","Maintenance services","Representing property owners","Other property role"];
const TYPE: Record<string,string> = { "Landlord":"individual_landlord","Property manager":"property_management_company","Real estate agent":"real_estate_agency",
  "Property investor":"investment_company","Property developer":"development_company","Maintenance services":"maintenance_organization" };
async function create(form: FormData) {
  "use server";
  const sb = await supabaseServer(); const { data: { user } } = await sb.auth.getUser(); if (!user) redirect("/login");
  const picked = form.getAll("activity").map(String);
  const name = String(form.get("workspace") || "").trim(); if (!name || !picked.length) redirect("/onboarding");
  const type = TYPE[picked.find(a => TYPE[a]) ?? "Landlord"] ?? "individual_landlord";
  await sb.from("profiles").update({ activities: picked, onboarded_at: new Date().toISOString() }).eq("id", user.id);
  const { data: ws, error } = await sb.rpc("create_workspace", { p_name: name, p_type: type });
  if (error) throw error;
  (await cookies()).set("lp_ws", ws, { path: "/", httpOnly: false, sameSite: "lax" });
  redirect("/");
}
export default function Onboarding() {
  return (<main><h1>Set up your workspace</h1><p>What will you do on Linda Ploti? Choose all that apply.</p>
    <form action={create}>
      <fieldset style={{ border: 0, padding: 0 }}><legend className="sr">Your activities</legend>
        {ACTIVITIES.map(a => <label key={a} className="check"><input type="checkbox" name="activity" value={a} />{a}</label>)}</fieldset>
      <label htmlFor="workspace">Workspace name</label><input id="workspace" name="workspace" placeholder="e.g. John's Properties" required />
      <button type="submit">Create workspace</button></form></main>);
}
