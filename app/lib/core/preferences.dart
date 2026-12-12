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

final imperialUnitsProvider = Provider<bool>((ref) =>
    ref.watch(userSettingsProvider).valueOrNull?['units'] == 'imperial');

double storedCentimeters(num enteredValue, {required bool imperial}) =>
    enteredValue.toDouble() * (imperial ? 2.54 : 1);

double storedCelsius(num enteredValue, {required bool imperial}) =>
    imperial ? (enteredValue.toDouble() - 32) * 5 / 9 : enteredValue.toDouble();

num displayTemperature(num celsius, {required bool imperial}) =>
    imperial ? celsius * 9 / 5 + 32 : celsius;

num displayWindSpeed(num kilometersPerHour, {required bool imperial}) =>
    imperial ? kilometersPerHour * 0.621371 : kilometersPerHour;

String formatHeight(num? centimeters, {required bool imperial}) {
  if (centimeters == null) return '—';
  final value = imperial ? centimeters / 2.54 : centimeters;
  return '${value.toStringAsFixed(1)} ${imperial ? 'in' : 'cm'}';
}

String formatTemperature(num? celsius, {required bool imperial}) {
  if (celsius == null) return '—';
  final value = displayTemperature(celsius, imperial: imperial);
  return '${value.toStringAsFixed(1)} °${imperial ? 'F' : 'C'}';
}

String formatWindSpeed(num? kilometersPerHour, {required bool imperial}) {
  if (kilometersPerHour == null) return '—';
  final value = displayWindSpeed(kilometersPerHour, imperial: imperial);
  return '${value.toStringAsFixed(0)} ${imperial ? 'mph' : 'km/h'}';
}

