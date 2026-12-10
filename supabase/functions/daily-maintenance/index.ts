// Planificador (cada hora, header x-cron-secret): cierra el día (vencidas) y genera recordatorios de fotos semanales.
import { handler, json, requireCron, serviceClient } from '../_shared/http.ts';
import { createAlert } from '../_shared/alerts.ts';

handler(async (req) => {
  requireCron(req);
  const sc = serviceClient();
  const started = new Date();
  const { data: overdue, error } = await sc.rpc('mark_overdue_events');
  if (error) throw error;
  const { data: weekly, error: e2 } = await sc.rpc('generate_weekly_photo_tasks');
  if (e2) throw e2;

  // Alertas por actividades que acaban de vencer
  const { data: fresh } = await sc.from('schedule_events').select('workspace_id, plant_id, title, scheduled_date, plants(name)')
    .eq('status', 'overdue').gte('updated_at', new Date(started.getTime() - 60_000).toISOString());
  const byWs = new Map<string, any[]>();
  for (const e of fresh ?? []) (byWs.get(e.workspace_id) ?? byWs.set(e.workspace_id, []).get(e.workspace_id)!).push(e);
  for (const [ws, list] of byWs) {
    await createAlert(sc, { workspace_id: ws, type: 'overdue', severity: 'medium', title: `${list.length} actividad(es) vencida(s)`,
      body: [...new Set(list.map((e) => e.plants?.name))].join(', '), dedupe_key: `overdue:${ws}:${started.toISOString().slice(0, 13)}`, deep_link: 'cultivo://history?status=overdue' });
  }
  // Una sola foto por ejecución para no sobrecargar los cupos de Gemini.
  // El interruptor de seguridad permanece desactivado por defecto.
  let aiQueue='paused';
  if(Deno.env.get('AI_ENABLED')==='true' && Deno.env.get('AI_FREE_ONLY')==='true'
    && (Deno.env.get('AI_PROVIDER')??'gemini').toLowerCase()==='gemini') {
    const {data:jobs,error:claimError}=await sc.rpc('claim_photo_analysis_v11');
    if(claimError){console.error('AI_QUEUE_CLAIM',claimError.message);}
    else if(jobs?.length){
      const job=jobs[0];
      try {
        const response=await fetch(
          `${Deno.env.get('SUPABASE_URL')}/functions/v1/analyze-photo`,{
            method:'POST',headers:{
              'Authorization':`Bearer ${Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')}`,
              'apikey':Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')??'',
              'x-cron-secret':Deno.env.get('CRON_SECRET')??'',
              'Content-Type':'application/json',
            },
            body:JSON.stringify({photo_id:job.photo_id,trigger:'auto'}),
          });
        if(response.ok)aiQueue='analyzed';
        else {
          const result=await response.json().catch(()=>({error:'La IA no está disponible'}));
          const permanent=[403,404,409].includes(response.status);
          await sc.from('photo_analysis_jobs').update({
            status:permanent?'done':'queued',
            last_error:String(result.error??response.status).slice(0,300),
            next_attempt_at:new Date(Date.now()+(response.status===429?24:1)*3600_000).toISOString(),
            finished_at:permanent?new Date().toISOString():null,
          }).eq('photo_id',job.photo_id);
          aiQueue='deferred';
        }
      }catch(e){
        await sc.from('photo_analysis_jobs').update({
          status:'queued',last_error:'Sin conexión con el servicio de análisis',
          next_attempt_at:new Date(Date.now()+3600_000).toISOString(),
        }).eq('photo_id',job.photo_id);
        aiQueue='deferred';
      }
    }else aiQueue='empty';
  }
  return json({ overdue_marked: overdue, weekly_tasks_created: weekly, ai_queue:aiQueue });
});
