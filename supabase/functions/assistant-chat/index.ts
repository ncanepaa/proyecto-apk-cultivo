// Endpoint heredado deshabilitado: el diseño sólo permite el análisis fotográfico
// semanal desde el planificador interno (Gemini gratuito sujeto a cupo).
import { handler, requireUser, HttpError } from '../_shared/http.ts';
handler(async(req)=>{
  await requireUser(req);
  throw new HttpError(410,'Función deshabilitada: Cultivo Control no realiza consultas de IA a demanda.');
});
