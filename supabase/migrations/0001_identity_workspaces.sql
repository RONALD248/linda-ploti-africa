-- LINDA PLOTI AFRICA - Phase 1: identity, workspaces, RBAC, RLS, audit
create extension if not exists pgcrypto;

create type workspace_type as enum ('individual_landlord','property_management_company','real_estate_agency',
  'investment_company','estate_management','development_company','maintenance_organization');

create table profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text, phone text, avatar_url text,
  country text not null default 'KE', language text not null default 'en', currency text not null default 'KES',
  status text not null default 'active' check (status in ('active','suspended','deleted')),
  activities text[] not null default '{}', onboarded_at timestamptz,
  created_at timestamptz not null default now());

create table workspaces (
  id uuid primary key default gen_random_uuid(),
  name text not null, type workspace_type not null, logo_url text,
  country text not null default 'KE', address text, contact_email text, contact_phone text,
  plan text not null default 'free', owner_id uuid not null references profiles(id),
  created_at timestamptz not null default now());

create table permissions (key text primary key, description text not null);

-- workspace_id NULL = system template, copied into each workspace on creation
create table roles (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid references workspaces(id) on delete cascade,
  key text not null, name text not null, is_system boolean not null default false,
  unique nulls not distinct (workspace_id, key));

create table role_permissions (
  role_id uuid references roles(id) on delete cascade,
  permission_key text references permissions(key) on delete cascade,
  primary key (role_id, permission_key));

create table workspace_members (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references workspaces(id) on delete cascade,
  user_id uuid not null references profiles(id) on delete cascade,
  status text not null default 'active' check (status in ('active','suspended')),
  created_at timestamptz not null default now(),
  unique (workspace_id, user_id));
create index on workspace_members (user_id, workspace_id);

create table member_roles (
  member_id uuid references workspace_members(id) on delete cascade,
  role_id uuid references roles(id) on delete cascade,
  primary key (member_id, role_id));

create table workspace_invitations (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references workspaces(id) on delete cascade,
  email text not null, role_id uuid references roles(id),
  token_hash text not null unique, invited_by uuid references profiles(id),
  expires_at timestamptz not null default now() + interval '7 days', accepted_at timestamptz,
  created_at timestamptz not null default now());

create table audit_logs (
  id bigint generated always as identity primary key,
  workspace_id uuid references workspaces(id) on delete set null,
  actor_id uuid, action text not null, entity text, entity_id uuid,
  meta jsonb not null default '{}', created_at timestamptz not null default now());
create index on audit_logs (workspace_id, created_at desc);

create function audit_immutable() returns trigger language plpgsql as
$$ begin raise exception 'audit_logs is append-only'; end $$;
create trigger audit_no_change before update or delete on audit_logs
  for each row execute function audit_immutable();

-- ---------- helpers (security definer, used by RLS and API) ----------
create function is_member(ws uuid) returns boolean language sql stable security definer set search_path = public as
$$ select exists (select 1 from workspace_members where workspace_id = ws and user_id = auth.uid() and status = 'active') $$;

create function has_permission(ws uuid, perm text) returns boolean language sql stable security definer set search_path = public as
$$ select exists (
     select 1 from workspace_members m
     join member_roles mr on mr.member_id = m.id
     join role_permissions rp on rp.role_id = mr.role_id
    where m.workspace_id = ws and m.user_id = auth.uid() and m.status = 'active' and rp.permission_key = perm) $$;

create function shares_workspace(other uuid) returns boolean language sql stable security definer set search_path = public as
$$ select exists (select 1 from workspace_members a join workspace_members b on a.workspace_id = b.workspace_id
    where a.user_id = auth.uid() and b.user_id = other and a.status = 'active') $$;

create function log_audit(ws uuid, act text, ent text, ent_id uuid, m jsonb default '{}') returns void
language sql security definer set search_path = public as
$$ insert into audit_logs (workspace_id, actor_id, action, entity, entity_id, meta) values (ws, auth.uid(), act, ent, ent_id, m) $$;
revoke execute on function log_audit from public, anon, authenticated;

-- new auth user -> profile
create function handle_new_user() returns trigger language plpgsql security definer set search_path = public as
$$ begin
  insert into profiles (id, full_name, phone) values (new.id, new.raw_user_meta_data->>'full_name', new.phone);
  return new; end $$;
create trigger on_auth_user_created after insert on auth.users for each row execute function handle_new_user();

-- ---------- seed permissions and role templates ----------
insert into permissions (key, description) values
 ('workspace.manage','Edit workspace settings'),('members.manage','Invite, remove, assign roles'),('audit.view','View audit logs'),
 ('properties.view','View properties'),('properties.create','Create properties'),('properties.edit','Edit properties'),('properties.delete','Delete properties'),
 ('tenants.view','View tenants'),('tenants.register','Register tenants'),('tenancies.manage','Manage tenancy agreements'),
 ('finance.view','View financial records'),('payments.record','Record payments'),('payments.verify','Verify payments'),('receipts.issue','Issue receipts'),
 ('rent.manage','Manage rent charges'),('arrears.manage','Manage arrears'),('agents.assign','Assign agents'),
 ('maintenance.manage','Manage maintenance'),('reports.view','View reports');

insert into roles (workspace_id, key, name, is_system) values
 (null,'workspace_owner','Workspace Owner',true),(null,'landlord','Landlord / Property Owner',true),
 (null,'property_manager','Property Manager',true),(null,'estate_manager','Estate Manager',true),
 (null,'agent','Real Estate Agent',true),(null,'caretaker','Caretaker',true),
 (null,'accountant','Accountant / Finance Officer',true),(null,'technician','Maintenance Technician',true),
 (null,'tenant','Tenant',true),(null,'investor','Property Investor',true),(null,'developer','Property Developer',true);

