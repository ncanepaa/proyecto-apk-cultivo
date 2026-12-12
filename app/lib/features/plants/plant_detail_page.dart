import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../core/data.dart';
import '../../core/preferences.dart';
import '../../core/theme.dart';
import 'photo_service.dart';
import 'plant_evolution.dart';
import 'guided_camera_page.dart';
import 'indoor_readings.dart';

final _plantProvider = FutureProvider.family<Json?, String>((ref, id) async =>
    await db.from('plants_with_age_v2').select().eq('id', id).maybeSingle());
final _photosProvider = FutureProvider.family<List<Json>, String>((ref, id) async =>
    List<Json>.from(await db.from('plant_photos').select().eq('plant_id', id).isFilter('deleted_at', null).order('taken_at', ascending: false)));
final _notesProvider=FutureProvider.family<List<Json>,String>((ref,id) async =>
  List<Json>.from(await db.from('plant_notes').select('id,body,created_at,voided_at')
  .eq('plant_id',id).order('created_at',ascending:false).limit(100)));
final _analysesProvider = FutureProvider.family<List<Json>, String>((ref, id) async =>
    List<Json>.from(await db.from('ai_analysis').select('*, ai_findings(*)').eq('plant_id', id).order('created_at', ascending: false).limit(20)));

class PlantDetailPage extends ConsumerStatefulWidget {
  final String plantId;
  const PlantDetailPage({super.key, required this.plantId});
  @override
  ConsumerState<PlantDetailPage> createState() => _S();
}

class _S extends ConsumerState<PlantDetailPage> {
  bool _busy = false;

  void _refresh() { ref.invalidate(_plantProvider(widget.plantId)); ref.invalidate(_photosProvider(widget.plantId)); ref.invalidate(_analysesProvider(widget.plantId));ref.invalidate(_notesProvider(widget.plantId)); }

