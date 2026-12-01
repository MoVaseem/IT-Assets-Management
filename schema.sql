-- =====================================================================
-- IT Asset Manager - Supabase (PostgreSQL) Schema
-- Paste this entire script into Supabase SQL Editor and click "RUN"
-- =====================================================================

-- 1. Employees Table
create table if not exists employees (
  "id" text primary key,
  "createdAt" text,
  "empCode" text,
  "name" text not null,
  "email" text,
  "phone" text,
  "designation" text,
  "department" text,
  "location" text,
  "company" text,
  "doj" text,
  "band" text,
  "status" text default 'Active',
  "exitDate" text,
  "notes" text
);

-- 2. Assets Table
create table if not exists assets (
  "id" text primary key,
  "createdAt" text,
  "tag" text not null,
  "type" text not null,
  "status" text default 'In Stock',
  "make" text,
  "model" text,
  "serialNo" text,
  "hostname" text,
  "processor" text,
  "ram" text,
  "storage" text,
  "os" text,
  "osLicense" text,
  "domainJoin" text,
  "imei" text,
  "simNumber" text,
  "screenTag" text,
  "accessories" text,
  "condition" text,
  "physical" text,
  "qsync" text,
  "empCode" text,
  "holderName" text,
  "holderEmail" text,
  "department" text,
  "location" text,
  "allocatedDate" text,
  "vendor" text,
  "purchaseDate" text,
  "warrantyEnd" text,
  "cost" numeric,
  "engineer" text,
  "adobeId" text,
  "extra" text,
  "remarks" text
);

-- 3. Software Table
create table if not exists software (
  "id" text primary key,
  "name" text not null,
  "version" text,
  "category" text,
  "licenseType" text,
  "vendor" text,
  "totalSeats" numeric default 0,
  "cost" numeric,
  "expiry" text,
  "departments" text,
  "notes" text
);

-- 4. Software Assignments Table
create table if not exists sw_assign (
  "id" text primary key,
  "empId" text,
  "swId" text,
  "name" text,
  "tag" text
);

-- 5. Maintenance Table
create table if not exists maint (
  "id" text primary key,
  "tag" text not null,
  "type" text,
  "cost" numeric,
  "engineer" text,
  "date" text,
  "note" text,
  "before" text,
  "after" text
);

-- 6. Audit History Table
create table if not exists history (
  "id" text primary key,
  "ts" text,
  "tag" text,
  "action" text,
  "detail" text,
  "who" jsonb,
  "by" text
);

-- 7. Settings Table
create table if not exists settings (
  "id" text primary key default 'global',
  "org" text,
  "engineer" text,
  "locations" jsonb,
  "theme" text,
  "lastBackup" text
);

-- Indexes for lightning-fast search
create index if not exists idx_assets_tag on assets ("tag");
create index if not exists idx_assets_serial on assets ("serialNo");
create index if not exists idx_assets_emp on assets ("empCode");
create index if not exists idx_emp_code on employees ("empCode");
create index if not exists idx_emp_email on employees ("email");

-- =====================================================================
-- 8. Enable Full Replica Identity for Real-Time Synchronization
-- Ensures Supabase Realtime sends complete row details on update/delete
-- =====================================================================
alter table employees replica identity full;
alter table assets replica identity full;
alter table software replica identity full;
alter table sw_assign replica identity full;
alter table maint replica identity full;
alter table history replica identity full;
alter table settings replica identity full;

-- Enable Realtime publication for all tables (idempotent block)
do $$
begin
  alter publication supabase_realtime add table employees, assets, software, sw_assign, maint, history, settings;
exception when others then null;
end $$;

