import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

import '../../core/data.dart';
import 'offline_photo_queue.dart';

class PhotoResult {
  final String photoId;
  final bool analyzed;
  final String? error;
  PhotoResult(this.photoId,this.analyzed,this.error);
}

/// Control básico de calidad *local* (no utiliza Gemini).
/// Un sensor de orientación podrá complementarlo en la cámara nativa.
String? photoQualityIssue(Uint8List bytes) {
  final photo=img.decodeImage(bytes);
  if(photo==null)return 'No pudimos abrir esta imagen. Tomá una nueva fotografía.';
  if(photo.width<900 || photo.height<900) {
    return 'La resolución es insuficiente. Acercate con una cámara de buena calidad y repetí la fotografía.';
  }
  var sum=0.0, sumSq=0.0, count=0;
  var edge=0.0, edges=0;
  final dx=max(1,photo.width~/80),dy=max(1,photo.height~/80);
  double light(int x,int y){
    final p=photo.getPixel(x,y);
    return 0.2126*p.r.toDouble()+0.7152*p.g.toDouble()+0.0722*p.b.toDouble();
  }
  for(var y=dy;y<photo.height-dy;y+=dy){
    for(var x=dx;x<photo.width-dx;x+=dx){
      final l=light(x,y);
      sum+=l;sumSq+=l*l;count++;
      edge+=(4*l-light(x-dx,y)-light(x+dx,y)-light(x,y-dy)-light(x,y+dy)).abs();
      edges++;
    }
  }
  if(count==0)return 'No se pudo comprobar la calidad de la fotografía.';
  final mean=sum/count;
  final contrast=sqrt(max(0.0,sumSq/count-mean*mean));
  if(mean<35)return 'La fotografía está muy oscura. Buscá iluminación uniforme y repetila.';
  if(mean>235)return 'La fotografía está sobreexpuesta. Evitá la luz directa intensa y repetila.';
  if(contrast<12 || edge/max(1,edges)<5) {
    return 'La fotografía parece borrosa o sin detalle. Enfocá la planta y mantené firme el teléfono.';
  }
  return null;
}

/// Captura, valida, solicita altura y sube la foto; no realiza análisis a demanda.
Future<PhotoResult?> addPhoto({
  required Json plant,
  required ImageSource source,
  XFile? supplied,
  required Future<double?> Function(String path) requestHeight,
}) async {
  final picked=supplied??await ImagePicker().pickImage(source:source,maxWidth:4096);
  if(picked==null)return null;
  final compressed=await FlutterImageCompress.compressWithFile(
    picked.path,minWidth:2560,minHeight:2560,quality:92,format:CompressFormat.jpeg);
  final bytes=compressed??await File(picked.path).readAsBytes();
  final issue=photoQualityIssue(bytes);
  if(issue!=null)throw FormatException(issue);
  final height=await requestHeight(picked.path);
  if(height==null)return null;
  if(!height.isFinite || height<=0 || height>2000)throw StateError('Ingresá una altura válida en centímetros.');


  Json? snapshot;
  try {
    final loc=plant['weather_location_id'];
    if(loc!=null && plant['environment']=='outdoor') {
      final w=await db.from('weather_records').select(
        'observed_at,temperature_c,humidity_pct,precip_mm,wind_kmh,uv_index,source')
        .eq('location_id',loc).order('observed_at',ascending:false).limit(1);
      if(w.isNotEmpty)snapshot={...w.first,
        'note':'Datos exteriores; no corresponden a mediciones del interior.'};
    }
  }catch(_){/* No bloquear el registro si no hay clima. */}
  // Primero confirmar persistencia local; una falla de internet nunca borra la foto.
  final id=await OfflinePhotoQueue.enqueue(
    plant:plant,bytes:bytes,heightCm:height,weatherSnapshot:snapshot);
  try{
    await OfflinePhotoQueue.syncPending();
    final found=await db.from('plant_photos').select('id').eq('id',id).maybeSingle();
    if(found!=null)return PhotoResult(id,false,null);
  }catch(_){/* Seguir con la copia local protegida. */}
  return PhotoResult(id,false,
    'Fotografía y altura guardadas en este dispositivo. Se sincronizarán cuando haya conexión.');

}
