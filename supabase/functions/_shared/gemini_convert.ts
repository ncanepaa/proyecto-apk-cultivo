// Conversión pura (sin Deno) entre el formato de mensajes interno y el de Gemini. Se prueba con Node.
export type Block =
  | { type: 'text'; text: string }
  | { type: 'image'; source: { type: 'base64'; media_type: string; data: string } }
  | { type: 'document'; source: { type: 'base64'; media_type: string; data: string } };
export interface Msg { role: 'user' | 'assistant'; content: string | Block[] }

export function toGeminiContents(messages: Msg[]) {
  return messages.map((m) => ({
    role: m.role === 'assistant' ? 'model' : 'user',
    parts: (typeof m.content === 'string' ? [{ type: 'text', text: m.content } as Block] : m.content).map((b) =>
      b.type === 'text' ? { text: b.text } : { inlineData: { mimeType: b.source.media_type, data: b.source.data } }),
  }));
}

/** Extrae el JSON de la respuesta aunque venga dentro de un bloque ```json. */
export function parseJsonReply(text: string): unknown {
  const t = text.trim().replace(/^```(?:json)?\s*/i, '').replace(/\s*```$/, '');
  try { return JSON.parse(t); } catch { throw new Error('AI_JSON: la respuesta no es JSON válido'); }
}
