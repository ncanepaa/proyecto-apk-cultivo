-- 0013: Archivo PDF privado de sólo lectura y cierre irreversible.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('cycle-reports','cycle-reports',false,15728640,array['application/pdf'])
on conflict(id) do nothing;

-- Ruta del archivo: <owner_user_id>/<plant_id>/informe.pdf
create policy cycle_reports_storage_read_v13 on storage.objects
  for select to authenticated using(
    bucket_id='cycle-reports'
    and (string_to_array(storage.objects.name,'/'))[1]=(select auth.uid())::text
  );
create policy cycle_reports_storage_insert_v13 on storage.objects
  for insert to authenticated with check(
    bucket_id='cycle-reports'
    and (string_to_array(storage.objects.name,'/'))[1]=(select auth.uid())::text
    and (string_to_array(storage.objects.name,'/'))[3]='informe.pdf'
    and exists(
      select 1 from public.plants p
      join public.workspaces w on w.id=p.workspace_id
      where p.id::text=(string_to_array(storage.objects.name,'/'))[2]
        and w.owner_id=(select auth.uid())
        and p.postharvest_stage='complete'
        and p.cycle_closed_at is null
    )
  );
-- Permitir limpiar una carga interrumpida exclusivamente antes del cierre.
-- Tras cycle_closed_at, el PDF es inmutable y no se puede borrar.
create policy cycle_reports_storage_retry_v13 on storage.objects
 for delete to authenticated using (
  bucket_id='cycle-reports'
  and (string_to_array(storage.objects.name,'/'))[1]=(select auth.uid())::text
  and exists(
    select 1 from public.plants p
    join public.workspaces w on w.id=p.workspace_id
    where p.id::text=(string_to_array(storage.objects.name,'/'))[2]
      and w.owner_id=(select auth.uid()) and p.cycle_closed_at is null
  )
);
-- No se permiten actualizaciones de archivos ya cargados.


create table if not exists public.cycle_reports(
 plant_id uuid primary key references public.plants(id) on delete cascade,
 owner_id uuid not null references auth.users(id) on delete cascade,
 storage_path text not null unique,
 sha256 text not null check(sha256~'^[0-9a-f]{64}$'),
 byte_count integer not null check(byte_count between 200 and 15728640),
 photo_count integer not null check(photo_count>=0),
 created_at timestamptz not null default now(),
 photos_cleaned_at timestamptz
);
alter table public.cycle_reports enable row level security;
create policy cycle_reports_read_v13 on public.cycle_reports
 for select to authenticated using(owner_id=(select auth.uid()));
revoke insert,update,delete on public.cycle_reports from authenticated;
grant select on public.cycle_reports to authenticated;

-- Cierre transaccional exclusivo del servicio, sólo tras verificar
-- el PDF privado ya cargado en Storage.
create or replace function public.close_cycle_v13(
 p_plant uuid,p_owner uuid,p_path text,p_hash text,p_size integer,p_photos integer
) returns boolean language plpgsql security definer set search_path=public as $$
declare p public.plants%rowtype;
begin
 if auth.role()<>'service_role' then
   raise exception 'FORBIDDEN' using errcode='42501';
 end if;
 select * into p from public.plants where id=p_plant for update;
 if not found then raise exception 'PLANT_NOT_FOUND'; end if;
 if not exists(select 1 from public.workspaces
   where id=p.workspace_id and owner_id=p_owner) then
   raise exception 'NOT_OWNER';
 end if;
 if p.cycle_closed_at is not null then return false; end if;
 if p.archived_at is null or p.postharvest_stage<>'complete' then
   raise exception 'POSTHARVEST_INCOMPLETE';
 end if;
 if p_path<>p_owner::text||'/'||p_plant::text||'/informe.pdf' then
   raise exception 'INVALID_REPORT_PATH';
 end if;
 if (select count(*) from public.plant_photos
   where plant_id=p_plant and deleted_at is null)<>p_photos then
   raise exception 'PHOTO_COUNT_CHANGED';
 end if;
 insert into public.cycle_reports(plant_id,owner_id,storage_path,sha256,byte_count,photo_count)
 values(p_plant,p_owner,p_path,p_hash,p_size,p_photos);
 update public.plants set cycle_closed_at=now() where id=p_plant;
 return true;
end $$;
revoke all on function public.close_cycle_v13(uuid,uuid,text,text,integer,integer)
 from public,anon,authenticated;
grant execute on function public.close_cycle_v13(uuid,uuid,text,text,integer,integer)
 to service_role;

-- Restringir mutaciones sobre un ciclo cerrado, con excepción de metadatos
-- de archivo manejados exclusivamente por el backend.
create or replace function public.protect_closed_child_v13()
returns trigger language plpgsql set search_path=public as $$
declare pid uuid;
begin
 pid=case when tg_op='DELETE' then old.plant_id else new.plant_id end;
 if exists(select 1 from public.plants
   where id=pid and cycle_closed_at is not null) then
   raise exception 'CYCLE_CLOSED' using errcode='23514';
 end if;
 if tg_op='DELETE' then return old; end if;
 return new;
end $$;
do $$
declare t text;
begin
 foreach t in array array['schedule_events','activity_records',
  'plant_notes','plant_fertilizer_choices','plant_photos'] loop
  execute format('create trigger %I_no_mutation_closed_v13
   before insert or update or delete on public.%I
   for each row execute function public.protect_closed_child_v13()',t,t);
 end loop;
end $$;
