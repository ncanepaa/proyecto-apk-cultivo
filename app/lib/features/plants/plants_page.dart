import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/data.dart';
import '../../core/theme.dart';

/// Último análisis de IA de cada planta (para el indicador de estado).
final latestAnalysisProvider = FutureProvider.family<Json?, String>((ref, plantId) async {
  final r = await db.from('ai_analysis').select('id,state,summary,created_at').eq('plant_id', plantId).order('created_at', ascending: false).limit(1);
  return r.isEmpty ? null : r.first;
});

class PlantsPage extends ConsumerWidget {
  const PlantsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ws = ref.watch(currentWorkspaceProvider).valueOrNull;
    final plants = ref.watch(plantsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Mis plantas')),
      floatingActionButton: canEdit(ws) ? FloatingActionButton.extended(onPressed: () => context.push('/plant/new'), icon: const Icon(Icons.add), label: const Text('Nueva planta')) : null,
      body: plants.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(friendlyError(e))),
        data: (l) => l.isEmpty ? const Center(child: Text('Todavía no hay plantas.')) : ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 100), children: [
          for (final p in l) Padding(padding: const EdgeInsets.only(bottom: 12), child: PlantCard(plant: p)),
        ]),
      ),
    );
  }
}

class PlantCard extends ConsumerWidget {
  final Json plant;
  const PlantCard({super.key, required this.plant});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final analysis = ref.watch(latestAnalysisProvider(plant['id'])).valueOrNull;
    final state = analysis?['state'] as String?;
    final pid = plant['main_photo_id'];
    final photo = pid == null ? null : ref.watch(_mainPhotoPath(pid)).valueOrNull;
    final url = photo == null ? null : ref.watch(signedUrlProvider(photo)).valueOrNull;
    final archived = plant['archived_at'] != null;
    return Card(child: InkWell(borderRadius: BorderRadius.circular(20), onTap: () => context.push('/plant/${plant['id']}'), child: Padding(padding: const EdgeInsets.all(12), child: Row(children: [
      ClipRRect(borderRadius: BorderRadius.circular(14), child: SizedBox(width: 84, height: 84, child: url != null
          ? Image.network(url, fit: BoxFit.cover, errorBuilder: (_, __, ___) => _ph())
          : _ph())),
      const SizedBox(width: 14),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(plant['name'], style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700), overflow: TextOverflow.ellipsis)),
          Tooltip(message: CC.healthLabel(state), child: Container(width: 12, height: 12, decoration: BoxDecoration(color: CC.health(state), shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: CC.health(state).withOpacity(.5), blurRadius: 8)]))),
        ]),
        Text([plant['species'], plant['variety']].where((x) => x != null && '$x'.isNotEmpty).join(' · '), style: TextStyle(color: Theme.of(context).hintColor), overflow: TextOverflow.ellipsis),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 4, children: [
          _chip('${plant['age_days']} días'), _chip('Semana ${plant['week_number']}'),
          _chip(plant['environment'] == 'outdoor' ? 'Exterior' : 'Interior'),
          if (archived) _chip('Archivada'),
        ]),
        const SizedBox(height: 4),
        Text(analysis == null ? 'Sin análisis todavía' : '${CC.healthLabel(state)} · ${DateFormat('d/M').format(DateTime.parse(analysis['created_at']).toLocal())}',
            style: TextStyle(fontSize: 12, color: CC.health(state))),
      ])),
    ]))));
  }

  Widget _ph() => Container(color: CC.graphite2, child: const Icon(Icons.eco_rounded, color: CC.emerald, size: 32));
  Widget _chip(String t) => Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: CC.graphite2, borderRadius: BorderRadius.circular(8)),
      child: Text(t, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)));
}

final _mainPhotoPath = FutureProvider.family<String?, String>((ref, photoId) async {
  final r = await db.from('plant_photos').select('storage_path').eq('id', photoId).maybeSingle();
  return r?['storage_path'] as String?;
});
