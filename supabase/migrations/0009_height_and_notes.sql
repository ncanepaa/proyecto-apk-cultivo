-- Diseño 2026-12-10: altura asociada a la fotografía semanal.
-- Los registros históricos conservan NULL; las nuevas fotos requieren centímetros positivos.
alter table public.plant_photos
  add column if not exists height_cm numeric(7,2);
alter table public.plant_photos
  add constraint plant_photos_height_cm_positive_v9
  check (height_cm is null or (height_cm > 0 and height_cm <= 2000));

-- La validación se realiza también en la base, nunca solo en Flutter.
create or replace function public.require_photo_height_v9()
returns trigger language plpgsql set search_path = public as $$
begin
  if new.height_cm is null or new.height_cm <= 0 then
    raise exception 'PHOTO_HEIGHT_REQUIRED' using errcode='23514';
  end if;
  return new;
end $$;
create trigger require_photo_height_insert_v9
  before insert on public.plant_photos
  for each row execute function public.require_photo_height_v9();

-- Notas simples por planta con anulación y autoría. Acceso por RLS heredado del espacio.
create table if not exists public.plant_notes (
  id uuid primary key default gen_random_uuid(),
  plant_id uuid not null references public.plants(id) on delete cascade,
  body text not null check (length(trim(body)) between 1 and 4000),
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  voided_at timestamptz,
  void_reason text,
  check ((voided_at is null) = (void_reason is null))
);
alter table public.plant_notes enable row level security;
create policy plant_notes_read_v9 on public.plant_notes for select to authenticated
  using (public.is_member(public.plant_ws(plant_id)));
create policy plant_notes_insert_v9 on public.plant_notes for insert to authenticated
  with check (public.can_edit(public.plant_ws(plant_id)) and created_by = (select auth.uid()) and voided_at is null);
create policy plant_notes_void_v9 on public.plant_notes for update to authenticated
  using (public.can_edit(public.plant_ws(plant_id)) and voided_at is null)
  with check (public.can_edit(public.plant_ws(plant_id)) and voided_at is not null and length(trim(void_reason)) > 0);
create index if not exists plant_notes_plant_time_v9
  on public.plant_notes (plant_id,created_at desc);

-- No almacena nada público de los cultivos finalizados.
-- El esquema para informes PDF privados se añadirá cuando la generación y limpieza
-- de fotografías funcionen transaccionalmente y tengan pruebas verificadas.
