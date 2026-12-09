-- Cultivo Control · Migración 0004 · Confirmación de guías de fertilización
-- El calendario solo se activa con filas que el usuario revisó y confirmó (vista previa editable).

create function confirm_guide(p_extraction uuid, p_plant uuid, p_rows jsonb)
returns integer language plpgsql security invoker set search_path = public as $$
declare ex extracted_guide_data; g uploaded_guides; r jsonb; n integer := 0; ws uuid; pw int;
begin
  select * into ex from extracted_guide_data where id = p_extraction for update;
  if not found then raise exception 'NOT_FOUND: extracción inexistente o sin acceso'; end if;
  if ex.confirmed_at is not null then raise exception 'ALREADY_CONFIRMED: la guía ya fue confirmada'; end if;
  select * into g from uploaded_guides where id = ex.guide_id;
  select workspace_id into ws from plants where id = p_plant;
  if ws is distinct from g.workspace_id then raise exception 'WORKSPACE_MISMATCH: la planta no pertenece al espacio de la guía'; end if;
  if jsonb_typeof(p_rows) <> 'array' or jsonb_array_length(p_rows) = 0 then
    raise exception 'EMPTY: no hay filas confirmadas';
  end if;

  for r in select * from jsonb_array_elements(p_rows) loop
    if (r->>'date') is null or (r->>'kind') not in ('water','product','custom') then
      raise exception 'INVALID_ROW: cada fila necesita fecha y tipo (water, product, custom): %', r;
    end if;
    insert into schedule_events (workspace_id, plant_id, kind, title, product_id, guide_id, quantity, unit,
                                 week_number, original_date, scheduled_date, min_interval_days, notes, created_by)
    values (ws, p_plant, (r->>'kind')::event_kind,
            coalesce(nullif(r->>'title',''), case r->>'kind' when 'water' then 'Riego con agua sola' else 'Aplicación' end),
            nullif(r->>'product_id','')::uuid, g.id,
            nullif(r->>'quantity','')::numeric, nullif(r->>'unit',''),
            nullif(r->>'week','')::int, (r->>'date')::date, (r->>'date')::date,
            nullif(r->>'min_interval_days','')::int, nullif(r->>'notes',''), auth.uid());
    n := n + 1;
  end loop;

  update extracted_guide_data set confirmed_rows = p_rows, confirmed_by = auth.uid(), confirmed_at = now()
   where id = p_extraction;
  update uploaded_guides set status = 'confirmed', plant_id = p_plant where id = g.id;
  return n;
end $$;
