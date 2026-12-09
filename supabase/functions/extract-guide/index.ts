// POST { guide_id, legend?: { [símbolo]: significado } } — Lee una tabla de fertilización (imagen/PDF) y la deja en revisión.
// Nada llega al calendario hasta que el usuario confirma (RPC confirm_guide).
import { handler, json, requireUser, serviceClient, HttpError, toBase64 } from '../_shared/http.ts';
import { structured, MODEL } from '../_shared/ai.ts';
import { validateGuideExtraction } from '../_shared/ai_schema.ts';

const SYSTEM = `Transcribís tablas de fertilización a partir de una imagen o PDF. Respondé en español.
Reglas estrictas:
- Extraé SOLO lo que se ve escrito. Prohibido inventar, estimar, redondear o completar cantidades, productos o instrucciones.
- Cada fila debe incluir source_text: el texto literal de la fuente del que sale. Toda cantidad debe aparecer en ese texto.
- Si una celda es ilegible, ambigua o está cortada: legible=false, product y quantity en null, y describí la ubicación en "unreadable".
- Marcá activity="water_only" para días de riego con agua sola, "product" para aplicaciones y "other" para el resto.
- Si hay símbolos o colores cuyo significado no está explicado ni fue indicado por el usuario, no los interpretes: agregá una pregunta en legend_questions.
- Mantené las unidades tal como figuran (ml/L, g/L, etc.).`;

const TOOL = {
  name: 'report_table', description: 'Informa las filas extraídas de la tabla.',
  input_schema: { type: 'object', required: ['rows', 'unreadable', 'legend_questions'], properties: {
    rows: { type: 'array', items: { type: 'object', required: ['activity', 'legible', 'source_text'], properties: {
      week: { type: ['integer', 'null'] }, product: { type: ['string', 'null'] }, quantity: { type: ['number', 'null'] },
      unit: { type: ['string', 'null'] }, activity: { enum: ['product', 'water_only', 'other'] },
      instruction: { type: ['string', 'null'] }, source_text: { type: 'string' }, legible: { type: 'boolean' } } } },
    unreadable: { type: 'array', items: { type: 'string' } }, legend_questions: { type: 'array', items: { type: 'string' } } } },
};

handler(async (req) => {
  const { client } = await requireUser(req);
  const { guide_id, legend } = await req.json();
  const { data: guide } = await client.from('uploaded_guides').select('*').eq('id', guide_id).is('deleted_at', null).maybeSingle();
  if (!guide) throw new HttpError(404, 'Guía no encontrada');

  const sc = serviceClient();
  await sc.from('uploaded_guides').update({ status: 'processing', ...(legend ? { legend } : {}) }).eq('id', guide_id);
  try {
    const { data: file, error } = await sc.storage.from('guides').download(guide.storage_path);
    if (error || !file) throw new HttpError(502, 'No se pudo leer el archivo de la guía');
    if (file.size > 10_000_000) throw new HttpError(413, 'El archivo es demasiado grande');
    const b64 = toBase64(await file.arrayBuffer());
    const isPdf = (file.type || '').includes('pdf') || guide.storage_path.toLowerCase().endsWith('.pdf');
    const block = isPdf
      ? { type: 'document', source: { type: 'base64', media_type: 'application/pdf', data: b64 } }
      : { type: 'image', source: { type: 'base64', media_type: file.type || 'image/jpeg', data: b64 } };
    const hint = legend || guide.legend ? `\nSignificado de símbolos/colores indicado por el usuario: ${JSON.stringify(legend ?? guide.legend)}` : '';

    const r = await structured({ system: SYSTEM, maxTokens: 6000, tool: TOOL,
      messages: [{ role: 'user', content: [block as any, { type: 'text', text: 'Extraé la tabla.' + hint }] }] });
    let ext;
    try { ext = validateGuideExtraction(r.input); }
    catch (e) { console.error(e); throw new HttpError(502, 'La IA devolvió una extracción que no pudo verificarse; reintentá o cargá una foto más nítida'); }

    const { data: row, error: e2 } = await sc.from('extracted_guide_data').insert({
      guide_id, rows: ext.rows, unreadable: ext.unreadable, model: r.model || MODEL() }).select().single();
    if (e2) throw e2;
    await sc.from('uploaded_guides').update({ status: 'needs_review' }).eq('id', guide_id);
    return json({ extraction: row, legend_questions: ext.legend_questions });
  } catch (e) {
    await sc.from('uploaded_guides').update({ status: 'failed' }).eq('id', guide_id);
    throw e;
  }
});
