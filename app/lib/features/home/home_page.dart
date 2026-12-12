import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/brand_logo.dart';
import '../../core/data.dart';
import '../../core/theme.dart';
import '../plants/plants_page.dart' show PlantCard;
import '../weather/weather_card.dart';

final _summaryProvider = StateProvider<AsyncValue<String>?>((ref) => null);

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ws = ref.watch(currentWorkspaceProvider).valueOrNull;
    final plants = ref.watch(plantsProvider);
    final events = ref.watch(todayEventsProvider);
    final name = (db.auth.currentUser?.userMetadata?['full_name'] as String?)?.split(' ').first ?? db.auth.currentUser?.email?.split('@').first ?? '';
    final h = DateTime.now().hour;
    final greet = h < 12 ? 'Buen día' : h < 20 ? 'Buenas tardes' : 'Buenas noches';
    final date = toBeginningOfSentenceCase(DateFormat("EEEE d 'de' MMMM", 'es').format(DateTime.now()));

    return Scaffold(
      body: SafeArea(child: RefreshIndicator(
        onRefresh: () async { ref.invalidate(plantsProvider); ref.invalidate(todayEventsProvider); },
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 24), children: [
          Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$greet, $name', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
              Text(date, style: TextStyle(color: Theme.of(context).hintColor)),
            ])),
            IconButton(onPressed: () => context.push('/notifications'), icon: const Icon(Icons.notifications_none_rounded)),
            IconButton(onPressed: () => _settings(context, ref), icon: const Icon(Icons.tune_rounded)),
          ]),
          const SizedBox(height: 16),
          const WeatherCard(),
          const SizedBox(height: 16),
          _Checklist(events: events, canEdit: canEdit(ws)),
          const SizedBox(height: 16),
          _AiSummary(),
          const SizedBox(height: 20),
          Row(children: [
            Text('Mis plantas', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            const Spacer(),
            plants.maybeWhen(data: (l) => Text('${l.where((p) => p['archived_at'] == null).length} activas', style: TextStyle(color: Theme.of(context).hintColor)), orElse: () => const SizedBox()),
          ]),
          const SizedBox(height: 10),
          plants.when(
            data: (l) {
              final active = l.where((p) => p['archived_at'] == null).toList();
              if (active.isEmpty) return _Empty(canEdit: canEdit(ws));
              return Column(children: [for (final p in active) Padding(padding: const EdgeInsets.only(bottom: 12), child: PlantCard(plant: p))]);
            },
            loading: () => const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
            error: (e, _) => Text(friendlyError(e)),
          ),
          const SizedBox(height: 16),
          const Center(child: BrandLogo(fontSize: 16)),
          const SizedBox(height: 8),
        ]),
      )),
    );
  }

  void _settings(BuildContext context, WidgetRef ref) => showModalBottomSheet(context: context, showDragHandle: true, builder: (_) => Consumer(builder: (ctx, ref, _) {
        final all = ref.watch(workspacesProvider).valueOrNull ?? [];
        return SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final w in all) ListTile(
            leading: const Icon(Icons.folder_shared_outlined), title: Text(w['name']), subtitle: Text('Rol: ${w['role']}'),
            onTap: () { ref.read(selectedWorkspaceIdProvider.notifier).state = w['id']; Navigator.pop(ctx); }),
          ListTile(leading: const Icon(Icons.place_outlined), title: const Text('Ubicación y clima'), onTap: () { Navigator.pop(ctx); context.push('/location'); }),
          ListTile(leading: const Icon(Icons.logout_rounded), title: const Text('Cerrar sesión'), onTap: () async { Navigator.pop(ctx); await db.auth.signOut(); }),
        ]));
      }));
}

class _Empty extends StatelessWidget {
  final bool canEdit;
  const _Empty({required this.canEdit});
  @override
  Widget build(BuildContext context) => Card(child: Padding(padding: const EdgeInsets.all(24), child: Column(children: [
        const Icon(Icons.eco_outlined, size: 40, color: CC.emerald), const SizedBox(height: 8),
        const Text('Todavía no hay plantas', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4), const Text('Agregá la primera para empezar el seguimiento.', textAlign: TextAlign.center),
        if (canEdit) Padding(padding: const EdgeInsets.only(top: 14), child: FilledButton.icon(onPressed: () => context.push('/plant/new'), icon: const Icon(Icons.add), label: const Text('Agregar planta'))),
      ])));
}