  Future<void> _photo(Json plant, ImageSource src) async {
    setState(() => _busy = true);
    try {
      final supplied=src==ImageSource.camera?await Navigator.push<XFile>(context,
        MaterialPageRoute(builder:(_)=>const GuidedCameraPage())):null;
      if(src==ImageSource.camera&&supplied==null){setState(()=>_busy=false);return;}
      final r = await addPhoto(plant: plant, source: src,
        supplied:supplied,requestHeight: _measureHeight);
      if (r?.error != null && mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(r!.error!)));
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e is FormatException ? e.message : friendlyError(e)))); }
    _refresh();
    if (mounted) setState(() => _busy = false);
  }

  /// Medición vinculada a la fotografía recién capturada.
  Future<double?> _measureHeight(String path) async {
    final imperial=ref.read(imperialUnitsProvider);
    final photos=ref.read(_photosProvider(widget.plantId)).valueOrNull ?? [];
    final prev=photos.isEmpty?null:num.tryParse('${photos.first['height_cm']}');
    final controller=TextEditingController();
    bool acknowledged=false;
    String? error;
    final result=await showDialog<double>(
      context:context,
      barrierDismissible:false,
      builder:(dialogContext)=>StatefulBuilder(builder:(dialogContext,setLocal){
        final number=double.tryParse(controller.text.trim().replaceAll(',','.'));
        final enteredCm=number==null?null:storedCentimeters(number,imperial:imperial);
        final decreased=enteredCm!=null&&prev!=null&&enteredCm<prev;
        return AlertDialog(
          title:const Text('Foto cenital + altura'),
          content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
            Image.file(File(path),height:180,fit:BoxFit.contain),
            const SizedBox(height:8),
            const Text('Confirmá que la planta se ve completa desde arriba, enfocada y con buena iluminación.'),
            const SizedBox(height:12),
            TextField(controller:controller,keyboardType:const TextInputType.numberWithOptions(decimal:true),
              decoration:InputDecoration(labelText:'Altura actual (${imperial?'in':'cm'}) *',
              helperText:'Desde el sustrato hasta la punta más alta',
              border:OutlineInputBorder()),
              onChanged:(_)=>setLocal((){error=null;acknowledged=false;})),
            if(decreased)...[
              const SizedBox(height:10),
              Text('La altura es inferior a la última medida (${formatHeight(prev,imperial:imperial)}). Verificá el dato.',
                style:const TextStyle(color:Colors.orange)),
              CheckboxListTile(value:acknowledged,contentPadding:EdgeInsets.zero,
                title:const Text('Confirmo que la medición es correcta'),
                onChanged:(v)=>setLocal(()=>acknowledged=v??false)),
            ],
            if(error!=null)Padding(padding:const EdgeInsets.only(top:8),
              child:Text(error!,style:const TextStyle(color:Colors.red))),
          ])),
          actions:[
            TextButton(onPressed:()=>Navigator.pop(dialogContext),child:const Text('Cancelar')),
            FilledButton(onPressed:()=>setLocal((){
              if(number==null || number<=0 || enteredCm!>2000) {
                error='Ingresá una altura válida en ${imperial?'pulgadas':'centímetros'}.';
              }else if(decreased&&!acknowledged){
                error='Confirmá la disminución antes de continuar.';
              }else{Navigator.pop(dialogContext,enteredCm);}
            }),child:const Text('Guardar foto')),
          ],
        );
      }),
    );
    return result;
  }

  Future<void> _addNote() async {
    final controller=TextEditingController();
    final value=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('Nueva observación'),
      content:TextField(controller:controller,maxLines:4,maxLength:4000,
        decoration:const InputDecoration(hintText:'¿Qué observaste en esta planta?')),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancelar')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,controller.text.trim()),child:const Text('Guardar'))],
    ));
    if(value==null||value.isEmpty)return;
    try{
      await db.from('plant_notes').insert({
        'plant_id':widget.plantId,'body':value,'created_by':db.auth.currentUser!.id,
      });
      _refresh();
    }catch(e){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content:Text(friendlyError(e))));
    }
  }


  @override
  Widget build(BuildContext context) {
    final plant = ref.watch(_plantProvider(widget.plantId)).valueOrNull;
    final photos = ref.watch(_photosProvider(widget.plantId)).valueOrNull ?? [];
    final analyses = ref.watch(_analysesProvider(widget.plantId)).valueOrNull ?? [];
    final ws = ref.watch(currentWorkspaceProvider).valueOrNull;
    final imperial=ref.watch(imperialUnitsProvider);
    final editor = canEdit(ws) && plant?['cycle_closed_at']==null, admin = ws?['role'] == 'admin';
    if (plant == null) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    final latest = analyses.isEmpty ? null : analyses.first;
    if(plant['cycle_closed_at']!=null){
      return Scaffold(appBar:AppBar(title:Text(plant['name'] as String)),
        body:Center(child:Padding(padding:const EdgeInsets.all(24),
          child:Column(mainAxisSize:MainAxisSize.min,children:[
            const Icon(Icons.lock_outline,size:48),
            const SizedBox(height:12),
            const Text('Este ciclo está cerrado y su informe es definitivo.',textAlign:TextAlign.center),
            const SizedBox(height:8),
            const Text('Consultá el PDF desde Poscosecha → Finalizadas.',textAlign:TextAlign.center),
          ]))));
    }
    return Scaffold(
      appBar: AppBar(title: Text(plant['name']), actions: [
        if (editor) PopupMenuButton<String>(onSelected: (v) async {
          final archived = plant['archived_at'] != null;
          try {
            if(v=='archive' && !archived){
              final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
                title:const Text('Registrar corte'),
                content:const Text('La planta pasará a Poscosecha y liberará su espacio activo. El historial permanecerá disponible.'),
                actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),
                  FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Confirmar corte'))]));
              if(yes==true)await db.from('plants').update({
                'archived_at':DateTime.now().toUtc().toIso8601String(),
                'postharvest_stage':'manicure',
              }).eq('id',plant['id']);
            }
            if (v == 'delete') {
              final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: const Text('¿Eliminar planta?'), content: const Text('Se oculta de la app y un administrador puede recuperarla.'),
                actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Eliminar'))]));
              if (ok == true) { await db.from('plants').update({'deleted_at': DateTime.now().toUtc().toIso8601String()}).eq('id', plant['id']); if (mounted) context.pop(); }
            }
            _refresh();
          } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e)))); }
        }, itemBuilder: (_) => [
          if(plant['archived_at']==null) const PopupMenuItem(value:'archive',
            child:Text('Registrar corte y comenzar poscosecha')),
          if (admin) const PopupMenuItem(value: 'delete', child: Text('Eliminar')),
        ]),
      ]),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Row(children: [
          Expanded(child: _stat('Edad', '${plant['age_days']} días')), const SizedBox(width: 10),
          Expanded(child: _stat('Semana', '${plant['week_number']}')), const SizedBox(width: 10),
          Expanded(child: _stat('Ambiente', plant['environment'] == 'outdoor' ? 'Exterior' : 'Interior')),
        ]),
        const SizedBox(height: 16),
        if (latest != null) _AnalysisCard(a: latest, highlight: true),
        const SizedBox(height: 12),
        if (editor) Row(children: [
          Expanded(child: FilledButton.icon(onPressed: _busy ? null : () => _photo(plant, ImageSource.camera), icon: const Icon(Icons.photo_camera_rounded), label: const Text('Tomar foto'))),
          const SizedBox(width: 10),
          IconButton.filledTonal(onPressed: _busy ? null : () => _photo(plant, ImageSource.gallery), icon: const Icon(Icons.photo_library_rounded)),
          const SizedBox(width: 6),
          // No existen consultas de IA a demanda; el backend sólo procesa el cupo semanal.
        ]),
        if (_busy) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
        const SizedBox(height: 8),
        Text('Fotografía principal: desde arriba hacia abajo, con toda la planta dentro del encuadre y buen enfoque. Registrá su altura en ${imperial?'pulgadas':'centímetros'}. El análisis de IA no se solicita manualmente.', style: const TextStyle(fontSize: 12, color: CC.gray)),
        const SizedBox(height: 20),
        Text('Evolución fotográfica (${photos.length})', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        if (photos.isEmpty) const Text('Sin fotografías todavía.') else SizedBox(height: 120, child: ListView.separated(scrollDirection: Axis.horizontal, itemCount: photos.length, separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (_, i) => _Thumb(photo: photos[i]))),
        PlantEvolution(photos:photos),
        if(plant['environment']=='indoor')...[
          const SizedBox(height:20),
          IndoorReadings(plantId:widget.plantId,editable:editor&&plant['cycle_closed_at']==null),
        ],
        const SizedBox(height:20),
        Row(children:[Expanded(child:Text('Observaciones',style:Theme.of(context).textTheme.titleMedium)),
          if(editor)TextButton.icon(onPressed:_addNote,icon:const Icon(Icons.add),label:const Text('Agregar nota'))]),
        ...((ref.watch(_notesProvider(widget.plantId)).valueOrNull??<Json>[]).map((n)=>ListTile(
          leading:Icon(n['voided_at']==null?Icons.note_alt_outlined:Icons.block),
          title:Text(n['body']?.toString()??''),
          subtitle:Text(DateFormat('d/M/y HH:mm').format(DateTime.parse(n['created_at']).toLocal())),
        ))),
        const SizedBox(height: 20),
        Text('Historial de análisis', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        if (analyses.isEmpty) const Text('Aún no hay análisis.'),
        for (final a in analyses.skip(1)) Padding(padding: const EdgeInsets.only(bottom: 10), child: _AnalysisCard(a: a)),
      ]),
    );
  }

  Widget _stat(String l, String v) => Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(children: [Text(v, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)), Text(l, style: const TextStyle(fontSize: 12, color: CC.gray))])));
}