with grants(role_key, perm) as (
  select 'workspace_owner', key from permissions
  union all select 'landlord', key from permissions where key <> 'members.manage' and key <> 'workspace.manage'
  union all select r, p from (values ('property_manager'),('estate_manager')) a(r), unnest(array['properties.view','properties.create','properties.edit','tenants.view','tenants.register','tenancies.manage','finance.view','payments.record','receipts.issue','rent.manage','arrears.manage','agents.assign','maintenance.manage','reports.view']) p
  union all select 'agent', p from unnest(array['properties.view','tenants.view','tenants.register','payments.record']) p
  union all select 'caretaker', p from unnest(array['properties.view','tenants.view','maintenance.manage']) p
  union all select 'accountant', p from unnest(array['properties.view','finance.view','payments.record','payments.verify','receipts.issue','arrears.manage','reports.view']) p
  union all select 'technician', 'maintenance.manage'
  union all select 'investor', p from unnest(array['properties.view','finance.view','reports.view']) p)
insert into role_permissions (role_id, permission_key)
select r.id, g.perm from grants g join roles r on r.key = g.role_key and r.workspace_id is null;

-- ---------- workspace creation (only path to create a workspace) ----------
create function create_workspace(p_name text, p_type workspace_type, p_country text default 'KE') returns uuid
language plpgsql security definer set search_path = public as $$
declare ws uuid; mem uuid; owner_role uuid;
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  insert into workspaces (name, type, country, owner_id) values (p_name, p_type, p_country, auth.uid()) returning id into ws;
  insert into roles (workspace_id, key, name, is_system)
    select ws, key, name, true from roles where workspace_id is null;
  insert into role_permissions (role_id, permission_key)
    select nr.id, rp.permission_key from roles t join role_permissions rp on rp.role_id = t.id
    join roles nr on nr.workspace_id = ws and nr.key = t.key where t.workspace_id is null;
  insert into workspace_members (workspace_id, user_id) values (ws, auth.uid()) returning id into mem;
  select id into owner_role from roles where workspace_id = ws and key = 'workspace_owner';
  insert into member_roles values (mem, owner_role);
  perform log_audit(ws, 'workspace.created', 'workspace', ws, jsonb_build_object('name', p_name));
  return ws;
end $$;
grant execute on function create_workspace to authenticated;

-- ---------- Row Level Security ----------
alter table profiles enable row level security;
alter table workspaces enable row level security;
alter table permissions enable row level security;
alter table roles enable row level security;
alter table role_permissions enable row level security;
alter table workspace_members enable row level security;
alter table member_roles enable row level security;
alter table workspace_invitations enable row level security;
alter table audit_logs enable row level security;

create policy profiles_read on profiles for select using (id = auth.uid() or shares_workspace(id));
create policy profiles_update on profiles for update using (id = auth.uid()) with check (id = auth.uid());

create policy permissions_read on permissions for select to authenticated using (true);

create policy ws_read on workspaces for select using (is_member(id));
create policy ws_update on workspaces for update using (has_permission(id,'workspace.manage')) with check (has_permission(id,'workspace.manage'));

create policy roles_read on roles for select using (workspace_id is null or is_member(workspace_id));
create policy roles_write on roles for all
  using (workspace_id is not null and not is_system and has_permission(workspace_id,'members.manage'))
  with check (workspace_id is not null and not is_system and has_permission(workspace_id,'members.manage'));

create policy rp_read on role_permissions for select
  using (exists (select 1 from roles r where r.id = role_id and (r.workspace_id is null or is_member(r.workspace_id))));
create policy rp_write on role_permissions for all
  using (exists (select 1 from roles r where r.id = role_id and not r.is_system and has_permission(r.workspace_id,'members.manage')))
  with check (exists (select 1 from roles r where r.id = role_id and not r.is_system and has_permission(r.workspace_id,'members.manage')));

create policy members_read on workspace_members for select using (is_member(workspace_id));
create policy members_insert on workspace_members for insert with check (has_permission(workspace_id,'members.manage'));
create policy members_update on workspace_members for update using (has_permission(workspace_id,'members.manage'))
  with check (has_permission(workspace_id,'members.manage'));
create policy members_delete on workspace_members for delete using (has_permission(workspace_id,'members.manage')
  and user_id <> (select owner_id from workspaces w where w.id = workspace_id));

create policy mr_read on member_roles for select
  using (exists (select 1 from workspace_members m where m.id = member_id and is_member(m.workspace_id)));
-- only the workspace owner may grant the owner role (blocks privilege escalation)
create policy mr_write on member_roles for all
  using (exists (select 1 from workspace_members m where m.id = member_id and has_permission(m.workspace_id,'members.manage')))
  with check (exists (select 1 from workspace_members m join roles r on r.id = role_id
    where m.id = member_id and has_permission(m.workspace_id,'members.manage') and r.workspace_id = m.workspace_id
      and (r.key <> 'workspace_owner' or exists (select 1 from workspaces w where w.id = m.workspace_id and w.owner_id = auth.uid()))));

create policy inv_all on workspace_invitations for all
  using (has_permission(workspace_id,'members.manage')) with check (has_permission(workspace_id,'members.manage'));

create policy audit_read on audit_logs for select using (workspace_id is not null and has_permission(workspace_id,'audit.view'));
-- no insert/update/delete policies: writes only through log_audit()
