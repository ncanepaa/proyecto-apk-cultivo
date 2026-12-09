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
  return json({ overdue_marked: overdue, weekly_tasks_created: weekly });
});
