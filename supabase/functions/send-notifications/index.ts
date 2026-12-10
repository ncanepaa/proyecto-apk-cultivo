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

const DAY=86_400_000;
const inQuiet=(minute:number,start:number,end:number)=>
  start===end?false:start<end?(minute>=start&&minute<end):(minute>=start||minute<end);
function moveOutOfQuiet(when:number,quietStart:number,quietEnd:number) {
  const m=((Math.floor(when/60_000)%1440)+1440)%1440;
  if(!inQuiet(m,quietStart,quietEnd))return when;
  const adjustment=(quietEnd-m+1440)%1440;
  return when+adjustment*60_000;
}

async function schedule(sc: any) {
  const { data: users,error:ue } = await sc.from('user_settings')
    .select('user_id,timezone,notification_preferences!inner(daily_time,followup_enabled,followup_minutes,quiet_start,quiet_end,weekly_photo)');
  if(ue)throw ue;
  let created=0;
  for(const u of users??[]){
    const prefs=Array.isArray(u.notification_preferences)?u.notification_preferences[0]:u.notification_preferences;
    if(!prefs)continue;
    const current=local(u.timezone||'UTC');
    const yesterday=new Date(Date.parse(current.date+'T00:00:00Z')-DAY).toISOString().slice(0,10);
    const now=Date.parse(current.date+'T00:00:00Z')+current.minutes*60_000;
    const {data:mem}=await sc.from('workspace_members').select('workspace_id').eq('user_id',u.user_id);
    const wsIds=(mem??[]).map((m:any)=>m.workspace_id);
    if(!wsIds.length)continue;
    const {data:events,error:evError}=await sc.from('schedule_events')
      .select('plant_id,kind,title,scheduled_date,status,plants(name)')
      .in('workspace_id',wsIds).in('scheduled_date',[yesterday,current.date])
      .is('deleted_at',null).in('status',['pending','rescheduled','overdue']);
    if(evError)throw evError;
    const plantIds=[...new Set((events??[]).map((e:any)=>e.plant_id))];
    const {data:overrides}=plantIds.length?await sc.from('plant_notification_overrides')
      .select('plant_id,daily_time,followup_minutes').eq('user_id',u.user_id).in('plant_id',plantIds):{data:[]};
    const overrideByPlant=new Map((overrides??[]).map((v:any)=>[v.plant_id,v]));
    const groups=new Map<string,any[]>();
    for(const e of events??[]){
      const k=e.plant_id+'|'+e.scheduled_date;
      (groups.get(k)??groups.set(k,[]).get(k)!).push(e);
    }
    const once=async(link:string,title:string,body:string)=>{
      const {count,error}=await sc.from('notifications').select('id',{count:'exact',head:true})
        .eq('user_id',u.user_id).eq('deep_link',link);
      if(error)throw error;
      if(count)return;
      const {error:insertErr}=await sc.from('notifications').insert({
        user_id:u.user_id,title,body,deep_link:link,
      });
      if(insertErr)throw insertErr;
      created++;
    };
    const quietStart=mins(prefs.quiet_start??'23:00'),quietEnd=mins(prefs.quiet_end??'08:00');
    for(const [key,evs] of groups){
      const first=evs[0];
      const override=overrideByPlant.get(first.plant_id);
      const initial=Date.parse(first.scheduled_date+'T00:00:00Z')
        +mins(override?.daily_time??prefs.daily_time)*60_000;
      const due=moveOutOfQuiet(initial,quietStart,quietEnd);
      const delay=Number(override?.followup_minutes??prefs.followup_minutes??60);
      const followup=moveOutOfQuiet(due+delay*60_000,quietStart,quietEnd);
      const name=first.plants?.name??'Planta';
      const description=evs.map((e:any)=>e.kind==='water'?'Riego':(e.title??'Actividad')).join(', ');
      const link=`cultivo://checklist?date=${first.scheduled_date}&p=${first.plant_id}`;
      if(now>=due&&now-due<WINDOW*60_000)await once(link+'&k=daily',
        `${name}: ${evs.length} actividad(es) pendiente(s)`,description);
      if(prefs.followup_enabled&&now>=followup&&now-followup<WINDOW*60_000)await once(link+'&k=followup',
        `Recordatorio: ${name}`,description);
    }
    const todayDue=moveOutOfQuiet(
      Date.parse(current.date+'T00:00:00Z')+mins(prefs.daily_time)*60_000,
      quietStart,quietEnd);
    if(prefs.weekly_photo&&now>=todayDue&&now-todayDue<WINDOW*60_000){
      const {data:tasks}=await sc.from('weekly_photo_records')
        .select('id,week_number,plant_id,plants!inner(name,workspace_id)')
        .in('plants.workspace_id',wsIds).in('status',['pending','postponed'])
        .lte('current_due_date',current.date);
      for(const t of tasks??[])
        await once(`cultivo://plant/${t.plant_id}/photo?w=${t.week_number}&d=${current.date}`,
          `Foto semanal: ${t.plants.name}`,
          `Corresponde registrar una foto desde arriba y la altura en centímetros.`);
    }
  }
  // Recordatorios de compras creados voluntariamente por cada usuario.
  // Se envían una sola vez y luego obedecen al horario de descanso normal.
  const {data:purchase,error:purchaseError}=await sc.from('purchase_reminders')
    .select('id,user_id,product_name').is('completed_at',null)
    .is('notified_at',null).lte('remind_at',new Date().toISOString()).limit(200);
  if(purchaseError)throw purchaseError;
  for(const p of purchase??[]){
    const link=`cultivo://purchase-reminder/${p.id}`;
    const {count,error:foundError}=await sc.from('notifications').select('id',
      {count:'exact',head:true}).eq('user_id',p.user_id).eq('deep_link',link);
    if(foundError)throw foundError;
    if(!count){
      const {error:insertErr}=await sc.from('notifications').insert({
        user_id:p.user_id,title:'Recordatorio de compra',
        body:`Comprar: ${p.product_name}`,deep_link:link,
      });
      if(insertErr)throw insertErr;
      created++;
    }
    await sc.from('purchase_reminders').update({
      notified_at:new Date().toISOString(),
    }).eq('id',p.id).is('notified_at',null);
  }
  return created;
}

