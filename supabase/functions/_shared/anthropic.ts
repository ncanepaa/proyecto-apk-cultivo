import { env, HttpError } from './http.ts';

export const MODEL = () => Deno.env.get('ANTHROPIC_MODEL') ?? 'claude-sonnet-5-5';

type Block = { type: 'text'; text: string }
  | { type: 'image'; source: { type: 'base64'; media_type: string; data: string } }
  | { type: 'document'; source: { type: 'base64'; media_type: 'application/pdf'; data: string } };

export interface Msg { role: 'user' | 'assistant'; content: string | Block[] }

/** Llama a la API de Anthropic. Si falla, propaga el error: la app nunca muestra una respuesta simulada. */
async function call(body: Record<string, unknown>) {
  const r = await fetch('https://api.anthropic.com/v1/messages', {
    method: 'POST',
    headers: { 'x-api-key': env('ANTHROPIC_API_KEY'), 'anthropic-version': '2023-06-01', 'content-type': 'application/json' },
    body: JSON.stringify({ model: MODEL(), ...body }),
  });
  if (!r.ok) {
    console.error('ANTHROPIC', r.status, await r.text());
    throw new HttpError(502, r.status === 429 ? 'La IA está saturada, reintentá en unos minutos' : 'La IA no está disponible en este momento');
  }
  return await r.json();
}

/** Respuesta estructurada: fuerza el uso de una herramienta con esquema JSON. */
export async function structured(opts: { system: string; messages: Msg[]; tool: { name: string; description: string; input_schema: object }; maxTokens?: number }) {
  const res = await call({ system: opts.system, messages: opts.messages, max_tokens: opts.maxTokens ?? 2000,
    tools: [opts.tool], tool_choice: { type: 'tool', name: opts.tool.name } });
  const block = res.content?.find((b: any) => b.type === 'tool_use');
  if (!block) throw new HttpError(502, 'La IA no devolvió un resultado estructurado');
  return { input: block.input, usage: res.usage, model: res.model as string };
}

export async function chat(opts: { system: string; messages: Msg[]; maxTokens?: number }) {
  const res = await call({ system: opts.system, messages: opts.messages, max_tokens: opts.maxTokens ?? 1200 });
  const text = res.content?.filter((b: any) => b.type === 'text').map((b: any) => b.text).join('\n') ?? '';
  if (!text.trim()) throw new HttpError(502, 'La IA devolvió una respuesta vacía');
  return { text, usage: res.usage, model: res.model as string };
}
