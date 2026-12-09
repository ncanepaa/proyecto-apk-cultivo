import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

import '../../core/data.dart';
import 'weather_card.dart';

class LocationPage extends ConsumerStatefulWidget {
  const LocationPage({super.key});
  @override
  ConsumerState<LocationPage> createState() => _LocationPageState();
}

class _LocationPageState extends ConsumerState<LocationPage> {
  final _q = TextEditingController();
  List<Json> _results = [];
  bool _busy = false;
  String? _msg;

  Future<void> _search(String text) async {
    if (text.trim().length < 2) { setState(() => _results = []); return; }
    try {
      final r = await http.get(Uri.https('geocoding-api.open-meteo.com', '/v1/search', {'name': text.trim(), 'count': '8', 'language': 'es'}));
      final j = jsonDecode(r.body) as Map;
      setState(() => _results = List<Json>.from(j['results'] ?? []));
    } catch (_) { setState(() => _msg = 'No se pudo buscar ciudades (¿sin conexión?).'); }
  }

  Future<void> _save({required String name, String? city, String? region, String? country, required double lat, required double lon, String tz = 'UTC'}) async {
    final ws = ref.read(currentWorkspaceProvider).valueOrNull;
    if (!canEdit(ws)) { setState(() => _msg = 'Tu rol no permite cambiar la ubicación.'); return; }
    setState(() => _busy = true);
    try {
      await db.from('weather_locations').update({'is_default': false}).eq('workspace_id', ws!['id']).eq('is_default', true);
      await db.from('weather_locations').insert({'workspace_id': ws['id'], 'name': name, 'city': city, 'region': region, 'country': country,
        'latitude': lat, 'longitude': lon, 'timezone': tz, 'is_default': true});
      ref.invalidate(defaultLocationProvider);
      if (mounted) Navigator.pop(context);
    } catch (e) { setState(() => _msg = friendlyError(e)); }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _gps() async {
    // El GPS se usa una sola vez al tocar el botón; no se pide acceso permanente.
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
    if (p == LocationPermission.denied || p == LocationPermission.deniedForever) { setState(() => _msg = 'Sin permiso de ubicación. Podés elegir una ciudad manualmente.'); return; }
    final pos = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.low));
    await _save(name: 'Mi ubicación (GPS)', lat: pos.latitude, lon: pos.longitude, tz: 'auto');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Ubicación y clima')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          TextField(controller: _q, onChanged: _search, decoration: const InputDecoration(labelText: 'Buscar ciudad', prefixIcon: Icon(Icons.search))),
          const SizedBox(height: 10),
          OutlinedButton.icon(onPressed: _busy ? null : _gps, icon: const Icon(Icons.my_location_rounded), label: const Text('Usar mi ubicación actual (GPS)')),
          if (_msg != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_msg!)),
          const SizedBox(height: 12),
          for (final r in _results) ListTile(
            leading: const Icon(Icons.place_outlined), title: Text('${r['name']}'),
            subtitle: Text([r['admin1'], r['country']].where((x) => x != null).join(', ')),
            onTap: _busy ? null : () => _save(name: '${r['name']}', city: r['name'], region: r['admin1'], country: r['country'],
                lat: (r['latitude'] as num).toDouble(), lon: (r['longitude'] as num).toDouble(), tz: r['timezone'] ?? 'UTC'),
          ),
        ]),
      );
}
