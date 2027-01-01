-- Secure role-removal directory for Main Admin, Manager and Super Admin.
create or replace function public.jimy_role_removal_members()
returns table(public_id bigint, role text)
language plpgsql
security definer
stable
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_actor_role text;
begin
  if v_actor is null then
    raise exception 'Login required';
  end if;

  select ar.role into v_actor_role
  from public.app_roles ar
  where ar.user_id = v_actor;

  if v_actor_role not in ('main_admin', 'manager', 'super_admin') then
    raise exception 'You do not have permission to view this list';
  end if;

  return query
  select up.public_id, ar.role
  from public.app_roles ar
  join public.user_public_ids up on up.user_id = ar.user_id
  where
    (v_actor_role = 'main_admin' and ar.role in ('manager', 'super_admin', 'admin'))
    or
    (v_actor_role = 'manager' and ar.appointed_by = v_actor and ar.role in ('super_admin', 'admin', 'coin_seller'))
    or
    (v_actor_role = 'super_admin' and ar.appointed_by = v_actor and ar.role in ('admin', 'agency_owner'))
  order by ar.role, up.public_id;
end;
$$;

revoke all on function public.jimy_role_removal_members() from public;
grant execute on function public.jimy_role_removal_members() to authenticated;
