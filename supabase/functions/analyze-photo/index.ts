// POST { photo_id, trigger?: 'auto' | 'manual' }  — Análisis de salud vegetal sobre una fotografía real.
import { handler, json, requireCron, serviceClient, HttpError, toBase64 } from '../_shared/http.ts';
import { structured, MODEL } from '../_shared/ai.ts';
import { validateHealthAnalysis } from '../_shared/ai_schema.ts';
import { createAlert, enforceQuota } from '../_shared/alerts.ts';

const SYSTEM = `Sos un asistente de observación de cultivos dentro de la app Cultivo Control. Respondé siempre en español rioplatense neutro.
Reglas estrictas:
1. Separá con claridad lo que VES en la fotografía (kind="observation") de lo que SUPONÉS (kind="hypothesis"). Nunca presentes una hipótesis como hecho.
2. No emitas diagnósticos definitivos. Si la foto es borrosa, está mal iluminada, no muestra la planta o falta contexto, usá state="gray", uncertainty="high" y pedí lo que falta en info_requested.
3. Compará con la fotografía anterior solo si se te entrega; si no hay anterior, historical_comparison debe ser null.
4. Usá únicamente los datos de contexto provistos (edad, actividades, clima). No inventes riegos, productos ni fechas. El clima es una estimación exterior de la ciudad, no una medición del ambiente de la planta.
5. No recomiendes dosis ni cantidades de productos.
Estados: green=sin anomalías visibles; yellow=requiere observación; orange=anomalía relevante; red=requiere revisión prioritaria; gray=información insuficiente.`;

const TOOL = {
  name: 'report_analysis',
  description: 'Informa el resultado del análisis visual de la planta.',
  input_schema: {
    type: 'object',
    required: ['state', 'summary', 'importance', 'uncertainty', 'findings'],
    properties: {
      state: { enum: ['green', 'yellow', 'orange', 'red', 'gray'] },
      summary: { type: 'string' },
      importance: { enum: ['info', 'low', 'medium', 'high', 'critical'] },
      uncertainty: { enum: ['low', 'medium', 'high'] },
      findings: { type: 'array', items: { type: 'object', required: ['kind', 'category', 'description'], properties: {
        kind: { enum: ['observation', 'hypothesis'] }, category: { type: 'string' }, description: { type: 'string' },
        confidence: { enum: ['low', 'medium', 'high'] } } } },
      historical_comparison: { type: ['string', 'null'] },
      info_requested: { type: ['string', 'null'] },
    },
  },
};

