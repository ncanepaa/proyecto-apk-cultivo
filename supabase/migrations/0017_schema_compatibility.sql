-- Compatibilidad de registro de bancos de semillas y alertas climáticas.
alter table public.plants
 add column if not exists seed_bank text;
alter table public.plants add constraint plants_seed_bank_length_v17
 check(seed_bank is null or length(seed_bank)<=160);

-- El pronóstico ahora considera también lluvia probable y UV alto.
alter table public.weather_alerts
 drop constraint if exists weather_alerts_kind_check;
alter table public.weather_alerts
 add constraint weather_alerts_kind_check
 check(kind in ('frost','extreme_temp','heat_wave','storm','hail','strong_wind',
 'temp_swing','official','rain','high_uv'));

-- Actualizar la vista con los campos nuevos del formulario.
drop view if exists public.plants_with_age_v2;
create view public.plants_with_age_v2 with(security_invoker=true) as
select p.*,
       ((now() at time zone w.timezone)::date-p.sprout_date) as age_days,
       floor(greatest(((now() at time zone w.timezone)::date-p.sprout_date),0)/7.0)::int+1 as week_number
from public.plants p join public.workspaces w on w.id=p.workspace_id;
grant select on public.plants_with_age_v2 to authenticated;
