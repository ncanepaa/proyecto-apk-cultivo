import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FileOptions;

import '../../core/data.dart';

class PhotoResult {
  final String photoId;
  final bool analyzed;
  final String? error;
  PhotoResult(this.photoId,this.analyzed,this.error);
}
String _rid() {final r=Random.secure();return List.generate(12,(_)=>r.nextInt(16).toRadixString(16)).join();}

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
  required Future<double?> Function(String path) requestHeight,
}) async {
  final picked=await ImagePicker().pickImage(source:source,maxWidth:3000);
  if(picked==null)return null;
  final compressed=await FlutterImageCompress.compressWithFile(
    picked.path,minWidth:1600,minHeight:1600,quality:85,format:CompressFormat.jpeg);
  final bytes=compressed??await File(picked.path).readAsBytes();
  final issue=photoQualityIssue(bytes);
  if(issue!=null)throw FormatException(issue);
  final height=await requestHeight(picked.path);
  if(height==null)return null;
  if(!height.isFinite || height<=0 || height>2000)throw StateError('Ingresá una altura válida en centímetros.');

  final stamp=DateTime.now();
  final path='${plant['workspace_id']}/${plant['id']}/${stamp.millisecondsSinceEpoch}_${_rid()}.jpg';
  await db.storage.from('plant-photos').uploadBinary(path,bytes,
    fileOptions:const FileOptions(contentType:'image/jpeg'));

  Json? snapshot;
  try {
    final loc=plant['weather_location_id'];
    if(loc!=null && plant['environment']=='outdoor') {
      final w=await db.from('weather_records').select(
        'observed_at,temperature_c,humidity_pct,precip_mm,wind_kmh,uv_index,source')
        .eq('location_id',loc).order('observed_at',ascending:false).limit(1);
      if(w.isNotEmpty)snapshot={...w.first,
        'note':'Pronóstico/medición exterior; no representa el ambiente interior.'};
    }
  }catch(_){ /* El clima es opcional y no bloquea la foto. */ }

  try {
    final row=await db.from('plant_photos').insert({
      'plant_id':plant['id'],'storage_path':path,'height_cm':height,
      'uploaded_by':db.auth.currentUser!.id,'weather_snapshot':snapshot,
    }).select('id').single();
    // La IA puede ejecutarse únicamente por un proceso de backend con cupo gratuito.
    // No se envían solicitudes de análisis desde la app.
    return PhotoResult(row['id'] as String,false,null);
  }catch(_){
    // Si falla la escritura del registro, no dejar archivos huérfanos.
    try {await db.storage.from('plant-photos').remove([path]);}catch(_){}
    rethrow;
  }
}
