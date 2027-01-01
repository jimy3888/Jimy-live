-- Fix agency logo Storage RLS checks without relying on agencies table RLS.
create or replace function public.jimy_can_manage_agency_logo(p_agency_id text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.agencies a
    where a.id::text = p_agency_id
      and a.owner_id = auth.uid()
  );
$$;

revoke all on function public.jimy_can_manage_agency_logo(text) from public;
grant execute on function public.jimy_can_manage_agency_logo(text) to authenticated;

drop policy if exists "Agency owners upload their logos" on storage.objects;
create policy "Agency owners upload their logos"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'agency-logos'
  and public.jimy_can_manage_agency_logo((storage.foldername(name))[1])
);

drop policy if exists "Agency owners update their logos" on storage.objects;
create policy "Agency owners update their logos"
on storage.objects for update to authenticated
using (
  bucket_id = 'agency-logos'
  and public.jimy_can_manage_agency_logo((storage.foldername(name))[1])
)
with check (
  bucket_id = 'agency-logos'
  and public.jimy_can_manage_agency_logo((storage.foldername(name))[1])
);

drop policy if exists "Agency owners view their logos" on storage.objects;
create policy "Agency owners view their logos"
on storage.objects for select to authenticated
using (
  bucket_id = 'agency-logos'
  and public.jimy_can_manage_agency_logo((storage.foldername(name))[1])
);
