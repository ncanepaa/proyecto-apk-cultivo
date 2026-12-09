# Instalación y puesta en marcha

Todo lo técnico está automatizado; vos solo tenés que crear cuentas y pegar claves en 3 lugares.

## 1. Supabase (base de datos, login, fotos, backend)
1. Crear proyecto en supabase.com (plan Free alcanza para empezar; ver COSTOS.md).
2. Instalar la CLI (`npm i -g supabase`), luego: `supabase link --project-ref <ID>` y `supabase db push` (aplica `supabase/migrations/0001…0004`).
3. En el panel → Authentication → Providers: activar Email (y Google/Apple si los querés, paso 7).
4. Secretos de las funciones: `supabase secrets set ANTHROPIC_API_KEY=… CRON_SECRET=<texto largo aleatorio> FCM_SERVICE_ACCOUNT_JSON='<json>'`
5. Desplegar: `supabase functions deploy analyze-photo extract-guide assistant-chat fetch-weather send-notifications daily-maintenance` (las tres últimas con `--no-verify-jwt`, porque las llama el planificador con `x-cron-secret`).
6. Activar extensiones `pg_cron` y `pg_net` y ejecutar `supabase/cron_setup.sql` (reemplazando proyecto y secreto).

## 2. IA (gratis por defecto: Gemini)
Crear una clave en aistudio.google.com (capa gratuita) y guardarla como secreto `GEMINI_API_KEY` (opcional `GEMINI_MODEL`; por defecto `gemini-2.5-flash`, verificar que siga vigente). Queda solo en el backend, nunca en la app.
**Privacidad:** en la capa gratuita Google puede usar las fotos y respuestas para mejorar sus productos y revisores humanos pueden leerlas (términos de Google, copia de oct-2025; revisarlos). Para evitarlo hay que pasar al plan pago de Gemini, o usar `AI_PROVIDER=anthropic` con `ANTHROPIC_API_KEY` (de pago).
Límites diarios: `AI_DAILY_ANALYSES` y `AI_DAILY_MESSAGES`. Cambiar `ANTHROPIC_API_KEY` por `GEMINI_API_KEY` en el paso 1.4.

## 3. Firebase (push)
Crear proyecto → agregar app Android (`com.cultivocontrol.cultivo_control`) → descargar `google-services.json` → guardarlo en base64 como secreto `GOOGLE_SERVICES_JSON_B64` en GitHub. Cuenta de servicio (Configuración → Cuentas de servicio → generar clave) → pegar el JSON en `FCM_SERVICE_ACCOUNT_JSON`. Falta además agregar el plugin `com.google.gms.google-services` a Gradle tras `flutter create` (el script lo avisa).

## 4. Compilar el APK sin instalar nada
Subir la carpeta a un repositorio de GitHub → Settings → Secrets: `SUPABASE_URL`, `SUPABASE_ANON_KEY` (opcional `GOOGLE_SERVICES_JSON_B64`) → pestaña Actions → «Compilar Cultivo Control» → Run. Al terminar, descargar el artefacto con el `.apk` y el `.aab`.
Para publicar en Play Store el AAB debe firmarse con tu clave (`key.properties`); pendiente de configurar.

## 5. Instalar en el teléfono
Pasar el `.apk` al teléfono y abrirlo (permitir «instalar apps desconocidas»).

## 6–7. Google / Apple / iOS
Google: credencial OAuth en Google Cloud + habilitar en Supabase. Apple e iOS requieren Mac y cuenta Apple Developer (USD 99/año). No están configurados.
