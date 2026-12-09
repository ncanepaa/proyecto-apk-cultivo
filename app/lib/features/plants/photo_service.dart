import 'dart:io';
import 'dart:math';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FileOptions;

import '../../core/data.dart';

class PhotoResult { final String photoId; final bool analyzed; final String? error; PhotoResult(this.photoId, this.analyzed, this.error); }

String _rid() { final r = Random.secure(); return List.generate(12, (_) => r.nextInt(16).toRadixString(16)).join(); }

/// Captura/elige una foto, la comprime, la sube, la registra con el clima disponible y dispara el análisis de IA.
Future<PhotoResult?> addPhoto({required Json plant, required ImageSource source}) async {
  final picked = await ImagePicker().pickImage(source: source, maxWidth: 3000);
  if (picked == null) return null;
  final bytes = await FlutterImageCompress.compressWithFile(picked.path, minWidth: 1600, minHeight: 1600, quality: 82, format: CompressFormat.jpeg)
      ?? await File(picked.path).readAsBytes();
  final path = '${plant['workspace_id']}/${plant['id']}/${DateTime.now().millisecondsSinceEpoch}_${_rid()}.jpg';
  await db.storage.from('plant-photos').uploadBinary(path, bytes, fileOptions: const FileOptions(contentType: 'image/jpeg'));

  // Condiciones meteorológicas disponibles en este momento (si la planta tiene ubicación)
  Json? snapshot;
  final loc = plant['weather_location_id'];
  if (loc != null) {
    final w = await db.from('weather_records').select('observed_at,temperature_c,humidity_pct,precip_mm,wind_kmh,uv_index,source')
        .eq('location_id', loc).order('observed_at', ascending: false).limit(1);
    if (w.isNotEmpty) snapshot = {...w.first, 'note': 'Estimación del exterior; no es una medición del ambiente de la planta'};
  }
  final row = await db.from('plant_photos').insert({
    'plant_id': plant['id'], 'storage_path': path, 'uploaded_by': db.auth.currentUser!.id, 'weather_snapshot': snapshot,
  }).select('id').single();

  try {
    await db.functions.invoke('analyze-photo', body: {'photo_id': row['id'], 'trigger': 'auto'});
    return PhotoResult(row['id'], true, null);
  } catch (e) {
    // La foto queda guardada; el análisis puede reintentarse con «Analizar ahora».
    return PhotoResult(row['id'], false, 'La foto se guardó, pero el análisis no pudo completarse. Podés reintentarlo con «Analizar ahora».');
  }
}