-- =====================================================================
-- 9. Row Level Security (RLS) - HARDENED
-- ---------------------------------------------------------------------
-- * Anonymous (not logged-in) users get NO access to any table.
-- * Roles live in the server-side table `user_roles` (NOT in user_metadata,
--   which every user can edit on their own account).
-- * A user with no row in user_roles is treated as plain 'employee'
--   (never as admin).
--
-- !! BEFORE RUNNING: make sure the bootstrap INSERT in section 9b has your
-- !! real admin email(s), otherwise you will lock yourself out.
-- =====================================================================

-- 9a. Server-side role table ------------------------------------------
create table if not exists user_roles (
  "email" text primary key,
  "role" text not null,
  "updated_at" timestamptz default now()
);
alter table user_roles enable row level security;

-- 9b. Bootstrap super admins (edit if needed) --------------------------
insert into user_roles (email, role) values
  ('movaseem@tractorjunction.com', 'it_admin'),
  ('movaseemjafri@gmail.com', 'it_admin')
on conflict (email) do update set role = excluded.role;

-- 9c. Role helper functions -------------------------------------------
-- INVITE-ONLY: user_roles IS the invite list. Returns NULL for anonymous callers
-- AND for logged-in users that the IT admin has not invited (no row in user_roles);
-- otherwise the assigned role. NULL means "no access to anything".
create or replace function current_app_role()
returns text
language plpgsql
stable
security definer
set search_path = public
as $$
declare r text;
begin
  if auth.uid() is null then
    return null;
  end if;
  select role into r from public.user_roles
   where email = lower(coalesce(auth.jwt() ->> 'email', ''));
  return r;
end;
$$;

create or replace function has_app_role(variadic roles text[])
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(current_app_role() = any(roles), false);
$$;

create or replace function is_it_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(current_app_role() = 'it_admin', false);
$$;

-- true only for users the IT admin has invited (any role)
create or replace function is_invited()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select current_app_role() is not null;
$$;

revoke all on function is_invited() from public, anon;
grant execute on function is_invited() to authenticated;

revoke all on function current_app_role() from public, anon;
revoke all on function has_app_role(text[]) from public, anon;
revoke all on function is_it_admin() from public, anon;
grant execute on function current_app_role() to authenticated;
grant execute on function has_app_role(text[]) to authenticated;
grant execute on function is_it_admin() to authenticated;

-- 9d. Enable RLS -------------------------------------------------------
alter table employees enable row level security;
alter table assets enable row level security;
alter table software enable row level security;
alter table sw_assign enable row level security;
alter table maint enable row level security;
alter table history enable row level security;
alter table settings enable row level security;

-- 9e. Drop every old / legacy policy (idempotent) ----------------------
drop policy if exists "Allow all operations for employees" on employees;
drop policy if exists "Allow all operations for assets" on assets;
drop policy if exists "Allow all operations for software" on software;
drop policy if exists "Allow all operations for sw_assign" on sw_assign;
drop policy if exists "Allow all operations for maint" on maint;
drop policy if exists "Allow all operations for history" on history;
drop policy if exists "Allow all operations for settings" on settings;

drop policy if exists "emp_select" on employees;
drop policy if exists "emp_insert" on employees;
drop policy if exists "emp_update" on employees;
drop policy if exists "emp_delete" on employees;
drop policy if exists "assets_select" on assets;
drop policy if exists "assets_insert" on assets;
drop policy if exists "assets_update" on assets;
drop policy if exists "assets_delete" on assets;
drop policy if exists "sw_select" on software;
drop policy if exists "sw_insert" on software;
drop policy if exists "sw_update" on software;
drop policy if exists "sw_delete" on software;
drop policy if exists "sw_assign_all" on sw_assign;
drop policy if exists "sw_assign_select" on sw_assign;
drop policy if exists "sw_assign_write" on sw_assign;
drop policy if exists "maint_all" on maint;
drop policy if exists "maint_select" on maint;
drop policy if exists "maint_write" on maint;
drop policy if exists "history_all" on history;
drop policy if exists "history_select" on history;
drop policy if exists "history_insert" on history;
drop policy if exists "history_update" on history;
drop policy if exists "history_delete" on history;
drop policy if exists "settings_all" on settings;
drop policy if exists "settings_select" on settings;
drop policy if exists "settings_insert" on settings;
drop policy if exists "settings_update" on settings;
drop policy if exists "settings_delete" on settings;
drop policy if exists "user_roles_select" on user_roles;
drop policy if exists "user_roles_write" on user_roles;