async function deliver(sc: any) {
  const { data: pending } = await sc.from('notifications').select('*, alerts(type,severity)').is('sent_at', null).is('archived_at', null).order('created_at').limit(200);
  let sent = 0, failed = 0;
  if (!pending?.length) return { sent, failed };
  if(!Deno.env.get('FCM_SERVICE_ACCOUNT_JSON'))return {sent,failed:pending.length};
  const sa=JSON.parse(env('FCM_SERVICE_ACCOUNT_JSON'));
  const userIds=[...new Set(pending.map((p:any)=>p.user_id))];
  const [us,ps]=await Promise.all([
    sc.from('user_settings').select('user_id,timezone').in('user_id',userIds),
    sc.from('notification_preferences').select('user_id,quiet_start,quiet_end').in('user_id',userIds),
  ]);
  const tzByUser=new Map((us.data??[]).map((u:any)=>[u.user_id,u.timezone]));
  const prefsByUser=new Map((ps.data??[]).map((p:any)=>[p.user_id,p]));
  const token = await fcmToken(sa);
  for (const n of pending) {
    const preference=prefsByUser.get(n.user_id);
    const time=local(tzByUser.get(n.user_id)??'UTC');
    const alert=Array.isArray(n.alerts)?n.alerts[0]:n.alerts;
    const urgentWeather=alert?.type==='weather'&&['high','critical'].includes(alert?.severity);
    if(preference && inQuiet(time.minutes,mins(preference.quiet_start),mins(preference.quiet_end))
      && !urgentWeather)continue;
    const { data: devices } = await sc.from('device_tokens').select('id, token').eq('user_id', n.user_id);
    let ok = false;
    for (const dv of devices ?? []) {
      const r = await fetch(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
        method: 'POST', headers: { Authorization: `Bearer ${token}`, 'content-type': 'application/json' },
        body: JSON.stringify({ message: { token: dv.token, notification: { title: n.title, body: n.body ?? '' },
          data: { deep_link: n.deep_link ?? '', notification_id: n.id }, android: { priority: urgentWeather ? 'HIGH' : 'NORMAL', notification: { channel_id: 'cultivo_default' } },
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
