import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/data.dart';
import '../../core/preferences.dart';
import '../../core/theme.dart';

/// Ubicación predeterminada del espacio y último registro meteorológico.
final defaultLocationProvider = FutureProvider<Json?>((ref) async {
  final ws = ref.watch(currentWorkspaceProvider).valueOrNull;
  if (ws == null) return null;
  final r = await db
      .from('weather_locations')
      .select()
      .eq('workspace_id', ws['id'])
      .eq('is_default', true)
      .isFilter('deleted_at', null)
      .limit(1);
  return r.isEmpty ? null : r.first;
});

final weatherProvider = FutureProvider.family<Json?, String>((ref, locId) async {
  // El servidor conserva una caché de 30 minutos para no consumir cuota.
  try {
    final r = await db.functions.invoke(
      'fetch-weather',
      body: {'location_id': locId},
    ).timeout(const Duration(seconds: 12));
    final data = r.data;
    if (data is Map) return data['record'] as Json?;
    throw const FormatException('Respuesta meteorológica inválida.');
  } catch (_) {
    final query = db
        .from('weather_records')
        .select()
        .eq('location_id', locId)
        .order('observed_at', ascending: false)
        .limit(1);
    final r = await query.timeout(const Duration(seconds: 6));
    return r.isEmpty ? null : r.first;
  }
});

/// Avisos vigentes y previstos para los próximos siete días en la ubicación.
final weatherAlertsProvider =
    FutureProvider.family<List<Json>, String>((ref, locId) async {
  final now = DateTime.now().toUtc();
  final today = DateTime.utc(now.year, now.month, now.day);
  final nextWeek = today.add(const Duration(days: 7));
  final rows = await db
      .from('weather_alerts')
      .select('kind,severity,message,starts_at,ends_at')
      .eq('location_id', locId)
      .gte('starts_at', today.toIso8601String())
      .lte('starts_at', nextWeek.toIso8601String())
      .or('ends_at.is.null,ends_at.gt.${now.toIso8601String()}')
      .order('starts_at', ascending: true)
      .limit(5);
  return List<Json>.from(rows);
});

class WeatherCard extends ConsumerStatefulWidget {
  const WeatherCard({super.key});

  @override
  ConsumerState<WeatherCard> createState() => _WeatherCardState();
}

class _WeatherCardState extends ConsumerState<WeatherCard> {
  Timer? _minuteTimer;
  Timer? _hideWarningTimer;
  bool _showWarning = false;
  String? _locationId;

