import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/data.dart';
import '../../core/theme.dart';

class AssistantPage extends ConsumerStatefulWidget {
  const AssistantPage({super.key});
  @override
  ConsumerState<AssistantPage> createState() => _S();
}

class _S extends ConsumerState<AssistantPage> {
  final _c = TextEditingController(), _scroll = ScrollController();
  final List<({bool user, String text})> _msgs = [];
  String? _conv;
  bool _busy = false;

  Future<void> _send([String? preset]) async {
    final t = (preset ?? _c.text).trim();
    if (t.isEmpty || _busy) return;
    setState(() { _msgs.add((user: true, text: t)); _busy = true; _c.clear(); });
    try {
      final r = await db.functions.invoke('assistant-chat', body: {'message': t, if (_conv != null) 'conversation_id': _conv});
      final d = r.data as Map;
      _conv = d['conversation_id'];
      setState(() => _msgs.add((user: false, text: d['reply'])));
    } on FunctionException catch (e) {
      final detail = e.details is Map ? (e.details as Map)['error'] : null;
      setState(() => _msgs.add((user: false, text: '⚠️ ${detail ?? 'El asistente no está disponible ahora.'}')));
    } catch (_) {
      setState(() => _msgs.add((user: false, text: '⚠️ Sin conexión: el asistente necesita internet.')));
    }
    setState(() => _busy = false);
    await Future.delayed(const Duration(milliseconds: 100));
    if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Asistente')),
        body: Column(children: [
          Expanded(child: _msgs.isEmpty
              ? Center(child: Padding(padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.auto_awesome_rounded, size: 44, color: CC.emeraldSoft), const SizedBox(height: 12),
                  const Text('Preguntame por tus plantas', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                  const SizedBox(height: 6),
                  const Text('Respondo solo con los datos registrados en la app y te aviso cuando falte información. No modifico ningún registro.', textAlign: TextAlign.center),
                  const SizedBox(height: 18),
                  Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                    for (final s in ['¿Qué actividades tengo pendientes esta semana?', 'Resumí cómo viene cada planta', '¿Qué información me falta registrar?'])
                      ActionChip(label: Text(s), onPressed: () => _send(s)),
                  ]),
                ])))
              : ListView.builder(controller: _scroll, padding: const EdgeInsets.all(16), itemCount: _msgs.length + (_busy ? 1 : 0), itemBuilder: (_, i) {
                  if (i == _msgs.length) return const Align(alignment: Alignment.centerLeft, child: Padding(padding: EdgeInsets.all(8), child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))));
                  final m = _msgs[i];
                  return Align(alignment: m.user ? Alignment.centerRight : Alignment.centerLeft, child: Container(
                    margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(14), constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .82),
                    decoration: BoxDecoration(color: m.user ? CC.emerald.withOpacity(.22) : CC.graphite, borderRadius: BorderRadius.circular(18)), child: SelectableText(m.text)));
                })),
          SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(12, 4, 12, 8), child: Row(children: [
            Expanded(child: TextField(controller: _c, minLines: 1, maxLines: 4, textInputAction: TextInputAction.send, onSubmitted: (_) => _send(), decoration: const InputDecoration(hintText: 'Escribí tu consulta…'))),
            const SizedBox(width: 8),
            IconButton.filled(onPressed: _busy ? null : _send, icon: const Icon(Icons.arrow_upward_rounded)),
          ]))),
        ]),
      );
}
