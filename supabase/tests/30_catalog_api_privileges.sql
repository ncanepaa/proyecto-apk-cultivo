-- RLS policies do not replace PostgreSQL table grants.
do $$
declare
  item record;
begin
  for item in
    select * from (values
      ('genetics_catalog','select'),
      ('genetics_catalog','insert'),
      ('genetics_catalog','update'),
      ('fertilizer_catalog','select'),
      ('fertilizer_catalog','insert'),
      ('fertilizer_catalog','update'),
      ('fertilizer_catalog','delete'),
      ('plant_fertilizer_choices','select'),
      ('plant_fertilizer_choices','insert'),
      ('plant_fertilizer_choices','delete'),
      ('seed_bank_catalog','select'),
      ('seed_bank_catalog','insert'),
      ('seed_bank_catalog','update')
    ) as expected(table_name, privilege)
  loop
    if not has_table_privilege(
      'authenticated', 'public.' || item.table_name, item.privilege
    ) then
      raise exception 'missing authenticated % privilege on public.%',
        item.privilege, item.table_name;
    end if;
  end loop;

  for item in
    select * from (values
      ('genetics_catalog'),
      ('fertilizer_catalog'),
      ('plant_fertilizer_choices'),
      ('seed_bank_catalog')
    ) as expected(table_name)
  loop
    if has_table_privilege('anon', 'public.' || item.table_name, 'select')
      or has_table_privilege('anon', 'public.' || item.table_name, 'insert')
      or has_table_privilege('anon', 'public.' || item.table_name, 'update')
      or has_table_privilege('anon', 'public.' || item.table_name, 'delete') then
      raise exception 'anon unexpectedly has table privileges on public.%', item.table_name;
    end if;
  end loop;
end
$$;

