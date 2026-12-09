-- 0005: almacenar ficha de variedad confirmada por el usuario.
-- Esquema aditivo: no altera ni elimina plantas existentes.
alter table public.plants
  add column if not exists seed_bank text,
  add column if not exists variety_info jsonb;

comment on column public.plants.seed_bank is 'Banco de semillas indicado por el usuario';
comment on column public.plants.variety_info is 'Ficha web confirmada: fields, evidence, sources, searched_at, confirmed_at';
