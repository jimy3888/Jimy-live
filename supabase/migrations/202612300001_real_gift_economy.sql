-- JIMY LIVE real gift economy (Phase 1)
-- Run this file in Supabase SQL Editor as the project owner.
-- Before real use, assign the single Main Admin in app_roles (instructions below).

create table if not exists public.app_roles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  role text not null check (role in ('main_admin','supervisor','admin','agency_owner','host','user')),
  created_at timestamptz not null default now()
);

create unique index if not exists one_jimy_main_admin
  on public.app_roles ((role)) where role = 'main_admin';

create table if not exists public.wallets (
  user_id uuid primary key references auth.users(id) on delete cascade,
  coins bigint not null default 0 check (coins >= 0),
  diamonds bigint not null default 0 check (diamonds >= 0),
  updated_at timestamptz not null default now()
);

create table if not exists public.gift_catalog (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  emoji text not null default '🎁',
  coin_price bigint not null check (coin_price > 0),
  is_lucky boolean not null default false,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.gift_transactions (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null,
  sender_id uuid not null references auth.users(id),
  receiver_id uuid not null references auth.users(id),
  gift_id uuid references public.gift_catalog(id),
  gift_name text not null,
  is_lucky boolean not null,
  coin_price bigint not null check (coin_price > 0),
  host_diamonds bigint not null check (host_diamonds >= 0),
  admin_diamonds bigint not null check (admin_diamonds >= 0),
  created_at timestamptz not null default now(),
  check (sender_id <> receiver_id),
  check (host_diamonds + admin_diamonds = coin_price)
);

create index if not exists gift_transactions_room_idx
  on public.gift_transactions(room_id, created_at desc);
create index if not exists gift_transactions_receiver_idx
  on public.gift_transactions(receiver_id, room_id);

create or replace function public.jimy_create_wallet()
returns trigger language plpgsql security definer
set search_path = ''
as $$
begin
  insert into public.wallets(user_id) values (new.id)
  on conflict (user_id) do nothing;
  return new;
end;
$$;

drop trigger if exists jimy_auth_user_wallet on auth.users;
create trigger jimy_auth_user_wallet
after insert on auth.users
for each row execute function public.jimy_create_wallet();

insert into public.wallets(user_id)
select id from auth.users
on conflict (user_id) do nothing;

alter table public.app_roles enable row level security;
alter table public.wallets enable row level security;
alter table public.gift_catalog enable row level security;
alter table public.gift_transactions enable row level security;

drop policy if exists "read own role" on public.app_roles;
create policy "read own role" on public.app_roles
for select to authenticated using (user_id = (select auth.uid()));

drop policy if exists "read own wallet" on public.wallets;
create policy "read own wallet" on public.wallets
for select to authenticated using (user_id = (select auth.uid()));

drop policy if exists "read active gifts" on public.gift_catalog;
create policy "read active gifts" on public.gift_catalog
for select to authenticated using (
  is_active or exists (
    select 1 from public.app_roles r
    where r.user_id = (select auth.uid()) and r.role = 'main_admin'
  )
);

drop policy if exists "main admin inserts gifts" on public.gift_catalog;
create policy "main admin inserts gifts" on public.gift_catalog
for insert to authenticated with check (exists (
  select 1 from public.app_roles r
  where r.user_id = (select auth.uid()) and r.role = 'main_admin'
));

drop policy if exists "main admin updates gifts" on public.gift_catalog;
create policy "main admin updates gifts" on public.gift_catalog
for update to authenticated using (exists (
  select 1 from public.app_roles r
  where r.user_id = (select auth.uid()) and r.role = 'main_admin'
)) with check (exists (
  select 1 from public.app_roles r
  where r.user_id = (select auth.uid()) and r.role = 'main_admin'
));

drop policy if exists "main admin deletes gifts" on public.gift_catalog;
create policy "main admin deletes gifts" on public.gift_catalog
for delete to authenticated using (exists (
  select 1 from public.app_roles r
  where r.user_id = (select auth.uid()) and r.role = 'main_admin'
));

drop policy if exists "read gift transactions involved" on public.gift_transactions;
create policy "read gift transactions involved" on public.gift_transactions
for select to authenticated using (
  sender_id = (select auth.uid())
  or receiver_id = (select auth.uid())
  or exists (
    select 1 from public.app_roles r
    where r.user_id = (select auth.uid()) and r.role = 'main_admin'
  )
);

create or replace function public.jimy_send_gift(
  p_room_id uuid,
  p_receiver_id uuid,
  p_gift_id uuid
)
returns table (
  transaction_id uuid,
  coins_spent bigint,
  host_diamonds_earned bigint,
  main_admin_diamonds_earned bigint,
  lucky_gift boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_sender uuid := auth.uid();
  v_admin uuid;
  v_gift public.gift_catalog%rowtype;
  v_host_diamonds bigint;
  v_admin_diamonds bigint;
  v_tx uuid;
begin
  if v_sender is null then
    raise exception 'You must be logged in to send a gift';
  end if;
  if p_receiver_id is null or p_receiver_id = v_sender then
    raise exception 'Invalid gift receiver';
  end if;

  select * into v_gift
  from public.gift_catalog
  where id = p_gift_id and is_active = true;
  if not found then
    raise exception 'Gift is unavailable';
  end if;

  if v_gift.is_lucky then
    select user_id into v_admin
    from public.app_roles where role = 'main_admin';
    if v_admin is null then
      raise exception 'Main Admin is not configured yet';
    end if;
    v_host_diamonds := floor(v_gift.coin_price::numeric * 0.10)::bigint;
    v_admin_diamonds := v_gift.coin_price - v_host_diamonds;
  else
    v_host_diamonds := v_gift.coin_price;
    v_admin_diamonds := 0;
  end if;

  insert into public.wallets(user_id) values (v_sender), (p_receiver_id)
  on conflict (user_id) do nothing;
  if v_admin is not null then
    insert into public.wallets(user_id) values (v_admin)
    on conflict (user_id) do nothing;
  end if;

  update public.wallets
  set coins = coins - v_gift.coin_price, updated_at = now()
  where user_id = v_sender and coins >= v_gift.coin_price;
  if not found then
    raise exception 'Not enough coins';
  end if;

  update public.wallets
  set diamonds = diamonds + v_host_diamonds, updated_at = now()
  where user_id = p_receiver_id;

  if v_admin_diamonds > 0 then
    update public.wallets
    set diamonds = diamonds + v_admin_diamonds, updated_at = now()
    where user_id = v_admin;
  end if;

  insert into public.gift_transactions(
    room_id, sender_id, receiver_id, gift_id, gift_name, is_lucky,
    coin_price, host_diamonds, admin_diamonds
  ) values (
    p_room_id, v_sender, p_receiver_id, v_gift.id, v_gift.name, v_gift.is_lucky,
    v_gift.coin_price, v_host_diamonds, v_admin_diamonds
  ) returning id into v_tx;

  return query select v_tx, v_gift.coin_price, v_host_diamonds,
    v_admin_diamonds, v_gift.is_lucky;
end;
$$;

revoke all on function public.jimy_send_gift(uuid, uuid, uuid) from public;
grant execute on function public.jimy_send_gift(uuid, uuid, uuid) to authenticated;

create or replace view public.jimy_room_gift_totals
with (security_invoker = true) as
select room_id, coalesce(sum(coin_price), 0)::bigint as total_gift_coins,
       coalesce(sum(host_diamonds), 0)::bigint as total_host_diamonds,
       count(*)::bigint as gift_count
from public.gift_transactions
group by room_id;

create or replace view public.jimy_room_member_gift_totals
with (security_invoker = true) as
select room_id, receiver_id, coalesce(sum(coin_price), 0)::bigint as received_gift_coins,
       coalesce(sum(host_diamonds), 0)::bigint as received_diamonds
from public.gift_transactions
group by room_id, receiver_id;

grant select on public.jimy_room_gift_totals to authenticated;
grant select on public.jimy_room_member_gift_totals to authenticated;

-- After running this migration, add the one Main Admin using the Auth user's UUID:
-- insert into public.app_roles(user_id, role)
-- values ('YOUR_AUTH_USER_UUID', 'main_admin');
--
-- Gift examples (prices can be edited later by Main Admin):
-- insert into public.gift_catalog(name, emoji, coin_price, is_lucky)
-- values ('Rose', '🌹', 10, false), ('Lucky Box', '🎁', 20, true);
