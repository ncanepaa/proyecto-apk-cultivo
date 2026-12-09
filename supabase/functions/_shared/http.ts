import { createClient, SupabaseClient, User } from 'npm:@supabase/supabase-js@2';

export const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};
export class HttpError extends Error { constructor(public status: number, msg: string) { super(msg); } }
export const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...CORS, 'Content-Type': 'application/json' } });

const env = (k: string) => { const v = Deno.env.get(k); if (!v) throw new HttpError(500, `Falta configurar ${k}`); return v; };
export { env };

/** Cliente con privilegios de servicio: solo en el backend, nunca expuesto a la app. */
export const serviceClient = (): SupabaseClient =>
  createClient(env('SUPABASE_URL'), env('SUPABASE_SERVICE_ROLE_KEY'), { auth: { persistSession: false } });

/** Cliente que actúa como el usuario: respeta RLS. */
export async function requireUser(req: Request): Promise<{ client: SupabaseClient; user: User }> {
  const auth = req.headers.get('Authorization');
  if (!auth) throw new HttpError(401, 'Sesión requerida');
  const client = createClient(env('SUPABASE_URL'), env('SUPABASE_ANON_KEY'),
    { global: { headers: { Authorization: auth } }, auth: { persistSession: false } });
  const { data, error } = await client.auth.getUser();
  if (error || !data.user) throw new HttpError(401, 'Sesión inválida');
  return { client, user: data.user };
}

/** Solo el planificador (cron) puede invocar funciones internas. */
export function requireCron(req: Request) {
  if (req.headers.get('x-cron-secret') !== env('CRON_SECRET')) throw new HttpError(401, 'No autorizado');
}

export function handler(fn: (req: Request) => Promise<Response>) {
  Deno.serve(async (req) => {
    if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
    try { return await fn(req); }
    catch (e) {
      if (e instanceof HttpError) return json({ error: e.message }, e.status);
      console.error('UNHANDLED', e);
      return json({ error: 'Error interno' }, 500);
    }
  });
}

export function toBase64(buf: ArrayBuffer): string {
  let s = ''; const b = new Uint8Array(buf);
  for (let i = 0; i < b.length; i += 0x8000) s += String.fromCharCode(...b.subarray(i, i + 0x8000));
  return btoa(s);
}
