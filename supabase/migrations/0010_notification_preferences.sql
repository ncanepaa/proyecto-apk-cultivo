-- Preferencias por usuario con intervalo para segundo aviso y horario de descanso.
alter table public.notification_preferences
 add column if not exists followup_minutes integer not null default 60
   check (followup_minutes between 10 and 240),
 add column if not exists quiet_start time not null default '23:00',
 add column if not exists quiet_end time not null default '08:00';

-- Opcional: horario distinto para una planta particular, sin afectar al resto.
create table if not exists public.plant_notification_overrides(
 user_id uuid not null references auth.users(id) on delete cascade,
 plant_id uuid not null references public.plants(id) on delete cascade,
 daily_time time not null,
 followup_minutes integer not null default 60
   check (followup_minutes between 10 and 240),
 primary key(user_id,plant_id)
);
alter table public.plant_notification_overrides enable row level security;
create policy plant_notify_read_v10 on public.plant_notification_overrides for select to authenticated
 using(user_id=(select auth.uid()) and public.is_member(public.plant_ws(plant_id)));
create policy plant_notify_write_v10 on public.plant_notification_overrides for insert to authenticated
 with check(user_id=(select auth.uid()) and public.is_member(public.plant_ws(plant_id)));
create policy plant_notify_update_v10 on public.plant_notification_overrides for update to authenticated
 using(user_id=(select auth.uid()) and public.is_member(public.plant_ws(plant_id)))
 with check(user_id=(select auth.uid()) and public.is_member(public.plant_ws(plant_id)));
create policy plant_notify_delete_v10 on public.plant_notification_overrides for delete to authenticated
 using(user_id=(select auth.uid()) and public.is_member(public.plant_ws(plant_id)));