-- 9f. Policies ----------------------------------------------------------
-- user_roles: a user can read their own row; only IT admins read/write all.
create policy "user_roles_select" on user_roles for select to authenticated
  using (is_it_admin() or email = lower(coalesce(auth.jwt() ->> 'email', '')));
create policy "user_roles_write" on user_roles for all to authenticated
  using (is_it_admin()) with check (is_it_admin());

-- Employees: any logged-in user can read (needed for helpdesk look-ups);
-- IT admin + HR can insert/update; only IT admin can delete.
create policy "emp_select" on employees for select to authenticated using (is_invited());
create policy "emp_insert" on employees for insert to authenticated
  with check (id is not null and has_app_role('it_admin', 'it_support', 'hr'));
create policy "emp_update" on employees for update to authenticated
  using (has_app_role('it_admin', 'it_support', 'hr')) with check (id is not null and has_app_role('it_admin', 'it_support', 'hr'));
create policy "emp_delete" on employees for delete to authenticated using (is_it_admin());

-- Assets / Software / Assignments / Maintenance:
-- read = IT admin, IT support, finance, viewer ; write = IT admin & IT support ; delete = IT admin only.
create policy "assets_select" on assets for select to authenticated
  using (has_app_role('it_admin', 'it_support', 'finance', 'viewer'));
create policy "assets_insert" on assets for insert to authenticated
  with check (id is not null and tag is not null and has_app_role('it_admin', 'it_support'));
create policy "assets_update" on assets for update to authenticated
  using (has_app_role('it_admin', 'it_support')) with check (id is not null and has_app_role('it_admin', 'it_support'));
create policy "assets_delete" on assets for delete to authenticated using (is_it_admin());

create policy "sw_select" on software for select to authenticated
  using (has_app_role('it_admin', 'it_support', 'finance', 'viewer'));
create policy "sw_insert" on software for insert to authenticated
  with check (id is not null and has_app_role('it_admin', 'it_support'));
create policy "sw_update" on software for update to authenticated
  using (has_app_role('it_admin', 'it_support')) with check (id is not null and has_app_role('it_admin', 'it_support'));
create policy "sw_delete" on software for delete to authenticated using (is_it_admin());

create policy "sw_assign_select" on sw_assign for select to authenticated
  using (has_app_role('it_admin', 'it_support', 'finance', 'viewer'));
create policy "sw_assign_write" on sw_assign for all to authenticated
  using (has_app_role('it_admin', 'it_support')) with check (id is not null and has_app_role('it_admin', 'it_support'));

create policy "maint_select" on maint for select to authenticated
  using (has_app_role('it_admin', 'it_support', 'finance', 'viewer'));
create policy "maint_write" on maint for all to authenticated
  using (has_app_role('it_admin', 'it_support')) with check (id is not null and has_app_role('it_admin', 'it_support'));

-- History (audit log): everyone logged-in may APPEND entries; only IT admin / IT support / finance / viewer can read; only IT admin can alter/delete.
create policy "history_select" on history for select to authenticated
  using (has_app_role('it_admin', 'it_support', 'finance', 'viewer'));
create policy "history_insert" on history for insert to authenticated
  with check (id is not null and is_invited());
create policy "history_update" on history for update to authenticated
  using (is_it_admin()) with check (is_it_admin());
create policy "history_delete" on history for delete to authenticated using (is_it_admin());

