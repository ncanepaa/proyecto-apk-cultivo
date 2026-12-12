-- Tables created after 0002 are not covered by its GRANT ON ALL TABLES.
-- Keep SQL privileges aligned with the RLS policies; anon remains unprivileged.
grant select, insert, update on public.genetics_catalog to authenticated;
grant select, insert, update, delete on public.fertilizer_catalog to authenticated;
grant select, insert, delete on public.plant_fertilizer_choices to authenticated;
grant select, insert, update on public.seed_bank_catalog to authenticated;

