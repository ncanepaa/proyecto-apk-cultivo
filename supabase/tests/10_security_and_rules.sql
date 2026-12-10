-- Pruebas de seguridad (RLS) y reglas de negocio. Falla con error si algo no se cumple.
\set ON_ERROR_STOP on
create schema if not exists t;
create or replace function t.as_user(u uuid) returns void language plpgsql as $$
begin perform set_config('request.jwt.claim.sub', u::text, false); execute 'set role authenticated'; end $$;
create or replace function t.as_service() returns void language plpgsql as $$
begin perform set_config('request.jwt.claim.sub', '', false); execute 'reset role'; execute 'set role service_role'; end $$;
create or replace function t.root() returns void language plpgsql as $$
begin execute 'reset role'; perform set_config('request.jwt.claim.sub', '', false); end $$;
create or replace function t.expect_count(q text, n int, label text) returns void language plpgsql as $$
declare c int; begin execute 'select count(*) from (' || q || ') s' into c;
  if c <> n then raise exception 'FALLÓ [%]: esperado %, obtenido %', label, n, c; end if;
  raise notice 'ok  %', label; end $$;
create or replace function t.expect_affected(q text, n int, label text) returns void language plpgsql as $$
declare c int; begin execute q; get diagnostics c = row_count;
  if c <> n then raise exception 'FALLÓ [%]: esperado % filas afectadas, obtenido %', label, n, c; end if;
  raise notice 'ok  %', label; end $$;
create or replace function t.expect_error(q text, pat text, label text) returns void language plpgsql as $$
begin
  begin execute q; exception when others then
    if sqlerrm ilike '%' || pat || '%' then raise notice 'ok  % (%)', label, left(sqlerrm,60); return; end if;
    raise exception 'FALLÓ [%]: error inesperado: %', label, sqlerrm;
  end;
  raise exception 'FALLÓ [%]: debía fallar y no falló', label;
end $$;
grant usage on schema t to authenticated, service_role;
grant execute on all functions in schema t to authenticated, service_role;

-- Usuarios: A (dueña), B (observador), C (editor), D (ajeno)
insert into auth.users(id,email) values
 ('aaaaaaaa-0000-0000-0000-000000000001','a@test.com'),
 ('bbbbbbbb-0000-0000-0000-000000000002','b@test.com'),
 ('cccccccc-0000-0000-0000-000000000003','c@test.com'),
 ('dddddddd-0000-0000-0000-000000000004','d@test.com');
select t.expect_count($$select 1 from profiles$$, 4, 'trigger crea 4 perfiles');
select t.expect_count($$select 1 from workspaces$$, 4, 'trigger crea 4 espacios');

-- A crea planta y producto
select t.as_user('aaaaaaaa-0000-0000-0000-000000000001');
select set_config('t.ws', (select id::text from workspaces limit 1), false);
insert into plants(workspace_id,name,sprout_date,created_by)
  values (current_setting('t.ws')::uuid,'Tomatera', current_date - 20, 'aaaaaaaa-0000-0000-0000-000000000001');
select set_config('t.plant', (select id::text from plants limit 1), false);
select t.expect_count($$select 1 from plants_with_age where age_days = 20 and week_number = 3$$, 1, 'edad=20 días, semana 3 desde fecha de brote');
select t.expect_error($$insert into plants(workspace_id,name) values (current_setting('t.ws')::uuid,'x')$$, 'null value', 'fecha de brote obligatoria');

-- Aislamiento: D y B no ven la planta
select t.as_user('dddddddd-0000-0000-0000-000000000004');
select t.expect_count($$select 1 from plants$$, 0, 'ajeno no ve plantas');
select t.expect_count($$select 1 from workspaces where id = current_setting('t.ws')::uuid$$, 0, 'ajeno no ve el espacio');
select t.expect_error($$insert into plants(workspace_id,name,sprout_date) values (current_setting('t.ws')::uuid,'intruso',current_date)$$, 'row-level security', 'ajeno no puede insertar en espacio ajeno');
select t.expect_error($$select accept_invite('token-falso')$$, 'INVITE_INVALID', 'invitación falsa rechazada');