-- Settings: everyone logged-in can read (branding, permissions, lists);
-- ONLY IT admin can write. (Tickets / onboarding / handovers now live in
-- their own tables - see section 10.)
create policy "settings_select" on settings for select to authenticated using (is_invited());
create policy "settings_insert" on settings for insert to authenticated
  with check (id is not null and is_it_admin());
create policy "settings_update" on settings for update to authenticated
  using (is_it_admin()) with check (id is not null and is_it_admin());
create policy "settings_delete" on settings for delete to authenticated using (is_it_admin());

-- 9g. Table permissions: NOTHING for anon, CRUD for logged-in users
-- (row access is then decided by the policies above) ---------------------
revoke all on all tables in schema public from anon;
revoke all on all sequences in schema public from anon;
alter default privileges in schema public revoke all on tables from anon;
alter default privileges in schema public revoke all on sequences from anon;

grant usage on schema public to authenticated;
grant select, insert, update, delete on all tables in schema public to authenticated;
grant usage, select on all sequences in schema public to authenticated;
alter default privileges in schema public grant select, insert, update, delete on tables to authenticated;
alter default privileges in schema public grant usage, select on sequences to authenticated;

-- =====================================================================
-- 10. Tickets, Email/Onboarding requests, Signed handovers
--     (previously crammed into the single `settings` row -> truncated at
--      1000/500 rows, last-write-wins races, writable by every user)
-- Each record is stored whole in `data` (jsonb) so the app's existing
-- object shape is preserved; a few columns are lifted out for RLS/indexing.
-- =====================================================================
create table if not exists tickets (
  "id" text primary key,
  "empEmail" text,
  "status" text,
  "data" jsonb not null,
  "updatedAt" timestamptz not null default now()
);

create table if not exists onboarding_requests (
  "id" text primary key,
  "status" text,
  "data" jsonb not null,
  "updatedAt" timestamptz not null default now()
);

create table if not exists handovers (
  "id" text primary key,
  "data" jsonb not null,
  "updatedAt" timestamptz not null default now()
);

create index if not exists idx_tickets_email on tickets (lower("empEmail"));
create index if not exists idx_tickets_status on tickets ("status");
create index if not exists idx_onb_status on onboarding_requests ("status");

create or replace function touch_updated_at()
returns trigger language plpgsql as $$
begin
  new."updatedAt" = now();
  return new;
end;
$$;
drop trigger if exists trg_tickets_touch on tickets;
create trigger trg_tickets_touch before update on tickets for each row execute function touch_updated_at();
drop trigger if exists trg_onb_touch on onboarding_requests;
create trigger trg_onb_touch before update on onboarding_requests for each row execute function touch_updated_at();
drop trigger if exists trg_handovers_touch on handovers;
create trigger trg_handovers_touch before update on handovers for each row execute function touch_updated_at();

-- Collision-free ticket numbers (an employee only SEES their own tickets, so
-- computing max(id)+1 in the browser would hand out duplicate numbers).
create table if not exists counters (
  "name" text primary key,
  "value" bigint not null
);
alter table counters enable row level security;      -- no policies: only the function below can touch it
revoke all on counters from anon, authenticated;

create or replace function next_ticket_no(min_next integer default 1001)
returns bigint
language plpgsql
security definer
set search_path = public
as $$
declare n bigint;
begin
  if not is_invited() then
    raise exception 'not invited';
  end if;
  insert into public.counters (name, value) values ('ticket', greatest(coalesce(min_next, 1001), 1001))
  on conflict (name) do update set value = greatest(public.counters.value + 1, excluded.value)
  returning value into n;
  return n;
end;
$$;
revoke all on function next_ticket_no(integer) from public, anon;
grant execute on function next_ticket_no(integer) to authenticated;

alter table tickets replica identity full;
alter table onboarding_requests replica identity full;
alter table handovers replica identity full;

alter table tickets enable row level security;
alter table onboarding_requests enable row level security;
alter table handovers enable row level security;

