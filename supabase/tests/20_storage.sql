\set ON_ERROR_STOP on
-- Usuarios: E (dueño del espacio), F (ajeno)
insert into auth.users(id,email) values ('eeeeeeee-0000-0000-0000-000000000005','e@test.com'),('ffffffff-0000-0000-0000-000000000006','f@test.com');
select set_config('t.wsE', (select w.id::text from workspaces w where owner_id='eeeeeeee-0000-0000-0000-000000000005'), false);
select t.as_user('eeeeeeee-0000-0000-0000-000000000005');
insert into storage.objects(bucket_id,name) values ('plant-photos', current_setting('t.wsE') || '/planta1/f1.jpg');
select t.expect_count($$select 1 from storage.objects$$, 1, 'miembro sube y ve su foto');
select t.expect_error($$insert into storage.objects(bucket_id,name) values ('plant-photos', 'no-es-uuid/x.jpg')$$, 'row-level security', 'ruta sin espacio válido rechazada');
select t.as_user('ffffffff-0000-0000-0000-000000000006');
select t.expect_count($$select 1 from storage.objects$$, 0, 'ajeno no ve fotos de otro espacio');
select t.expect_error($$insert into storage.objects(bucket_id,name) values ('plant-photos', current_setting('t.wsE') || '/hack.jpg')$$, 'row-level security', 'ajeno no sube a espacio ajeno');
insert into storage.objects(bucket_id,name) values ('avatars','ffffffff-0000-0000-0000-000000000006/yo.png');
select t.expect_error($$insert into storage.objects(bucket_id,name) values ('avatars','eeeeeeee-0000-0000-0000-000000000005/yo.png')$$, 'row-level security', 'no se sube avatar a nombre de otro');
select t.root();
select 'PRUEBAS DE STORAGE OK' as resultado;

-- Confirmación de guías
\set ON_ERROR_STOP on
select t.as_user('eeeeeeee-0000-0000-0000-000000000005');
insert into plants(workspace_id,name,sprout_date) values (current_setting('t.wsE')::uuid,'Albahaca',current_date-5);
insert into uploaded_guides(workspace_id,storage_path,status) values (current_setting('t.wsE')::uuid, current_setting('t.wsE')||'/g/tabla.jpg','needs_review');
select t.root();
insert into extracted_guide_data(guide_id,rows) select id,'[{"week":1}]'::jsonb from uploaded_guides;  -- lo hace el backend
select t.as_user('eeeeeeee-0000-0000-0000-000000000005');
select set_config('t.ex',(select id::text from extracted_guide_data limit 1),false);
select set_config('t.pl',(select id::text from plants limit 1),false);
select t.expect_count($$select 1 from schedule_events$$, 0, 'antes de confirmar el calendario está vacío');
select t.expect_error($$select confirm_guide(current_setting('t.ex')::uuid, current_setting('t.pl')::uuid, '[{"kind":"product","quantity":2}]')$$, 'INVALID_ROW', 'fila sin fecha rechazada');
select t.expect_count($$select 1 from schedule_events$$, 0, 'confirmación inválida no crea nada');
select confirm_guide(current_setting('t.ex')::uuid, current_setting('t.pl')::uuid,
  '[{"kind":"water","date":"2030-01-10","week":1},{"kind":"product","date":"2030-01-12","week":1,"quantity":2.5,"unit":"ml/L","title":"Grow"}]');
select t.expect_count($$select 1 from schedule_events where status='pending' and guide_id is not null$$, 2, 'se crean 2 actividades pendientes desde la guía');
select t.expect_error($$select confirm_guide(current_setting('t.ex')::uuid, current_setting('t.pl')::uuid, '[{"kind":"water","date":"2030-02-01"}]')$$, 'ALREADY_CONFIRMED', 'no se confirma dos veces');
select t.as_user('ffffffff-0000-0000-0000-000000000006');
select t.expect_error($$select confirm_guide(current_setting('t.ex')::uuid, current_setting('t.pl')::uuid, '[{"kind":"water","date":"2030-02-01"}]')$$, 'NOT_FOUND', 'ajeno no puede confirmar guías');
select t.root();
select 'PRUEBAS DE GUIAS OK' as resultado;