  @override
  void initState() {
    super.initState();
    _minuteTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      final locationId = _locationId;
      if (locationId != null) {
        ref.invalidate(weatherAlertsProvider(locationId));
      }
      if (!mounted) return;
      setState(() => _showWarning = true);
      _hideWarningTimer?.cancel();
      _hideWarningTimer = Timer(const Duration(seconds: 10), () {
        if (mounted) setState(() => _showWarning = false);
      });
    });
  }

  @override
  void dispose() {
    _minuteTimer?.cancel();
    _hideWarningTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final loc = ref.watch(defaultLocationProvider);
    final imperial = ref.watch(imperialUnitsProvider);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => context.push('/location'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: loc.when(
            loading: () => const SizedBox(
              height: 60,
              child: Row(
                children: [
                  Icon(Icons.cloud_outlined, color: CC.emeraldSoft),
                  SizedBox(width: 12),
                  Expanded(child: Text('Cargando el clima de tu ubicación…')),
                  SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ],
              ),
            ),
            error: (e, _) => Text(friendlyError(e)),
            data: (location) {
              if (location == null) {
                _locationId = null;
                return const Row(
                  children: [
                    Icon(Icons.place_outlined, color: CC.emeraldSoft),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Elegí una ciudad para ver el clima actual y sus alertas.',
                      ),
                    ),
                  ],
                );
              }

              final locationId = location['id'] as String;
              final locationName = location['name'] as String? ?? 'Tu ubicación';
              _locationId = locationId;
              final weather = ref.watch(weatherProvider(locationId));
              final alerts = ref.watch(weatherAlertsProvider(locationId));
              return weather.when(
                loading: () => _WeatherStatus(
                  title: locationName,
                  message: 'Consultando el clima actual…',
                  loading: true,
                ),
                error: (_, __) => _WeatherStatus(
                  title: locationName,
                  message: 'No se pudo actualizar el clima. Revisá la conexión e intentá de nuevo.',
                  onRetry: () => ref.invalidate(weatherProvider(locationId)),
                ),
                data: (record) {
                  if (record == null) {
                    return _WeatherStatus(
                      title: locationName,
                      message: 'Todavía no hay datos meteorológicos para esta ubicación.',
                      onRetry: () => ref.invalidate(weatherProvider(locationId)),
                    );
                  }
                  final updatedAt =
                      DateTime.tryParse('${record['fetched_at']}')?.toLocal();
                  String temperature(dynamic value) => value == null
                      ? '–'
                      : displayTemperature(value as num, imperial: imperial)
                          .toStringAsFixed(0);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.place_rounded,
                              size: 16, color: CC.emeraldSoft),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              locationName,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                          const Text('Ahora',
                              style: TextStyle(fontWeight: FontWeight.w600)),
                        ],
                      ),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 350),
                        child: _showWarning
                            ? _WeatherWarningBanner(
                                key: const ValueKey('weather-warning'),
                                alerts: alerts.valueOrNull ?? const <Json>[],
                                loading: alerts.isLoading,
                                hasError: alerts.hasError,
                              )
                            : Column(
                                key: const ValueKey('weather-current'),
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SizedBox(height: 6),
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        '${temperature(record['temperature_c'])}°${imperial ? 'F' : 'C'}',
                                        style: const TextStyle(
                                          fontSize: 46,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Text(
                                          'Sensación ${temperature(record['feels_like_c'])}° · Mín ${temperature(record['temp_min_c'])}° / Máx ${temperature(record['temp_max_c'])}°\n'
                                          'Humedad ${record['humidity_pct'] ?? '–'}% · Lluvia ${record['precip_prob_pct'] ?? '–'}% · Viento ${formatWindSpeed(num.tryParse('${record['wind_kmh']}'), imperial: imperial)}',
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Fuente: ${record['source']} · actualizado ${updatedAt == null ? '–' : DateFormat('d/M HH:mm').format(updatedAt)} · exterior',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Theme.of(context).hintColor,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

class _WeatherStatus extends StatelessWidget {
  const _WeatherStatus({
    required this.title,
    required this.message,
    this.loading = false,
    this.onRetry,
  });

  final String title;
  final String message;
  final bool loading;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          const Icon(Icons.cloud_outlined, color: CC.emeraldSoft),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 3),
                Text(message),
              ],
            ),
          ),
          if (loading)
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else if (onRetry != null)
            IconButton(
              tooltip: 'Reintentar clima',
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
            ),
        ],
      );
}

class _WeatherWarningBanner extends StatelessWidget {
  const _WeatherWarningBanner({
    super.key,
    required this.alerts,
    required this.loading,
    required this.hasError,
  });

  final List<Json> alerts;
  final bool loading;
  final bool hasError;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final visible = alerts.take(3).toList();
    final hasAlerts = visible.isNotEmpty;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: hasAlerts ? colors.errorContainer : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: hasAlerts ? colors.error.withOpacity(.45) : colors.outlineVariant,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            hasAlerts ? Icons.warning_amber_rounded : Icons.info_outline_rounded,
            color: hasAlerts ? colors.onErrorContainer : colors.onSurfaceVariant,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  hasAlerts ? 'Advertencias meteorológicas' : 'Estado de alertas',
                  style: TextStyle(
                    color: hasAlerts ? colors.onErrorContainer : colors.onSurfaceVariant,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                if (loading)
                  Text(
                    'Revisando el pronóstico de los próximos días…',
                    style: TextStyle(color: colors.onSurfaceVariant),
                  )
                else if (hasError)
                  Text(
                    'No se pudieron consultar las advertencias; se volverá a intentar.',
                    style: TextStyle(color: colors.onSurfaceVariant),
                  )
                else if (!hasAlerts)
                  Text(
                    'Sin alertas meteorológicas para los próximos 7 días.',
                    style: TextStyle(color: colors.onSurfaceVariant),
                  ),
                for (final alert in visible)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      '• ${alert['message']}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: hasAlerts ? colors.onErrorContainer : colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                if (alerts.length > visible.length)
                  Text(
                    '+${alerts.length - visible.length} avisos más',
                    style: TextStyle(
                      color: hasAlerts ? colors.onErrorContainer : colors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

