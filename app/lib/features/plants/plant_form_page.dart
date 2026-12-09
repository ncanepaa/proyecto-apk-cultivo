import 'dart:convert';
import 'dart:async';
import 'package:url_launcher/url_launcher.dart';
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

  // Búsqueda automática: se inicia cuando banco y variedad dejan de editarse.
  Timer? _lookupTimer;
  bool _searching = false;
  String _lastQuery = '';
  List<Map<String, String>> _sources = [];

  void _queueLookup(String _) {
    _lookupTimer?.cancel();
    // Una ficha anterior no puede guardarse para otra combinación de banco y variedad.
    _lastQuery = '';
    if (_info != null || _sources.isNotEmpty) {
      setState(() { _info = null; _sources = []; });
    }
    if (_seedBank.text.trim().length < 2 || _variety.text.trim().length < 2) return;
    _lookupTimer = Timer(const Duration(milliseconds: 1600), () => _lookupVariety());
  }

  Future<void> _lookupVariety({bool force = false}) async {
    if (!mounted) return;
    if (_searching) {
      _lookupTimer?.cancel();
      _lookupTimer = Timer(const Duration(milliseconds: 1000), () => _lookupVariety(force: true));
      return;
    }
    final bank = _seedBank.text.trim(), variety = _variety.text.trim();
    if (bank.length < 2 || variety.length < 2) {
      if (force) _snack('Ingresá primero el banco y la variedad.');
      return;
    }
    final query = '${bank.toLowerCase()}|${variety.toLowerCase()}';
    if (!force && query == _lastQuery) return;
    _lookupTimer?.cancel();
    setState(() { _searching = true; _lastQuery = query; });
    try {
      final response = await db.functions.invoke('extract-variety', body: {
        'bank': bank, 'variety': variety,
      });
      if (!mounted || query != '${_seedBank.text.trim().toLowerCase()}|${_variety.text.trim().toLowerCase()}') return;
      // Dependiendo del content-type/runtime, invoke puede devolver JSON
      // decodificado o una cadena JSON. Ambos casos deben aceptarse.
      final dynamic payload = response.data is String
          ? jsonDecode(response.data as String)
          : response.data;
      if (payload is! Map) {
        throw const FormatException('La función devolvió una respuesta que no es un objeto JSON.');
      }
      final data = Map<String, dynamic>.from(payload);
      final sources = (data['sources'] as List? ?? [])
          .whereType<Map>()
          .map((s) => {'title': '${s['title'] ?? 'Fuente'}', 'url': '${s['url'] ?? ''}'})
          .where((s) => s['url']!.startsWith('https://') || s['url']!.startsWith('http://'))
          .toList();
      _sources = sources;
      final fields = Map<String, dynamic>.from(data['fields'] as Map? ?? {});
      final items = <_Suggestion>[];
      for (final key in _labels.keys) {
        final f = fields[key];
        if (f is Map && f['value'] != null && f['evidence'] != null) {
          items.add(_Suggestion(key, '${f['value']}', '${f['evidence']}'));
        }
      }
      if (data['matched'] != true || items.isEmpty) {
        _snack('No encontramos una ficha verificable para esa combinación. Podés completar los campos manualmente.');
      } else {
        // Completar automáticamente TODOS los campos verificados.
        // El usuario no debe copiar texto ni abrir una ventana para aceptar la ficha.
        final verified = <String, dynamic>{};
        final evidence = <String, String>{};
        for (final suggestion in items) {
          final text = suggestion.ctl.text.trim();
          final value = _numericKeys.contains(suggestion.key) ? int.tryParse(text) : text;
          if (value == null || text.isEmpty) continue;
          verified[suggestion.key] = value;
          evidence[suggestion.key] = suggestion.evidence;
          suggestion.ctl.dispose();
        }
        setState(() {
          if (_name.text.trim().isEmpty) _name.text = variety;
          if (verified['species'] != null) _species.text = '${verified['species']}';
          _info = {
            'fields': verified,
            'evidence': evidence,
            'source': 'Búsqueda web con Google Search',
            'sources': sources,
            'searched_at': data['searched_at'] ?? DateTime.now().toUtc().toIso8601String(),
          };
        });
        _snack('Ficha encontrada: se completaron ${verified.length} características verificadas.');
      }
    } on FunctionException catch (e, stack) {
      debugPrint('extract-variety (Supabase): ${e.toString()}');
      debugPrintStack(stackTrace: stack);
      final d = e.details;
      String detail = '';
      if (d is Map) {
        detail = '${d['error'] ?? d['message'] ?? ''}';
      } else if (d is String) {
        // No mostrar respuestas HTML ni tokens; solo los mensajes JSON.
        try {
          final parsed = jsonDecode(d);
          if (parsed is Map) detail = '${parsed['error'] ?? parsed['message'] ?? ''}';
        } catch (_) {}
      }
      final status = e.status ?? 0;
      final message = detail.isNotEmpty
          ? detail
          : status == 401 || status == 403
              ? 'Acceso rechazado por Supabase ($status). Revisar sesión y verificación JWT de Edge Functions.'
              : status == 404
                  ? 'La función extract-variety no está publicada en este proyecto (404).'
                  : status == 429
                      ? 'La búsqueda alcanzó el límite de solicitudes (429).'
                      : 'La función no respondió correctamente (HTTP $status: ${e.reasonPhrase}).';
      _snack(message);
    } catch (e, stack) {
      debugPrint('extract-variety (Flutter): $e');
      debugPrintStack(stackTrace: stack);
      final cause = e is FormatException
          ? 'La respuesta de Supabase no tiene el formato esperado: ${e.message}'
          : 'Error de conexión o lectura: ${e.runtimeType}. Revisá los registros de Supabase.';
      _snack(cause);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  @override
  void dispose() {
    _lookupTimer?.cancel();
    for (final ctl in [_name, _species, _variety, _seedBank, _desc, _place]) {
      ctl.dispose();
    }
    super.dispose();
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
              const Text('Datos encontrados automáticamente en fuentes web. Podés corregir o descartar cada dato antes de guardar la planta.',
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
              if (_sources.isNotEmpty) ...[
                const Divider(height: 20),
                const Text('Fuentes encontradas (abrí y comprobá antes de confirmar):',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                for (final source in _sources)
                  TextButton.icon(
                    icon: const Icon(Icons.open_in_new, size: 15),
                    label: Text(source['title'] ?? 'Fuente web'),
                    onPressed: () async {
                      final link = Uri.tryParse(source['url'] ?? '');
                      if (link != null && (link.scheme == 'http' || link.scheme == 'https')) {
                        await launchUrl(link, mode: LaunchMode.externalApplication);
                      }
                    },
                  ),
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
        'source': 'Búsqueda web con Google Search',
        'sources': _sources,
        'searched_at': DateTime.now().toUtc().toIso8601String(),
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
            const Expanded(child: Text('Ficha encontrada automáticamente', style: TextStyle(fontWeight: FontWeight.w700))),
            TextButton(onPressed: () async {
              final fields = Map<String, dynamic>.from(_info!['fields'] as Map);
              final evidence = Map<String, dynamic>.from(_info!['evidence'] as Map);
              await _review([
                for (final entry in fields.entries)
                  _Suggestion(entry.key, '${entry.value}', '${evidence[entry.key] ?? ''}')
              ], const []);
            }, child: const Text('Editar')),
            TextButton(onPressed: () => setState(() => _info = null), child: const Text('Quitar')),
          ]),
          for (final e in f.entries) Text('• ${_labels[e.key] ?? e.key}: ${e.value}'),
          if (_sources.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Text('Fuentes:', style: TextStyle(fontWeight: FontWeight.bold)),
            for (final source in _sources)
              TextButton.icon(
                icon: const Icon(Icons.open_in_new, size: 14),
                label: Text(source['title'] ?? 'Consultar fuente'),
                onPressed: () async {
                  final uri = Uri.tryParse(source['url'] ?? '');
                  if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http')) {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  }
                },
              ),
          ],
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
          TextFormField(controller: _variety, onChanged: _queueLookup, decoration: const InputDecoration(labelText: 'Variedad (ej. Mandarino XXL)')),
          const SizedBox(height: 12),
          TextFormField(controller: _seedBank, onChanged: _queueLookup, decoration: const InputDecoration(labelText: 'Banco de semillas')),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _busy || _searching ? null : () => _lookupVariety(force: true),
            icon: const Icon(Icons.auto_awesome_rounded),
            label: Text(_searching ? 'Buscando fuentes...' : 'Buscar características automáticamente'),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          ),
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text('Escribí banco y variedad: la búsqueda es interna y completa automáticamente todos los datos que pueda verificar. No hay que pegar textos ni visitar sitios externos.', style: TextStyle(fontSize: 12)),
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