class _Checklist extends ConsumerWidget {
  final AsyncValue<List<Json>> events;
  final bool canEdit;
  const _Checklist({required this.events, required this.canEdit});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Card(child: Padding(padding: const EdgeInsets.all(16), child: events.when(
        loading: () => const LinearProgressIndicator(),
        error: (e, _) => Text(friendlyError(e)),
        data: (list) {
          final done = list.where((e) => e['status'] == 'done').length;
          final progress = list.isEmpty ? 0.0 : done / list.length;
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Text('Actividades de hoy', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              const Spacer(), Text('$done / ${list.length}', style: const TextStyle(fontWeight: FontWeight.w700, color: CC.emeraldSoft)),
            ]),
            const SizedBox(height: 10),
            ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: progress, minHeight: 10, color: CC.emerald, backgroundColor: CC.graphite2)),
            const SizedBox(height: 8),
            if (list.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('No hay actividades programadas para hoy.')),
            for (final e in list) _EventTile(e: e, canEdit: canEdit),
          ]);
        },
      )));
}

class _EventTile extends ConsumerWidget {
  final Json e; final bool canEdit;
  const _EventTile({required this.e, required this.canEdit});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final done = e['status'] == 'done';
    final kind = e['kind'] as String;
    final qty = e['quantity'] != null ? ' · ${e['quantity']} ${e['unit'] ?? ''}' : '';
    final label = kind == 'water' ? 'Riego (agua sola)' : (e['title'] ?? 'Actividad');
    return CheckboxListTile(
      contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.trailing, value: done,
      activeColor: CC.emerald,
      secondary: CircleAvatar(backgroundColor: CC.kind(kind).withOpacity(.18), child: Icon(CC.kindIcon(kind), color: CC.kind(kind), size: 20)),
      title: Text('${e['plants']?['name'] ?? ''}', style: TextStyle(fontWeight: FontWeight.w600, decoration: done ? TextDecoration.lineThrough : null)),
      subtitle: Text('$label$qty${e['status'] == 'overdue' ? ' · VENCIDA' : ''}', style: TextStyle(color: e['status'] == 'overdue' ? CC.red : null)),
      onChanged: !canEdit ? null : (v) async {
        final m = ScaffoldMessenger.of(context);
        try {
          if (v == true) {
            await db.rpc('complete_event', params: {'p_event': e['id']});
          } else {
            final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
              title: const Text('¿Corregir confirmación?'), content: const Text('La actividad volverá a pendiente y el registro quedará anulado en el historial.'),
              actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Corregir'))]));
            if (ok == true) await db.rpc('undo_complete_event', params: {'p_event': e['id'], 'p_reason': 'corrección del usuario'});
          }
        } catch (err) { m.showSnackBar(SnackBar(content: Text(friendlyError(err)))); }
      },
    );
  }
}

class _AiSummary extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(_summaryProvider);
    return Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Row(children: [Icon(Icons.auto_awesome_rounded, color: CC.emeraldSoft, size: 20), SizedBox(width: 8), Text('Resumen inteligente', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16))]),
      const SizedBox(height: 8),
      if (s == null) const Text('Se genera a pedido para cuidar el consumo de IA.')
      else s.when(data: (t) => Text(t), loading: () => const LinearProgressIndicator(), error: (e, _) => Text('$e')),
      const SizedBox(height: 8),
      Row(children: [
        TextButton.icon(onPressed: () async {
          ref.read(_summaryProvider.notifier).state = const AsyncLoading();
          try {
            final r = await db.functions.invoke('assistant-chat', body: {'mode': 'summary'});
            ref.read(_summaryProvider.notifier).state = AsyncData((r.data as Map)['summary'] as String);
          } catch (e) { ref.read(_summaryProvider.notifier).state = AsyncError('No se pudo generar el resumen ahora.', StackTrace.current); }
        }, icon: const Icon(Icons.refresh_rounded), label: Text(s == null ? 'Generar resumen' : 'Actualizar')),
        const Spacer(),
        TextButton(onPressed: () => context.go('/assistant'), child: const Text('Abrir asistente')),
      ]),
    ])));
  }
}
