#!/usr/bin/env bash
# Genera las carpetas android/ e ios/ (no se versionan a mano) y aplica permisos y nombre de la app.
# Requiere Flutter instalado. Uso: ./scripts/bootstrap_android.sh
set -euo pipefail
cd "$(dirname "$0")/../app"
[ -d android ] || flutter create --platforms=android,ios --org com.cultivocontrol --project-name cultivo_control .
flutter pub get
dart run flutter_launcher_icons
M=android/app/src/main/AndroidManifest.xml
grep -q "ACCESS_COARSE_LOCATION" "$M" || sed -i 's#<application#<uses-permission android:name="android.permission.INTERNET"/>\n    <uses-permission android:name="android.permission.CAMERA"/>\n    <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>\n    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>\n    <application#' "$M"
sed -i 's#android:label="[^"]*"#android:label="Cultivo Control"#' "$M"
# Firebase (push): si existe google-services.json se activa el plugin
if [ -f android/app/google-services.json ]; then
  grep -q "google-services" android/app/build.gradle* || echo "AVISO: agregá el plugin com.google.gms.google-services (ver docs/INSTALACION.md, paso 6)"
fi
echo "Listo. Compilar: flutter build apk --release --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=..."