drop policy if exists "tickets_select" on tickets;
drop policy if exists "tickets_insert" on tickets;
drop policy if exists "tickets_update" on tickets;
drop policy if exists "tickets_delete" on tickets;
drop policy if exists "onb_select" on onboarding_requests;
drop policy if exists "onb_insert" on onboarding_requests;
drop policy if exists "onb_update" on onboarding_requests;
drop policy if exists "onb_delete" on onboarding_requests;
drop policy if exists "handovers_all" on handovers;

-- Tickets: you see your own; IT admin / IT support / finance / viewer see all.
-- Insert: for yourself (or IT admin / IT support / HR on behalf of someone). IT admin / IT support can update; only IT admin deletes.
create policy "tickets_select" on tickets for select to authenticated
  using (has_app_role('it_admin', 'it_support', 'finance', 'viewer')
         or (is_invited() and lower("empEmail") = lower(coalesce(auth.jwt() ->> 'email', ''))));
create policy "tickets_insert" on tickets for insert to authenticated
  with check (id is not null and is_invited() and (has_app_role('it_admin', 'it_support', 'hr')
         or lower("empEmail") = lower(coalesce(auth.jwt() ->> 'email', ''))));
create policy "tickets_update" on tickets for update to authenticated
  using (has_app_role('it_admin', 'it_support')) with check (has_app_role('it_admin', 'it_support'));
create policy "tickets_delete" on tickets for delete to authenticated using (is_it_admin());

-- Email / onboarding requests: HR raises them, IT admin / IT support processes them.
create policy "onb_select" on onboarding_requests for select to authenticated
  using (has_app_role('it_admin', 'it_support', 'hr'));
create policy "onb_insert" on onboarding_requests for insert to authenticated
  with check (id is not null and has_app_role('it_admin', 'it_support', 'hr'));
create policy "onb_update" on onboarding_requests for update to authenticated
  using (has_app_role('it_admin', 'it_support', 'hr')) with check (has_app_role('it_admin', 'it_support', 'hr'));
create policy "onb_delete" on onboarding_requests for delete to authenticated using (is_it_admin());

-- Signed handover certificates (contain signature images): IT admin only.
create policy "handovers_all" on handovers for all to authenticated
  using (is_it_admin()) with check (id is not null and is_it_admin());

grant select, insert, update, delete on public.user_roles, public.settings, public.employees, public.assets, public.software, public.sw_assign, public.maint, public.history, public.tickets, public.onboarding_requests, public.handovers to authenticated;
revoke all on tickets, onboarding_requests, handovers from anon;

-- Realtime (per-table, errors are NOT swallowed)
do $$
declare t text;
begin
  foreach t in array array['tickets', 'onboarding_requests', 'handovers'] loop
    if not exists (select 1 from pg_publication_tables
                   where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

-- =====================================================================
-- 11. INVITE-ONLY SIGN-UP (server side)
-- Nobody can create a login unless the IT admin already invited that
-- email (row in user_roles). The portal's "Invite user" button saves the
-- role first and then creates the account, so the normal flow just works;
-- anyone else trying to sign up with the public anon key is rejected here,
-- no matter what the Supabase dashboard "Allow new users to sign up"
-- switch says.
-- NOTE: users created manually from the Supabase dashboard (Auth > Users
-- > Add / Invite) must be invited in the portal first.
-- =====================================================================
create or replace function enforce_invite_only()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if not exists (select 1 from public.user_roles where email = lower(new.email)) then
    raise exception 'Invite only: % has not been invited by the IT Admin', new.email;
  end if;
  return new;
end;
$$;

do $$
begin
  drop trigger if exists trg_invite_only on auth.users;
  create trigger trg_invite_only before insert on auth.users
    for each row execute function enforce_invite_only();
exception when others then
  raise notice 'Could not create the invite-only trigger on auth.users (%). Turn OFF "Allow new users to sign up" in Supabase Dashboard > Authentication > Providers > Email instead.', sqlerrm;
end $$;
