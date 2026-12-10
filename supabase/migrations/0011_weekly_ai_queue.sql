-- Cola persistente: fotos válidas pendientes de análisis semanal.
-- La cola no llama al proveedor; sólo el cron habilitado explícitamente puede hacerlo.
create table if not exists public.photo_analysis_jobs (
  photo_id uuid primary key references public.plant_photos(id) on delete cascade,
  plant_id uuid not null references public.plants(id) on delete cascade,
  requested_by uuid references auth.users(id) on delete set null,
  status text not null default 'queued'
    check (status in ('queued','processing','done')),
  attempts integer not null default 0 check (attempts between 0 and 100),
  enqueued_at timestamptz not null default now(),
  claimed_at timestamptz,
  next_attempt_at timestamptz not null default now(),
  finished_at timestamptz,
  last_error text
);
create index if not exists photo_jobs_status_v11
  on public.photo_analysis_jobs(status,enqueued_at) where status='queued';

alter table public.photo_analysis_jobs enable row level security;
create policy photo_jobs_read_v11 on public.photo_analysis_jobs for select to authenticated
  using(public.is_member(public.plant_ws(plant_id)));

-- La inserción se hace exclusivamente por trigger; usuarios no pueden alterar la cola.
create or replace function public.queue_photo_analysis_v11()
returns trigger language plpgsql security definer set search_path=public as $$
begin
  insert into public.photo_analysis_jobs(photo_id,plant_id,requested_by)
    values(new.id,new.plant_id,new.uploaded_by)
    on conflict(photo_id) do nothing;
  return new;
end $$;
create trigger queue_photo_analysis_v11 after insert on public.plant_photos
for each row execute function public.queue_photo_analysis_v11();

-- Una sola extracción atómica por invocación, priorizando la fotografía reciente.
-- La tarea bloqueada por timeout vuelve a estar disponible tras 30 minutos.
create or replace function public.claim_photo_analysis_v11()
returns table(photo_id uuid,plant_id uuid,requested_by uuid)
language plpgsql security definer set search_path=public as $$
declare picked uuid;
begin
  if auth.role() <> 'service_role' then
    raise exception 'FORBIDDEN' using errcode='42501';
  end if;
  select j.photo_id into picked
  from public.photo_analysis_jobs j
  join public.plant_photos p on p.id=j.photo_id and p.deleted_at is null
  join public.plants pl on pl.id=p.plant_id and pl.deleted_at is null
  where (j.status='queued' or
    (j.status='processing' and j.claimed_at<now()-interval '30 minutes'))
    and j.attempts < 100 and j.next_attempt_at<=now()
  order by j.enqueued_at desc
  for update of j skip locked limit 1;
  if picked is null then return; end if;
  update public.photo_analysis_jobs j set status='processing',claimed_at=now(),
    attempts=j.attempts+1,last_error=null where j.photo_id=picked;
  return query select j.photo_id,j.plant_id,j.requested_by
    from public.photo_analysis_jobs j where j.photo_id=picked;
end $$;
revoke all on function public.claim_photo_analysis_v11() from public,anon,authenticated;
grant execute on function public.claim_photo_analysis_v11() to service_role;
