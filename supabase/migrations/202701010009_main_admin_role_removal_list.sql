-- Main Admin role removal directory.
create or replace function public.jimy_main_admin_role_members()
returns table(public_id bigint, role text)
language plpgsql
security definer
stable
set search_path = ''
as $$
begin
  if not exists (
    select 1 from public.app_roles ar
    where ar.user_id = auth.uid() and ar.role = 'main_admin'
  ) then
    raise exception 'Only Main Admin can view appointed role members';
  end if;

  return query
  select up.public_id, ar.role
  from public.app_roles ar
  join public.user_public_ids up on up.user_id = ar.user_id
  where ar.role in ('manager', 'super_admin', 'admin')
  order by ar.role, up.public_id;
end;
$$;

revoke all on function public.jimy_main_admin_role_members() from public;
grant execute on function public.jimy_main_admin_role_members() to authenticated;
