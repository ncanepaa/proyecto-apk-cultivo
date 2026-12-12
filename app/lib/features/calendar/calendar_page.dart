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
  String _viewMode = 'month';
  String? _plantFilter;

  (DateTime, DateTime) _visibleRange() {
    final selected = DateTime(_selected.year, _selected.month, _selected.day);
    switch (_viewMode) {
      case 'day':
        return (selected, selected);
      case 'week':
        final monday = selected.subtract(Duration(days: selected.weekday - 1));
        return (monday, monday.add(const Duration(days: 6)));
      case 'agenda':
        final first = DateTime(_month.year, _month.month, 1);
        return (first.subtract(const Duration(days: 7)),
            DateTime(_month.year, _month.month + 1, 0).add(const Duration(days: 7)));
      default:
        final first = DateTime(_month.year, _month.month, 1);
        return (first.subtract(const Duration(days: 7)),
            DateTime(_month.year, _month.month + 1, 0).add(const Duration(days: 7)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final range = _visibleRange();
    final from = range.$1;
    final to = range.$2;
    final events = ref.watch(_rangeProvider((from, to)));
    final ws = ref.watch(currentWorkspaceProvider).valueOrNull;
    final plants=ref.watch(plantsProvider).valueOrNull ?? <Json>[];
    return Scaffold(
      appBar: AppBar(title: const Text('Calendario'), actions: [
        PopupMenuButton<String>(
          tooltip: 'Cambiar vista',
          initialValue: _viewMode,
          onSelected: (value) => setState(() => _viewMode = value),
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'month', child: Text('Vista mensual')),
            PopupMenuItem(value: 'week', child: Text('Esta semana')),
            PopupMenuItem(value: 'day', child: Text('Este día')),
            PopupMenuItem(value: 'agenda', child: Text('Agenda del período')),
          ],
          icon: const Icon(Icons.view_agenda_outlined),
        ),
        const SizedBox(width: 8),
      ]),
      floatingActionButton: canEdit(ws)
          ? FloatingActionButton.extended(
              onPressed: () => _createActivity(ws!, plants),
              icon: const Icon(Icons.add),
              label: const Text('Agregar actividad'),
            )
          : null,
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
          return _viewMode == 'month'
              ? _monthView(filtered, canEdit(ws))
              : _agendaView(filtered, canEdit(ws));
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

  Future<void> _createActivity(Json workspace, List<Json> allPlants) async {
    final availablePlants = allPlants.where((p) => p['archived_at'] == null).toList();
    if (availablePlants.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Primero agregá una planta activa.')),
      );
      return;
    }
    List<Json> products = [];
    try {
      products = List<Json>.from(await db.from('fertilizer_products')
          .select('id,name,brand,unit')
          .eq('workspace_id', workspace['id'])
          .isFilter('deleted_at', null)
          .order('name'));
    } catch (_) {
      // El resto de las actividades puede crearse aunque no haya productos disponibles.
    }
    if (!mounted) return;

    final title = TextEditingController();
    final quantity = TextEditingController();
    final notes = TextEditingController();
    var kind = 'water';
    var plantId = availablePlants.first['id'] as String;
    String? productId;
    var unit = 'L';
    final today = DateTime.now();
    var day = _selected.isBefore(DateTime(today.year, today.month, today.day))
        ? DateTime(today.year, today.month, today.day)
        : _selected;
    final formKey = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Nueva actividad'),
          content: SizedBox(
            width: 480,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      value: plantId,
                      decoration: const InputDecoration(labelText: 'Planta'),
                      items: [for (final p in availablePlants)
                        DropdownMenuItem(value: p['id'] as String, child: Text(p['name'] as String))],
                      onChanged: (v) { if (v != null) setDialogState(() => plantId = v); },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: kind,
                      decoration: const InputDecoration(labelText: 'Tipo de actividad'),
                      items: const [
                        DropdownMenuItem(value: 'water', child: Text('Riego (agua sola)')),
                        DropdownMenuItem(value: 'product', child: Text('Producto')),
                        DropdownMenuItem(value: 'observation', child: Text('Observación')),
                        DropdownMenuItem(value: 'photo', child: Text('Fotografía')),
                        DropdownMenuItem(value: 'custom', child: Text('Otra actividad')),
                      ],
                      onChanged: (v) {
                        if (v != null) setDialogState(() {
                          kind = v;
                          if (kind == 'water') {
                            unit = 'L';
                          } else if (kind == 'product') {
                            if (products.isNotEmpty) {
                              productId = products.first['id'] as String;
                              unit = (products.first['unit'] as String?) ?? 'ml';
                            } else {
                              unit = 'ml';
                            }
                          }
                        });
                      },
                    ),
                    if (kind == 'product' && products.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        value: productId ?? products.first['id'] as String,
                        decoration: const InputDecoration(labelText: 'Producto del espacio'),
                        items: [for (final p in products)
                          DropdownMenuItem(
                            value: p['id'] as String,
                            child: Text([p['brand'], p['name']].where((x) => x != null && '$x'.trim().isNotEmpty).join(' · ')),
                          )],
                        onChanged: (v) {
                          if (v == null) return;
                          final p = products.firstWhere((item) => item['id'] == v);
                          setDialogState(() { productId = v; unit = (p['unit'] as String?) ?? 'ml'; });
                        },
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: title,
                      maxLength: 120,
                      decoration: InputDecoration(
                        labelText: kind == 'water' ? 'Descripción' : 'Actividad',
                        hintText: kind == 'water' ? 'Ej.: riego habitual' : null,
                      ),
                      validator: (v) => v == null || v.trim().isEmpty ? 'Completá este campo.' : null,
                    ),
                    if (kind == 'product' || kind == 'water') ...[
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(
                          child: TextFormField(
                            controller: quantity,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: const InputDecoration(labelText: 'Cantidad (opcional)'),
                            validator: (v) {
                              if (v == null || v.trim().isEmpty) return null;
                              final n = double.tryParse(v.trim().replaceAll(',', '.'));
                              return n == null || n <= 0 ? 'Usá un número mayor que cero.' : null;
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 96,
                          child: DropdownButtonFormField<String>(
                            value: unit,
                            decoration: const InputDecoration(labelText: 'Unidad'),
                            items: (kind == 'water' ? const ['L', 'ml'] : <String>{unit, 'ml', 'L', 'g', 'kg'}.toList())
                                .map((u) => DropdownMenuItem(value: u, child: Text(u))).toList(),
                            onChanged: (v) { if (v != null) setDialogState(() => unit = v); },
                          ),
                        ),
                      ]),
                    ],
                    const SizedBox(height: 12),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.event_outlined),
                      title: const Text('Fecha programada'),
                      subtitle: Text(DateFormat('EEEE d/M/y', 'es').format(day)),
                      onTap: () async {
                        final chosen = await showDatePicker(
                          context: dialogContext,
                          initialDate: day,
                          firstDate: DateTime(today.year, today.month, today.day),
                          lastDate: DateTime.now().add(const Duration(days: 3650)),
                        );
                        if (chosen != null) setDialogState(() => day = chosen);
                      },
                    ),
                    TextField(
                      controller: notes,
                      maxLength: 500,
                      maxLines: 2,
                      decoration: const InputDecoration(labelText: 'Nota (opcional)'),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'La app registra lo que ingresás. No calcula dosis ni crea recomendaciones de uso.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () {
                if (formKey.currentState?.validate() ?? false) Navigator.pop(dialogContext, true);
              },
              child: const Text('Guardar actividad'),
            ),
          ],
        ),
      ),
    );
    if (saved == true) {
      try {
        final parsedQuantity = double.tryParse(quantity.text.trim().replaceAll(',', '.'));
        await db.from('schedule_events').insert({
          'workspace_id': workspace['id'],
          'plant_id': plantId,
          'kind': kind,
          'title': title.text.trim(),
          if (kind == 'product' && products.isNotEmpty && productId != null) 'product_id': productId,
          if (parsedQuantity != null) 'quantity': parsedQuantity,
          if (parsedQuantity != null) 'unit': unit,
          'original_date': isoDay(day),
          'scheduled_date': isoDay(day),
          'status': 'pending',
          if (notes.text.trim().isNotEmpty) 'notes': notes.text.trim(),
          'created_by': db.auth.currentUser?.id,
        });
        ref.invalidate(todayEventsProvider);
        ref.invalidate(_rangeProvider(_visibleRange()));
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Actividad agregada al calendario.')),
        );
      } catch (error) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(error))),
        );
      }
    }
    title.dispose();
    quantity.dispose();
    notes.dispose();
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


