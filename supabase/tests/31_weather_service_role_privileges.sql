-- fetch-weather writes through the service client, while app users remain read-only.
do $$
declare
  item record;
begin
  for item in
    select * from (values
      ('weather_locations', 'select'),
      ('plants', 'select'),
      ('workspace_members', 'select'),
      ('notification_preferences', 'select'),
      ('weather_records', 'select'),
      ('weather_records', 'insert'),
      ('weather_records', 'update'),
      ('weather_alerts', 'select'),
      ('weather_alerts', 'insert'),
      ('alerts', 'select'),
      ('alerts', 'insert'),
      ('notifications', 'insert'),
      ('schedule_events', 'select'),
      ('schedule_events', 'insert')
    ) as expected(table_name, privilege)
  loop
    if not has_table_privilege(
      'service_role', 'public.' || item.table_name, item.privilege
    ) then
      raise exception 'missing service_role % privilege on public.%',
        item.privilege, item.table_name;
    end if;
  end loop;

  if has_table_privilege('anon', 'public.weather_records', 'select')
    or has_table_privilege('anon', 'public.weather_alerts', 'select')
    or has_table_privilege('authenticated', 'public.weather_records', 'insert')
    or has_table_privilege('authenticated', 'public.weather_records', 'update')
    or has_table_privilege('authenticated', 'public.weather_alerts', 'insert') then
    raise exception 'weather tables expose privileges beyond the intended access';
  end if;
end
$$;