-- Invitaciones: B observador, C editor
select t.as_user('aaaaaaaa-0000-0000-0000-000000000001');
select set_config('t.tokB', create_invite(current_setting('t.ws')::uuid,'b@test.com','viewer'), false);
select set_config('t.tokC', create_invite(current_setting('t.ws')::uuid,'c@test.com','editor'), false);
select t.expect_count($$select 1 from workspace_invites where token_hash = current_setting('t.tokB')$$, 0, 'el token no se guarda en claro');
select t.as_user('bbbbbbbb-0000-0000-0000-000000000002');
select t.expect_error($$select accept_invite(current_setting('t.tokC'))$$, 'otro correo', 'invitación de otro correo rechazada');
select accept_invite(current_setting('t.tokB'));
select t.expect_error($$select accept_invite(current_setting('t.tokB'))$$, 'INVITE_INVALID', 'invitación de un solo uso');
select t.as_user('cccccccc-0000-0000-0000-000000000003');
select accept_invite(current_setting('t.tokC'));

-- Permisos por rol
select t.as_user('bbbbbbbb-0000-0000-0000-000000000002');
select t.expect_count($$select 1 from plants where id = current_setting('t.plant')::uuid$$, 1, 'observador ve la planta compartida');
select t.expect_error($$insert into plants(workspace_id,name,sprout_date) values (current_setting('t.ws')::uuid,'no',current_date)$$, 'row-level security', 'observador no crea plantas');
select t.expect_error($$insert into workspace_members(workspace_id,user_id,role) values (current_setting('t.ws')::uuid,'bbbbbbbb-0000-0000-0000-000000000002','admin')$$, 'row-level security', 'nadie se auto-agrega como admin');
select t.expect_affected($$update workspace_members set role='admin' where user_id='bbbbbbbb-0000-0000-0000-000000000002' and workspace_id = current_setting('t.ws')::uuid$$, 0, 'observador no se asciende a admin');

-- Actividades: nacen pendientes aunque se intente forzar "realizada"
select t.as_user('cccccccc-0000-0000-0000-000000000003');
insert into schedule_events(workspace_id,plant_id,kind,title,original_date,scheduled_date,status,min_interval_days)
  values (current_setting('t.ws')::uuid,current_setting('t.plant')::uuid,'water','Riego', current_date, current_date,'pending',3);
insert into schedule_events(workspace_id,plant_id,kind,title,original_date,scheduled_date,min_interval_days)
  values (current_setting('t.ws')::uuid,current_setting('t.plant')::uuid,'water','Riego', current_date+5, current_date+5,3);
select set_config('t.ev', (select id::text from schedule_events order by scheduled_date limit 1), false);
insert into schedule_events(workspace_id,plant_id,kind,title,original_date,scheduled_date,status)
  values (current_setting('t.ws')::uuid,current_setting('t.plant')::uuid,'water','forzada',current_date+9,current_date+9,'done');
select t.expect_count($$select 1 from schedule_events where title='forzada' and status='pending' and completed_by is null$$, 1, 'una actividad nueva nunca nace como realizada');

-- Observador no puede confirmar
select t.as_user('bbbbbbbb-0000-0000-0000-000000000002');
select t.expect_error($$select complete_event(current_setting('t.ev')::uuid)$$, 'NOT_FOUND', 'observador no confirma riegos') ;

-- ═════ Parte 2: confirmación, reprogramación, historial, fotos, vencidas ═════
-- Editor confirma; queda responsable, fecha y registro con clima
select t.as_user('cccccccc-0000-0000-0000-000000000003');
select complete_event(current_setting('t.ev')::uuid, '{"temp_c":21.5,"source":"open-meteo"}'::jsonb, 'regado a mano');
select t.expect_count($$select 1 from schedule_events where id = current_setting('t.ev')::uuid and status='done'
   and completed_by='cccccccc-0000-0000-0000-000000000003' and completed_at is not null$$, 1, 'confirmación registra usuario y hora');
