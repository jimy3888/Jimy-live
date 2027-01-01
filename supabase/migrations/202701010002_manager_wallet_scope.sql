-- Restrict Manager wallet visibility to their own appointed team tree.
-- Main Admin retains platform-wide wallet visibility.
create or replace function public.jimy_manager_wallets()
returns table(user_id uuid, coins bigint, diamonds bigint)
language sql
security definer
set search_path = ''
as $$
  with recursive team(user_id) as (
    select r.user_id
    from public.app_roles r
    where r.appointed_by = auth.uid()
    union
    select child.user_id
    from public.app_roles child
    join team parent on child.appointed_by = parent.user_id
  )
  select w.user_id, w.coins, w.diamonds
  from public.wallets w
  join team t on t.user_id = w.user_id
  order by w.coins desc;
$$;

revoke all on function public.jimy_manager_wallets() from public;
grant execute on function public.jimy_manager_wallets() to authenticated;

drop policy if exists "read own wallet or management balances" on public.wallets;
create policy "read own wallet or main admin balances" on public.wallets
for select to authenticated using (
  user_id = (select auth.uid())
  or exists (
    select 1 from public.app_roles r
    where r.user_id = (select auth.uid())
      and r.role = 'main_admin'
  )
);
