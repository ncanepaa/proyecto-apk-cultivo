import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/env.dart';
import 'core/app_lock.dart';
import 'core/push.dart';
import 'core/router.dart';
import 'core/theme.dart';
import 'features/plants/offline_photo_queue.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!Env.configured) {
    runApp(const _MissingConfig());
    return;
  }
  await Supabase.initialize(url: Env.supabaseUrl, anonKey: Env.supabaseAnonKey);
  AppLifecycleListener(onResume:()=>unawaited(OfflinePhotoQueue.syncPending()));
  Supabase.instance.client.auth.onAuthStateChange.listen((state){
    if(state.session!=null)unawaited(OfflinePhotoQueue.syncPending());
  });
  Connectivity().onConnectivityChanged.listen((states){
    if(states.any((s)=>s!=ConnectivityResult.none)){
      unawaited(OfflinePhotoQueue.syncPending());
    }
  });
  unawaited(OfflinePhotoQueue.syncPending());
  // Las notificaciones push requieren google-services.json; sin él la app funciona igual, sin push.
  try { await Firebase.initializeApp(); await Push.init(); } catch (_) {}
  runApp(const ProviderScope(child: CultivoApp()));
}

class CultivoApp extends ConsumerWidget {
  const CultivoApp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final mode = ref.watch(themeModeProvider);
    return MaterialApp.router(
      title: 'Cultivo Control',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: mode,
      routerConfig: router,
      builder:(context,child)=>DeviceLockGate(child:child??const SizedBox()),
      locale: const Locale('es'),
      supportedLocales: const [Locale('es'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
    );
  }
}

final themeModeProvider = StateProvider<ThemeMode>((ref) => ThemeMode.dark);

class _MissingConfig extends StatelessWidget {
  const _MissingConfig();
  @override
  Widget build(BuildContext context) => const MaterialApp(
        home: Scaffold(body: Center(child: Padding(padding: EdgeInsets.all(32),
          child: Text('Falta configurar SUPABASE_URL y SUPABASE_ANON_KEY al compilar la aplicación (ver docs/INSTALACION.md).',
              textAlign: TextAlign.center)))));
}
