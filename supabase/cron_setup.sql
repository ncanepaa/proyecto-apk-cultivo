-- Ejecutar una vez en el SQL Editor de Supabase, DESPUÉS de desplegar las funciones y definir CRON_SECRET.
-- Reemplazá <PROYECTO> y <CRON_SECRET>. Requiere extensiones pg_cron y pg_net (se activan desde el panel).
select cron.schedule('cc-notificaciones', '*/5 * * * *', $$ select net.http_post('https://<PROYECTO>.supabase.co/functions/v1/send-notifications', '{}'::jsonb, headers := '{"x-cron-secret":"<CRON_SECRET>","Content-Type":"application/json"}'::jsonb) $$);
select cron.schedule('cc-mantenimiento',  '5 * * * *',   $$ select net.http_post('https://<PROYECTO>.supabase.co/functions/v1/daily-maintenance', '{}'::jsonb, headers := '{"x-cron-secret":"<CRON_SECRET>","Content-Type":"application/json"}'::jsonb) $$);
select cron.schedule('cc-clima',          '15 */3 * * *', $$ select net.http_post('https://<PROYECTO>.supabase.co/functions/v1/fetch-weather', '{"all":true}'::jsonb, headers := '{"x-cron-secret":"<CRON_SECRET>","Content-Type":"application/json"}'::jsonb) $$);