select t.expect_count($$select 1 from activity_records where event_id = current_setting('t.ev')::uuid
   and performed_by='cccccccc-0000-0000-0000-000000000003' and weather_snapshot->>'source'='open-meteo' and voided_at is null$$, 1, 'registro de actividad con responsable y clima');
select t.expect_error($$select complete_event(current_setting('t.ev')::uuid)$$, 'ALREADY_DONE', 'no se confirma dos veces');
select t.expect_error($$insert into activity_records(workspace_id,plant_id,kind,effective_date,performed_by)
   values (current_setting('t.ws')::uuid,current_setting('t.plant')::uuid,'water',current_date,'aaaaaaaa-0000-0000-0000-000000000001')$$, 'row-level security', 'no se puede falsear el usuario responsable');

-- Corrección de confirmación errónea
select undo_complete_event(current_setting('t.ev')::uuid, 'me equivoqué de planta');
select t.expect_count($$select 1 from schedule_events where id = current_setting('t.ev')::uuid and status='pending' and completed_by is null$$, 1, 'corrección vuelve a pendiente');
select t.expect_count($$select 1 from activity_records where event_id = current_setting('t.ev')::uuid and voided_at is not null$$, 1, 'registro anulado se conserva');
select complete_event(current_setting('t.ev')::uuid);

-- Reprogramación con restricción de intervalo mínimo (evento a +5 días, intervalo 3)
select set_config('t.ev2', (select id::text from schedule_events where original_date = current_date + 5), false);
select t.expect_count($$select 1 from (select (reschedule_event(current_setting('t.ev2')::uuid, current_date + 1)->>'rescheduled')::boolean r) x where r = false$$, 1, 'reprogramación en conflicto se advierte y no se aplica');
select t.expect_count($$select 1 from schedule_conflicts where event_id = current_setting('t.ev2')::uuid and conflict='min_interval'$$, 1, 'conflicto registrado');
select t.expect_count($$select 1 from (select (reschedule_event(current_setting('t.ev2')::uuid, current_date + 13)->>'rescheduled')::boolean r) x where r = true$$, 1, 'reprogramación válida se aplica');
select t.expect_count($$select 1 from schedule_events where id = current_setting('t.ev2')::uuid and status='rescheduled'
   and original_date = current_date + 5 and scheduled_date = current_date + 13$$, 1, 'conserva fecha original y estado reprogramado');
select t.expect_error($$select reschedule_event(current_setting('t.ev2')::uuid, current_date - 2)$$, 'PAST_DATE', 'no reprograma al pasado');

-- Historial de modificaciones
select t.as_user('aaaaaaaa-0000-0000-0000-000000000001');
select t.expect_count($$select 1 from activity_history where entity='schedule_events' and entity_id = current_setting('t.ev2')::uuid and action='update'$$, 1, 'historial registra la reprogramación');
select t.expect_error($$insert into activity_history(workspace_id,entity,entity_id,action) values (current_setting('t.ws')::uuid,'x',gen_random_uuid(),'insert')$$, 'permission denied', 'el historial no se escribe desde el cliente');
select t.expect_error($$insert into ai_analysis(plant_id,state,summary,uncertainty,model) values (current_setting('t.plant')::uuid,'green','x','low','m')$$, 'permission denied', 'el cliente no puede fabricar análisis de IA');
select t.expect_error($$insert into alerts(workspace_id,type,title) values (current_setting('t.ws')::uuid,'custom','x')$$, 'permission denied', 'el cliente no puede fabricar alertas');

-- Fotos: la última foto es la principal; al borrar la última vuelve la anterior
select t.as_user('cccccccc-0000-0000-0000-000000000003');
insert into plant_photos(plant_id,storage_path,taken_at,uploaded_by,height_cm) values
 (current_setting('t.plant')::uuid,'p/1.jpg', now() - interval '10 days','cccccccc-0000-0000-0000-000000000003',5.00),
 (current_setting('t.plant')::uuid,'p/2.jpg', now() - interval '3 days','cccccccc-0000-0000-0000-000000000003',10.00),
 (current_setting('t.plant')::uuid,'p/3.jpg', now() - interval '1 hour','cccccccc-0000-0000-0000-000000000003',15.00);
