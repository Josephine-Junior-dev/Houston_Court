-- CourtDesk: two-account access and private Kenyan membership fields.
-- Run this AFTER supabase/schema.sql in the existing Garage Operations project.
-- Existing CourtDesk records and auth users are preserved.

begin;

create table if not exists public.cd_authorized_users (
  user_id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null,
  access_role text not null check (access_role in ('developer','court_admin')),
  created_at timestamptz not null default now()
);
alter table public.cd_authorized_users enable row level security;
revoke all on public.cd_authorized_users from anon, authenticated;

-- Replace these two placeholder UUIDs privately in the SQL Editor before running.
-- testhustle@gmail.com is the developer; houstoncourt@gmail.com is the court admin.
do $
declare
  testhustle_id   uuid := '00000000-0000-0000-0000-000000000001';
  houstoncourt_id uuid := '00000000-0000-0000-0000-000000000002';
begin
  if not exists (select 1 from auth.users where id = testhustle_id) then
    raise exception 'Replace josephine_id with Josephine exact Auth user UUID before running this migration.';
  end if;
  if not exists (select 1 from auth.users where id = houstoncourt_id) then
    raise exception 'Replace kim_id with Kim exact Auth user UUID before running this migration.';
  end if;

  insert into public.cd_authorized_users(user_id, display_name, access_role)
  values
    (testhustle_id, 'TestHustle', 'developer'),
    (houstoncourt_id, 'Houston Court', 'court_admin')
  on conflict (user_id) do update
  set display_name = excluded.display_name,
      access_role = excluded.access_role;
end $$;

create table if not exists public.cd_workspace_access (
  association_id uuid not null references public.cd_associations(id) on delete cascade,
  user_id uuid not null references public.cd_authorized_users(user_id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (association_id, user_id)
);
alter table public.cd_workspace_access enable row level security;
revoke all on public.cd_workspace_access from anon, authenticated;

-- Preserve the existing workspace and its records.
-- CourtDesk has one workspace in this schema. If its owner was the previous
-- account, transfer the owner_id to the new developer account before applying RLS.
do $
declare
  testhustle_id uuid;
  workspace_count integer;
begin
  select user_id into testhustle_id
  from public.cd_authorized_users
  where access_role = 'developer';

  select count(*) into workspace_count from public.cd_associations;
  if workspace_count > 1 then
    raise exception 'More than one CourtDesk workspace exists. Stop and review before migrating ownership.';
  end if;

  if workspace_count = 1 then
    update public.cd_associations
    set owner_id = testhustle_id
    where owner_id <> testhustle_id;
  end if;
end $;

-- Link the existing workspace owned by Josephine to both authorised users.
insert into public.cd_workspace_access(association_id, user_id)
select a.id, allowed.user_id
from public.cd_associations a
join public.cd_authorized_users owner_user
  on owner_user.user_id = a.owner_id
 and owner_user.access_role = 'developer'
cross join public.cd_authorized_users allowed
on conflict do nothing;

-- Add Kenyan membership registration fields without deleting existing member rows.
alter table public.cd_members
  add column if not exists national_id text,
  add column if not exists date_joined date not null default current_date,
  add column if not exists registration_fee numeric(12,2) not null default 0,
  add column if not exists registration_fee_paid boolean not null default false,
  add column if not exists monthly_contribution numeric(12,2) not null default 0;

alter table public.cd_members drop constraint if exists cd_members_status_check;
alter table public.cd_members
  add constraint cd_members_status_check
  check (status in ('Active','Pending','Suspended','Inactive'));

create or replace function public.cd_is_authorized_user()
returns boolean
language sql stable security definer
set search_path = public, pg_temp
as $$
  select exists (select 1 from public.cd_authorized_users where user_id = auth.uid());
$$;

-- Keep the legacy function name for compatibility with existing RLS policies.
create or replace function public.cd_is_owner(p_association uuid)
returns boolean
language sql stable security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.cd_workspace_access
    where association_id = p_association and user_id = auth.uid()
  );
$$;

create or replace function public.cd_my_association()
returns jsonb
language sql stable security definer
set search_path = public, pg_temp
as $$
  select to_jsonb(a)
  from public.cd_associations a
  join public.cd_workspace_access wa on wa.association_id = a.id
  where wa.user_id = auth.uid()
  order by a.created_at
  limit 1;
$$;

