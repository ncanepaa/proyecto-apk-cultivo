-- Cultivo Control · Migración 0002 · Reglas de negocio, RPCs y Row Level Security

-- ───────────── Funciones de pertenencia / rol (SECURITY DEFINER para evitar recursión de RLS) ─────────────
create function is_member(ws uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from workspace_members
                 where workspace_id = ws and user_id = auth.uid());
$$;

create function can_edit(ws uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from workspace_members
                 where workspace_id = ws and user_id = auth.uid() and role in ('admin','editor'));
$$;

create function is_admin(ws uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from workspace_members
                 where workspace_id = ws and user_id = auth.uid() and role = 'admin');
$$;

create function plant_ws(p uuid) returns uuid
language sql stable security definer set search_path = public as $$
  select workspace_id from plants where id = p;
$$;

create function location_ws(l uuid) returns uuid
language sql stable security definer set search_path = public as $$
  select workspace_id from weather_locations where id = l;
$$;

create function guide_ws(g uuid) returns uuid
language sql stable security definer set search_path = public as $$
  select workspace_id from uploaded_guides where id = g;
$$;

create function shares_workspace(other uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from workspace_members a join workspace_members b using (workspace_id)
    where a.user_id = auth.uid() and b.user_id = other);
$$;

-- ───────────── Alta de usuario: perfil, ajustes y espacio inicial ─────────────
create function handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare ws uuid;
begin
  insert into profiles (id, email, display_name)
  values (new.id, new.email,
          coalesce(nullif(new.raw_user_meta_data->>'full_name',''), split_part(coalesce(new.email,''), '@', 1)));
  insert into user_settings (user_id) values (new.id);
  insert into notification_preferences (user_id) values (new.id);
  insert into workspaces (name, owner_id) values ('Mi cultivo', new.id) returning id into ws;
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function handle_new_user();

-- El creador de un espacio es su administrador
create function workspace_owner_membership() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into workspace_members (workspace_id, user_id, role) values (new.id, new.owner_id, 'admin');
  return new;
end $$;
create trigger workspaces_owner_member after insert on workspaces
  for each row execute function workspace_owner_membership();

-- Nunca dejar un espacio sin administrador
create function protect_last_admin() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if old.role = 'admin' and (tg_op = 'DELETE' or new.role <> 'admin')
     and exists (select 1 from workspaces where id = old.workspace_id)
     and not exists (select 1 from workspace_members
                     where workspace_id = old.workspace_id and role = 'admin' and user_id <> old.user_id) then
    raise exception 'LAST_ADMIN: el espacio debe conservar al menos un administrador';
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end $$;
create trigger workspace_members_last_admin before update of role or delete on workspace_members
  for each row execute function protect_last_admin();

-- ───────────── Foto principal = última fotografía vigente ─────────────
create function photo_before_insert() returns trigger
language plpgsql security definer set search_path = public as $$
declare sprout date; tz text;
begin
  select p.sprout_date, w.timezone into sprout, tz
  from plants p join workspaces w on w.id = p.workspace_id where p.id = new.plant_id;
  new.age_days    := (new.taken_at at time zone tz)::date - sprout;
  new.week_number := floor(greatest(new.age_days, 0) / 7.0)::int + 1;
  return new;
end $$;
create trigger plant_photos_derive before insert on plant_photos
  for each row execute function photo_before_insert();

create function photo_sync_main() returns trigger
language plpgsql security definer set search_path = public as $$
declare target uuid := coalesce(new.plant_id, old.plant_id);
begin
  update plants set main_photo_id = (
      select id from plant_photos
      where plant_id = target and deleted_at is null
      order by taken_at desc, created_at desc limit 1)
  where id = target;
  if tg_op = 'INSERT' then
    -- Una foto cumple el recordatorio semanal pendiente más antiguo
    update weekly_photo_records set status = 'done', photo_id = new.id
    where id = (select id from weekly_photo_records
                where plant_id = new.plant_id and status in ('pending','postponed')
                order by week_number limit 1);
  end if;
  return null;
