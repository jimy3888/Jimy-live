-- JIMY LIVE role removal permissions.
-- Removed accounts are downgraded to normal Host; account, public ID and wallets remain intact.

create or replace function public.jimy_remove_role_by_public_id(p_public_id bigint)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_actor_role text;
  v_target_id uuid;
  v_target_role text;
  v_target_appointed_by uuid;
  v_allowed boolean := false;
begin
  if v_actor is null then
    raise exception 'Login required';
  end if;

  select role into v_actor_role
  from public.app_roles
  where user_id = v_actor;

  select user_id into v_target_id
  from public.user_public_ids
  where public_id = p_public_id;

  if v_target_id is null then
    raise exception 'JIMY ID not found';
  end if;
  if v_target_id = v_actor then
    raise exception 'You cannot remove your own role';
  end if;

  select role, appointed_by
    into v_target_role, v_target_appointed_by
  from public.app_roles
  where user_id = v_target_id;

  if v_target_role is null then
    raise exception 'This user has no appointed role';
  end if;
  if v_target_role = 'main_admin' then
    raise exception 'Main Admin cannot be removed';
  end if;

  if v_actor_role = 'main_admin' then
    v_allowed := true;
  elsif v_target_appointed_by = v_actor and v_actor_role = 'manager' then
    v_allowed := v_target_role in ('super_admin','admin','coin_seller');
  elsif v_target_appointed_by = v_actor and v_actor_role = 'super_admin' then
    v_allowed := v_target_role in ('admin','agency_owner');
  else
    v_allowed := false;
  end if;

  if not v_allowed then
    raise exception 'You do not have permission to remove this user';
  end if;

  update public.app_roles
  set role = 'host', appointed_by = null
  where user_id = v_target_id;

  if exists (
    select 1 from information_schema.columns
    where table_schema = 'public'
      and table_name = 'profiles'
      and column_name = 'role'
  ) then
    update public.profiles set role = 'host' where id = v_target_id;
  end if;
end;
$$;

revoke all on function public.jimy_remove_role_by_public_id(bigint) from public;
grant execute on function public.jimy_remove_role_by_public_id(bigint) to authenticated;
