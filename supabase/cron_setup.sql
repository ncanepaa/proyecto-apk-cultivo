-- Ejecutar una vez en el SQL Editor después de habilitar pg_cron y pg_net.
-- Crear antes en Supabase Vault los secretos project_url (URL base del proyecto)
-- y cron_secret (mismo valor configurado para las funciones internas).
-- Los trabajos consultan Vault en cada ejecución: el valor secreto no queda
-- almacenado en el comando de cron.job.
do $setup$
declare
  job record;
begin
  if not exists(select 1 from vault.decrypted_secrets where name = 'project_url' and decrypted_secret <> '')
     or not exists(select 1 from vault.decrypted_secrets where name = 'cron_secret' and decrypted_secret <> '') then
    raise exception 'Vault requiere project_url y cron_secret antes de programar tareas';
  end if;

  for job in select jobid from cron.job
    where jobname in ('cc-notificaciones', 'cc-mantenimiento', 'cc-clima')
  loop
    perform cron.unschedule(job.jobid);
  end loop;

  perform cron.schedule('cc-notificaciones', '*/5 * * * *', $job$
    select net.http_post(
      url := (select rtrim(decrypted_secret, '/') || '/functions/v1/send-notifications'
        from vault.decrypted_secrets where name = 'project_url' limit 1),
      body := '{}'::jsonb,
      headers := jsonb_build_object('x-cron-secret',
        (select decrypted_secret from vault.decrypted_secrets where name = 'cron_secret' limit 1),
        'Content-Type', 'application/json')
    )
  $job$);

  perform cron.schedule('cc-mantenimiento', '5 * * * *', $job$
    select net.http_post(
      url := (select rtrim(decrypted_secret, '/') || '/functions/v1/daily-maintenance'
        from vault.decrypted_secrets where name = 'project_url' limit 1),
      body := '{}'::jsonb,
      headers := jsonb_build_object('x-cron-secret',
        (select decrypted_secret from vault.decrypted_secrets where name = 'cron_secret' limit 1),
        'Content-Type', 'application/json')
    )
  $job$);

  perform cron.schedule('cc-clima', '15 */3 * * *', $job$
    select net.http_post(
      url := (select rtrim(decrypted_secret, '/') || '/functions/v1/fetch-weather'
        from vault.decrypted_secrets where name = 'project_url' limit 1),
      body := '{"all":true}'::jsonb,
      headers := jsonb_build_object('x-cron-secret',
        (select decrypted_secret from vault.decrypted_secrets where name = 'cron_secret' limit 1),
        'Content-Type', 'application/json')
    )
  $job$);
end;
$setup$;