end $$;
create trigger plant_photos_main after insert or update of deleted_at, taken_at or delete on plant_photos
  for each row execute function photo_sync_main();

-- ───────────── Actividades: estado inicial y confirmación explícita ─────────────
create function event_before_write() returns trigger
language plpgsql as $$
begin
  if tg_op = 'INSERT' then
    new.status := 'pending';           -- toda actividad nace pendiente
    new.completed_by := null;
    new.completed_at := null;
  else
    if new.status = 'done' and old.status <> 'done' then
      new.completed_by := coalesce(auth.uid(), new.completed_by);
      new.completed_at := now();
    elsif new.status <> 'done' and old.status = 'done' then
      new.completed_by := null;
      new.completed_at := null;
    end if;
  end if;
  return new;
end $$;
create trigger schedule_events_before before insert or update on schedule_events
  for each row execute function event_before_write();

-- ───────────── Borrado lógico solo para administradores ─────────────
create function row_workspace(r jsonb, tbl text) returns uuid
language sql stable security definer set search_path = public as $$
  select coalesce((r->>'workspace_id')::uuid,
                  case when tbl = 'workspaces' then (r->>'id')::uuid end,
                  plant_ws((r->>'plant_id')::uuid));
$$;

create function require_admin_for_delete() returns trigger
language plpgsql as $$
declare ws uuid := row_workspace(to_jsonb(new), tg_table_name);
begin
  if new.deleted_at is distinct from old.deleted_at and auth.uid() is not null and not is_admin(ws) then
    raise exception 'FORBIDDEN: solo un administrador puede eliminar o recuperar registros';
  end if;
  return new;
