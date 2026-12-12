import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data.dart';

final userSettingsProvider = FutureProvider.autoDispose<Json?>((ref) async {
  ref.watch(authStateProvider);
  final userId = db.auth.currentUser?.id;
  if (userId == null) return null;
  return await db
      .from('user_settings')
      .select('theme, units, language, timezone')
      .eq('user_id', userId)
      .maybeSingle();
});

final themeModeProvider = Provider<ThemeMode>((ref) {
  final settings = ref.watch(userSettingsProvider).valueOrNull;
  return switch (settings?['theme']) {
    'light' => ThemeMode.light,
    'system' => ThemeMode.system,
    _ => ThemeMode.dark,
  };
});

