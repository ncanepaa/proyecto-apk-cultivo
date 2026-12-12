import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FileOptions;
import '../../core/data.dart';

/// Cola persistente por dispositivo: nunca elimina una foto hasta verificar el registro remoto.
class OfflinePhotoQueue {
  static const _key='cultivo_pending_photos_v1';
  static bool _syncing=false;
  static String _uuid(){
    final r=Random.secure();
    final h=List.generate(32,(_)=>r.nextInt(16).toRadixString(16));
    h[12]='4';h[16]=(8+r.nextInt(4)).toRadixString(16);
    final s=h.join();
    return '${s.substring(0,8)}-${s.substring(8,12)}-${s.substring(12,16)}-${s.substring(16,20)}-${s.substring(20)}';
  }
  static Future<List<Map<String,dynamic>>> _read()async{
    final prefs=await SharedPreferences.getInstance();
    final raw=prefs.getString(_key);
    if(raw==null)return [];
    try{return (jsonDecode(raw) as List).map((e)=>Map<String,dynamic>.from(e as Map)).toList();}
    catch(_){return [];}
  }
  static Future<void> _write(List<Map<String,dynamic>> rows)async{
    final prefs=await SharedPreferences.getInstance();
    if(!await prefs.setString(_key,jsonEncode(rows)))throw StateError('No se pudo guardar la cola local.');
  }
  static Future<int> countPending()async=>(await _read()).length;
  static Future<int> countForUser(String userId)async=>
    (await _read()).where((e)=>e['user_id']==userId).length;
  static Future<int> countForPlant(String plantId)async=>
    (await _read()).where((e)=>e['plant_id']==plantId).length;
  static Future<String> enqueue({
    required Json plant,required Uint8List bytes,required double heightCm,
    Json? weatherSnapshot,
  })async{
    final user=db.auth.currentUser?.id;
    if(user==null)throw StateError('Iniciá sesión para guardar el registro.');
    final id=_uuid();
    final dir=Directory('${(await getApplicationDocumentsDirectory()).path}/pending_photos');
    if(!await dir.exists())await dir.create(recursive:true);
    final file=File('${dir.path}/$id.jpg');
    await file.writeAsBytes(bytes,flush:true);
    try {
      final rows=await _read();
      rows.add({
        'id':id,'user_id':user,'plant_id':plant['id'],'workspace_id':plant['workspace_id'],
        'storage_path':'${plant['workspace_id']}/${plant['id']}/$id.jpg',
        'local_path':file.path,'height_cm':heightCm,'weather_snapshot':weatherSnapshot,
        'taken_at':DateTime.now().toUtc().toIso8601String(),
      });
      await _write(rows);
      return id;
    }catch(_){
      // Sólo eliminar el archivo si NO se pudo registrar en la cola.
      if(await file.exists())await file.delete();
      rethrow;
    }
  }
  static Future<int> syncPending()async{
    if(_syncing)return await countPending();
    if(db.auth.currentUser==null)return await countPending();
    _syncing=true;
    try{
      final rows=await _read();
      for(final row in rows){
        // No mezclar datos locales de cuentas distintas.
        if(row['user_id']!=db.auth.currentUser?.id)continue;
        final file=File(row['local_path'] as String);
        if(!await file.exists())continue;
        try{
          final existing=await db.from('plant_photos').select('id')
            .eq('id',row['id']).maybeSingle();
          if(existing==null){
            await db.storage.from('plant-photos').uploadBinary(
              row['storage_path'] as String,await file.readAsBytes(),
              fileOptions:const FileOptions(contentType:'image/jpeg',upsert:true));
            await db.from('plant_photos').insert({
              'id':row['id'],'plant_id':row['plant_id'],
              'storage_path':row['storage_path'],'taken_at':row['taken_at'],
              'height_cm':row['height_cm'],'uploaded_by':row['user_id'],
              'weather_snapshot':row['weather_snapshot'],
            });
          }
          // Nunca eliminar el original si no quedó confirmado en la base.
          final verified=await db.from('plant_photos').select('id')
            .eq('id',row['id']).maybeSingle();
          if(verified==null)continue;
          // Releer antes de quitar un item: no perder capturas añadidas mientras sincronizamos.
          final latest=await _read();
          await _write(latest.where((e)=>e['id']!=row['id']).toList());
          try{await file.delete();}catch(_){}
        }catch(_){/* La foto permanece pendiente para el próximo intento. */}
      }
      return await countPending();
    }finally{_syncing=false;}
  }
}

