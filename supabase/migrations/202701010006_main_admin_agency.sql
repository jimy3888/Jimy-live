-- Allow Main Admin to appoint Agency Owners and create agencies.
create or replace function public.jimy_assign_role(
  p_user_id uuid,
  p_role text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_actor_role text;
  v_existing_role text;
  v_allowed boolean := false;
begin
  if v_actor is null then raise exception 'Login required'; end if;
  if p_user_id is null or p_user_id = v_actor then raise exception 'Invalid target user'; end if;
  if p_role not in ('manager','coin_merchant','super_admin','admin','agency_owner','coin_seller','host','user') then
    raise exception 'Invalid role';
  end if;

  select role into v_actor_role from public.app_roles where user_id = v_actor;
  if v_actor_role = 'main_admin' then
    v_allowed := p_role in ('manager','coin_merchant','agency_owner');
  elsif v_actor_role = 'manager' then
    v_allowed := p_role in ('super_admin','admin','coin_seller');
  elsif v_actor_role = 'super_admin' then
    v_allowed := p_role in ('admin','agency_owner');
  elsif v_actor_role = 'admin' then
    v_allowed := p_role = 'agency_owner';
  elsif v_actor_role = 'coin_merchant' then
    v_allowed := p_role = 'coin_seller';
  end if;

  if not v_allowed then raise exception 'You do not have permission to appoint this role'; end if;
  if not exists (select 1 from auth.users where id = p_user_id) then
    raise exception 'Target account not found. User must register first.';
  end if;
  select role into v_existing_role from public.app_roles where user_id = p_user_id;
  if v_existing_role = 'main_admin' then raise exception 'Main Admin role cannot be changed'; end if;

  insert into public.app_roles(user_id, role, appointed_by)
  values (p_user_id, p_role, v_actor)
  on conflict (user_id) do update set role = excluded.role, appointed_by = excluded.appointed_by;

  if exists (select 1 from information_schema.columns
    where table_schema='public' and table_name='profiles' and column_name='role') then
    update public.profiles set role = p_role where id = p_user_id;
  end if;
end;
$$;

revoke all on function public.jimy_assign_role(uuid,text) from public;
grant execute on function public.jimy_assign_role(uuid,text) to authenticated;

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
  if v_actor_role not in ('main_admin','super_admin','admin') then
    raise exception 'Only Main Admin, Super Admin or Admin can create an agency';
  end if;
  if p_name is null or char_length(trim(p_name)) < 2 or char_length(trim(p_name)) > 60 then
    raise exception 'Agency name must be 2 to 60 characters';
  end if;

  select user_id into v_owner_id from public.user_public_ids where public_id = p_owner_public_id;
  if v_owner_id is null then raise exception 'Agency Owner JIMY ID not found'; end if;
  select role into v_owner_role from public.app_roles where user_id = v_owner_id;
  if v_owner_role <> 'agency_owner' then raise exception 'First appoint this registered user as Agency Owner'; end if;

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

revoke all on function public.jimy_create_agency(text,bigint) from public;
grant execute on function public.jimy_create_agency(text,bigint) to authenticated;

create or replace function public.jimy_my_created_agencies()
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
  where a.created_by = auth.uid()
  order by a.created_at desc;
$$;

revoke all on function public.jimy_my_created_agencies() from public;
grant execute on function public.jimy_my_created_agencies() to authenticated;
