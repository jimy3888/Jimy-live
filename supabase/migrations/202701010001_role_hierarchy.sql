-- JIMY LIVE role hierarchy v1
-- Roles: main_admin, manager, coin_merchant, super_admin, admin,
-- agency_owner, coin_seller, host, user. Supervisor is retired.

alter table public.app_roles
  add column if not exists appointed_by uuid references auth.users(id) on delete set null;

do $$
declare c record;
begin
  for c in
    select conname from pg_constraint
    where conrelid = 'public.app_roles'::regclass and contype = 'c'
  loop
    execute format('alter table public.app_roles drop constraint %I', c.conname);
  end loop;
end $$;

alter table public.app_roles
  add constraint app_roles_role_check
  check (role in ('main_admin','manager','coin_merchant','super_admin','admin','agency_owner','coin_seller','host','user'));

-- Keep the legacy profile role column in sync when that column exists.
do $$
declare c record;
begin
  if to_regclass('public.profiles') is not null then
    for c in
      select conname from pg_constraint
      where conrelid = 'public.profiles'::regclass and contype = 'c'
        and pg_get_constraintdef(oid) ilike '%role%'
    loop
      execute format('alter table public.profiles drop constraint %I', c.conname);
    end loop;
    if exists (
      select 1 from information_schema.columns
      where table_schema='public' and table_name='profiles' and column_name='role'
    ) then
      alter table public.profiles
        add constraint profiles_role_hierarchy_check
        check (role in ('main_admin','manager','coin_merchant','super_admin','admin','agency_owner','coin_seller','host','user'));
    end if;
  end if;
end $$;

-- Retire old supervisor assignments; they become regular users pending reassignment.
update public.app_roles set role = 'user', appointed_by = null
where role = 'supervisor';

-- Only the Main Admin can appoint Managers and Coin Merchants.
-- Managers appoint Super Admins, Admins and Coin Sellers.
-- Super Admins appoint Admins and Agency Owners.
-- Admins appoint Agency Owners for agencies they provide.
-- Coin Merchants appoint Coin Sellers.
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
  if v_actor is null then
    raise exception 'Login required';
  end if;
  if p_user_id is null or p_user_id = v_actor then
    raise exception 'Invalid target user';
  end if;
  if p_role not in ('manager','coin_merchant','super_admin','admin','agency_owner','coin_seller','host','user') then
    raise exception 'Invalid role';
  end if;

  select role into v_actor_role
  from public.app_roles where user_id = v_actor;

  if v_actor_role = 'main_admin' then
    v_allowed := p_role in ('manager','coin_merchant');
  elsif v_actor_role = 'manager' then
    v_allowed := p_role in ('super_admin','admin','coin_seller');
  elsif v_actor_role = 'super_admin' then
    v_allowed := p_role in ('admin','agency_owner');
  elsif v_actor_role = 'admin' then
    v_allowed := p_role = 'agency_owner';
  elsif v_actor_role = 'coin_merchant' then
    v_allowed := p_role = 'coin_seller';
  end if;

  if not v_allowed then
    raise exception 'You do not have permission to appoint this role';
  end if;

  if not exists (select 1 from auth.users where id = p_user_id) then
    raise exception 'Target account not found. User must register first.';
  end if;

  select role into v_existing_role
  from public.app_roles where user_id = p_user_id;

  if v_existing_role = 'main_admin' then
    raise exception 'Main Admin role cannot be changed';
  end if;

  insert into public.app_roles(user_id, role, appointed_by)
  values (p_user_id, p_role, v_actor)
  on conflict (user_id) do update
    set role = excluded.role, appointed_by = excluded.appointed_by;

  if exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='profiles' and column_name='role'
  ) then
    update public.profiles set role = p_role where id = p_user_id;
  end if;
end;
$$;

revoke all on function public.jimy_assign_role(uuid, text) from public;
grant execute on function public.jimy_assign_role(uuid, text) to authenticated;

-- Managers and Main Admin can inspect wallet balances. Coin Merchants and
-- Coin Sellers are not granted balance visibility by this policy.
drop policy if exists "read own wallet" on public.wallets;
drop policy if exists "read own wallet or management balances" on public.wallets;
create policy "read own wallet or management balances" on public.wallets
for select to authenticated using (
  user_id = (select auth.uid())
  or exists (
    select 1 from public.app_roles r
    where r.user_id = (select auth.uid())
      and r.role in ('main_admin','manager')
  )
);

