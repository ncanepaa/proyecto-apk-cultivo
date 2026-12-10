-- 0006: formulario asistido de plantas y biblioteca global de productos.
-- Seguro para registros existentes. Los catálogos globales son solo lectura pública.
alter table public.plants
  add column if not exists lighting_config jsonb not null default '{}'::jsonb,
  add column if not exists flowering_type text,
  add column if not exists seed_category text,
  add column if not exists cycle_months integer;

alter table public.plants
  add constraint plants_flowering_type_v6 check (flowering_type is null or flowering_type in ('auto','photo','unknown')),
  add constraint plants_seed_category_v6 check (seed_category is null or seed_category in ('feminized','regular','unknown')),
  add constraint plants_cycle_months_v6 check (cycle_months is null or cycle_months between 1 and 24);

-- El rol de administrador de un espacio NO concede permisos sobre bibliotecas globales.
create table if not exists public.catalog_administrators (
  user_id uuid primary key references auth.users(id) on delete cascade
);
alter table public.catalog_administrators enable row level security;
revoke all on public.catalog_administrators from anon, authenticated;

create or replace function public.is_catalog_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.catalog_administrators where user_id = (select auth.uid()));
$$;
revoke all on function public.is_catalog_admin() from public, anon;
grant execute on function public.is_catalog_admin() to authenticated;

create table if not exists public.genetics_catalog (
  id uuid primary key default gen_random_uuid(),
  bank text not null,
  variety text not null,
  characteristics jsonb not null default '{}'::jsonb,
  sources jsonb not null default '[]'::jsonb,
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  submitted_by uuid references auth.users(id) on delete set null,
  reviewed_by uuid references auth.users(id) on delete set null,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  unique (bank, variety)
);
alter table public.genetics_catalog enable row level security;
create policy genetics_read_approved_v6 on public.genetics_catalog for select to authenticated
  using (status = 'approved' or submitted_by = (select auth.uid()) or public.is_catalog_admin());
create policy genetics_submit_v6 on public.genetics_catalog for insert to authenticated
  with check (status = 'pending' and submitted_by = (select auth.uid()) and reviewed_by is null);
create policy genetics_admin_update_v6 on public.genetics_catalog for update to authenticated
  using (public.is_catalog_admin()) with check (public.is_catalog_admin());
create index if not exists genetics_search_v6 on public.genetics_catalog (bank, variety);

create table if not exists public.fertilizer_catalog (
  id uuid primary key default gen_random_uuid(),
  brand text not null,
  name text not null,
  stages text[] not null default '{}',
  source_url text,
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  created_at timestamptz not null default now(),
  unique (brand, name),
  check (stages <@ array['vegetation','preflower','flower']::text[])
);
alter table public.fertilizer_catalog enable row level security;
create policy fertilizer_catalog_read_v6 on public.fertilizer_catalog for select to authenticated
  using (status = 'approved' or public.is_catalog_admin());
create policy fertilizer_catalog_admin_write_v6 on public.fertilizer_catalog for all to authenticated
  using (public.is_catalog_admin()) with check (public.is_catalog_admin());
create index if not exists fertilizer_catalog_brand_v6 on public.fertilizer_catalog (brand);

-- Cada usuario configura productos para sus propias plantas; una ficha puede servir en varias etapas.
create table if not exists public.plant_fertilizer_choices (
  plant_id uuid not null references public.plants(id) on delete cascade,
  catalog_id uuid not null references public.fertilizer_catalog(id),
  stage text not null check (stage in ('vegetation','preflower','flower')),
  created_at timestamptz not null default now(),
  primary key (plant_id, catalog_id, stage)
);
alter table public.plant_fertilizer_choices enable row level security;
create policy plant_fertilizer_choices_select_v6 on public.plant_fertilizer_choices for select to authenticated
  using (public.is_member(public.plant_ws(plant_id)));
create policy plant_fertilizer_choices_insert_v6 on public.plant_fertilizer_choices for insert to authenticated
  with check (public.can_edit(public.plant_ws(plant_id)) and exists
    (select 1 from public.fertilizer_catalog c where c.id = catalog_id and c.status = 'approved' and stage = any(c.stages)));
create policy plant_fertilizer_choices_delete_v6 on public.plant_fertilizer_choices for delete to authenticated
  using (public.can_edit(public.plant_ws(plant_id)));

-- Marcas frecuentes: se pueden ampliar desde el catálogo sin actualizar la app.
-- No publicar productos/etapas sin verificación documental por un administrador.
