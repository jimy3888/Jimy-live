-- Give every agency a unique, human-friendly 5-digit UID.
create or replace function public.jimy_generate_agency_uid()
returns integer
language plpgsql
volatile
set search_path = ''
as $$
declare
  v_uid integer;
begin
  loop
    v_uid := 10000 + floor(random() * 90000)::integer;
    if not exists (select 1 from public.agencies where agency_uid = v_uid) then
      return v_uid;
    end if;
  end loop;
end;
$$;

alter table public.agencies add column if not exists agency_uid integer;
update public.agencies a
set agency_uid = public.jimy_generate_agency_uid()
where agency_uid is null;
alter table public.agencies alter column agency_uid set default public.jimy_generate_agency_uid();
alter table public.agencies alter column agency_uid set not null;
create unique index if not exists agencies_agency_uid_unique on public.agencies(agency_uid);
alter table public.agencies add constraint agencies_agency_uid_5_digits
  check (agency_uid between 10000 and 99999);

drop function if exists public.jimy_my_agency();
create function public.jimy_my_agency()
returns table (
  agency_id uuid,
  agency_name text,
  agency_owner_id bigint,
  agency_created_at timestamptz,
  agency_creator_role text,
  logo_url text,
  host_count bigint,
  agency_uid integer
)
language sql
security definer
set search_path = ''
as $$
  select a.id, a.name, p.public_id, a.created_at, creator.role, a.logo_url,
    (select count(*) from public.agency_members m where m.agency_id = a.id),
    a.agency_uid
  from public.agencies a
  left join public.user_public_ids p on p.user_id = a.owner_id
  left join public.app_roles creator on creator.user_id = a.created_by
  where a.owner_id = auth.uid()
  order by a.created_at desc
  limit 1;
$$;

drop function if exists public.jimy_my_created_agencies();
create function public.jimy_my_created_agencies()
returns table (
  agency_id uuid,
  agency_name text,
  agency_owner_id bigint,
  agency_created_at timestamptz,
  agency_creator_role text,
  agency_uid integer
)
language sql
security definer
set search_path = ''
as $$
  select a.id, a.name, p.public_id, a.created_at, creator.role, a.agency_uid
  from public.agencies a
  left join public.user_public_ids p on p.user_id = a.owner_id
  left join public.app_roles creator on creator.user_id = a.created_by
  where a.created_by = auth.uid()
  order by a.created_at desc;
$$;

drop function if exists public.jimy_super_admin_all_agencies();
create function public.jimy_super_admin_all_agencies()
returns table (
  agency_id uuid,
  agency_name text,
  agency_owner_id bigint,
  agency_created_at timestamptz,
  agency_creator_role text,
  agency_uid integer
)
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (
    select 1 from public.app_roles
    where user_id = auth.uid() and role = 'super_admin'
  ) then
    raise exception 'Only Super Admin can view all agencies';
  end if;

  return query
  select a.id, a.name, p.public_id, a.created_at, creator.role, a.agency_uid
  from public.agencies a
  left join public.user_public_ids p on p.user_id = a.owner_id
  left join public.app_roles creator on creator.user_id = a.created_by
  order by a.created_at desc;
end;
$$;

revoke all on function public.jimy_generate_agency_uid() from public;
revoke all on function public.jimy_my_agency() from public;
revoke all on function public.jimy_my_created_agencies() from public;
revoke all on function public.jimy_super_admin_all_agencies() from public;
grant execute on function public.jimy_my_agency() to authenticated;
grant execute on function public.jimy_my_created_agencies() to authenticated;
grant execute on function public.jimy_super_admin_all_agencies() to authenticated;
