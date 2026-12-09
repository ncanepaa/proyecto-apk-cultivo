import { SupabaseClient } from 'npm:@supabase/supabase-js@2';

export interface NewAlert {
  workspace_id: string; plant_id?: string | null; type: string; severity: string;
  title: string; body?: string; ref_table?: string; ref_id?: string; dedupe_key?: string; deep_link?: string;
}
const PREF: Record<string, string | null> = {
  ai_anomaly: 'ai_alerts', new_analysis: 'ai_alerts', weather: 'weather_alerts', overdue: 'overdue_alerts',
  member_change: 'member_changes', weekly_photo: 'weekly_photo', custom: null, daily_activities: null, pending_followup: null,
};

/** Crea la alerta (una sola vez por dedupe_key) y una notificación por cada miembro que la tenga habilitada. */
export async function createAlert(sc: SupabaseClient, a: NewAlert, exceptUser?: string): Promise<string | null> {
  const { deep_link, ...row } = a;
  const { data, error } = await sc.from('alerts').insert(row).select('id').single();
  if (error) { if (error.code === '23505') return null; throw error; }   // ya existía
  const { data: members } = await sc.from('workspace_members').select('user_id').eq('workspace_id', a.workspace_id);
  const ids = (members ?? []).map((m: any) => m.user_id).filter((u: string) => u !== exceptUser);
  const col = PREF[a.type];
  let targets = ids;
  if (col && ids.length) {
    const { data: prefs } = await sc.from('notification_preferences').select(`user_id, ${col}`).in('user_id', ids);
    const off = new Set((prefs ?? []).filter((p: any) => p[col] === false).map((p: any) => p.user_id));
    targets = ids.filter((u: string) => !off.has(u));
  }
  if (targets.length) {
    await sc.from('notifications').insert(targets.map((user_id: string) => ({
      user_id, alert_id: data.id, title: a.title, body: a.body ?? null,
      deep_link: deep_link ?? (a.plant_id ? `cultivo://plant/${a.plant_id}` : 'cultivo://alerts'),
    })));
  }
  return data.id;
}

/** Límite diario de consultas de IA (control de costos). */
export async function enforceQuota(sc: SupabaseClient, table: 'analysis' | 'messages', scopeId: string, limit: number) {
  const since = new Date(Date.now() - 24 * 3600 * 1000).toISOString();
  const q = table === 'analysis'
    ? sc.from('ai_analysis').select('id, plants!inner(workspace_id)', { count: 'exact', head: true }).eq('plants.workspace_id', scopeId).gte('created_at', since)
    : sc.from('ai_messages').select('id, ai_conversations!inner(user_id)', { count: 'exact', head: true }).eq('role', 'user').eq('ai_conversations.user_id', scopeId).gte('created_at', since);
  const { count } = await q;
  return (count ?? 0) < limit;
}
