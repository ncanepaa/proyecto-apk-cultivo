import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FileOptions;
import '../../core/data.dart';
import '../../core/preferences.dart';
import '../plants/offline_photo_queue.dart';

class CycleReportDraft {
  final Uint8List bytes;
  final int photos;
  final String plantName;
  const CycleReportDraft(this.bytes,this.photos,this.plantName);
}

class CycleReportService {
  static Future<List<Json>> _records(String table,String plantId,String dateColumn)async{
    final out=<Json>[];
    for(var page=0;page<100;page++){
      final items=List<Json>.from(await db.from(table).select().eq('plant_id',plantId)
        .order(dateColumn).range(page*500,page*500+499));
      out.addAll(items);
      if(items.length<500)return out;
    }
    throw StateError('El historial es demasiado extenso para generar el informe.');
  }
  static String _date(dynamic s){
    final parsed=DateTime.tryParse(s?.toString()??'')?.toLocal();
    return parsed==null?(s?.toString()??'—'):DateFormat('dd/MM/yyyy HH:mm').format(parsed);
  }
  static pw.Widget _text(String text,{bool bold=false})=>
    pw.Padding(padding:const pw.EdgeInsets.only(bottom:5),
      child:pw.Text(text,style:pw.TextStyle(fontSize:9,
        fontWeight:bold?pw.FontWeight.bold:pw.FontWeight.normal)));
  static pw.Widget _heading(String title)=>pw.Padding(
    padding:const pw.EdgeInsets.only(top:14,bottom:8),
    child:pw.Text(title,style:pw.TextStyle(fontSize:15,fontWeight:pw.FontWeight.bold,
      color:PdfColors.green800)));

  /// No se modifica ningún registro: sólo produce una copia legible para revisar.
  static Future<CycleReportDraft> prepare(String plantId)async {
    await OfflinePhotoQueue.syncPending();
    final pending=await OfflinePhotoQueue.countForPlant(plantId);
    if(pending>0)throw StateError(
      'Todavía hay $pending fotografía(s) de esta planta sin sincronizar.');
    final plant=await db.from('plants').select('*,workspaces(owner_id)')
      .eq('id',plantId).single();
    final current=db.auth.currentUser?.id;
    if(current==null||plant['workspaces']?['owner_id']!=current)
      throw StateError('Solamente el propietario puede cerrar esta planta.');
    final settings=await db.from('user_settings').select('units')
      .eq('user_id',current).maybeSingle();
    final imperial=settings?['units']=='imperial';
    if(plant['postharvest_stage']!='complete'||plant['cycle_closed_at']!=null)
      throw StateError('La planta no está lista para el cierre definitivo.');

    final photos=await _records('plant_photos',plantId,'taken_at');
    final activePhotos=photos.where((p)=>p['deleted_at']==null).toList();
    final activities=await _records('activity_records',plantId,'effective_at');
    final events=await _records('schedule_events',plantId,'scheduled_date');
    final notes=await _records('plant_notes',plantId,'created_at');
    final analysis=await _records('ai_analysis',plantId,'created_at');
    final stages=await _records('postharvest_events',plantId,'changed_at');
    final indoor=await _records('plant_environment_readings',plantId,'measured_at');
    final products=List<Json>.from(await db.from('plant_fertilizer_choices')
      .select('brand,product_name,stage').eq('plant_id',plantId).limit(1000));

    final pdf=pw.Document(
      title:'Informe final — ${plant['name']}',
      author:'Cultivo Control',compress:true);
    final content=<pw.Widget>[
      pw.Header(level:0,child:pw.Text('CULTIVO CONTROL',
        style:pw.TextStyle(fontSize:22,fontWeight:pw.FontWeight.bold))),
      _text('Informe definitivo del cultivo · Documento histórico de solo lectura'),
      _text('Planta: ${plant['name']}',bold:true),
      _text('Banco: ${plant['seed_bank']??'No registrado'} · Genética: ${plant['variety']??'No registrada'}'),
      _text('Brote: ${plant['sprout_date']??'No registrado'} · Corte: ${_date(plant['cut_at'])}'),
      _text('Ambiente: ${plant['environment']??'No registrado'}'),
      _heading('Resumen de registros'),
      _text('Fotografías: ${activePhotos.length} · Actividades: ${activities.length} · '
        'Eventos planificados: ${events.length} · Observaciones: ${notes.length}'),
      _heading('Fertilizantes seleccionados'),
      if(products.isEmpty)_text('Sin productos registrados.'),
      for(final p in products)_text('${p['brand']} · ${p['product_name']} · Etapa: ${p['stage']}'),
      _heading('Etapas de poscosecha'),
      for(final e in stages)_text('${_date(e['changed_at'])} — '
        '${e['previous_stage']??'Inicio'} → ${e['next_stage']}'),
      _heading('Calendario de actividades'),
      for(final e in events)_text(
        '${e['scheduled_date']} — ${e['title']} — Estado: ${e['status']}'
        '${e['quantity']!=null?' · Referencia: ${e['quantity']} ${e['unit']??''}':''}'
        '${e['notes']!=null?' · ${e['notes']}':''}'),
      _heading('Actividades realmente registradas'),
      for(final a in activities)_text(
        '${a['effective_date']} — ${a['kind']}'
        '${a['quantity']!=null?' · ${a['quantity']} ${a['unit']??''}':''}'
        '${a['voided_at']!=null?' · ANULADA':''}'
        '${a['notes']!=null?' · ${a['notes']}':''}'),
      _heading('Notas y observaciones'),
      for(final n in notes)_text('${_date(n['created_at'])} — '
        '${n['body']}${n['voided_at']!=null?' (anulada)':''}'),
      _heading('Mediciones ambientales interiores'),
      for(final r in indoor)_text('${_date(r['measured_at'])} — '
        '${formatTemperature(num.tryParse('${r['temperature_c']}'),imperial:imperial)} · ${r['humidity_pct']??'—'}% HR'
        '${r['notes']!=null?' · ${r['notes']}':''}'),
      _heading('Observaciones de IA'),
      for(final a in analysis)_text('${_date(a['created_at'])} — '
        'Estado: ${a['state']} · Incertidumbre: ${a['uncertainty']} — ${a['summary']}'
        '${a['historical_comparison']!=null?' · ${a['historical_comparison']}':''}'),
      _heading('Registro fotográfico semanal'),
      _text('Las fotografías se integran en tamaño reducido para disminuir el peso del PDF. '
        'Las copias originales siguen privadas en el historial de la app.'),
    ];
    for(final photo in activePhotos){
      final path=photo['storage_path'] as String;
      final bytes=await db.storage.from('plant-photos').download(path);
      final decoded=img.decodeImage(bytes);
      if(decoded==null)throw StateError('No se pudo recuperar una fotografía del historial.');
      final reduced=img.copyResize(decoded,width:480);
      final compact=Uint8List.fromList(img.encodeJpg(reduced,quality:62));
      content.add(pw.Column(crossAxisAlignment:pw.CrossAxisAlignment.start,children:[
        _text('${_date(photo['taken_at'])} — '
          'Altura: ${formatHeight(num.tryParse('${photo['height_cm']}'),imperial:imperial)}',bold:true),
        pw.Image(pw.MemoryImage(compact),width:185,height:160,fit:pw.BoxFit.contain),
        pw.SizedBox(height:8),
      ]));
    }
    pdf.addPage(pw.MultiPage(
      pageFormat:PdfPageFormat.a4,
      maxPages:200,
      margin:const pw.EdgeInsets.all(36),
      footer:(context)=>pw.Text('Cultivo Control · Página ${context.pageNumber} de ${context.pagesCount}',
        style:const pw.TextStyle(fontSize:8)),
      build:(context)=>content,
    ));
    final out=await pdf.save();
    if(out.length>15728640)throw StateError(
      'El PDF supera el límite de almacenamiento. No se cerró el cultivo.');
    return CycleReportDraft(out,activePhotos.length,plant['name'] as String);
  }

