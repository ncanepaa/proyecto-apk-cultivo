import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/data.dart';
import '../../core/theme.dart';

final _rangeProvider = StreamProvider.family<List<Json>, (DateTime, DateTime)>((ref, r) async* {
  final ws = ref.watch(currentWorkspaceProvider).valueOrNull;
  if (ws == null) { yield []; return; }
  Future<List<Json>> load() async => List<Json>.from(await db.from('schedule_events').select('*, plants(name)')
      .eq('workspace_id', ws['id']).gte('scheduled_date', isoDay(r.$1)).lte('scheduled_date', isoDay(r.$2)).isFilter('deleted_at', null).order('scheduled_date'));
  yield await load();
  yield* db.from('schedule_events').stream(primaryKey: ['id']).eq('workspace_id', ws['id']).asyncMap((_) => load());
});

class CalendarPage extends ConsumerStatefulWidget {
  const CalendarPage({super.key});
  @override
  ConsumerState<CalendarPage> createState() => _S();
}

class _S extends ConsumerState<CalendarPage> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _selected = DateTime.now();
  bool _agenda = false;
  String? _plantFilter;

  @override
  Widget build(BuildContext context) {
    final from = DateTime(_month.year, _month.month, 1).subtract(const Duration(days: 7));
    final to = DateTime(_month.year, _month.month + 1, 0).add(const Duration(days: 7));
    final events = ref.watch(_rangeProvider((from, to)));
    final ws = ref.watch(currentWorkspaceProvider).valueOrNull;
    final plants=ref.watch(plantsProvider).valueOrNull ?? <Json>[];
    return Scaffold(
      appBar: AppBar(title: const Text('Calendario'), actions: [
        SegmentedButton<bool>(showSelectedIcon: false, segments: const [ButtonSegment(value: false, label: Text('Mes')), ButtonSegment(value: true, label: Text('Agenda'))], selected: {_agenda}, onSelectionChanged: (s) => setState(() => _agenda = s.first)),
        const SizedBox(width: 12),
      ]),
      body: Column(children:[
        Padding(padding:const EdgeInsets.symmetric(horizontal:16,vertical:8),
          child:DropdownButtonFormField<String>(
            value:_plantFilter??'all',isExpanded:true,
            decoration:const InputDecoration(labelText:'Mostrar actividades de',border:OutlineInputBorder()),
            items:[const DropdownMenuItem(value:'all',child:Text('Todas mis plantas')),
              for(final p in plants) DropdownMenuItem(value:p['id'] as String,child:Text(p['name'] as String))],
            onChanged:(v)=>setState(()=>_plantFilter=v=='all'?null:v),
          )),
        Expanded(child:events.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(friendlyError(e))),
        data: (list) {
          final filtered=_plantFilter==null?list:list.where((e)=>e['plant_id']==_plantFilter).toList();
          return _agenda?_agendaView(filtered,canEdit(ws)):_monthView(filtered,canEdit(ws));
        },
      ))]),
    );
  }

  Widget _monthView(List<Json> list, bool editor) {
    final byDay = <String, List<Json>>{};
    for (final e in list) { (byDay[e['scheduled_date']] ??= []).add(e); }
    final first = DateTime(_month.year, _month.month, 1);
    final offset = (first.weekday + 6) % 7;                    // lunes = 0
    final days = DateTime(_month.year, _month.month + 1, 0).day;
    final dayEvents = byDay[isoDay(_selected)] ?? [];
    return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
      Row(children: [
        IconButton(onPressed: () => setState(() => _month = DateTime(_month.year, _month.month - 1)), icon: const Icon(Icons.chevron_left)),
        Expanded(child: Text(toBeginningOfSentenceCase(DateFormat('MMMM y', 'es').format(_month))!, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18))),
        IconButton(onPressed: () => setState(() => _month = DateTime(_month.year, _month.month + 1)), icon: const Icon(Icons.chevron_right)),
      ]),
      Row(children: [for (final d in ['L', 'M', 'M', 'J', 'V', 'S', 'D']) Expanded(child: Center(child: Text(d, style: const TextStyle(color: CC.gray, fontWeight: FontWeight.w600))))]),
      const SizedBox(height: 6),
      GridView.count(crossAxisCount: 7, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), childAspectRatio: 0.9, children: [
        for (var i = 0; i < offset; i++) const SizedBox(),
        for (var d = 1; d <= days; d++) Builder(builder: (_) {
          final date = DateTime(_month.year, _month.month, d), key = isoDay(date), evs = byDay[key] ?? [];
          final sel = isoDay(_selected) == key, today = isoDay(DateTime.now()) == key;
          return InkWell(borderRadius: BorderRadius.circular(12), onTap: () => setState(() => _selected = date), child: Container(
            margin: const EdgeInsets.all(2),
            decoration: BoxDecoration(color: sel ? CC.emerald.withOpacity(.2) : null, borderRadius: BorderRadius.circular(12), border: today ? Border.all(color: CC.emerald) : null),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text('$d', style: TextStyle(fontWeight: sel ? FontWeight.w800 : FontWeight.w500)),
              const SizedBox(height: 3),
              Wrap(spacing: 2, children: [for (final k in evs.map((e) => e['kind'] as String).toSet().take(3)) Container(width: 6, height: 6, decoration: BoxDecoration(color: CC.kind(k), shape: BoxShape.circle))]),
            ])));
        }),
      ]),
      const SizedBox(height: 12),
      Text(toBeginningOfSentenceCase(DateFormat("EEEE d 'de' MMMM", 'es').format(_selected))!, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
      const SizedBox(height: 8),
      if (dayEvents.isEmpty) const Text('Sin actividades este día.'),
      for (final e in dayEvents) _tile(e, editor),
    ]);
  }

  Widget _agendaView(List<Json> list, bool editor) {
    final groups = <String, List<Json>>{};
    for (final e in list) { (groups[e['scheduled_date']] ??= []).add(e); }
    final keys = groups.keys.toList()..sort();
    if (keys.isEmpty) return const Center(child: Text('Sin actividades en este período.'));
    return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
      for (final k in keys) ...[
        Padding(padding: const EdgeInsets.only(top: 14, bottom: 6), child: Text(toBeginningOfSentenceCase(DateFormat("EEEE d 'de' MMMM", 'es').format(DateTime.parse(k)))!, style: const TextStyle(fontWeight: FontWeight.w700))),
        for (final e in groups[k]!) _tile(e, editor),
      ]
    ]);
  }

  Widget _tile(Json e, bool editor) {
    final k = e['kind'] as String, st = e['status'] as String;
    const labels = {'pending': 'Pendiente', 'done': 'Realizado', 'rescheduled': 'Reprogramado', 'overdue': 'Vencido'};
    final color = st == 'overdue' ? CC.red : st == 'done' ? CC.green : st == 'rescheduled' ? CC.yellow : CC.gray;
    return Card(child: ListTile(
      leading: CircleAvatar(backgroundColor: CC.kind(k).withOpacity(.18), child: Icon(CC.kindIcon(k), color: CC.kind(k), size: 20)),
      title: Text('${e['plants']?['name'] ?? ''} · ${k == 'water' ? 'Riego' : (e['title'] ?? 'Actividad')}'),
      subtitle: Text('${e['quantity'] != null ? '${e['quantity']} ${e['unit'] ?? ''} · ' : ''}${labels[st]}', style: TextStyle(color: color)),
      onTap: () => _detail(e, editor),
    ));
  }

  void _detail(Json e, bool editor) => showModalBottomSheet(context: context, showDragHandle: true, builder: (ctx) => SafeArea(child: Padding(padding: const EdgeInsets.all(20), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${e['plants']?['name'] ?? ''} · ${e['title']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
        const SizedBox(height: 6),
        Text('Programada: ${e['scheduled_date']}${e['original_date'] != e['scheduled_date'] ? ' (original ${e['original_date']})' : ''}'),
        if (e['notes'] != null) Text('Notas: ${e['notes']}'),
        const SizedBox(height: 14),
        if (editor && e['status'] != 'done') Row(children: [
          Expanded(child: FilledButton.icon(onPressed: () async { Navigator.pop(ctx); await _run(() => db.rpc('complete_event', params: {'p_event': e['id']})); }, icon: const Icon(Icons.check), label: const Text('Confirmar'))),
          const SizedBox(width: 10),
          Expanded(child: OutlinedButton.icon(onPressed: () { Navigator.pop(ctx); _reschedule(e); }, icon: const Icon(Icons.event_repeat), label: const Text('Reprogramar'), style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)))),
        ]),
      ]))));

  Future<void> _run(Future<dynamic> Function() f) async {
    try { await f(); } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e)))); }
  }

  Future<void> _reschedule(Json e) async {
    final d = await showDatePicker(context: context, initialDate: DateTime.now().add(const Duration(days: 1)), firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 365)));
    if (d == null) return;
    try {
      var r = await db.rpc('reschedule_event', params: {'p_event': e['id'], 'p_new_date': isoDay(d), 'p_override': false}) as Map;
      if (r['rescheduled'] == false) {
        final conflicts = List.from(r['conflicts']).map((c) => '• ${c['detail']}').join('\n');
        final go = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: const Text('Conflicto con las restricciones'), content: Text(conflicts),
            actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Reprogramar igual'))]));
        if (go == true) await db.rpc('reschedule_event', params: {'p_event': e['id'], 'p_new_date': isoDay(d), 'p_override': true});
      }
    } catch (err) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(err)))); }
  }
}
