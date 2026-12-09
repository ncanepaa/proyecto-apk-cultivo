import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/data.dart';
import '../weather/weather_card.dart';

class PlantFormPage extends ConsumerStatefulWidget {
  const PlantFormPage({super.key});
  @override
  ConsumerState<PlantFormPage> createState() => _S();
}

class _S extends ConsumerState<PlantFormPage> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(), _species = TextEditingController(), _variety = TextEditingController(), _desc = TextEditingController(), _place = TextEditingController();
  DateTime? _sprout, _germ;
  String _env = 'indoor';
  bool _busy = false;

  Future<DateTime?> _pick(DateTime? init) => showDatePicker(context: context, initialDate: init ?? DateTime.now(), firstDate: DateTime(2020), lastDate: DateTime.now());

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_sprout == null) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('La fecha de brote es obligatoria.'))); return; }
    setState(() => _busy = true);
    try {
      final ws = ref.read(currentWorkspaceProvider).valueOrNull!;
      final loc = ref.read(defaultLocationProvider).valueOrNull;
      await db.from('plants').insert({
        'workspace_id': ws['id'], 'name': _name.text.trim(), 'species': _species.text.trim().isEmpty ? null : _species.text.trim(),
        'variety': _variety.text.trim().isEmpty ? null : _variety.text.trim(), 'description': _desc.text.trim().isEmpty ? null : _desc.text.trim(),
        'sprout_date': isoDay(_sprout!), 'germination_date': _germ == null ? null : isoDay(_germ!), 'environment': _env,
        'place_label': _place.text.trim().isEmpty ? null : _place.text.trim(), 'weather_location_id': loc?['id'], 'created_by': db.auth.currentUser!.id,
      });
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('d/M/yyyy');
    return Scaffold(
      appBar: AppBar(title: const Text('Nueva planta')),
      body: Form(key: _form, child: ListView(padding: const EdgeInsets.all(20), children: [
        TextFormField(controller: _name, decoration: const InputDecoration(labelText: 'Nombre *'), validator: (v) => (v ?? '').trim().isEmpty ? 'Ingresá un nombre' : null),
        const SizedBox(height: 12),
        TextFormField(controller: _species, decoration: const InputDecoration(labelText: 'Especie')),
        const SizedBox(height: 12),
        TextFormField(controller: _variety, decoration: const InputDecoration(labelText: 'Variedad')),
        const SizedBox(height: 12),
        TextFormField(controller: _desc, maxLines: 3, decoration: const InputDecoration(labelText: 'Descripción')),
        const SizedBox(height: 12),
        ListTile(tileColor: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(.2), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            title: const Text('Fecha de brote *'), subtitle: const Text('Referencia para calcular edad y semanas'), trailing: Text(_sprout == null ? 'Elegir' : fmt.format(_sprout!)),
            onTap: () async { final d = await _pick(_sprout); if (d != null) setState(() => _sprout = d); }),
        const SizedBox(height: 8),
        ListTile(tileColor: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(.2), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            title: const Text('Fecha de germinación'), subtitle: const Text('Opcional'), trailing: Text(_germ == null ? 'Elegir' : fmt.format(_germ!)),
            onTap: () async { final d = await _pick(_germ); if (d != null) setState(() => _germ = d); }),
        const SizedBox(height: 12),
        SegmentedButton<String>(segments: const [ButtonSegment(value: 'indoor', label: Text('Interior'), icon: Icon(Icons.home_outlined)), ButtonSegment(value: 'outdoor', label: Text('Exterior'), icon: Icon(Icons.wb_sunny_outlined))],
            selected: {_env}, onSelectionChanged: (s) => setState(() => _env = s.first)),
        const SizedBox(height: 12),
        TextFormField(controller: _place, decoration: const InputDecoration(labelText: 'Ubicación (ej. balcón, carpa 1)')),
        const SizedBox(height: 24),
        FilledButton(onPressed: _busy ? null : _save, child: _busy ? const CircularProgressIndicator(strokeWidth: 2) : const Text('Guardar planta')),
      ])),
    );
  }
}
