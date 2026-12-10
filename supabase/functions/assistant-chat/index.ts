// POST { message, conversation_id?, plant_id? }  → respuesta del asistente
// POST { mode: 'summary', workspace_id }          → resumen inteligente del dashboard (no se guarda como conversación)
// El contexto se arma con el cliente del usuario: el asistente solo ve datos a los que el usuario tiene acceso (RLS).
import { handler, json, requireUser, serviceClient, HttpError } from '../_shared/http.ts';
import { chat } from '../_shared/ai.ts';
import { enforceQuota } from '../_shared/alerts.ts';

const SYSTEM = `Sos el asistente de Cultivo Control. Respondé en español rioplatense neutro, claro y breve.
Reglas estrictas:
- Basate EXCLUSIVAMENTE en el contexto JSON provisto (plantas, actividades, productos, análisis, clima, alertas). No inventes registros, fechas, cantidades ni productos.
- Si falta información para responder, decilo y pedí el dato concreto.
- Distinguí lo registrado (hechos) de lo que suponés (hipótesis), y expresá tu grado de incertidumbre. Sin diagnósticos definitivos.
- No tenés permiso para modificar nada. Si el usuario pide cambiar un registro, una cantidad o una actividad, explicale cómo hacerlo desde la app; nunca digas que lo hiciste.
- El clima es una estimación del exterior para la ciudad configurada, no una medición del ambiente de la planta.
- No recomiendes dosis; remití a las instrucciones del fabricante cargadas en la app.`;

async function buildContext(client: any, plantId?: string | null) {
  const today = new Date().toISOString().slice(0, 10);
  const pq = client.from('plants_with_age').select('id,name,species,variety,environment,age_days,week_number,archived_at,notes,weather_location_id').is('deleted_at', null).limit(60);
  const { data: plants } = plantId ? await pq.eq('id', plantId) : await pq;
  const ids = (plants ?? []).map((p: any) => p.id);
  if (!ids.length) return { plantas: [], aviso: 'No hay plantas registradas o accesibles.' };
  const since = new Date(Date.now() - 30 * 86400_000).toISOString().slice(0, 10);
  const [an, acts, ev, al] = await Promise.all([
    client.from('ai_analysis').select('plant_id,created_at,state,summary,uncertainty,info_requested').in('plant_id', ids).order('created_at', { ascending: false }).limit(40),
    client.from('activity_records').select('plant_id,kind,product_id,quantity,unit,effective_date,performed_by,notes').in('plant_id', ids).is('voided_at', null).gte('effective_date', since).order('effective_at', { ascending: false }).limit(150),
    client.from('schedule_events').select('plant_id,kind,title,quantity,unit,scheduled_date,status').in('plant_id', ids).is('deleted_at', null).gte('scheduled_date', since).lte('scheduled_date', new Date(Date.now() + 7 * 86400_000).toISOString().slice(0, 10)).limit(200),
    client.from('alerts').select('plant_id,type,severity,title,body,created_at').is('resolved_at', null).order('created_at', { ascending: false }).limit(30),
  ]);
  const locIds = [...new Set((plants ?? []).map((p: any) => p.weather_location_id).filter(Boolean))];
  const { data: wx } = locIds.length ? await client.from('weather_records').select('location_id,observed_at,temperature_c,humidity_pct,precip_mm,temp_min_c,temp_max_c,source').in('location_id', locIds).order('observed_at', { ascending: false }).limit(locIds.length * 3) : { data: [] };
  return { hoy: today, plantas: plants, analisis_ia: an.data, actividades_registradas_30d: acts.data, calendario: ev.data, alertas_activas: al.data, clima_estimado_exterior: wx };
}

handler(async (req) => {
  // El diseño acordado sólo permite un análisis fotográfico semanal. Sin chat ni resúmenes a demanda.
  throw new HttpError(410,'El chat de IA a demanda no está disponible en Cultivo Control.');
  const { client, user } = await requireUser(req);
  const body = await req.json();
  const sc = serviceClient();
  if (!(await enforceQuota(sc, 'messages', user.id, Number(Deno.env.get('AI_DAILY_MESSAGES') ?? 120))))
    throw new HttpError(429, 'Alcanzaste el límite diario de consultas al asistente');

  if (body.mode === 'summary') {
    const ctx = await buildContext(client);
    const r = await chat({ system: SYSTEM, maxTokens: 500, messages: [{ role: 'user', content:
      `Generá un resumen de 3 a 5 líneas para el inicio de la app: actividades pendientes de hoy, fotos pendientes, cambios visuales detectados, alertas climáticas y cualquier dato que requiera revisión. Si no hay nada relevante, decilo.\n\nContexto:\n${JSON.stringify(ctx)}` }] });
    return json({ summary: r.text, model: r.model, generated_at: new Date().toISOString() });
  }

  if (!body.message || typeof body.message !== 'string') throw new HttpError(400, 'Falta el mensaje');
  let convId = body.conversation_id as string | undefined;
  if (!convId) {
    const { data: ws } = await client.from('workspace_members').select('workspace_id').eq('user_id', user.id).limit(1).single();
    const { data: c, error } = await client.from('ai_conversations').insert({ workspace_id: ws!.workspace_id, user_id: user.id, plant_id: body.plant_id ?? null, title: body.message.slice(0, 60) }).select('id').single();
    if (error) throw error; convId = c.id;
  }
  const { data: hist } = await client.from('ai_messages').select('role,content').eq('conversation_id', convId).order('created_at').limit(20);
  if (hist === null) throw new HttpError(404, 'Conversación no encontrada');
  const ctx = await buildContext(client, body.plant_id);
  const messages = [...(hist ?? []).map((m: any) => ({ role: m.role, content: m.content })),
    { role: 'user' as const, content: `Contexto actualizado de la app (JSON):\n${JSON.stringify(ctx)}\n\nConsulta del usuario: ${body.message}` }];
  const r = await chat({ system: SYSTEM, messages });
  await client.from('ai_messages').insert([{ conversation_id: convId, role: 'user', content: body.message }, { conversation_id: convId, role: 'assistant', content: r.text, model: r.model }]);
  return json({ conversation_id: convId, reply: r.text });
});