end $$;
do $$
declare t text;
begin
  foreach t in array array['plants','fertilizer_products','schedule_events','plant_photos',
                           'uploaded_guides','weather_locations','workspaces'] loop
    execute format('create trigger %I_admin_delete before update of deleted_at on %I
                    for each row execute function require_admin_for_delete()', t, t);
  end loop;
end $$;

-- ───────────── Historial de modificaciones ─────────────
create function log_history() returns trigger
language plpgsql security definer set search_path = public as $$
declare r jsonb; ws uuid;
begin
  r  := to_jsonb(case when tg_op = 'DELETE' then old else new end);
  ws := row_workspace(r, tg_table_name);
  if ws is null then return null; end if;   -- borrado en cascada de un espacio completo
  insert into activity_history (workspace_id, entity, entity_id, action, old_data, new_data, changed_by)
  values (ws, tg_table_name, (r->>'id')::uuid, lower(tg_op),
          case when tg_op <> 'INSERT' then to_jsonb(old) end,
          case when tg_op <> 'DELETE' then to_jsonb(new) end,
          auth.uid());
  return null;
end $$;
do $$
declare t text;
begin
  foreach t in array array['plants','plant_photos','fertilizer_products','schedule_events',
                           'activity_records','extracted_guide_data','weekly_photo_records'] loop
    execute format('create trigger %I_history after insert or update or delete on %I
                    for each row execute function log_history()', t, t);
  end loop;
end $$;

-- Altas y bajas de miembros van al registro de auditoría
create function audit_members() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into audit_logs (workspace_id, user_id, action, entity, detail)
  values (coalesce(new.workspace_id, old.workspace_id), auth.uid(), 'member_' || lower(tg_op), 'workspace_members',
          jsonb_build_object('member', coalesce(new.user_id, old.user_id),
                             'old_role', old.role, 'new_role', new.role));
  return null;
end $$;
create trigger workspace_members_audit after insert or update or delete on workspace_members
  for each row execute function audit_members();

-- ───────────── RPC: confirmar, corregir y reprogramar actividades ─────────────
create function complete_event(p_event uuid, p_weather jsonb default null, p_notes text default null)
returns schedule_events language plpgsql security invoker set search_path = public as $$
declare ev schedule_events; tz text;
begin
  select * into ev from schedule_events where id = p_event and deleted_at is null for update;
  if not found then raise exception 'NOT_FOUND: actividad inexistente o sin acceso'; end if;
  if ev.status = 'done' then raise exception 'ALREADY_DONE: la actividad ya fue confirmada'; end if;
  select timezone into tz from workspaces where id = ev.workspace_id;

  update schedule_events set status = 'done', notes = coalesce(p_notes, notes)
  where id = p_event returning * into ev;
  if ev.status <> 'done' then raise exception 'FORBIDDEN: sin permiso para confirmar'; end if;

  insert into activity_records (workspace_id, event_id, plant_id, kind, product_id, quantity, unit,
                                original_date, effective_date, effective_at, week_number,
                                performed_by, notes, weather_snapshot)
  values (ev.workspace_id, ev.id, ev.plant_id, ev.kind, ev.product_id, ev.quantity, ev.unit,
          ev.original_date, (now() at time zone tz)::date, now(), ev.week_number,
          auth.uid(), p_notes, p_weather);
  return ev;
end $$;

create function undo_complete_event(p_event uuid, p_reason text default null)
returns schedule_events language plpgsql security invoker set search_path = public as $$
declare ev schedule_events; tz text; today date;
begin
  select * into ev from schedule_events where id = p_event and deleted_at is null for update;
  if not found then raise exception 'NOT_FOUND: actividad inexistente o sin acceso'; end if;
  if ev.status <> 'done' then raise exception 'NOT_DONE: la actividad no está confirmada'; end if;
  select timezone into tz from workspaces where id = ev.workspace_id;
  today := (now() at time zone tz)::date;

  update activity_records set voided_at = now(), voided_by = auth.uid(),
         notes = concat_ws(' | ', notes, 'Anulado: ' || coalesce(p_reason, 'corrección'))
  where event_id = p_event and voided_at is null;

  update schedule_events
     set status = case when scheduled_date < today then 'overdue'::event_status else 'pending'::event_status end
   where id = p_event returning * into ev;
  return ev;
end $$;

create function reschedule_event(p_event uuid, p_new_date date, p_override boolean default false)
returns jsonb language plpgsql security invoker set search_path = public as $$
declare ev schedule_events; tz text; today date; c jsonb := '[]'::jsonb; clash record;
begin
  select * into ev from schedule_events where id = p_event and deleted_at is null for update;
  if not found then raise exception 'NOT_FOUND: actividad inexistente o sin acceso'; end if;
  if ev.status = 'done' then raise exception 'ALREADY_DONE: corregí la confirmación antes de reprogramar'; end if;
  select timezone into tz from workspaces where id = ev.workspace_id;
  today := (now() at time zone tz)::date;
  if p_new_date < today then raise exception 'PAST_DATE: no se puede reprogramar a una fecha pasada'; end if;

  if ev.not_before is not null and p_new_date < ev.not_before then
    c := c || jsonb_build_object('conflict','not_before','detail','Anterior a la fecha mínima ' || ev.not_before);
  end if;
  if ev.not_after is not null and p_new_date > ev.not_after then
    c := c || jsonb_build_object('conflict','not_after','detail','Posterior a la fecha máxima ' || ev.not_after);
  end if;
  if ev.min_interval_days is not null then
    for clash in
      select scheduled_date from schedule_events e
      where e.plant_id = ev.plant_id and e.kind = ev.kind
        and e.product_id is not distinct from ev.product_id
        and e.id <> ev.id and e.deleted_at is null
        and abs(e.scheduled_date - p_new_date) < ev.min_interval_days
    loop
      c := c || jsonb_build_object('conflict','min_interval',
             'detail','Menos de ' || ev.min_interval_days || ' días respecto de la actividad del ' || clash.scheduled_date);
    end loop;
  end if;

  if jsonb_array_length(c) > 0 then
    insert into schedule_conflicts (event_id, conflict, detail, attempted_date, detected_by, overridden)
    select p_event, x->>'conflict', x->>'detail', p_new_date, auth.uid(), p_override
    from jsonb_array_elements(c) x;
    if not p_override then
      return jsonb_build_object('rescheduled', false, 'conflicts', c);
    end if;
  end if;

  update schedule_events set scheduled_date = p_new_date, status = 'rescheduled' where id = p_event;
  return jsonb_build_object('rescheduled', true, 'conflicts', c);
end $$;

create function postpone_photo_task(p_task uuid, p_new_date date)
returns weekly_photo_records language plpgsql security invoker set search_path = public as $$
declare t weekly_photo_records;
begin
  update weekly_photo_records
     set current_due_date = p_new_date, status = 'postponed', postponed_count = postponed_count + 1
   where id = p_task and status <> 'done' returning * into t;
  if not found then raise exception 'NOT_FOUND: tarea inexistente, sin acceso o ya cumplida'; end if;
  return t;
end $$;

-- ───────────── RPC: invitaciones, cuenta ─────────────
create extension if not exists pgcrypto;

create function create_invite(p_workspace uuid, p_email text, p_role member_role default 'viewer')
returns text language plpgsql security definer set search_path = public, extensions as $$
declare tok text := encode(gen_random_bytes(24), 'hex');
begin
  if not is_admin(p_workspace) then raise exception 'FORBIDDEN: solo administradores invitan'; end if;
  insert into workspace_invites (workspace_id, email, role, token_hash, created_by)
  values (p_workspace, lower(p_email), p_role, encode(digest(tok, 'sha256'), 'hex'), auth.uid());
  return tok;     -- se entrega una sola vez; en la base solo queda el hash
end $$;

create function accept_invite(p_token text) returns uuid
language plpgsql security definer set search_path = public, extensions as $$
declare inv workspace_invites; my_email text;
begin
  select * into inv from workspace_invites
   where token_hash = encode(digest(p_token, 'sha256'), 'hex')
     and accepted_at is null and expires_at > now() for update;
  if not found then raise exception 'INVITE_INVALID: invitación inexistente, usada o vencida'; end if;
  select lower(email) into my_email from profiles where id = auth.uid();
  if inv.email is not null and inv.email <> my_email then
    raise exception 'INVITE_INVALID: la invitación es para otro correo';
  end if;
  insert into workspace_members (workspace_id, user_id, role, invited_by)
  values (inv.workspace_id, auth.uid(), inv.role, inv.created_by)
  on conflict (workspace_id, user_id) do nothing;
  update workspace_invites set accepted_by = auth.uid(), accepted_at = now() where id = inv.id;
  return inv.workspace_id;
end $$;

-- Eliminación de cuenta: traspasa la titularidad o elimina los espacios que quedarían huérfanos
create function delete_my_account() returns void
language plpgsql security definer set search_path = public, auth as $$
declare me uuid := auth.uid(); w record; successor uuid;
begin
  if me is null then raise exception 'UNAUTHENTICATED'; end if;
  -- Espacios de los que soy titular: se traspasan (prefiriendo administradores) o se eliminan si quedo solo
  for w in select id from workspaces where owner_id = me loop
    select user_id into successor from workspace_members
     where workspace_id = w.id and user_id <> me
     order by (role = 'admin') desc, created_at limit 1;
    if successor is null then
      delete from workspaces where id = w.id;
    else
      update workspace_members set role = 'admin' where workspace_id = w.id and user_id = successor;
      update workspaces set owner_id = successor where id = w.id;
    end if;
  end loop;
  -- Espacios ajenos donde yo era el único administrador: asciende al miembro más antiguo
  for w in select workspace_id from workspace_members m where user_id = me and role = 'admin'
           and not exists (select 1 from workspace_members o
                           where o.workspace_id = m.workspace_id and o.role = 'admin' and o.user_id <> me) loop
    update workspace_members set role = 'admin'
     where workspace_id = w.workspace_id and user_id = (
       select user_id from workspace_members where workspace_id = w.workspace_id and user_id <> me
       order by created_at limit 1);
  end loop;
  insert into audit_logs (user_id, action, entity) values (me, 'account_deleted', 'profiles');
  delete from auth.users where id = me;
end $$;

-- ───────────── Tareas programadas (solo service_role) ─────────────
create function mark_overdue_events() returns integer
language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  with upd as (
    update schedule_events e set status = 'overdue'
    from workspaces w
    where w.id = e.workspace_id and e.deleted_at is null
      and e.status in ('pending','rescheduled')
      and e.scheduled_date < (now() at time zone w.timezone)::date
    returning e.id)
  select count(*) into n from upd;
  return n;
end $$;

create function generate_weekly_photo_tasks() returns integer
language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  with ins as (
    insert into weekly_photo_records (plant_id, week_number, original_due_date, current_due_date)
    select p.id,
           floor(((now() at time zone w.timezone)::date - p.sprout_date) / 7.0)::int + 1,
           p.sprout_date + 7 * floor(((now() at time zone w.timezone)::date - p.sprout_date) / 7)::int,
           p.sprout_date + 7 * floor(((now() at time zone w.timezone)::date - p.sprout_date) / 7)::int
    from plants p join workspaces w on w.id = p.workspace_id
    where p.deleted_at is null and p.archived_at is null
      and (now() at time zone w.timezone)::date >= p.sprout_date
    on conflict (plant_id, week_number) do nothing
    returning 1)
  select count(*) into n from ins;
  return n;
end $$;

revoke all on function mark_overdue_events(), generate_weekly_photo_tasks() from public, anon, authenticated;
grant execute on function mark_overdue_events(), generate_weekly_photo_tasks() to service_role;

-- Vista con edad y semana calculadas (la fecha de brote es la referencia)
create view plants_with_age with (security_invoker = true) as
select p.*,
       ((now() at time zone w.timezone)::date - p.sprout_date)                      as age_days,
       floor(greatest(((now() at time zone w.timezone)::date - p.sprout_date), 0) / 7.0)::int + 1 as week_number
from plants p join workspaces w on w.id = p.workspace_id;

-- ═════════════ ROW LEVEL SECURITY ═════════════
do $$
declare t text;
begin
  for t in select tablename from pg_tables where schemaname = 'public' loop
    execute format('alter table %I enable row level security', t);
  end loop;
end $$;

-- Perfiles y ajustes personales
create policy profiles_select on profiles for select using (id = auth.uid() or shares_workspace(id));
create policy profiles_update on profiles for update using (id = auth.uid()) with check (id = auth.uid());
create policy settings_all on user_settings for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy notifprefs_all on notification_preferences for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy devices_all on device_tokens for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy notifications_select on notifications for select using (user_id = auth.uid());
create policy notifications_update on notifications for update using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Espacios y miembros
create policy ws_select on workspaces for select using (is_member(id) and deleted_at is null);
create policy ws_insert on workspaces for insert with check (owner_id = auth.uid());
create policy ws_update on workspaces for update using (is_admin(id)) with check (is_admin(id));
create policy ws_delete on workspaces for delete using (is_admin(id));

create policy members_select on workspace_members for select using (is_member(workspace_id));
create policy members_update on workspace_members for update using (is_admin(workspace_id)) with check (is_admin(workspace_id));
create policy members_delete on workspace_members for delete using (is_admin(workspace_id) or user_id = auth.uid());
-- Las altas de miembros ocurren solo vía accept_invite() / trigger de creación (sin política INSERT).

create policy invites_admin on workspace_invites for all using (is_admin(workspace_id)) with check (is_admin(workspace_id));

-- Tablas con workspace_id: leer = miembro · escribir = admin/editor · borrar = admin
do $$
declare t text;
begin
  foreach t in array array['weather_locations','plants','fertilizer_products','uploaded_guides',
                           'schedule_events','activity_records'] loop
    execute format('create policy %I_select on %I for select using (is_member(workspace_id))', t, t);
    execute format('create policy %I_insert on %I for insert with check (can_edit(workspace_id))', t, t);
    execute format('create policy %I_update on %I for update using (can_edit(workspace_id)) with check (can_edit(workspace_id))', t, t);
    execute format('create policy %I_delete on %I for delete using (is_admin(workspace_id))', t, t);
  end loop;
end $$;

-- Quién figura como responsable no puede falsearse
drop policy activity_records_insert on activity_records;
create policy activity_records_insert on activity_records for insert
  with check (can_edit(workspace_id) and performed_by = auth.uid());

-- Tablas hijas de una planta
do $$
declare t text;
begin
  foreach t in array array['plant_locations','plant_photos','weekly_photo_records','plant_products','ai_analysis'] loop
    execute format('create policy %I_select on %I for select using (is_member(plant_ws(plant_id)))', t, t);
  end loop;
  foreach t in array array['plant_locations','plant_photos','weekly_photo_records','plant_products'] loop
    execute format('create policy %I_insert on %I for insert with check (can_edit(plant_ws(plant_id)))', t, t);
    execute format('create policy %I_update on %I for update using (can_edit(plant_ws(plant_id))) with check (can_edit(plant_ws(plant_id)))', t, t);
    execute format('create policy %I_delete on %I for delete using (is_admin(plant_ws(plant_id)))', t, t);
  end loop;
end $$;

-- Análisis de IA: los escribe solo el backend (service_role); los miembros pueden leer
create policy ai_findings_select on ai_findings for select
  using (is_member(plant_ws((select plant_id from ai_analysis a where a.id = analysis_id))));

-- Clima: lectura por miembros; escritura solo backend
create policy weather_records_select on weather_records for select using (is_member(location_ws(location_id)));
create policy weather_alerts_select on weather_alerts for select using (is_member(location_ws(location_id)));

-- Guías extraídas
create policy extracted_select on extracted_guide_data for select using (is_member(guide_ws(guide_id)));
create policy extracted_update on extracted_guide_data for update
  using (can_edit(guide_ws(guide_id))) with check (can_edit(guide_ws(guide_id)));

-- Conflictos
create policy conflicts_select on schedule_conflicts for select
  using (is_member((select workspace_id from schedule_events e where e.id = event_id)));
create policy conflicts_insert on schedule_conflicts for insert
  with check (can_edit((select workspace_id from schedule_events e where e.id = event_id)));

-- Alertas
create policy alerts_select on alerts for select using (is_member(workspace_id));
create policy alerts_update on alerts for update using (can_edit(workspace_id)) with check (can_edit(workspace_id));

-- Asistente: cada usuario ve solo sus conversaciones
create policy conv_all on ai_conversations for all
  using (user_id = auth.uid() and is_member(workspace_id))
  with check (user_id = auth.uid() and is_member(workspace_id));
create policy msgs_all on ai_messages for all
  using (exists (select 1 from ai_conversations c where c.id = conversation_id and c.user_id = auth.uid()))
  with check (exists (select 1 from ai_conversations c where c.id = conversation_id and c.user_id = auth.uid()));

-- Historial y auditoría (solo lectura)
create policy history_select on activity_history for select using (is_member(workspace_id));
create policy audit_select on audit_logs for select using (workspace_id is not null and is_admin(workspace_id));

-- ───────────── Privilegios ─────────────
revoke all on all tables in schema public from anon;
grant usage on schema public to authenticated;
grant select, insert, update, delete on all tables in schema public to authenticated;
grant usage, select on all sequences in schema public to authenticated;
-- Escrituras reservadas al backend: ningún cliente puede crearlas
revoke insert, update, delete on ai_analysis, ai_findings, weather_records, weather_alerts,
  alerts, notifications, activity_history, audit_logs from authenticated;
grant update (read_at, archived_at) on notifications to authenticated;
grant update (resolved_at) on alerts to authenticated;
