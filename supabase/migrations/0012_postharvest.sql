-- Etapas manuales de poscosecha. Un corte libera el espacio activo sin borrar el historial.
alter table public.plants
 add column if not exists cut_at timestamptz,
 add column if not exists postharvest_stage text,
 add column if not exists cycle_closed_at timestamptz;

alter table public.plants add constraint plants_postharvest_stage_v12
  check(postharvest_stage is null or postharvest_stage in ('manicure','drying','curing','complete'));
alter table public.plants add constraint plants_cut_consistency_v12
  check(cut_at is null or archived_at is not null);

create table if not exists public.postharvest_events(
 id uuid primary key default gen_random_uuid(),
 plant_id uuid not null references public.plants(id) on delete cascade,
 previous_stage text,
 next_stage text not null,
 changed_by uuid references auth.users(id) on delete set null,
 changed_at timestamptz not null default now()
);
alter table public.postharvest_events enable row level security;
create policy postharvest_events_read_v12 on public.postharvest_events for select to authenticated
  using(public.is_member(public.plant_ws(plant_id)));
create index postharvest_events_plant_v12
  on public.postharvest_events(plant_id,changed_at desc);

create or replace function public.advance_postharvest_v12()
returns trigger language plpgsql security definer set search_path=public as $$
begin
  if tg_op='UPDATE' and old.cycle_closed_at is not null then
    raise exception 'CYCLE_CLOSED' using errcode='23514';
  end if;
  if new.archived_at is not null and new.cut_at is null then
    new.cut_at=new.archived_at;
  end if;
  if new.cut_at is not null and new.postharvest_stage is null then
    new.postharvest_stage='manicure';
  end if;
  if tg_op='UPDATE' and new.postharvest_stage is distinct from old.postharvest_stage then
    if not (
      (old.postharvest_stage is null and new.postharvest_stage='manicure') or
      (old.postharvest_stage='manicure' and new.postharvest_stage='drying') or
      (old.postharvest_stage='drying' and new.postharvest_stage='curing') or
      (old.postharvest_stage='curing' and new.postharvest_stage='complete')
    ) then
      raise exception 'INVALID_POSTHARVEST_TRANSITION' using errcode='23514';
    end if;
  end if;
  return new;
end $$;
create trigger advance_postharvest_v12
before update on public.plants for each row execute function public.advance_postharvest_v12();

create or replace function public.audit_postharvest_v12()
returns trigger language plpgsql security definer set search_path=public as $$
begin
  if new.postharvest_stage is distinct from old.postharvest_stage then
    insert into public.postharvest_events(plant_id,previous_stage,next_stage,changed_by)
    values(new.id,old.postharvest_stage,new.postharvest_stage,auth.uid());
  end if;
  return new;
end $$;
create trigger audit_postharvest_v12
after update on public.plants for each row execute function public.audit_postharvest_v12();
