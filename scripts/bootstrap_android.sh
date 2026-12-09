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
# Registrar el callback OAuth para que Android reabra Cultivo Control tras el login.
# Flutter genera AndroidManifest.xml en CI, por eso lo ajustamos aquí.
python3 - <<'PY'
from pathlib import Path

manifest = Path("android/app/src/main/AndroidManifest.xml")
content = manifest.read_text()
scheme = 'android:scheme="cultivocontrol"'
if scheme not in content:
    closing = "</activity>"
    if closing not in content:
        raise SystemExit("No se encontró la actividad principal en AndroidManifest.xml")
    intent_filter = """        <intent-filter>
            <action android:name="android.intent.action.VIEW" />
            <category android:name="android.intent.category.DEFAULT" />
            <category android:name="android.intent.category.BROWSABLE" />
            <data android:scheme="cultivocontrol" android:host="login-callback" />
        </intent-filter>
"""
    content = content.replace(closing, intent_filter + "    " + closing, 1)
    manifest.write_text(content)
    print("Android: callback OAuth cultivocontrol://login-callback registrado")
PY
# flutter_local_notifications requiere core library desugaring en Android.
# El proyecto Android se genera en CI, por eso configuramos Gradle aquí.
python3 - <<'PY'
from pathlib import Path
import re

gradle = Path("android/app/build.gradle.kts")
if not gradle.is_file():
    raise SystemExit(f"No se encontró {gradle}; revisar la plantilla de Flutter")

content = gradle.read_text()
if "isCoreLibraryDesugaringEnabled = true" not in content:
    match = re.search(r"(?m)^(\s*)compileOptions\s*\{", content)
    if match is None:
        raise SystemExit("No se encontró compileOptions en build.gradle.kts")
    indent = match.group(1) + "    "
    content = content[:match.end()] + "\n" + indent + "isCoreLibraryDesugaringEnabled = true" + content[match.end():]

dependency = 'coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")'
if dependency not in content:
    content += "\n\ndependencies {\n    " + dependency + "\n}\n"

gradle.write_text(content)
print("Android: core library desugaring configurado")
PY

# Firebase (push): si existe google-services.json se activa el plugin
if [ -f android/app/google-services.json ]; then
  grep -q "google-services" android/app/build.gradle* || echo "AVISO: agregá el plugin com.google.gms.google-services (ver docs/INSTALACION.md, paso 6)"
fi
echo "Listo. Compilar: flutter build apk --release --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=..."
