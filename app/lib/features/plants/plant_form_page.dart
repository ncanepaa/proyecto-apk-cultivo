import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException;

import '../../core/data.dart';
import '../weather/weather_card.dart';

/// Etiquetas de los datos que la IA puede encontrar en la ficha del banco.
const _labels = <String, String>{
  'variety_name': 'Variedad',
  'species': 'Especie',
  'genetics': 'Genética',
  'seed_type': 'Tipo de semilla',
  'flowering_days_min': 'Floración mínima (días)',
  'flowering_days_max': 'Floración máxima (días)',
  'flowering_weeks_min': 'Floración mínima (semanas)',
  'flowering_weeks_max': 'Floración máxima (semanas)',
  'cycle_days_min': 'Ciclo completo mínimo (días)',
  'cycle_days_max': 'Ciclo completo máximo (días)',
  'height': 'Altura',
  'yield': 'Rendimiento',
  'aroma_flavor': 'Aroma y sabor',
};
const _numericKeys = {
  'flowering_days_min', 'flowering_days_max', 'flowering_weeks_min', 'flowering_weeks_max', 'cycle_days_min', 'cycle_days_max',
};

class _Suggestion {
  final String key;
  final String evidence;
  final TextEditingController ctl;
  bool use = true;
  _Suggestion(this.key, String value, this.evidence) : ctl = TextEditingController(text: value);
}

class PlantFormPage extends ConsumerStatefulWidget {
  const PlantFormPage({super.key});
  @override
  ConsumerState<PlantFormPage> createState() => _S();
}