create or replace function public.cd_create_association(p_name text, p_location text default null)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare a public.cd_associations;
begin
  if not exists (
    select 1 from public.cd_authorized_users
    where user_id = auth.uid() and access_role = 'developer'
  ) then
    raise exception 'Only the CourtDesk developer can create the workspace';
  end if;

  select ca.* into a
  from public.cd_associations ca
  join public.cd_workspace_access wa on wa.association_id = ca.id
  where wa.user_id = auth.uid()
  order by ca.created_at
  limit 1;

  if found then return to_jsonb(a); end if;

  insert into public.cd_associations(name, location, owner_id)
  values (trim(p_name), nullif(trim(p_location), ''), auth.uid())
  returning * into a;

  insert into public.cd_workspace_access(association_id, user_id)
  select a.id, user_id from public.cd_authorized_users
  on conflict do nothing;

  return to_jsonb(a);
end;
$$;

drop policy if exists cd_association_owner_select on public.cd_associations;
drop policy if exists cd_members_owner_all on public.cd_members;
drop policy if exists cd_payments_owner_all on public.cd_payments;
drop policy if exists cd_expenses_owner_all on public.cd_expenses;
drop policy if exists cd_meetings_owner_all on public.cd_meetings;
drop policy if exists cd_correspondence_owner_all on public.cd_correspondence;

drop policy if exists cd_association_two_user_select on public.cd_associations;
drop policy if exists cd_members_two_user_all on public.cd_members;
drop policy if exists cd_payments_two_user_all on public.cd_payments;
drop policy if exists cd_expenses_two_user_all on public.cd_expenses;
drop policy if exists cd_meetings_two_user_all on public.cd_meetings;
drop policy if exists cd_correspondence_two_user_all on public.cd_correspondence;

-- Remove any older or accidental permissive policies on CourtDesk tables.
-- PostgreSQL combines permissive policies with OR, so leaving an old broad policy
-- could accidentally grant access beyond the two-user allowlist.
do $$
declare p record;
begin
  for p in
    select schemaname, tablename, policyname
    from pg_policies
    where schemaname = 'public'
      and tablename in (
        'cd_associations','cd_members','cd_payments',
        'cd_expenses','cd_meetings','cd_correspondence'
      )
  loop
    execute format('drop policy if exists %I on %I.%I',
      p.policyname, p.schemaname, p.tablename);
  end loop;
end $$;

create policy cd_association_two_user_select
on public.cd_associations for select to authenticated
using (public.cd_is_owner(id));

create policy cd_members_two_user_all
on public.cd_members for all to authenticated
using (public.cd_is_owner(association_id))
with check (public.cd_is_owner(association_id));

create policy cd_payments_two_user_all
on public.cd_payments for all to authenticated
using (public.cd_is_owner(association_id))
with check (public.cd_is_owner(association_id));

create policy cd_expenses_two_user_all
on public.cd_expenses for all to authenticated
using (public.cd_is_owner(association_id))
with check (public.cd_is_owner(association_id));

create policy cd_meetings_two_user_all
on public.cd_meetings for all to authenticated
using (public.cd_is_owner(association_id))
with check (public.cd_is_owner(association_id));

create policy cd_correspondence_two_user_all
on public.cd_correspondence for all to authenticated
using (public.cd_is_owner(association_id))
with check (public.cd_is_owner(association_id));

-- Reassert RLS and least-privilege table grants for the CourtDesk tables.
alter table public.cd_associations enable row level security;
alter table public.cd_members enable row level security;
alter table public.cd_payments enable row level security;
alter table public.cd_expenses enable row level security;
alter table public.cd_meetings enable row level security;
alter table public.cd_correspondence enable row level security;

revoke all on public.cd_associations, public.cd_members, public.cd_payments,
  public.cd_expenses, public.cd_meetings, public.cd_correspondence from anon;
grant usage on schema public to authenticated;
grant select on public.cd_associations to authenticated;
grant select, insert, update, delete on public.cd_members, public.cd_payments,
  public.cd_expenses, public.cd_meetings, public.cd_correspondence to authenticated;

revoke all on function public.cd_is_authorized_user() from public, anon;
revoke all on function public.cd_my_association() from public, anon;
revoke all on function public.cd_create_association(text,text) from public, anon;
revoke all on function public.cd_is_owner(uuid) from public, anon;
grant execute on function public.cd_is_authorized_user() to authenticated;
grant execute on function public.cd_my_association() to authenticated;
grant execute on function public.cd_create_association(text,text) to authenticated;
grant execute on function public.cd_is_owner(uuid) to authenticated;

commit;