  static Future<void> preview(CycleReportDraft draft)async{
    await Printing.layoutPdf(name:'Cultivo Control - ${draft.plantName}',
      onLayout:(format)async=>draft.bytes);
  }

  static Future<String> finalize(String plantId,CycleReportDraft draft)async{
    final uid=db.auth.currentUser?.id;
    if(uid==null)throw StateError('Iniciá sesión.');
    final pending=await OfflinePhotoQueue.countForPlant(plantId);
    if(pending>0)throw StateError('Hay fotografías sin sincronizar.');
    final path='$uid/$plantId/informe.pdf';
    try {
      await db.storage.from('cycle-reports').uploadBinary(path,draft.bytes,
        fileOptions:const FileOptions(contentType:'application/pdf',upsert:false));
    }catch(_) {
      // Puede existir una carga incompleta anterior. Sólo se podrá reintentar
      // mientras el ciclo siga abierto; después el servidor la protege.
      final old=await db.from('plants').select('cycle_closed_at')
        .eq('id',plantId).single();
      if(old['cycle_closed_at']==null){
        await db.storage.from('cycle-reports').remove([path]);
        await db.storage.from('cycle-reports').uploadBinary(path,draft.bytes,
          fileOptions:const FileOptions(contentType:'application/pdf',upsert:false));
      }else{rethrow;}
    }
    final result=await db.functions.invoke('finalize-cycle',
      body:{'plant_id':plantId,'photo_count':draft.photos});
    if(result.status!=200 || result.data is! Map ||
      result.data['closed']!=true){
      throw StateError('El servidor no confirmó el cierre del cultivo.');
    }
    return path;
  }
  static Future<void> openArchived(String path)async{
    final blob=await db.storage.from('cycle-reports').download(path);
    final bytes=blob;
    await Printing.layoutPdf(name:'Cultivo Control — Informe definitivo',
      onLayout:(format)async=>bytes);
  }
}
