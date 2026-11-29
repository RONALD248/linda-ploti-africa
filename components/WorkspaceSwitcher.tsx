"use client";
import { useRouter } from "next/navigation";
export default function WorkspaceSwitcher({ items, active }: { items: { id: string; name: string }[]; active: string }) {
  const router = useRouter();
  return (<select aria-label="Switch workspace" value={active} style={{ width: "auto" }} onChange={e => {
    document.cookie = `lp_ws=${e.target.value}; path=/; samesite=lax`; router.refresh(); }}>
    {items.map(w => <option key={w.id} value={w.id}>{w.name}</option>)}</select>);
}
