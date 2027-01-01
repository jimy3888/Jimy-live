-- JIMY LIVE agency backend v1
-- Super Admin/Admin create isolated agencies and assign an already-appointed Agency Owner.
-- Agency Owner can add registered Hosts to their own agency.

create table if not exists public.agencies (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(trim(name)) between 2 and 60),
  created_by uuid not null references auth.users(id) on delete restrict,
  owner_id uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  unique (owner_id)
);

create table if not exists public.agency_members (
  agency_id uuid not null references public.agencies(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  member_role text not null default 'host' check (member_role = 'host'),
  added_by uuid not null references auth.users(id) on delete restrict,
  added_at timestamptz not null default now(),
  primary key (agency_id, user_id)
);

create index if not exists agencies_created_by_idx on public.agencies(created_by);
create index if not exists agency_members_user_id_idx on public.agency_members(user_id);

alter table public.agencies enable row level security;
alter table public.agency_members enable row level security;

drop policy if exists "agency visible to authorized users" on public.agencies;
create policy "agency visible to authorized users"
on public.agencies for select to authenticated
using (
  created_by = auth.uid()
  or owner_id = auth.uid()
  or exists (
    select 1 from public.app_roles r
    where r.user_id = auth.uid() and r.role = 'main_admin'
  )
);

drop policy if exists "agency members visible to authorized users" on public.agency_members;
create policy "agency members visible to authorized users"
on public.agency_members for select to authenticated
using (
  user_id = auth.uid()
  or exists (
    select 1 from public.agencies a
    where a.id = agency_id
      and (a.owner_id = auth.uid() or a.created_by = auth.uid())
  )
  or exists (
    select 1 from public.app_roles r
    where r.user_id = auth.uid() and r.role = 'main_admin'
  )
);

create or replace function public.jimy_create_agency(
  p_name text,
  p_owner_public_id bigint
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_actor_role text;
  v_owner_id uuid;
  v_owner_role text;
  v_agency_id uuid;
begin
  if v_actor is null then raise exception 'Login required'; end if;
  select role into v_actor_role from public.app_roles where user_id = v_actor;
  if v_actor_role not in ('super_admin','admin') then
    raise exception 'Only Super Admin or Admin can create an agency';
  end if;
  if p_name is null or char_length(trim(p_name)) < 2 or char_length(trim(p_name)) > 60 then
    raise exception 'Agency name must be 2 to 60 characters';
  end if;

  select user_id into v_owner_id
  from public.user_public_ids where public_id = p_owner_public_id;
  if v_owner_id is null then raise exception 'Agency Owner JIMY ID not found'; end if;

  select role into v_owner_role from public.app_roles where user_id = v_owner_id;
  if v_owner_role <> 'agency_owner' then
    raise exception 'First appoint this registered user as Agency Owner';
  end if;

  if not exists (
    select 1 from public.app_roles
    where user_id = v_owner_id and appointed_by = v_actor
  ) then
    raise exception 'You can only assign an Agency Owner appointed under your authority';
  end if;

  insert into public.agencies(name, created_by, owner_id)
  values (trim(p_name), v_actor, v_owner_id)
  returning id into v_agency_id;

  return v_agency_id;
end;
$$;

create or replace function public.jimy_my_agency()
returns table (
  agency_id uuid,
  agency_name text,
  agency_owner_id bigint,
  agency_created_at timestamptz,
  agency_creator_role text
)
language sql
security definer
set search_path = ''
as $$
  select a.id, a.name, p.public_id, a.created_at, creator.role
  from public.agencies a
  left join public.user_public_ids p on p.user_id = a.owner_id
  left join public.app_roles creator on creator.user_id = a.created_by
  where a.owner_id = auth.uid()
  order by a.created_at desc
  limit 1;
$$;

create or replace function public.jimy_agency_add_host(p_host_public_id bigint)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_agency_id uuid;
  v_host_id uuid;
  v_host_role text;
begin
  if v_actor is null then raise exception 'Login required'; end if;
  select id into v_agency_id from public.agencies where owner_id = v_actor;
  if v_agency_id is null then raise exception 'You do not own an agency'; end if;

  select user_id into v_host_id
  from public.user_public_ids where public_id = p_host_public_id;
  if v_host_id is null then raise exception 'Host JIMY ID not found'; end if;
  if v_host_id = v_actor then raise exception 'You cannot add yourself as a Host'; end if;

  select role into v_host_role from public.app_roles where user_id = v_host_id;
  if v_host_role not in ('host','user') then
    raise exception 'Only a normal user/Host can be added to this agency';
  end if;

  insert into public.agency_members(agency_id, user_id, member_role, added_by)
  values (v_agency_id, v_host_id, 'host', v_actor)
  on conflict (agency_id, user_id) do nothing;

  insert into public.app_roles(user_id, role, appointed_by)
  values (v_host_id, 'host', v_actor)
  on conflict (user_id) do update set role = 'host', appointed_by = v_actor;

  if exists (select 1 from information_schema.columns
    where table_schema='public' and table_name='profiles' and column_name='role') then
    update public.profiles set role = 'host' where id = v_host_id;
  end if;
end;
$$;

create or replace function public.jimy_my_agency_hosts()
returns table (public_id bigint, member_role text, added_at timestamptz)
language sql
security definer
set search_path = ''
as $$
  select p.public_id, m.member_role, m.added_at
  from public.agency_members m
  join public.agencies a on a.id = m.agency_id
  join public.user_public_ids p on p.user_id = m.user_id
  where a.owner_id = auth.uid()
  order by m.added_at desc;
$$;

revoke all on function public.jimy_create_agency(text,bigint) from public;
revoke all on function public.jimy_my_agency() from public;
revoke all on function public.jimy_agency_add_host(bigint) from public;
revoke all on function public.jimy_my_agency_hosts() from public;
grant execute on function public.jimy_create_agency(text,bigint) to authenticated;
grant execute on function public.jimy_my_agency() to authenticated;
grant execute on function public.jimy_agency_add_host(bigint) to authenticated;
grant execute on function public.jimy_my_agency_hosts() to authenticated;
