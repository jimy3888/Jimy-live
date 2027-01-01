-- Allow authenticated room hosts to change only their own room capacity.
alter table public.rooms enable row level security;

drop policy if exists "room_hosts_update_own_room_capacity" on public.rooms;

create policy "room_hosts_update_own_room_capacity"
on public.rooms
for update
to authenticated
using (auth.uid() = host_id)
with check (auth.uid() = host_id);
