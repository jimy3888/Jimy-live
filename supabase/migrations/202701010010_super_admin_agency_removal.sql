-- Super Admin can view and remove any user's agency.
create or replace function public.jimy_super_admin_all_agencies()
returns table (
  agency_id uuid,
  agency_name text,
  agency_owner_id bigint,
  agency_created_at timestamptz,
  agency_creator_role text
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
  select a.id, a.name, p.public_id, a.created_at, creator.role
  from public.agencies a
  left join public.user_public_ids p on p.user_id = a.owner_id
  left join public.app_roles creator on creator.user_id = a.created_by
  order by a.created_at desc;
end;
$$;

create or replace function public.jimy_super_admin_remove_agency(p_agency_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_owner_id uuid;
begin
  if auth.uid() is null then
    raise exception 'Login required';
  end if;

  if not exists (
    select 1 from public.app_roles
    where user_id = auth.uid() and role = 'super_admin'
  ) then
    raise exception 'Only Super Admin can remove an agency';
  end if;

  select owner_id into v_owner_id
  from public.agencies
  where id = p_agency_id
  for update;

  if v_owner_id is null then
    raise exception 'Agency not found';
  end if;

  delete from public.agencies where id = p_agency_id;

  update public.app_roles
  set role = 'host', appointed_by = null
  where user_id = v_owner_id and role = 'agency_owner';

  if exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'profiles' and column_name = 'role'
  ) then
    update public.profiles
    set role = 'host'
    where id = v_owner_id
      and exists (
        select 1 from public.app_roles r
        where r.user_id = v_owner_id and r.role = 'host'
      );
  end if;
end;
$$;

revoke all on function public.jimy_super_admin_all_agencies() from public;
revoke all on function public.jimy_super_admin_remove_agency(uuid) from public;
grant execute on function public.jimy_super_admin_all_agencies() to authenticated;
grant execute on function public.jimy_super_admin_remove_agency(uuid) to authenticated;
