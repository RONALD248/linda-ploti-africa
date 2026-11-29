# Linda Ploti Africa - Phase 1 (identity, workspaces, RBAC, RLS)

## Run
1. `npm install`; install the Supabase CLI and run `supabase start`.
2. Copy `.env.example` to `.env.local` and fill in the URL and anon key printed by `supabase start`.
3. `supabase db reset` applies `supabase/migrations/0001_identity_workspaces.sql`.
4. `psql "<local db url>" -f supabase/tests/rls_isolation.sql` - expect `ALL RLS CHECKS PASSED`.
5. `npm run dev`.

## Business rules
- Workspaces are created only through `create_workspace()`; it copies role templates, makes the caller owner, and writes an audit row.
- Every access check goes through `is_member()` / `has_permission()`; the same functions back the RLS policies and the API.
- Only the workspace owner can grant the owner role; the owner cannot be removed; `audit_logs` is append-only.
- Active workspace is a cookie hint only. RLS decides what is visible.

## Not built yet
Phone/OTP, Google sign-in, MFA enrolment UI, invitations UI, custom-role editor, member management screens (schema and policies exist). Phases 2-7.
