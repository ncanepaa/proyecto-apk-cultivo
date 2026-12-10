// Finalización del ciclo: verifica archivo PDF, registra cierre inmutable
// y después limpia fotos individuales. Si falla la limpieza, se reintenta.
import { handler, json, requireUser, serviceClient, HttpError } from '../_shared/http.ts';

async function clearPhotos(sc: ReturnType<typeof serviceClient>, plantId: string) {
  const {data:photos,error}=await sc.from('plant_photos')
    .select('storage_path').eq('plant_id',plantId).is('deleted_at',null);
  if(error)throw error;
  const paths=[...new Set((photos??[]).map(p=>p.storage_path).filter(Boolean))] as string[];
  for(let i=0;i<paths.length;i+=100) {
    const {error:rm}=await sc.storage.from('plant-photos').remove(paths.slice(i,i+100));
    if(rm)throw rm;
  }
  const {error:upd}=await sc.from('cycle_reports')
    .update({photos_cleaned_at:new Date().toISOString()}).eq('plant_id',plantId);
  if(upd)throw upd;
}
handler(async(req)=>{
  if(req.method!=='POST')throw new HttpError(405,'Método no permitido');
  const {user}=await requireUser(req);
  const body=await req.json();
  const plantId=String(body.plant_id??'');
  if(!/^[a-f0-9-]{36}$/i.test(plantId))
    throw new HttpError(400,'ID de planta inválido');
  const sc=serviceClient();
  const {data:plant,error:pe}=await sc.from('plants')
    .select('id,workspace_id,archived_at,postharvest_stage,cycle_closed_at,workspaces!inner(owner_id)')
    .eq('id',plantId).is('deleted_at',null).maybeSingle();
  if(pe)throw pe;
  if(!plant || (plant.workspaces as any).owner_id!==user.id)
    throw new HttpError(403,'Sólo el propietario puede finalizar el cultivo.');

  const {data:old}=await sc.from('cycle_reports').select('*')
    .eq('plant_id',plantId).maybeSingle();
  if(old){
    if(old.owner_id!==user.id)throw new HttpError(403,'Informe no autorizado');
    let cleanupPending=old.photos_cleaned_at===null;
    if(cleanupPending){
      try{await clearPhotos(sc,plantId);cleanupPending=false;}
      catch(e){console.error('PDF_CLEANUP',e);}
    }
    return json({closed:true,report_path:old.storage_path,cleanup_pending:cleanupPending});
  }
  if(plant.postharvest_stage!=='complete' || !plant.archived_at)
    throw new HttpError(409,'La poscosecha todavía no está completa.');
  const path=`${user.id}/${plantId}/informe.pdf`;
  const {data:blob,error:storageError}=await sc.storage.from('cycle-reports').download(path);
  if(storageError||!blob)throw new HttpError(409,'El PDF todavía no está respaldado.');
  if(blob.size<200 || blob.size>15_728_640)
    throw new HttpError(422,'El informe supera el tamaño admitido o está incompleto.');
  const bytes=new Uint8Array(await blob.arrayBuffer());
  const prefix=new TextDecoder().decode(bytes.slice(0,5));
  if(prefix!=='%PDF-')throw new HttpError(422,'El archivo no es un PDF válido.');
  const digest=await crypto.subtle.digest('SHA-256',bytes);
  const hash=[...new Uint8Array(digest)].map(b=>b.toString(16).padStart(2,'0')).join('');
  const {count,error:countError}=await sc.from('plant_photos')
    .select('id',{head:true,count:'exact'})
    .eq('plant_id',plantId).is('deleted_at',null);
  if(countError)throw countError;
  const expected=Number(body.photo_count);
  if(!Number.isInteger(expected)||expected!==count)
    throw new HttpError(409,'La cantidad de fotos cambió. Revisá el informe antes de cerrar.');

  const {error:rpcError}=await sc.rpc('close_cycle_v13',{
    p_plant:plantId,p_owner:user.id,p_path:path,
    p_hash:hash,p_size:blob.size,p_photos:expected,
  });
  if(rpcError)throw new HttpError(409,rpcError.message);
  // Una planta cerrada no debe volver a gastar cupo de IA pendiente.
  await sc.from('photo_analysis_jobs').update({
    status:'done',finished_at:new Date().toISOString(),
    last_error:'Cultivo finalizado sin análisis pendiente',
  }).eq('plant_id',plantId).neq('status','done');
  let cleanupPending=false;
  try{await clearPhotos(sc,plantId);}
  catch(e){cleanupPending=true;console.error('PDF_CLEANUP',e);}
  return json({closed:true,report_path:path,sha256:hash,
    cleanup_pending:cleanupPending});
});