class _Thumb extends ConsumerWidget {
  final Json photo;
  const _Thumb({required this.photo});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final imperial=ref.watch(imperialUnitsProvider);
    final url = ref.watch(signedUrlProvider(photo['storage_path'])).valueOrNull;
    return Column(children: [
      ClipRRect(borderRadius: BorderRadius.circular(12), child: Container(width: 92, height: 92, color: CC.graphite2, child: url == null ? null : Image.network(url, fit: BoxFit.cover))),
      const SizedBox(height: 4),
      Text(DateFormat('d/M').format(DateTime.parse(photo['taken_at']).toLocal()), style: const TextStyle(fontSize: 11)),
      if(photo['height_cm']!=null)Text(formatHeight(num.tryParse('${photo['height_cm']}'),imperial:imperial),style:const TextStyle(fontSize:11)),
    ]);
  }
}

class _AnalysisCard extends StatelessWidget {
  final Json a; final bool highlight;
  const _AnalysisCard({required this.a, this.highlight = false});
  @override
  Widget build(BuildContext context) {
    final c = CC.health(a['state']);
    final findings = List<Json>.from(a['ai_findings'] ?? []);
    final obs = findings.where((f) => f['kind'] == 'observation').toList(), hyp = findings.where((f) => f['kind'] == 'hypothesis').toList();
    return Card(child: Container(decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border(left: BorderSide(color: c, width: 4))),
      padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(CC.healthLabel(a['state']), style: TextStyle(color: c, fontWeight: FontWeight.w800)), const Spacer(),
          Text(DateFormat('d/M HH:mm').format(DateTime.parse(a['created_at']).toLocal()), style: const TextStyle(fontSize: 12, color: CC.gray)),
        ]),
        const SizedBox(height: 6), Text(a['summary']),
        if (highlight || obs.isNotEmpty || hyp.isNotEmpty) ...[
          if (obs.isNotEmpty) ...[const SizedBox(height: 10), const Text('Lo que se observa', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)), for (final f in obs) Text('• ${f['description']}')],
          if (hyp.isNotEmpty) ...[const SizedBox(height: 10), const Text('Hipótesis (no confirmadas)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: CC.yellow)), for (final f in hyp) Text('• ${f['description']}${f['confidence'] != null ? ' (confianza ${f['confidence']})' : ''}')],
        ],
        if (a['historical_comparison'] != null) ...[const SizedBox(height: 8), Text('Comparación: ${a['historical_comparison']}', style: const TextStyle(fontStyle: FontStyle.italic))],
        if (a['info_requested'] != null) ...[const SizedBox(height: 8), Text('La IA necesita saber: ${a['info_requested']}', style: const TextStyle(color: CC.yellow))],
        const SizedBox(height: 6), Text('Incertidumbre: ${a['uncertainty']} · modelo ${a['model']}', style: const TextStyle(fontSize: 11, color: CC.gray)),
      ])));
  }
}
