import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:io' show Platform;

/// Registro del dispositivo para notificaciones push reales (FCM; en iOS vía APNs configurado en Firebase).
class Push {
  static Future<void> init() async {
    final fm = FirebaseMessaging.instance;
    await fm.requestPermission();
    Supabase.instance.client.auth.onAuthStateChange.listen((s) async {
      if (s.session != null) await _register(await fm.getToken());
    });
    fm.onTokenRefresh.listen(_register);
  }

  static Future<void> _register(String? token) async {
    final u = Supabase.instance.client.auth.currentUser;
    if (token == null || u == null) return;
    await Supabase.instance.client.from('device_tokens').upsert(
      {'user_id': u.id, 'token': token, 'platform': Platform.isIOS ? 'ios' : 'android', 'last_seen_at': DateTime.now().toUtc().toIso8601String()},
      onConflict: 'token');
  }

  static Future<void> unregister() async {
    final t = await FirebaseMessaging.instance.getToken();
    if (t != null) await Supabase.instance.client.from('device_tokens').delete().eq('token', t);
  }
}
