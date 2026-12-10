// POST { location_id, force?: boolean }  (usuario)  ·  POST { all: true } con x-cron-secret (planificador)
// Obtiene clima real de Open-Meteo, lo guarda con caché de 30 min y genera alertas derivadas.
import { handler, json, requireUser, requireCron, serviceClient, HttpError } from '../_shared/http.ts';
import { deriveWeatherAlerts, preventiveAdvice, WEATHER_DISCLAIMER } from '../_shared/weather_rules.ts';
import { createAlert } from '../_shared/alerts.ts';

const CACHE_MIN = 30;
const iso = (s: number) => new Date(s * 1000).toISOString();

async function refresh(sc: ReturnType<typeof serviceClient>, loc: any, force: boolean) {
  const { data: last } = await sc.from('weather_records').select('*').eq('location_id', loc.id).order('observed_at', { ascending: false }).limit(1);
  if (!force && last?.[0] && Date.now() - Date.parse(last[0].fetched_at) < CACHE_MIN * 60_000)
    return { record: last[0], cached: true };

  const u = new URL('https://api.open-meteo.com/v1/forecast');
  u.search = new URLSearchParams({
    latitude: String(loc.latitude), longitude: String(loc.longitude), timezone: 'auto', timeformat: 'unixtime', forecast_days: '7',
    current: 'temperature_2m,relative_humidity_2m,apparent_temperature,precipitation,wind_speed_10m,wind_direction_10m,wind_gusts_10m,cloud_cover',
    hourly: 'temperature_2m,precipitation_probability,precipitation,wind_speed_10m',
    daily: 'temperature_2m_max,temperature_2m_min,sunrise,sunset,uv_index_max,precipitation_sum,precipitation_probability_max,wind_gusts_10m_max,weather_code',
  }).toString();
  const res = await fetch(u);
  if (!res.ok) throw new HttpError(502, 'El servicio meteorológico no respondió');
  const w = await res.json();
  const c = w.current, d = w.daily, off = w.utc_offset_seconds ?? 0;

  const record = {
    location_id: loc.id, observed_at: iso(c.time), source: 'open-meteo', fetched_at: new Date().toISOString(),
    temperature_c: c.temperature_2m, temp_min_c: d.temperature_2m_min[0], temp_max_c: d.temperature_2m_max[0],
    feels_like_c: c.apparent_temperature, humidity_pct: c.relative_humidity_2m,
    precip_prob_pct: d.precipitation_probability_max?.[0] ?? null, precip_mm: c.precipitation,
    wind_kmh: c.wind_speed_10m, wind_dir_deg: c.wind_direction_10m, gust_kmh: c.wind_gusts_10m,
    uv_index: d.uv_index_max[0], cloud_pct: c.cloud_cover, sunrise: iso(d.sunrise[0]), sunset: iso(d.sunset[0]),
    forecast: { daily: d, hourly: w.hourly, utc_offset_seconds: off, disclaimer: WEATHER_DISCLAIMER },
  };
  const { data: saved, error } = await sc.from('weather_records').upsert(record, { onConflict: 'location_id,observed_at,source' }).select().single();
  if (error) throw error;

  // Alertas derivadas (fechas locales de la ubicación)
  const day = (t: number) => new Date((t + off) * 1000).toISOString().slice(0, 10);
  const derived = deriveWeatherAlerts({
    time: d.time.map(day), temperature_2m_min: d.temperature_2m_min, temperature_2m_max: d.temperature_2m_max,
    wind_gusts_10m_max: d.wind_gusts_10m_max, weather_code: d.weather_code,
    precipitation_probability_max:d.precipitation_probability_max,
    precipitation_sum:d.precipitation_sum,uv_index_max:d.uv_index_max });
  if (derived.length) {
    // Cada advertencia y revisión corresponde a una planta exterior concreta.
    const {data: plants,error:plantsError}=await sc.from('plants')
      .select('id,name,workspace_id').eq('weather_location_id',loc.id)
      .eq('environment','outdoor').is('deleted_at',null).is('archived_at',null);
    if(plantsError)throw plantsError;
    for (const a of derived) {
      const { data: existing } = await sc.from('weather_alerts').select('id').eq('location_id', loc.id).eq('kind', a.kind).eq('starts_at', `${a.date}T00:00:00Z`).limit(1);
      if (!existing?.length)
        await sc.from('weather_alerts').insert({ location_id: loc.id, kind: a.kind, severity: a.severity, message: a.message, starts_at: `${a.date}T00:00:00Z`, source: 'derived' });
      for(const plant of plants??[]){
        const advice=preventiveAdvice(a.kind);
        await createAlert(sc,{
          workspace_id:plant.workspace_id,plant_id:plant.id,
          type:'weather',severity:a.severity,
          title:`${plant.name}: alerta de clima`,
          body:`${a.message} Acción opcional: ${advice}`,
          dedupe_key:`wx:${loc.id}:${plant.id}:${a.dedupeKey}`,
          deep_link:`cultivo://plant/${plant.id}`,
        });
        const followUpKinds=['storm','hail','strong_wind','frost','extreme_temp','heat_wave'];
        if(followUpKinds.includes(a.kind)){
          const date=new Date(Date.parse(a.date+'T00:00:00Z')+86400000)
            .toISOString().slice(0,10);
          const title=`Revisar planta después de ${a.kind} (${a.date})`;
          const {data:old,error:oldError}=await sc.from('schedule_events')
            .select('id').eq('plant_id',plant.id)
            .eq('scheduled_date',date).eq('title',title)
            .is('deleted_at',null).limit(1);
          if(oldError)throw oldError;
          if(!old?.length){
            const {error:writeError}=await sc.from('schedule_events').insert({
              workspace_id:plant.workspace_id,plant_id:plant.id,
              kind:'custom',title,original_date:date,scheduled_date:date,
              notes:`Revisar visualmente efectos del clima; ${advice} No confirmar acciones no realizadas.`,
            });
            if(writeError)throw writeError;
          }
        }
      }
    }
  }
  return { record: saved, cached: false };
}

handler(async (req) => {
  const body = await req.json().catch(() => ({}));
  const sc = serviceClient();
  if (body.all) {
    requireCron(req);
    const { data: locs } = await sc.from('weather_locations').select('*').is('deleted_at', null);
    let n = 0;
    for (const loc of locs ?? []) {
      const { count } = await sc.from('plants').select('id', { count: 'exact', head: true }).eq('weather_location_id', loc.id).is('deleted_at', null).is('archived_at', null);
      if (!count) continue;                       // no consultar ubicaciones sin plantas activas (ahorro de cuota)
      try { await refresh(sc, loc, false); n++; } catch (e) { console.error('weather', loc.id, e); }
    }
    return json({ refreshed: n });
  }
  const { client } = await requireUser(req);
  const { data: loc } = await client.from('weather_locations').select('*').eq('id', body.location_id).is('deleted_at', null).maybeSingle();
  if (!loc) throw new HttpError(404, 'Ubicación no encontrada');
  return json(await refresh(sc, loc, !!body.force));
});
