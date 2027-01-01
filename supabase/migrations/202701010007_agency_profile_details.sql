-- Agency Owner profile details and agency logo upload.
alter table public.agencies
  add column if not exists logo_url text;

drop function if exists public.jimy_my_agency();
create function public.jimy_my_agency()
returns table (
  agency_id uuid,
  agency_name text,
  agency_owner_id bigint,
  agency_created_at timestamptz,
  agency_creator_role text,
  logo_url text,
  host_count bigint
)
language sql
security definer
set search_path = ''
as $$
  select a.id, a.name, p.public_id, a.created_at, creator.role, a.logo_url,
    (select count(*) from public.agency_members m where m.agency_id = a.id)
  from public.agencies a
  left join public.user_public_ids p on p.user_id = a.owner_id
  left join public.app_roles creator on creator.user_id = a.created_by
  where a.owner_id = auth.uid()
  order by a.created_at desc
  limit 1;
$$;

create or replace function public.jimy_update_agency_logo(p_logo_url text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then raise exception 'Login required'; end if;
  if p_logo_url is null or length(trim(p_logo_url)) = 0 then
    raise exception 'Logo URL is required';
  end if;
  update public.agencies
  set logo_url = trim(p_logo_url)
  where owner_id = auth.uid();
  if not found then raise exception 'You do not own an agency'; end if;
end;
$$;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('agency-logos', 'agency-logos', true, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public = true, file_size_limit = 5242880,
  allowed_mime_types = array['image/jpeg','image/png','image/webp'];

drop policy if exists "Agency owners upload their logos" on storage.objects;
create policy "Agency owners upload their logos"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'agency-logos'
  and exists (
    select 1 from public.agencies a
    where a.id::text = (storage.foldername(name))[1]
      and a.owner_id = auth.uid()
  )
);

drop policy if exists "Agency owners update their logos" on storage.objects;
create policy "Agency owners update their logos"
on storage.objects for update to authenticated
using (
  bucket_id = 'agency-logos'
  and exists (
    select 1 from public.agencies a
    where a.id::text = (storage.foldername(name))[1]
      and a.owner_id = auth.uid()
  )
)
with check (
  bucket_id = 'agency-logos'
  and exists (
    select 1 from public.agencies a
    where a.id::text = (storage.foldername(name))[1]
      and a.owner_id = auth.uid()
  )
);

revoke all on function public.jimy_my_agency() from public;
revoke all on function public.jimy_update_agency_logo(text) from public;
grant execute on function public.jimy_my_agency() to authenticated;
grant execute on function public.jimy_update_agency_logo(text) to authenticated;
