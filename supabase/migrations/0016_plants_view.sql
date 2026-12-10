-- La vista original se creó antes de añadir campos del asistente,
-- altura y poscosecha. PostgreSQL congela la expansión de p.* al crear vistas:
-- nueva vista con todas las columnas vigentes sin alterar la API anterior.
create view public.plants_with_age_v2 with (security_invoker=true) as
select p.*,
       ((now() at time zone w.timezone)::date - p.sprout_date) as age_days,
       floor(greatest(((now() at time zone w.timezone)::date - p.sprout_date),0)/7.0)::int+1 as week_number
from public.plants p join public.workspaces w on w.id=p.workspace_id;
grant select on public.plants_with_age_v2 to authenticated;