select t.expect_count($$select 1 from plants p join plant_photos f on f.id = p.main_photo_id where p.id = current_setting('t.plant')::uuid and f.storage_path='p/3.jpg'$$, 1, 'la última foto es la principal');
select t.expect_count($$select 1 from plant_photos where storage_path='p/1.jpg' and age_days = 10 and week_number = 2$$, 1, 'foto guarda edad y semana de la planta');
select t.expect_error($$update plant_photos set deleted_at = now() where storage_path='p/3.jpg'$$, 'FORBIDDEN', 'editor no elimina fotos');
select t.as_user('aaaaaaaa-0000-0000-0000-000000000001');
update plant_photos set deleted_at = now() where storage_path='p/3.jpg';
select t.expect_count($$select 1 from plants p join plant_photos f on f.id = p.main_photo_id where p.id = current_setting('t.plant')::uuid and f.storage_path='p/2.jpg'$$, 1, 'al eliminar la última, vuelve la anterior');

-- Las capturas nuevas deben incluir una altura positiva en centímetros.
select t.expect_error('insert into plant_photos(plant_id,storage_path,taken_at,uploaded_by) values (current_setting(''t.plant'')::uuid,''p/bad.jpg'',now(),''cccccccc-0000-0000-0000-000000000003'')', 'PHOTO_HEIGHT_REQUIRED', 'la foto sin altura debe rechazarse');

-- Recordatorio semanal permanece pendiente hasta registrar foto
select t.as_service();
select generate_weekly_photo_tasks();
select t.root();
select t.expect_count($$select 1 from weekly_photo_records where status='pending'$$, 1, 'se genera recordatorio semanal pendiente');
select t.as_user('cccccccc-0000-0000-0000-000000000003');
select postpone_photo_task((select id from weekly_photo_records limit 1), current_date + 2);
select t.expect_count($$select 1 from weekly_photo_records where status='postponed' and original_due_date <> current_due_date$$, 1, 'posponer conserva la fecha original');
insert into plant_photos(plant_id,storage_path,taken_at,uploaded_by,height_cm) values (current_setting('t.plant')::uuid,'p/4.jpg', now(),'cccccccc-0000-0000-0000-000000000003',18.50);
select t.expect_count($$select 1 from weekly_photo_records where status='done' and photo_id is not null$$, 1, 'subir foto cumple el recordatorio');

-- Vencidas: solo el servicio las marca, y se conservan en el historial
select t.root();
update schedule_events set scheduled_date = current_date - 1 where id = current_setting('t.ev2')::uuid;
select t.as_user('bbbbbbbb-0000-0000-0000-000000000002');
select t.expect_error($$select mark_overdue_events()$$, 'permission denied', 'cliente no puede ejecutar el cierre de día');
select t.as_service();
select mark_overdue_events();
select t.root();
select t.expect_count($$select 1 from schedule_events where id = current_setting('t.ev2')::uuid and status='overdue'$$, 1, 'actividad sin confirmar pasa a vencida');
select t.expect_count($$select 1 from schedule_events where id = current_setting('t.ev')::uuid and status='done'$$, 1, 'las confirmadas no se tocan');

-- Último administrador protegido y baja de cuenta
select t.as_user('aaaaaaaa-0000-0000-0000-000000000001');
select t.expect_error($$delete from workspace_members where user_id='aaaaaaaa-0000-0000-0000-000000000001' and workspace_id=current_setting('t.ws')::uuid$$, 'LAST_ADMIN', 'no se puede dejar el espacio sin administrador');
select delete_my_account();
select t.root();
select t.expect_count($$select 1 from profiles where id='aaaaaaaa-0000-0000-0000-000000000001'$$, 0, 'cuenta eliminada');
select t.expect_count($$select 1 from workspace_members where workspace_id=current_setting('t.ws')::uuid and role='admin'$$, 1, 'el espacio compartido pasa a otro administrador');
select 'TODAS LAS PRUEBAS PASARON' as resultado;
