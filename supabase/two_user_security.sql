-- CourtDesk customer privacy migration.
-- Run in the existing Garage Operations Supabase project.
-- IMPORTANT:
--   * Every account can access ONLY workspaces it owns.
--   * Kim's Houston Court workspace and records remain owned by Kim.
--   * The developer account cannot read Kim's records through the app/API.
--   * No workspace, member, payment, or expense records are moved or deleted.
--   * Do not add the developer to Kim's workspace.

begin;

-- Add Kenyan membership fields without changing existing member records.
alter table public.cd_members
  add column if not exists national_id text,
  add column if not exists date_joined date not null default current_date,
  add column if not exists registration_fee numeric(12,2) not null default 0,
  add column if not exists registration_fee_paid boolean not null default false,
  add column if not exists monthly_contribution numeric(12,2) not null default 0;

-- Keep the app's supported member status values.
alter table public.cd_members
  drop constraint if exists cd_members_status_check;

alter table public.cd_members
  add constraint cd_members_status_check
  check (status in ('Active','Pending','Suspended','Inactive'));

-- Owner check: the signed-in user must own the workspace.
-- This deliberately does NOT consult an allowlist or shared-access table.
create or replace function public.cd_is_owner(p_association uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
    from public.cd_associations a
    where a.id = p_association
      and a.owner_id = auth.uid()
  );
$$;

-- Return only the current user's own workspace.
create or replace function public.cd_my_association()
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select to_jsonb(a)
  from public.cd_associations a
  where a.owner_id = auth.uid()
  order by a.created_at
  limit 1;
$$;

-- Create a workspace only for the signed-in user; never share it with another account.
create or replace function public.cd_create_association(
  p_name text,
  p_location text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  a public.cd_associations;
begin
  if auth.uid() is null then
    raise exception 'Sign in first';
  end if;

  select * into a
  from public.cd_associations
  where owner_id = auth.uid()
  limit 1;

  if found then
    return to_jsonb(a);
  end if;

  insert into public.cd_associations(name, location, owner_id)
  values (trim(p_name), nullif(trim(p_location), ''), auth.uid())
  returning * into a;

  return to_jsonb(a);
end;
$$;

-- Remove every existing policy on CourtDesk tables. PostgreSQL combines
-- permissive policies with OR, so old policies must not remain in place.
do $$
declare
  p record;
begin
  for p in
    select schemaname, tablename, policyname
    from pg_policies
    where schemaname = 'public'
      and tablename in (
        'cd_associations',
        'cd_members',
        'cd_payments',
        'cd_expenses',
        'cd_meetings',
        'cd_correspondence'
      )
  loop
    execute format(
      'drop policy if exists %I on %I.%I',
      p.policyname,
      p.schemaname,
      p.tablename
    );
  end loop;
end;
$$;

-- Re-enable row-level security on every customer-data table.
alter table public.cd_associations enable row level security;
alter table public.cd_members enable row level security;
alter table public.cd_payments enable row level security;
alter table public.cd_expenses enable row level security;
alter table public.cd_meetings enable row level security;
alter table public.cd_correspondence enable row level security;

-- Each user sees only their own workspace.
create policy cd_associations_owner_select
on public.cd_associations
for select to authenticated
using (owner_id = auth.uid());

create policy cd_members_owner_all
on public.cd_members
for all to authenticated
using (public.cd_is_owner(association_id))
with check (public.cd_is_owner(association_id));

create policy cd_payments_owner_all
on public.cd_payments
for all to authenticated
using (public.cd_is_owner(association_id))
with check (public.cd_is_owner(association_id));

create policy cd_expenses_owner_all
on public.cd_expenses
for all to authenticated
using (public.cd_is_owner(association_id))
with check (public.cd_is_owner(association_id));

create policy cd_meetings_owner_all
on public.cd_meetings
for all to authenticated
using (public.cd_is_owner(association_id))
with check (public.cd_is_owner(association_id));

create policy cd_correspondence_owner_all
on public.cd_correspondence
for all to authenticated
using (public.cd_is_owner(association_id))
with check (public.cd_is_owner(association_id));

-- Anonymous visitors receive no access to customer records.
revoke all on public.cd_associations,
  public.cd_members,
  public.cd_payments,
  public.cd_expenses,
  public.cd_meetings,
  public.cd_correspondence
from anon;

grant usage on schema public to authenticated;
grant select on public.cd_associations to authenticated;
grant select, insert, update, delete
on public.cd_members,
   public.cd_payments,
   public.cd_expenses,
   public.cd_meetings,
   public.cd_correspondence
to authenticated;

-- Only signed-in users may call these app functions.
revoke all on function public.cd_is_owner(uuid) from public, anon;
revoke all on function public.cd_my_association() from public, anon;
revoke all on function public.cd_create_association(text,text) from public, anon;

grant execute on function public.cd_is_owner(uuid) to authenticated;
grant execute on function public.cd_my_association() to authenticated;
grant execute on function public.cd_create_association(text,text) to authenticated;

commit;
