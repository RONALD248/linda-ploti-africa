-- Run after `supabase db reset`:  psql "$LOCAL_DB_URL" -f supabase/tests/rls_isolation.sql
begin;
insert into auth.users (id, instance_id, aud, role, email, raw_user_meta_data) values
 ('aaaaaaaa-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000000','authenticated','authenticated','a@test.dev','{}'),
 ('bbbbbbbb-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000000','authenticated','authenticated','b@test.dev','{}');

create temp table res (name text, ok boolean);
grant all on res to authenticated;
create function pg_temp.as_user(u uuid) returns void language plpgsql as
$$ begin perform set_config('request.jwt.claims', json_build_object('sub',u,'role','authenticated')::text, true);
         set local role authenticated; end $$;

select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000001');
select create_workspace('A Properties','individual_landlord') \gset wsa_
select pg_temp.as_user('bbbbbbbb-0000-0000-0000-000000000002');
select create_workspace('B Estates','property_management_company') \gset wsb_

-- B cannot see A's workspace, members, roles, or audit log
insert into res select 'B sees only own workspace', count(*) = 1 from workspaces;
insert into res select 'B cannot read A members', count(*) = 1 from workspace_members;
insert into res select 'B cannot read A audit', not exists (select 1 from audit_logs where workspace_id <> (select id from workspaces limit 1));
insert into res select 'B cannot see A profile', not exists (select 1 from profiles where id = 'aaaaaaaa-0000-0000-0000-000000000001');
-- B cannot rename A's workspace
update workspaces set name = 'hacked' where owner_id = 'aaaaaaaa-0000-0000-0000-000000000001';
-- audit is immutable
do $$ begin begin update audit_logs set action='x'; insert into res values ('audit immutable', false);
  exception when others then insert into res values ('audit immutable', true); end; end $$;

reset role;
insert into res select 'A name untouched', name = 'A Properties' from workspaces where owner_id = 'aaaaaaaa-0000-0000-0000-000000000001';
select * from res;
select case when bool_and(ok) then 'ALL RLS CHECKS PASSED' else 'RLS FAILURE' end from res;
rollback;
