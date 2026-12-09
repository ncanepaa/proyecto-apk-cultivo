import 'package:flutter/material.dart';

class CC {
  static const black = Color(0xFF080A09);
  static const graphite = Color(0xFF161B18);
  static const graphite2 = Color(0xFF1F2622);
  static const emerald = Color(0xFF10B981);
  static const emeraldSoft = Color(0xFF34D399);
  // Estados de salud
  static const green = Color(0xFF22C55E);
  static const yellow = Color(0xFFEAB308);
  static const orange = Color(0xFFF97316);
  static const red = Color(0xFFEF4444);
  static const gray = Color(0xFF8A938E);
  // Actividades
  static const water = Color(0xFF38BDF8);
  static const product = Color(0xFFA78BFA);
  static const photo = Color(0xFFF472B6);

  static Color health(String? s) => switch (s) {
        'green' => green, 'yellow' => yellow, 'orange' => orange, 'red' => red, _ => gray };
  static String healthLabel(String? s) => switch (s) {
        'green' => 'Sin anomalías visibles', 'yellow' => 'Requiere observación',
        'orange' => 'Anomalía relevante', 'red' => 'Revisión prioritaria', _ => 'Información insuficiente' };
  static Color kind(String k) => switch (k) { 'water' => water, 'product' => product, 'photo' => photo, _ => emeraldSoft };
  static IconData kindIcon(String k) => switch (k) {
        'water' => Icons.water_drop_rounded, 'product' => Icons.science_rounded,
        'photo' => Icons.photo_camera_rounded, 'observation' => Icons.visibility_rounded, _ => Icons.event_rounded };
}

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final scheme = ColorScheme.fromSeed(seedColor: CC.emerald, brightness: b).copyWith(
    primary: CC.emerald, surface: dark ? CC.graphite : const Color(0xFFF4F7F5),
  );
  return ThemeData(
    useMaterial3: true, colorScheme: scheme,
    scaffoldBackgroundColor: dark ? CC.black : const Color(0xFFFFFFFF),
    cardTheme: CardThemeData(
      color: dark ? CC.graphite : const Color(0xFFF4F7F5), elevation: 0, margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: dark ? CC.graphite2 : const Color(0xFFE2E8E4))),
    ),
    appBarTheme: AppBarTheme(backgroundColor: Colors.transparent, elevation: 0, scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: scheme.onSurface)),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark ? CC.graphite : null, indicatorColor: CC.emerald.withOpacity(.2),
      labelTextStyle: WidgetStatePropertyAll(const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true, fillColor: dark ? CC.graphite2 : const Color(0xFFEEF2F0),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
    ),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)))),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: ZoomPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    }),
  );
}
