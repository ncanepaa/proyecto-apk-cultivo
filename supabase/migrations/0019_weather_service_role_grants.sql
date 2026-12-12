-- Edge Functions use service_role on the server. RLS bypass does not imply
-- PostgreSQL table privileges, so grant only the operations fetch-weather uses.
grant select on public.weather_locations to service_role;
grant select on public.plants to service_role;
grant select on public.workspace_members to service_role;
grant select on public.notification_preferences to service_role;

grant select, insert, update on public.weather_records to service_role;
grant select, insert on public.weather_alerts to service_role;
grant select, insert on public.alerts to service_role;
grant insert on public.notifications to service_role;
grant select, insert on public.schedule_events to service_role;

