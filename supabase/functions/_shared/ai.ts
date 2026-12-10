// Punto único de acceso a la IA. AI_PROVIDER = 'gemini' (por defecto, capa gratuita) | 'anthropic'.
import { env, HttpError } from './http.ts';
import * as anthropic from './anthropic.ts';
import { toGeminiContents, parseJsonReply, Msg } from './gemini_convert.ts';

export type { Msg };
// Cierre de seguridad: no habilitar IA hasta verificar que el proyecto use sólo cupos gratuitos.
export function requireFreeAi() {
  if(Deno.env.get('AI_ENABLED')!=='true' || Deno.env.get('AI_FREE_ONLY')!=='true') {
    throw new HttpError(503,'Análisis de IA pausado para evitar costos; la fotografía queda guardada.');
  }
  if((Deno.env.get('AI_PROVIDER')??'gemini').toLowerCase()!=='gemini') {
    throw new HttpError(403,'Se permiten únicamente modelos Gemini configurados sin facturación.');
  }
}
const provider = () => (Deno.env.get('AI_PROVIDER') ?? 'gemini').toLowerCase();
export const MODEL = () => provider() === 'anthropic' ? anthropic.MODEL() : (Deno.env.get('GEMINI_MODEL') ?? 'gemini-2.5-flash');

async function gemini(body: Record<string, unknown>) {
  const r = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${MODEL()}:generateContent`, {
    method: 'POST', headers: { 'x-goog-api-key': env('GEMINI_API_KEY'), 'content-type': 'application/json' }, body: JSON.stringify(body) });
  if (!r.ok) {
    console.error('GEMINI', r.status, await r.text());
    throw new HttpError(502, r.status === 429 ? 'Se alcanzó el límite gratuito de la IA; reintentá más tarde' : 'La IA no está disponible en este momento');
  }
  const j = await r.json();
  const text = j.candidates?.[0]?.content?.parts?.map((p: any) => p.text ?? '').join('') ?? '';
  if (!text.trim()) throw new HttpError(502, 'La IA devolvió una respuesta vacía');
  return { text, model: j.modelVersion ?? MODEL() };
}

export async function structured(opts: { system: string; messages: Msg[]; tool: { name: string; description: string; input_schema: object }; maxTokens?: number }) {
  requireFreeAi();
  if (provider() === 'anthropic') return anthropic.structured(opts);
  const sys = `${opts.system}\n\nRespondé ÚNICAMENTE con un objeto JSON que cumpla este esquema (sin texto adicional):\n${JSON.stringify(opts.tool.input_schema)}`;
  const r = await gemini({ systemInstruction: { parts: [{ text: sys }] }, contents: toGeminiContents(opts.messages),
    generationConfig: { responseMimeType: 'application/json', maxOutputTokens: opts.maxTokens ?? 4000, temperature: 0.2 } });
  try { return { input: parseJsonReply(r.text), usage: null, model: r.model }; }
  catch { throw new HttpError(502, 'La IA devolvió una respuesta ilegible; reintentá'); }
}

export async function chat(opts: { system: string; messages: Msg[]; maxTokens?: number }) {
  requireFreeAi();
  if (provider() === 'anthropic') return anthropic.chat(opts);
  const r = await gemini({ systemInstruction: { parts: [{ text: opts.system }] }, contents: toGeminiContents(opts.messages),
    generationConfig: { maxOutputTokens: opts.maxTokens ?? 1200, temperature: 0.4 } });
  return { text: r.text, usage: null, model: r.model };
}
