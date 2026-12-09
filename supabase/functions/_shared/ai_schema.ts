// Validación de las respuestas estructuradas de la IA antes de guardarlas.
// Principio: lo que no cumple el esquema se rechaza; nada se "completa" por la IA.

export type HealthState = 'green' | 'yellow' | 'orange' | 'red' | 'gray';
const STATES: HealthState[] = ['green', 'yellow', 'orange', 'red', 'gray'];
const LEVELS = ['low', 'medium', 'high'];
const IMPORTANCE = ['info', 'low', 'medium', 'high', 'critical'];

export interface Finding { kind: 'observation' | 'hypothesis'; category: string; description: string; confidence?: 'low' | 'medium' | 'high' }
export interface HealthAnalysis {
  state: HealthState; summary: string; importance: string; uncertainty: 'low' | 'medium' | 'high';
  findings: Finding[]; historical_comparison: string | null; info_requested: string | null;
}

export function validateHealthAnalysis(x: any): HealthAnalysis {
  const fail = (m: string): never => { throw new Error('AI_SCHEMA: ' + m); };
  if (!x || typeof x !== 'object') fail('no es un objeto');
  if (!STATES.includes(x.state)) fail('estado inválido');
  if (typeof x.summary !== 'string' || !x.summary.trim()) fail('falta resumen');
  if (!LEVELS.includes(x.uncertainty)) fail('incertidumbre inválida');
  const importance = IMPORTANCE.includes(x.importance) ? x.importance : fail('importancia inválida');
  if (!Array.isArray(x.findings)) fail('faltan hallazgos');
  for (const f of x.findings) {
    if (!['observation', 'hypothesis'].includes(f?.kind)) fail('hallazgo sin tipo observación/hipótesis');
    if (typeof f.category !== 'string' || typeof f.description !== 'string' || !f.description.trim()) fail('hallazgo incompleto');
    if (f.confidence !== undefined && !LEVELS.includes(f.confidence)) fail('confianza inválida');
  }
  // Con información insuficiente no se admiten estados "verde" ni diagnósticos de alta confianza.
  if (x.state === 'gray' && x.findings.some((f: Finding) => f.kind === 'hypothesis' && f.confidence === 'high'))
    fail('estado gris con hipótesis de alta confianza');
  // Una hipótesis nunca puede declararse con certeza alta si la incertidumbre global es alta.
  if (x.uncertainty === 'high' && x.findings.some((f: Finding) => f.kind === 'hypothesis' && f.confidence === 'high'))
    fail('hipótesis de alta confianza con incertidumbre global alta');
  return {
    state: x.state, summary: x.summary.trim(), importance, uncertainty: x.uncertainty,
    findings: x.findings, historical_comparison: x.historical_comparison ?? null, info_requested: x.info_requested ?? null,
  };
}

export interface GuideRow {
  week: number | null; product: string | null; quantity: number | null; unit: string | null;
  activity: 'product' | 'water_only' | 'other'; instruction: string | null; source_text: string | null; legible: boolean;
}
export interface GuideExtraction { rows: GuideRow[]; unreadable: string[]; legend_questions: string[] }

export function validateGuideExtraction(x: any): GuideExtraction {
  const fail = (m: string): never => { throw new Error('AI_SCHEMA: ' + m); };
  if (!x || !Array.isArray(x.rows)) fail('faltan filas');
  const rows: GuideRow[] = x.rows.map((r: any, i: number) => {
    if (!['product', 'water_only', 'other'].includes(r?.activity)) fail(`fila ${i}: actividad inválida`);
    if (r.quantity !== null && r.quantity !== undefined && (typeof r.quantity !== 'number' || r.quantity < 0)) fail(`fila ${i}: cantidad inválida`);
    // Toda cantidad extraída debe poder rastrearse a texto visible de la fuente.
    if (r.quantity != null && !(typeof r.source_text === 'string' && r.source_text.includes(String(r.quantity).replace('.', ',')) ||
        typeof r.source_text === 'string' && r.source_text.includes(String(r.quantity))))
      fail(`fila ${i}: la cantidad ${r.quantity} no figura en el texto fuente citado`);
    if (r.legible === false && (r.quantity != null || r.product != null)) fail(`fila ${i}: fila ilegible con datos inventados`);
    return { week: r.week ?? null, product: r.product ?? null, quantity: r.quantity ?? null, unit: r.unit ?? null,
             activity: r.activity, instruction: r.instruction ?? null, source_text: r.source_text ?? null, legible: r.legible !== false };
  });
  return { rows, unreadable: Array.isArray(x.unreadable) ? x.unreadable : [], legend_questions: Array.isArray(x.legend_questions) ? x.legend_questions : [] };
}
