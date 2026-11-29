import { redirect } from "next/navigation";
import { cookies } from "next/headers";
import { supabaseServer } from "@/lib/supabase/server";
import WorkspaceSwitcher from "@/components/WorkspaceSwitcher";
export default async function Home() {
  const sb = await supabaseServer();
  const { data: workspaces } = await sb.from("workspaces").select("id,name,type").order("created_at"); // RLS limits to memberships
  if (!workspaces?.length) redirect("/onboarding");
  const saved = (await cookies()).get("lp_ws")?.value;
  const active = workspaces.find(w => w.id === saved) ?? workspaces[0]; // cookie only selects; RLS still enforces access
  return (<><header><strong>Linda Ploti Africa</strong><WorkspaceSwitcher items={workspaces} active={active.id} /></header>
    <main><h1>{active.name}</h1><p>Workspace type: {active.type.replaceAll("_", " ")}</p>
      <p>Phase 1 foundation is running. Properties, tenants and billing arrive in Phases 2 and 3.</p></main></>);
}
