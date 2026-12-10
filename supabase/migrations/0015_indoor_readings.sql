-- Mediciones ambientales manuales y opcionales para cultivos de interior.
create table if not exists public.plant_environment_readings(
 id uuid primary key default gen_random_uuid(),
 plant_id uuid not null references public.plants(id) on delete cascade,
 measured_at timestamptz not null default now(),
 temperature_c numeric(5,2) check(temperature_c between -30 and 65),
 humidity_pct numeric(5,2) check(humidity_pct between 0 and 100),
 notes text,
 created_by uuid not null references auth.users(id),
 created_at timestamptz not null default now(),
 check(temperature_c is not null or humidity_pct is not null),
 check(notes is null or length(notes)<=1000)
);
alter table public.plant_environment_readings enable row level security;
create policy indoor_readings_select_v15 on public.plant_environment_readings
 for select to authenticated using(public.is_member(public.plant_ws(plant_id)));
create policy indoor_readings_insert_v15 on public.plant_environment_readings
 for insert to authenticated with check(
  public.can_edit(public.plant_ws(plant_id))
  and created_by=(select auth.uid())
  and exists(select 1 from public.plants p
    where p.id=plant_id and p.environment='indoor'
      and p.cycle_closed_at is null)
 );
create trigger indoor_readings_closed_v15
 before insert or update or delete on public.plant_environment_readings
 for each row execute function public.protect_closed_child_v13();
create index if not exists indoor_readings_by_plant_v15
 on public.plant_environment_readings(plant_id,measured_at desc);
