-- CourtDesk database setup. Run once in Supabase SQL Editor for the existing Garage project.
create extension if not exists pgcrypto;
create table if not exists public.cd_associations(
 id uuid primary key default gen_random_uuid(), name text not null, location text,
 owner_id uuid not null references auth.users(id) on delete cascade,
 created_at timestamptz not null default now()
);
create unique index if not exists cd_one_workspace_per_owner on public.cd_associations(owner_id);
create or replace function public.cd_my_association() returns jsonb
language sql stable security definer set search_path=public as $$
 select to_jsonb(a) from public.cd_associations a where a.owner_id=auth.uid() limit 1;
$$;
create or replace function public.cd_create_association(p_name text,p_location text default null) returns jsonb
language plpgsql security definer set search_path=public as $$
declare a public.cd_associations;
begin
 if auth.uid() is null then raise exception 'Sign in first'; end if;
 select * into a from public.cd_associations where owner_id=auth.uid();
 if found then return to_jsonb(a); end if;
 insert into public.cd_associations(name,location,owner_id) values(trim(p_name),nullif(trim(p_location),''),auth.uid()) returning * into a;
 return to_jsonb(a);
end $$;
create or replace function public.cd_is_owner(p_association uuid) returns boolean
language sql stable security definer set search_path=public as $$
 select exists(select 1 from public.cd_associations where id=p_association and owner_id=auth.uid());
$$;
create table if not exists public.cd_members(
 id uuid primary key default gen_random_uuid(), association_id uuid not null references public.cd_associations(id) on delete cascade,
 member_no text generated always as ('HC-'||upper(substr(replace(id::text,'-',''),1,8))) stored,
 full_name text not null, house_plot text, phone text, email text, status text not null default 'Active' check(status in('Active','Inactive')),
 notes text, created_at timestamptz not null default now()
);
create table if not exists public.cd_payments(
 id uuid primary key default gen_random_uuid(), association_id uuid not null references public.cd_associations(id) on delete cascade,
 member_id uuid references public.cd_members(id) on delete set null, member_name text, receipt_no text not null,
 purpose text not null default 'Contribution', amount numeric(12,2) not null check(amount>0), paid_at date not null default current_date,
 method text not null default 'Cash', reference text, notes text, created_at timestamptz not null default now(),
 unique(association_id,receipt_no)
);
create table if not exists public.cd_expenses(
 id uuid primary key default gen_random_uuid(), association_id uuid not null references public.cd_associations(id) on delete cascade,
 description text not null, category text, amount numeric(12,2) not null check(amount>0), spent_at date not null default current_date,
 payee text, method text, reference text, created_at timestamptz not null default now()
);
create table if not exists public.cd_meetings(
 id uuid primary key default gen_random_uuid(), association_id uuid not null references public.cd_associations(id) on delete cascade,
 title text not null, meeting_date date not null default current_date, venue text, notes text, created_at timestamptz not null default now()
);
create table if not exists public.cd_correspondence(
 id uuid primary key default gen_random_uuid(), association_id uuid not null references public.cd_associations(id) on delete cascade,
 direction text not null check(direction in('Incoming','Outgoing')), record_date date not null default current_date,
 party text, subject text not null, description text, status text not null default 'Open', created_at timestamptz not null default now()
);
alter table public.cd_associations enable row level security;
alter table public.cd_members enable row level security;
alter table public.cd_payments enable row level security;
alter table public.cd_expenses enable row level security;
alter table public.cd_meetings enable row level security;
alter table public.cd_correspondence enable row level security;
drop policy if exists cd_association_owner_select on public.cd_associations;
create policy cd_association_owner_select on public.cd_associations for select to authenticated using(owner_id=auth.uid());
drop policy if exists cd_members_owner_all on public.cd_members;
create policy cd_members_owner_all on public.cd_members for all to authenticated using(public.cd_is_owner(association_id)) with check(public.cd_is_owner(association_id));
drop policy if exists cd_payments_owner_all on public.cd_payments;
create policy cd_payments_owner_all on public.cd_payments for all to authenticated using(public.cd_is_owner(association_id)) with check(public.cd_is_owner(association_id));
drop policy if exists cd_expenses_owner_all on public.cd_expenses;
create policy cd_expenses_owner_all on public.cd_expenses for all to authenticated using(public.cd_is_owner(association_id)) with check(public.cd_is_owner(association_id));
drop policy if exists cd_meetings_owner_all on public.cd_meetings;
create policy cd_meetings_owner_all on public.cd_meetings for all to authenticated using(public.cd_is_owner(association_id)) with check(public.cd_is_owner(association_id));
drop policy if exists cd_correspondence_owner_all on public.cd_correspondence;
create policy cd_correspondence_owner_all on public.cd_correspondence for all to authenticated using(public.cd_is_owner(association_id)) with check(public.cd_is_owner(association_id));
grant usage on schema public to authenticated;
grant select on public.cd_associations to authenticated;
grant select,insert,update,delete on public.cd_members,public.cd_payments,public.cd_expenses,public.cd_meetings,public.cd_correspondence to authenticated;
revoke all on function public.cd_my_association() from public, anon;
revoke all on function public.cd_create_association(text,text) from public, anon;
revoke all on function public.cd_is_owner(uuid) from public, anon;
grant execute on function public.cd_my_association() to authenticated;
grant execute on function public.cd_is_owner(uuid) to authenticated;
grant execute on function public.cd_create_association(text,text) to authenticated;