class _S extends ConsumerState<PlantFormPage> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(),
      _species = TextEditingController(),
      _variety = TextEditingController(),
      _seedBank = TextEditingController(),
      _desc = TextEditingController(),
      _place = TextEditingController();
  DateTime? _sprout, _germ;
  String _env = 'indoor';
  bool _busy = false;

  /// Ficha confirmada por el usuario: {fields, evidence, source, confirmed_at}. Null si no cargó ninguna.
  Map<String, dynamic>? _info;

  Future<DateTime?> _pick(DateTime? init) =>
      showDatePicker(context: context, initialDate: init ?? DateTime.now(), firstDate: DateTime(2020), lastDate: DateTime.now());

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  String? _nullIfEmpty(String s) => s.trim().isEmpty ? null : s.trim();

  // ───────────── Ficha del banco de semillas ─────────────

  Future<String?> _askText() {
    // El controlador se crea fuera del builder: si no, al aparecer el teclado se recrea y se pierde el texto pegado.
    final ctl = TextEditingController();
    return showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (ctx) {
          return Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Pegá la ficha del banco', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              const Text(
                'Copiá la descripción de la variedad desde la web del banco (o de la ficha del sobre) y pegala acá. '
                'La IA solo ordena lo que esté escrito en ese texto: no agrega datos de su cuenta.',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 12),
              TextField(controller: ctl, maxLines: 8, maxLength: 6000, decoration: const InputDecoration(hintText: 'Pegá el texto acá')),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: () => Navigator.pop(ctx, ctl.text),
                icon: const Icon(Icons.auto_awesome_rounded),
                label: const Text('Analizar texto'),
              ),
            ]),
          );
        },
      );
  }

  Future<void> _fromBankText() async {
    final text = await _askText();
    if (text == null || text.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      final r = await db.functions.invoke('extract-variety', body: {
        'text': text,
        'variety': _variety.text.trim(),
        'bank': _seedBank.text.trim(),
      });
      final data = Map<String, dynamic>.from(r.data as Map);
      final fields = Map<String, dynamic>.from(data['fields'] as Map? ?? {});
      final items = <_Suggestion>[];
      for (final k in _labels.keys) {
        final f = fields[k];
        if (f is Map) items.add(_Suggestion(k, '${f['value']}', '${f['evidence']}'));
      }
      final dropped = List<String>.from(data['dropped'] as List? ?? []);
      if (!mounted) return;
      if (items.isEmpty) {
        _snack('No se encontraron datos que se puedan respaldar con el texto. Probá pegando más contenido de la ficha.');
      } else {
        await _review(items, dropped);
      }
    } on FunctionException catch (e) {
      final d = e.details;
      _snack(d is Map && d['error'] != null ? '${d['error']}' : 'No se pudo analizar el texto ahora. Reintentá más tarde.');
    } catch (_) {
      _snack('No se pudo analizar el texto. ¿Hay conexión a internet?');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _review(List<_Suggestion> items, List<String> dropped) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Revisá lo encontrado'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(shrinkWrap: true, children: [
              const Text('Estos datos figuran en el texto que pegaste. Editá o descartá lo que quieras: nada se guarda hasta que confirmes.',
                  style: TextStyle(fontSize: 12)),
              for (final s in items) ...[
                const Divider(height: 20),
                Row(children: [
                  Checkbox(value: s.use, onChanged: (v) => setD(() => s.use = v ?? false)),
                  Expanded(child: Text(_labels[s.key] ?? s.key, style: const TextStyle(fontWeight: FontWeight.w700))),
                ]),
                TextField(
                  controller: s.ctl,
                  enabled: s.use,
                  keyboardType: _numericKeys.contains(s.key) ? TextInputType.number : TextInputType.text,
                  decoration: const InputDecoration(isDense: true),
                ),
                const SizedBox(height: 4),
                Text('Texto de origen: «${s.evidence}»', style: const TextStyle(fontSize: 11, fontStyle: FontStyle.italic)),
              ],
              if (dropped.isNotEmpty) ...[
                const Divider(height: 20),
                Text('Se descartaron ${dropped.length} dato(s) que la IA no pudo respaldar con el texto.', style: const TextStyle(fontSize: 11)),
              ],
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Usar estos datos')),
          ],
        ),
      ),
    );
    if (ok != true) return;

    final fields = <String, dynamic>{};
    final evidence = <String, String>{};
    for (final s in items.where((s) => s.use)) {
      final raw = s.ctl.text.trim();
      if (raw.isEmpty) continue;
      final dynamic v = _numericKeys.contains(s.key) ? int.tryParse(raw) : raw;
      if (v == null) continue;
      fields[s.key] = v;
      evidence[s.key] = s.evidence;
    }
    if (fields.isEmpty) return;
    setState(() {
      if (fields['species'] != null && _species.text.trim().isEmpty) _species.text = '${fields['species']}';
      if (fields['variety_name'] != null && _variety.text.trim().isEmpty) _variety.text = '${fields['variety_name']}';
      _info = {
        'fields': fields,
        'evidence': evidence,
        'source': 'Texto pegado por el usuario',
        'confirmed_at': DateTime.now().toUtc().toIso8601String(),
      };
    });
  }

  Widget _infoCard() {
    final f = Map<String, dynamic>.from(_info!['fields'] as Map);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.fact_check_rounded, size: 18),
            const SizedBox(width: 8),
            const Expanded(child: Text('Ficha de la variedad (confirmada por vos)', style: TextStyle(fontWeight: FontWeight.w700))),
            TextButton(onPressed: () => setState(() => _info = null), child: const Text('Quitar')),
          ]),
          for (final e in f.entries) Text('• ${_labels[e.key] ?? e.key}: ${e.value}'),
        ]),
      ),
    );
  }

  // ───────────── Guardar ─────────────

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_sprout == null) {
      _snack('La fecha de brote es obligatoria.');
      return;
    }
    if (_germ != null && _germ!.isAfter(_sprout!)) {
      _snack('La germinación no puede ser posterior al brote.');
      return;
    }
    setState(() => _busy = true);
    try {
      final ws = ref.read(currentWorkspaceProvider).valueOrNull!;
      final loc = ref.read(defaultLocationProvider).valueOrNull;
      await db.from('plants').insert({
        'workspace_id': ws['id'],
        'name': _name.text.trim(),
        'species': _nullIfEmpty(_species.text),
        'variety': _nullIfEmpty(_variety.text),
        'seed_bank': _nullIfEmpty(_seedBank.text),
        'variety_info': _info,
        'description': _nullIfEmpty(_desc.text),
        'sprout_date': isoDay(_sprout!),
        'germination_date': _germ == null ? null : isoDay(_germ!),
        'environment': _env,
        'place_label': _nullIfEmpty(_place.text),
        'weather_location_id': loc?['id'],
        'created_by': db.auth.currentUser!.id,
      });
    } catch (e) {
      if (mounted) {
        final msg = friendlyError(e);
        final technical = e.toString().split('\n').first;
        // Si el error es genérico se agrega el detalle técnico para poder diagnosticarlo.
        _snack(msg.startsWith('Ocurrió') ? '$msg (${technical.length > 140 ? technical.substring(0, 140) : technical})' : msg);
        setState(() => _busy = false);
      }
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/plants');
    }
  }

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('d/M/yyyy');
    final tile = Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(.2);
    return Scaffold(
      appBar: AppBar(title: const Text('Nueva planta')),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(20), children: [
          TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Nombre *'),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Ingresá un nombre' : null),
          const SizedBox(height: 20),
          const Text('Semilla y variedad', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 10),
          TextFormField(controller: _variety, decoration: const InputDecoration(labelText: 'Variedad (ej. Mandarino XXL)')),
          const SizedBox(height: 12),
          TextFormField(controller: _seedBank, decoration: const InputDecoration(labelText: 'Banco de semillas')),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _busy ? null : _fromBankText,
            icon: const Icon(Icons.auto_awesome_rounded),
            label: const Text('Completar con la ficha del banco'),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          ),
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text('Pegás el texto de la web del banco y la IA lo ordena. Solo usa lo que está escrito ahí.', style: TextStyle(fontSize: 12)),
          ),
          if (_info != null) ...[const SizedBox(height: 10), _infoCard()],
          const SizedBox(height: 12),
          TextFormField(controller: _species, decoration: const InputDecoration(labelText: 'Especie')),
          const SizedBox(height: 12),
          TextFormField(controller: _desc, maxLines: 3, decoration: const InputDecoration(labelText: 'Descripción')),
          const SizedBox(height: 20),
          ListTile(
              tileColor: tile,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              title: const Text('Fecha de brote *'),
              subtitle: const Text('Referencia para calcular edad y semanas'),
              trailing: Text(_sprout == null ? 'Elegir' : fmt.format(_sprout!)),
              onTap: () async {
                final d = await _pick(_sprout);
                if (d != null) setState(() => _sprout = d);
              }),
          const SizedBox(height: 8),
          ListTile(
              tileColor: tile,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              title: const Text('Fecha de germinación'),
              subtitle: const Text('Opcional'),
              trailing: Text(_germ == null ? 'Elegir' : fmt.format(_germ!)),
              onTap: () async {
                final d = await _pick(_germ);
                if (d != null) setState(() => _germ = d);
              }),
          const SizedBox(height: 12),
          SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'indoor', label: Text('Interior'), icon: Icon(Icons.home_outlined)),
                ButtonSegment(value: 'outdoor', label: Text('Exterior'), icon: Icon(Icons.wb_sunny_outlined)),
              ],
              selected: {_env},
              onSelectionChanged: (s) => setState(() => _env = s.first)),
          const SizedBox(height: 12),
          TextFormField(controller: _place, decoration: const InputDecoration(labelText: 'Ubicación (ej. balcón, carpa 1)')),
          const SizedBox(height: 24),
          FilledButton(
              onPressed: _busy ? null : _save,
              child: _busy ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Guardar planta')),
        ]),
      ),
    );
  }
}
