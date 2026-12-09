// Consulta fichas públicas con Google Search Grounding, usando Gemini en el backend.
// Nunca acepta secretos del cliente ni se basa solo en la memoria del modelo.
import { handler, json, requireUser, env, HttpError } from '../_shared/http.ts';

const FIELDS = [
  'variety_name', 'species', 'genetics', 'seed_type',
  'flowering_days_min', 'flowering_days_max',
  'flowering_weeks_min', 'flowering_weeks_max',
  'cycle_days_min', 'cycle_days_max', 'height', 'yield', 'aroma_flavor',
] as const;
const NUMERIC = new Set<string>([
  'flowering_days_min', 'flowering_days_max', 'flowering_weeks_min',
  'flowering_weeks_max', 'cycle_days_min', 'cycle_days_max',
]);
const MODEL = () => Deno.env.get('GEMINI_SEARCH_MODEL') ?? 'gemini-2.5-flash';

handler(async (req) => {
  if (req.method !== 'POST') throw new HttpError(405, 'Método no permitido');
  await requireUser(req);
  const payload = await req.json().catch(() => null);
  const bank = typeof payload?.bank === 'string' ? payload.bank.trim() : '';
  const variety = typeof payload?.variety === 'string' ? payload.variety.trim() : '';
  if (bank.length < 2 || bank.length > 100 || variety.length < 2 || variety.length > 120) {
    throw new HttpError(400, 'Ingresá el banco y la variedad (2 a 100/120 caracteres)');
  }

  // Google Search Grounding devuelve metadatos de fuentes. Si no hay fuentes, no presentar ficha.
  const prompt = [
    'Investigá en la web la ficha oficial de una variedad de semilla para un catálogo informativo.',
    'Banco/fabricante exacto: ' + bank,
    'Nombre de variedad exacto: ' + variety,
    'Priorizá el sitio del fabricante. Verificá que coincidan banco y nombre completo; no confundas variedades de nombre similar.',
    'Extraé solamente hechos explícitos de las páginas encontradas, sin inferencias ni consejos de cultivo.',
    'Si no podés verificar la identidad exacta, devolvé matched=false y fields={}.',
    'Si se verifica la variedad, devolvé matched=true; para cada campo incluido registrá value y evidence (cita textual breve de la fuente).',
    'Campos permitidos: ' + FIELDS.join(', '),
    'Los campos *_min y *_max deben ser enteros si la fuente declara ese rango. No conviertas ni adivines unidades.',
    'Respondé EXCLUSIVAMENTE JSON válido con el objeto: {"matched":boolean,"fields":{"nombre_campo":{"value":"texto o entero","evidence":"texto fuente"}},"notes":"breve explicación"}',
    'No rellenes campos no publicados. Si la búsqueda no muestra fuentes confiables, matched=false.',
  ].join('\n');

  const response = await fetch(
    'https://generativelanguage.googleapis.com/v1beta/models/' + encodeURIComponent(MODEL()) + ':generateContent',
    {
      method: 'POST',
      headers: { 'content-type': 'application/json', 'x-goog-api-key': env('GEMINI_API_KEY') },
      body: JSON.stringify({
        contents: [{ role: 'user', parts: [{ text: prompt }] }],
        tools: [{ google_search: {} }],
        generationConfig: { temperature: 0.1, maxOutputTokens: 2800 },
      }),
    },
  );
  if (!response.ok) {
    console.error('VARIETY_SEARCH', response.status, await response.text());
    throw new HttpError(502, 'No se pudo consultar la búsqueda web. Verificá la API de Gemini y su cuota.');
  }
  const body = await response.json();
  const candidate = body.candidates?.[0];
  const chunks = candidate?.groundingMetadata?.groundingChunks ?? [];
  const sources = chunks
    .map((c: any) => c?.web)
    .filter((w: any) => typeof w?.uri === 'string' && /^https?:\/\//.test(w.uri))
    .map((w: any) => ({ title: String(w.title ?? 'Fuente web'), url: String(w.uri) }))
    .filter((w: any, i: number, a: any[]) => a.findIndex((v: any) => v.url === w.url) === i)
    .slice(0, 8);
  if (sources.length === 0) {
    return json({ matched: false, fields: {}, sources: [], notes: 'No se encontraron fuentes web verificables para esta variedad.' });
  }
  const raw = (candidate?.content?.parts ?? []).map((p: any) => p.text ?? '').join('').trim();
  let parsed: any;
  try {
    const cleaned = raw.replace(/^\x60\x60\x60(?:json)?\s*/i, '').replace(/\s*\x60\x60\x60$/, '');
    parsed = JSON.parse(cleaned);
  } catch {
    throw new HttpError(502, 'La IA no devolvió una ficha válida. Reintentá la búsqueda.');
  }
  if (parsed?.matched !== true || typeof parsed.fields !== 'object' || !parsed.fields) {
    return json({ matched: false, fields: {}, sources, notes: 'No se pudo confirmar que banco y variedad coincidan.' });
  }
  const fields: Record<string, {value: string | number; evidence: string}> = {};
  for (const key of FIELDS) {
    const item = parsed.fields[key];
    if (!item || typeof item !== 'object' || typeof item.evidence !== 'string' || !item.evidence.trim()) continue;
    const value = item.value;
    if (NUMERIC.has(key)) {
      if (!Number.isInteger(value) || value < 0 || value > 1000) continue;
    } else if (typeof value !== 'string' || !value.trim() || value.length > 300) continue;
    fields[key] = { value, evidence: item.evidence.trim().slice(0, 400) };
  }
  return json({
    matched: Object.keys(fields).length > 0, fields, sources,
    notes: String(parsed.notes ?? '').slice(0, 500),
    searched_at: new Date().toISOString(), bank, variety,
  });
});
