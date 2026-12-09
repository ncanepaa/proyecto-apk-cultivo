// Planificador (cada 5 min, header x-cron-secret):
//  1) genera notificaciones diarias / de seguimiento / de fotos semanales según la hora local de cada usuario;
//  2) envía por FCM las notificaciones pendientes (Android directo; iOS vía APNs configurado en Firebase).
import { handler, json, requireCron, serviceClient, env } from '../_shared/http.ts';

// ───── OAuth de cuenta de servicio de Google (FCM HTTP v1) ─────
const b64u = (b: ArrayBuffer | string) => btoa(typeof b === 'string' ? b : String.fromCharCode(...new Uint8Array(b))).replace(/=/g, '').replace(/\+/g, '-').replace(/\//g, '_');
let cached: { token: string; exp: number } | null = null;
async function fcmToken(sa: any): Promise<string> {
  if (cached && cached.exp > Date.now() + 60_000) return cached.token;
  const now = Math.floor(Date.now() / 1000);
  const head = b64u(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const claim = b64u(JSON.stringify({ iss: sa.client_email, scope: 'https://www.googleapis.com/auth/firebase.messaging', aud: 'https://oauth2.googleapis.com/token', iat: now, exp: now + 3600 }));
  const pem = sa.private_key.replace(/-----[^-]+-----|\s/g, '');
  const key = await crypto.subtle.importKey('pkcs8', Uint8Array.from(atob(pem), (c) => c.charCodeAt(0)), { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['sign']);
  const sig = await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, new TextEncoder().encode(`${head}.${claim}`));
  const r = await fetch('https://oauth2.googleapis.com/token', { method: 'POST', headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion: `${head}.${claim}.${b64u(sig)}` }) });
  if (!r.ok) throw new Error('FCM auth ' + r.status);
  const j = await r.json(); cached = { token: j.access_token, exp: Date.now() + j.expires_in * 1000 }; return j.access_token;
}

// ───── Hora local de cada usuario ─────
function local(tz: string, at = new Date()) {
  const f = new Intl.DateTimeFormat('en-CA', { timeZone: tz, hourCycle: 'h23', year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit' });
  const p = Object.fromEntries(f.formatToParts(at).map((x) => [x.type, x.value]));
  return { date: `${p.year}-${p.month}-${p.day}`, minutes: Number(p.hour) * 60 + Number(p.minute) };
}
const mins = (t: string) => { const [h, m] = t.split(':').map(Number); return h * 60 + m; };
const WINDOW = 180;   // se envía si pasaron menos de 3 h desde el horario elegido (tolera caídas del planificador)

async function schedule(sc: any) {
  const { data: users } = await sc.from('user_settings').select('user_id, timezone, notification_preferences!inner(daily_time, followup_enabled, followup_time, weekly_photo)');
  let created = 0;
  for (const u of users ?? []) {
    const prefs = Array.isArray(u.notification_preferences) ? u.notification_preferences[0] : u.notification_preferences;
    const { date, minutes } = local(u.timezone || 'UTC');
    const { data: mem } = await sc.from('workspace_members').select('workspace_id').eq('user_id', u.user_id);
    const wsIds = (mem ?? []).map((m: any) => m.workspace_id);
    if (!wsIds.length) continue;

    const { data: events } = await sc.from('schedule_events').select('plant_id, kind, title, quantity, unit, status, plants(name)')
      .in('workspace_id', wsIds).eq('scheduled_date', date).is('deleted_at', null).in('status', ['pending', 'rescheduled']);
    const group = (evs: any[]) => {
      const by = new Map<string, string[]>();
      for (const e of evs) { const n = e.plants?.name ?? 'Planta'; (by.get(n) ?? by.set(n, []).get(n)!).push(e.kind === 'water' ? 'riego' : (e.title ?? 'aplicación')); }
      return [...by.entries()].map(([n, a]) => `${n}: ${a.join(', ')}`).join(' · ');
    };
    const once = async (link: string, title: string, body: string) => {
      const { count } = await sc.from('notifications').select('id', { count: 'exact', head: true }).eq('user_id', u.user_id).eq('deep_link', link);
      if (count) return;
      await sc.from('notifications').insert({ user_id: u.user_id, title, body, deep_link: link }); created++;
    };

    // Notificación diaria (agrupa todas las plantas)
    const d = minutes - mins(prefs.daily_time);
    if (d >= 0 && d < WINDOW && events?.length) {
      const plants = new Set(events.map((e: any) => e.plant_id)).size;
      await once(`cultivo://checklist?date=${date}&k=daily`, `Hoy: ${events.length} actividad(es) en ${plants} planta(s)`, group(events));
    }
    // Segunda notificación: solo si siguen pendientes
    const f = minutes - mins(prefs.followup_time);
    if (prefs.followup_enabled && f >= 0 && f < WINDOW && events?.length)
      await once(`cultivo://checklist?date=${date}&k=followup`, `Te faltan ${events.length} actividad(es) por confirmar`, group(events));

    // Foto semanal pendiente (se repite una vez por día hasta que se registre)
    if (prefs.weekly_photo && d >= 0 && d < WINDOW) {
      const { data: tasks } = await sc.from('weekly_photo_records').select('id, week_number, plant_id, plants!inner(name, workspace_id)')
        .in('plants.workspace_id', wsIds).in('status', ['pending', 'postponed']).lte('current_due_date', date);
      for (const t of tasks ?? [])
        await once(`cultivo://plant/${t.plant_id}/photo?w=${t.week_number}&d=${date}`, `Foto semanal pendiente: ${t.plants.name}`, `Corresponde la semana ${t.week_number}. Tomá una foto con encuadre similar a la anterior.`);
    }
  }
  return created;
}

async function deliver(sc: any) {
  const sa = JSON.parse(env('FCM_SERVICE_ACCOUNT_JSON'));
  const { data: pending } = await sc.from('notifications').select('*').is('sent_at', null).is('archived_at', null).order('created_at').limit(200);
  let sent = 0, failed = 0;
  if (!pending?.length) return { sent, failed };
  const token = await fcmToken(sa);
  for (const n of pending) {
    const { data: devices } = await sc.from('device_tokens').select('id, token').eq('user_id', n.user_id);
    let ok = false;
    for (const dv of devices ?? []) {
      const r = await fetch(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
        method: 'POST', headers: { Authorization: `Bearer ${token}`, 'content-type': 'application/json' },
        body: JSON.stringify({ message: { token: dv.token, notification: { title: n.title, body: n.body ?? '' },
          data: { deep_link: n.deep_link ?? '', notification_id: n.id }, android: { priority: 'HIGH', notification: { channel_id: 'cultivo_default' } },
          apns: { payload: { aps: { sound: 'default' } } } } }) });
      if (r.ok) ok = true;
      else { const t = await r.text(); if (t.includes('UNREGISTERED') || t.includes('INVALID_ARGUMENT')) await sc.from('device_tokens').delete().eq('id', dv.id); else console.error('FCM', r.status, t); }
    }
    // Sin dispositivos o con error transitorio: queda visible en el centro de notificaciones igualmente.
    if (ok || !(devices?.length)) { await sc.from('notifications').update({ sent_at: new Date().toISOString() }).eq('id', n.id); ok ? sent++ : null; } else failed++;
  }
  return { sent, failed };
}

handler(async (req) => {
  requireCron(req);
  const sc = serviceClient();
  const created = await schedule(sc);
  const delivery = await deliver(sc);
  return json({ created, ...delivery });
});
