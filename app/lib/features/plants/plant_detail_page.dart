import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../core/data.dart';
import '../../core/theme.dart';
import 'photo_service.dart';

final _plantProvider = FutureProvider.family<Json?, String>((ref, id) async =>
    await db.from('plants_with_age').select().eq('id', id).maybeSingle());
final _photosProvider = FutureProvider.family<List<Json>, String>((ref, id) async =>
    List<Json>.from(await db.from('plant_photos').select().eq('plant_id', id).isFilter('deleted_at', null).order('taken_at', ascending: false)));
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

  void _refresh() { ref.invalidate(_plantProvider(widget.plantId)); ref.invalidate(_photosProvider(widget.plantId)); ref.invalidate(_analysesProvider(widget.plantId)); }

  Future<void> _photo(Json plant, ImageSource src) async {
    setState(() => _busy = true);
    try {
      final r = await addPhoto(plant: plant, source: src);
      if (r?.error != null && mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(r!.error!)));
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e)))); }
    _refresh();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _analyzeNow(Json plant) async {
    final photos = ref.read(_photosProvider(widget.plantId)).valueOrNull ?? [];
    if (photos.isEmpty) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Primero cargá una fotografía.'))); return; }
    setState(() => _busy = true);
    try { await db.functions.invoke('analyze-photo', body: {'photo_id': photos.first['id'], 'trigger': 'manual'}); }
    catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se pudo analizar ahora. Reintentá en unos minutos.'))); }
    _refresh();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final plant = ref.watch(_plantProvider(widget.plantId)).valueOrNull;
    final photos = ref.watch(_photosProvider(widget.plantId)).valueOrNull ?? [];
    final analyses = ref.watch(_analysesProvider(widget.plantId)).valueOrNull ?? [];
    final ws = ref.watch(currentWorkspaceProvider).valueOrNull;
    final editor = canEdit(ws), admin = ws?['role'] == 'admin';
    if (plant == null) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    final latest = analyses.isEmpty ? null : analyses.first;
    return Scaffold(
      appBar: AppBar(title: Text(plant['name']), actions: [
        if (editor) PopupMenuButton<String>(onSelected: (v) async {
          final archived = plant['archived_at'] != null;
          try {
            if (v == 'archive') await db.from('plants').update({'archived_at': archived ? null : DateTime.now().toUtc().toIso8601String()}).eq('id', plant['id']);
            if (v == 'delete') {
              final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: const Text('¿Eliminar planta?'), content: const Text('Se oculta de la app y un administrador puede recuperarla.'),
                actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Eliminar'))]));
              if (ok == true) { await db.from('plants').update({'deleted_at': DateTime.now().toUtc().toIso8601String()}).eq('id', plant['id']); if (mounted) context.pop(); }
            }
            _refresh();
          } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e)))); }
        }, itemBuilder: (_) => [
          PopupMenuItem(value: 'archive', child: Text(plant['archived_at'] != null ? 'Recuperar del archivo' : 'Archivar')),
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
          IconButton.filledTonal(tooltip: 'Analizar ahora', onPressed: _busy ? null : () => _analyzeNow(plant), icon: const Icon(Icons.auto_awesome_rounded)),
        ]),
        if (_busy) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
        const SizedBox(height: 8),
        const Text('Consejos para fotos comparables: buena luz, buen enfoque, mismo encuadre y distancia; una general y otras de detalle si hay manchas.', style: TextStyle(fontSize: 12, color: CC.gray)),
        const SizedBox(height: 20),
        Text('Evolución fotográfica (${photos.length})', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        if (photos.isEmpty) const Text('Sin fotografías todavía.') else SizedBox(height: 120, child: ListView.separated(scrollDirection: Axis.horizontal, itemCount: photos.length, separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (_, i) => _Thumb(photo: photos[i]))),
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
    final url = ref.watch(signedUrlProvider(photo['storage_path'])).valueOrNull;
    return Column(children: [
      ClipRRect(borderRadius: BorderRadius.circular(12), child: Container(width: 92, height: 92, color: CC.graphite2, child: url == null ? null : Image.network(url, fit: BoxFit.cover))),
      const SizedBox(height: 4),
      Text(DateFormat('d/M').format(DateTime.parse(photo['taken_at']).toLocal()), style: const TextStyle(fontSize: 11)),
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
