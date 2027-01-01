-- JIMY LIVE public numeric IDs, starting at 200000.
-- UUIDs remain internal database/auth keys.
create sequence if not exists public.jimy_public_id_seq start with 200000 increment by 1 minvalue 200000 maxvalue 999999;

create table if not exists public.user_public_ids (
  user_id uuid primary key references auth.users(id) on delete cascade,
  public_id bigint not null unique
    default nextval('public.jimy_public_id_seq')
    check (public_id between 200000 and 999999),
  created_at timestamptz not null default now()
);

alter table public.user_public_ids enable row level security;
drop policy if exists "read own public id" on public.user_public_ids;
create policy "read own public id" on public.user_public_ids
for select to authenticated using (user_id = (select auth.uid()));

-- Give existing accounts IDs in creation order.
insert into public.user_public_ids(user_id, public_id)
select id, 199999 + row_number() over (order by created_at, id)
from auth.users
on conflict (user_id) do nothing;

select setval(
  'public.jimy_public_id_seq',
  greatest(199999, coalesce((select max(public_id) from public.user_public_ids), 199999)),
  true
);

create or replace function public.jimy_assign_public_id()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.user_public_ids(user_id)
  values (new.id)
  on conflict (user_id) do nothing;
  return new;
end;
$$;

drop trigger if exists jimy_assign_public_id_after_signup on auth.users;
create trigger jimy_assign_public_id_after_signup
after insert on auth.users
for each row execute function public.jimy_assign_public_id();

create or replace function public.jimy_my_public_id()
returns bigint
language sql
security definer
stable
set search_path = ''
as $$
  select public_id from public.user_public_ids where user_id = auth.uid();
$$;
revoke all on function public.jimy_my_public_id() from public;
grant execute on function public.jimy_my_public_id() to authenticated;

create or replace function public.jimy_assign_role_by_public_id(
  p_public_id bigint,
  p_role text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid;
begin
  select user_id into v_user_id
  from public.user_public_ids
  where public_id = p_public_id;

  if v_user_id is null then
    raise exception 'JIMY ID not found';
  end if;

  perform public.jimy_assign_role(v_user_id, p_role);
end;
$$;
revoke all on function public.jimy_assign_role_by_public_id(bigint, text) from public;
grant execute on function public.jimy_assign_role_by_public_id(bigint, text) to authenticated;

create or replace function public.jimy_visible_wallets()
returns table(public_id bigint, coins bigint, diamonds bigint)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_role text;
begin
  select role into v_role from public.app_roles where user_id = auth.uid();

  if v_role = 'main_admin' then
    return query
      select ids.public_id, w.coins, w.diamonds
      from public.wallets w
      join public.user_public_ids ids on ids.user_id = w.user_id
      order by w.coins desc;
  elsif v_role = 'manager' then
    return query
      with recursive team(user_id) as (
        select r.user_id from public.app_roles r where r.appointed_by = auth.uid()
        union
        select child.user_id
        from public.app_roles child
        join team parent on child.appointed_by = parent.user_id
      )
      select ids.public_id, w.coins, w.diamonds
      from public.wallets w
      join team t on t.user_id = w.user_id
      join public.user_public_ids ids on ids.user_id = w.user_id
      order by w.coins desc;
  else
    raise exception 'You do not have permission to view wallet balances';
  end if;
end;
$$;
revoke all on function public.jimy_visible_wallets() from public;
grant execute on function public.jimy_visible_wallets() to authenticated;
