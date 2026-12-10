-- 0007: biblioteca global de bancos de semillas, sin búsquedas por IA.
-- Bancos enviados por usuarios permanecen pendientes hasta aprobación global.
create table if not exists public.seed_bank_catalog (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  submitted_by uuid references auth.users(id) on delete set null,
  reviewed_by uuid references auth.users(id) on delete set null,
  reviewed_at timestamptz,
  created_at timestamptz not null default now()
);
create unique index if not exists seed_bank_catalog_name_ci_v7 on public.seed_bank_catalog (lower(trim(name)));
alter table public.seed_bank_catalog enable row level security;
create policy seed_bank_read_v7 on public.seed_bank_catalog for select to authenticated
  using (status = 'approved' or submitted_by = (select auth.uid()) or public.is_catalog_admin());
create policy seed_bank_submit_v7 on public.seed_bank_catalog for insert to authenticated
  with check (status = 'pending' and submitted_by = (select auth.uid())
    and reviewed_by is null and length(trim(name)) between 2 and 120);
create policy seed_bank_admin_update_v7 on public.seed_bank_catalog for update to authenticated
  using (public.is_catalog_admin()) with check (public.is_catalog_admin());

-- La tabla genetics_catalog de 0006 ya identifica cada variedad por banco.
-- Se mantienen datos anteriores; nuevas propuestas no requieren investigación IA.
comment on table public.genetics_catalog is
  'Variedades por banco; aprobación exclusiva del administrador global. No utiliza búsqueda por IA.';
comment on table public.seed_bank_catalog is
  'Bancos globales aprobados y propuestas pendientes, independientes de los espacios de usuarios.';
