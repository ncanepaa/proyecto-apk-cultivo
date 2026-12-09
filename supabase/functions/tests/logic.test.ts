import { deriveWeatherAlerts } from '../_shared/weather_rules.ts';
import { validateHealthAnalysis, validateGuideExtraction } from '../_shared/ai_schema.ts';
import assert from 'node:assert/strict';
let n = 0; const ok = (name: string, f: () => void) => { f(); n++; console.log('ok  ' + name); };
const throws = (name: string, f: () => void, re: RegExp) => ok(name, () => assert.throws(f, re));

const base = { time: ['2026-06-10','2026-06-11','2026-06-12','2026-06-13'],
  temperature_2m_min: [8, 1.5, -3, 6], temperature_2m_max: [20, 22, 18, 35] };
ok('helada media y fuerte', () => {
  const a = deriveWeatherAlerts(base).filter(x => x.kind === 'frost');
  assert.deepEqual(a.map(x => [x.date, x.severity]), [['2026-06-11','medium'],['2026-06-12','high']]);
});
ok('el horizonte es de 3 días', () => assert.equal(deriveWeatherAlerts(base).some(x => x.date === '2026-06-13' && x.kind === 'extreme_temp'), false));
ok('ola de calor tras 3 días seguidos', () => {
  const h = { time: ['a','b','c','d'], temperature_2m_min: [20,20,20,20], temperature_2m_max: [33,34,35,25] };
  assert.equal(deriveWeatherAlerts(h).filter(x => x.kind === 'heat_wave').length, 1);
});
ok('2 días calurosos no son ola de calor', () => {
  const h = { time: ['a','b','c'], temperature_2m_min: [20,20,20], temperature_2m_max: [33,34,25] };
  assert.equal(deriveWeatherAlerts(h).some(x => x.kind === 'heat_wave'), false);
});
ok('viento, tormenta y granizo', () => {
  const w = { time: ['d1'], temperature_2m_min: [10], temperature_2m_max: [20], wind_gusts_10m_max: [85], weather_code: [96] };
  const k = deriveWeatherAlerts(w).map(x => x.kind).sort();
  assert.deepEqual(k, ['hail','storm','strong_wind']);
});
ok('sin granizo si el proveedor no lo informa', () => {
  const w = { time: ['d1'], temperature_2m_min: [10], temperature_2m_max: [20], weather_code: [95] };
  assert.equal(deriveWeatherAlerts(w).some(x => x.kind === 'hail'), false);
});
ok('cambio brusco de temperatura', () => {
  const w = { time: ['d1','d2'], temperature_2m_min: [10,5], temperature_2m_max: [30,18] };
  assert.equal(deriveWeatherAlerts(w).some(x => x.kind === 'temp_swing'), true);
});
ok('datos faltantes (NaN/undefined) no generan alertas falsas', () => {
  const w = { time: ['d1'], temperature_2m_min: [NaN], temperature_2m_max: [undefined as any] };
  assert.equal(deriveWeatherAlerts(w).length, 0);
});

const good = { state: 'yellow', summary: 'Hojas inferiores con amarillamiento.', importance: 'low', uncertainty: 'medium',
  findings: [{ kind: 'observation', category: 'color', description: 'Hojas bajas amarillas' },
             { kind: 'hypothesis', category: 'nutrición', description: 'Posible carencia de nitrógeno', confidence: 'low' }],
  historical_comparison: null, info_requested: '¿Cuándo fue el último riego?' };
ok('análisis válido', () => assert.equal(validateHealthAnalysis(good).state, 'yellow'));
throws('rechaza estado inventado', () => validateHealthAnalysis({ ...good, state: 'purple' }), /estado inválido/);
throws('rechaza hallazgo sin separar observación/hipótesis', () => validateHealthAnalysis({ ...good, findings: [{ category: 'x', description: 'y' }] }), /observación\/hipótesis/);
throws('rechaza hipótesis de alta confianza con incertidumbre alta', () =>
  validateHealthAnalysis({ ...good, uncertainty: 'high', findings: [{ kind: 'hypothesis', category: 'plaga', description: 'Es araña roja', confidence: 'high' }] }), /alta confianza/);

const g = { rows: [{ week: 3, product: 'Grow', quantity: 2.5, unit: 'ml/L', activity: 'product', source_text: 'Semana 3: Grow 2,5 ml/L', legible: true },
                   { week: 4, product: null, quantity: null, unit: null, activity: 'water_only', source_text: 'Agua sola', legible: true }],
            unreadable: ['Semana 5, celda borrosa'], legend_questions: ['¿Qué significa el círculo azul?'] };
ok('extracción válida', () => assert.equal(validateGuideExtraction(g).rows.length, 2));
throws('rechaza cantidad que no figura en el texto fuente', () =>
  validateGuideExtraction({ rows: [{ ...g.rows[0], quantity: 4 }], unreadable: [] }), /no figura en el texto fuente/);
throws('rechaza fila ilegible con datos', () =>
  validateGuideExtraction({ rows: [{ ...g.rows[0], legible: false }], unreadable: [] }), /ilegible con datos/);
console.log(`\n${n} pruebas de lógica OK`);

import { toGeminiContents, parseJsonReply } from '../_shared/gemini_convert.ts';
ok('convierte texto e imagen al formato Gemini', () => {
  const c = toGeminiContents([{ role: 'user', content: [{ type: 'text', text: 'hola' }, { type: 'image', source: { type: 'base64', media_type: 'image/jpeg', data: 'AAA' } }] },
    { role: 'assistant', content: 'ok' }]);
  assert.deepEqual(c, [{ role: 'user', parts: [{ text: 'hola' }, { inlineData: { mimeType: 'image/jpeg', data: 'AAA' } }] }, { role: 'model', parts: [{ text: 'ok' }] }]);
});
ok('parsea JSON con o sin bloque de código', () => {
  assert.deepEqual(parseJsonReply('```json\n{"a":1}\n```'), { a: 1 });
  assert.deepEqual(parseJsonReply('{"a":2}'), { a: 2 });
});
throws('rechaza respuesta que no es JSON', () => parseJsonReply('no es json'), /AI_JSON/);
console.log('pruebas de conversión OK');