handler(async (req) => {
  requireCron(req); // Sólo la tarea programada puede solicitar el análisis.
  const sc=serviceClient();
  const { photo_id, trigger = 'auto' } = await req.json();
  if (!photo_id) throw new HttpError(400, 'Falta photo_id');
  if(trigger!=='auto') throw new HttpError(403,'Los análisis de IA manuales están deshabilitados.');
  if(Deno.env.get('AI_ENABLED')!=='true' || Deno.env.get('AI_FREE_ONLY')!=='true' ||
     (Deno.env.get('AI_PROVIDER')??'gemini').toLowerCase()!=='gemini')
    throw new HttpError(503,'El análisis está pendiente hasta verificar la disponibilidad gratuita.');

  // RLS: si el usuario no pertenece al espacio, esta consulta no devuelve nada.
  const { data: photo } = await sc.from('plant_photos').select('*, plants(*)').eq('id', photo_id).is('deleted_at', null).maybeSingle();
  if (!photo) throw new HttpError(404, 'Fotografía no encontrada');
  const plant = photo.plants;

  // No analizar dos veces la misma foto ni una planta más de una vez cada 7 días.
  const {data: existing,error: existingError}=await sc.from('ai_analysis').select('id,photo_id,created_at')
    .eq('plant_id',plant.id).order('created_at',{ascending:false}).limit(1);
  if(existingError)throw existingError;
  if(existing?.[0]?.photo_id===photo_id)throw new HttpError(409,'La foto ya tiene un análisis.');
  if(existing?.[0] && Date.now()-new Date(existing[0].created_at).getTime()<7*86400_000)
    throw new HttpError(429,'Esta planta ya recibió su análisis semanal.');
  // Fallar cerrado: límites desconocidos o errores consultando cuotas impiden llamar al proveedor.
  const globalLimit=Number(Deno.env.get('AI_DAILY_ANALYSES_GLOBAL')??'0');
  const userLimit=Number(Deno.env.get('AI_DAILY_ANALYSES_USER')??'0');
  const since=new Date(Date.now()-86400_000).toISOString();
  if(!Number.isInteger(globalLimit)||globalLimit<=0||!Number.isInteger(userLimit)||userLimit<=0)
    throw new HttpError(503,'No están configurados los límites gratuitos.');
  const [globalQ,userQ]=await Promise.all([
    sc.from('ai_analysis').select('id',{count:'exact',head:true}).gte('created_at',since),
    sc.from('ai_analysis').select('id',{count:'exact',head:true}).eq('requested_by',photo.uploaded_by).gte('created_at',since),
  ]);
  if(globalQ.error||userQ.error)throw new HttpError(503,'No se pudo verificar el cupo gratuito.');
  if((globalQ.count??globalLimit)>=globalLimit||(userQ.count??userLimit)>=userLimit)
    throw new HttpError(429,'Cupo gratuito agotado. La foto queda disponible para un análisis posterior.');


  const download = async (path: string) => {
    const { data, error } = await sc.storage.from('plant-photos').download(path);
    if (error || !data) throw new HttpError(502, 'No se pudo leer la fotografía almacenada');
    if (data.size > 4_500_000) throw new HttpError(413, 'La fotografía es demasiado grande para analizar; se espera una versión comprimida');
    return { b64: toBase64(await data.arrayBuffer()), type: data.type || 'image/jpeg' };
  };

  const { data: prev } = await sc.from('plant_photos').select('id, storage_path, taken_at, age_days')
    .eq('plant_id', plant.id).is('deleted_at', null).lt('taken_at', photo.taken_at).order('taken_at', { ascending: false }).limit(1);
  const { data: lastAnalyses } = await sc.from('ai_analysis').select('created_at, state, summary').eq('plant_id', plant.id).order('created_at', { ascending: false }).limit(3);
  const { data: acts } = await sc.from('activity_records').select('kind, quantity, unit, effective_date, product_id').eq('plant_id', plant.id).is('voided_at', null).order('effective_at', { ascending: false }).limit(10);

  const ctx = {
    planta: { nombre: plant.name, especie: plant.species, variedad: plant.variety, ambiente: plant.environment },
    foto_actual: { tomada: photo.taken_at, edad_dias: photo.age_days, semana: photo.week_number },
    foto_anterior: prev?.[0] ? { tomada: prev[0].taken_at, edad_dias: prev[0].age_days } : null,
    clima_estimado_exterior: photo.weather_snapshot ?? 'no disponible',
    ultimas_actividades_registradas: acts ?? [],
    analisis_previos: lastAnalyses ?? [],
  };

  const content: any[] = [];
  const cur = await download(photo.storage_path);
  if (prev?.[0]) { const p = await download(prev[0].storage_path); content.push({ type: 'text', text: 'FOTOGRAFÍA ANTERIOR:' }, { type: 'image', source: { type: 'base64', media_type: p.type, data: p.b64 } }); }
  content.push({ type: 'text', text: 'FOTOGRAFÍA ACTUAL (la que se analiza):' }, { type: 'image', source: { type: 'base64', media_type: cur.type, data: cur.b64 } },
    { type: 'text', text: 'Contexto registrado en la app (JSON):\n' + JSON.stringify(ctx) });

  const r = await structured({ system: SYSTEM, messages: [{ role: 'user', content }], tool: TOOL });
  let a;
  try { a = validateHealthAnalysis(r.input); }
  catch (e) { console.error(e); throw new HttpError(502, 'La IA devolvió un análisis inválido; reintentá'); }

  const { data: row, error } = await sc.from('ai_analysis').insert({
    plant_id: plant.id, photo_id, state: a.state, summary: a.summary, importance: a.importance, uncertainty: a.uncertainty,
    historical_comparison: a.historical_comparison, info_requested: a.info_requested, weather_context: photo.weather_snapshot,
    model: r.model || MODEL(), trigger, requested_by: photo.uploaded_by }).select().single();
  if (error) throw error;
  if (a.findings.length) await sc.from('ai_findings').insert(a.findings.map((f) => ({ ...f, analysis_id: row.id })));

  await sc.from('photo_analysis_jobs').update({status:'done',finished_at:new Date().toISOString(),last_error:null})
    .eq('photo_id',photo_id);

  if (a.state === 'orange' || a.state === 'red') {
    await createAlert(sc, { workspace_id: plant.workspace_id, plant_id: plant.id, type: 'ai_anomaly',
      severity: a.state === 'red' ? 'high' : 'medium', title: `${plant.name}: ${a.state === 'red' ? 'revisión prioritaria' : 'anomalía relevante'}`,
      body: a.summary, ref_table: 'ai_analysis', ref_id: row.id, dedupe_key: `ai:${row.id}`,
      deep_link: `cultivo://plant/${plant.id}/analysis/${row.id}` });
  }
  return json({ analysis: row, findings: a.findings });
});
