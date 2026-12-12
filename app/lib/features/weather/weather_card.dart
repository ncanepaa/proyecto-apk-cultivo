import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/data.dart';
import '../../core/preferences.dart';
import '../../core/theme.dart';

/// Ubicación predeterminada del espacio + último registro meteorológico.
final defaultLocationProvider = FutureProvider<Json?>((ref) async {
  final ws = ref.watch(currentWorkspaceProvider).valueOrNull;
  if (ws == null) return null;
  final r = await db.from('weather_locations').select().eq('workspace_id', ws['id']).eq('is_default', true).isFilter('deleted_at', null).limit(1);
  return r.isEmpty ? null : r.first;
});

final weatherProvider = FutureProvider.family<Json?, String>((ref, locId) async {
  // El servidor aplica un caché de 30 min: abrir la app no consume cuota innecesaria.
  try { final r = await db.functions.invoke('fetch-weather', body: {'location_id': locId}); return (r.data as Map)['record'] as Json?; }
  catch (_) {
    final r = await db.from('weather_records').select().eq('location_id', locId).order('observed_at', ascending: false).limit(1);
    return r.isEmpty ? null : r.first;
  }
});

class WeatherCard extends ConsumerWidget {
  const WeatherCard({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loc = ref.watch(defaultLocationProvider);
    final imperial = ref.watch(imperialUnitsProvider);
    return Card(child: InkWell(borderRadius: BorderRadius.circular(20), onTap: () => context.push('/location'), child: Padding(padding: const EdgeInsets.all(16),
      child: loc.when(
        loading: () => const SizedBox(height: 60, child: Center(child: CircularProgressIndicator())),
        error: (e, _) => Text(friendlyError(e)),
        data: (l) {
          if (l == null) return const Row(children: [Icon(Icons.place_outlined, color: CC.emeraldSoft), SizedBox(width: 12), Expanded(child: Text('Elegí una ciudad para ver el clima y recibir alertas de heladas, calor y viento.'))]);
          final w = ref.watch(weatherProvider(l['id']));
          return w.when(
            loading: () => const SizedBox(height: 60, child: Center(child: CircularProgressIndicator())),
            error: (_, __) => const Text('Clima no disponible sin conexión.'),
            data: (r) {
              if (r == null) return const Text('Sin datos meteorológicos todavía.');
              final upd = DateTime.tryParse('${r['fetched_at']}')?.toLocal();
              String temperature(v) => v == null
                  ? '–'
                  : displayTemperature(v as num, imperial: imperial).toStringAsFixed(0);
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Icon(Icons.place_rounded, size: 16, color: CC.emeraldSoft), const SizedBox(width: 4), Text(l['name'], style: const TextStyle(fontWeight: FontWeight.w600)),
                ]),
                const SizedBox(height: 6),
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text('${temperature(r['temperature_c'])}°${imperial ? 'F' : 'C'}', style: const TextStyle(fontSize: 46, fontWeight: FontWeight.w800)),
                  const SizedBox(width: 14),
                  Expanded(child: Text('Sensación ${temperature(r['feels_like_c'])}° · Mín ${temperature(r['temp_min_c'])}° / Máx ${temperature(r['temp_max_c'])}°\nHumedad ${r['humidity_pct'] ?? '–'}% · Lluvia ${r['precip_prob_pct'] ?? '–'}% · Viento ${formatWindSpeed(num.tryParse('${r['wind_kmh']}'), imperial: imperial)}')),
                ]),
                const SizedBox(height: 6),
                Text('Fuente: ${r['source']} · actualizado ${upd == null ? '–' : DateFormat('d/M HH:mm').format(upd)} · estimación del exterior, no del ambiente de la planta',
                    style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor)),
              ]);
            },
          );
        },
      ))));
  }
}
