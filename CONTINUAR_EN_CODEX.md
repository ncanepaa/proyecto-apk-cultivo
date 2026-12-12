# Continuar Cultivo Control en otra cuenta de Codex

Abrí el repositorio en Codex desde la cuenta de destino: https://github.com/ncanepaa/proyecto-apk-cultivo. Para reanudar el trabajo pendiente, abrí el PR #22 y leé este archivo junto con AGENTS.md. El historial de este chat no se mueve entre cuentas; este documento y el repositorio reúnen el estado técnico.

## Estado al 12/12/2026

- App Flutter + Supabase: repositorio ncanepaa/proyecto-apk-cultivo.
- PR #21 sigue abierto y sin fusionar: https://github.com/ncanepaa/proyecto-apk-cultivo/pull/21. Su CI pasó, pero no hay verificación de punta a punta en el emulador.
- Supabase conectado: proyecto uweqpbsqoqzoabmkxpsr.
- Se aplicaron remotamente 0006, 0007, 0008 y 0018 (registrada como catalog_api_grants). No repetirlas.
- Verificación SQL posterior a 0018: authenticated tiene los permisos previstos en las cuatro tablas de catálogo; anon sigue sin permisos.
- El PR #22 agrega 0018_catalog_api_grants.sql, una prueba SQL de privilegios y su inclusión en CI y en el runner local. Consultar estado de CI aquí: https://github.com/ncanepaa/proyecto-apk-cultivo/actions/runs/49002456279
- La prueba local no se pudo correr porque no había psql ni Docker. database-tests y logic-tests de CI ya pasaron; el trabajo Android continúa en la compilación APK/AAB.
- El emulador conservó su app y sus datos; no se guardó ninguna planta de prueba.

## Próximos pasos

1. Revisar PR #22 y esperar su CI completo; luego probar Inicio, Mis plantas y Nueva planta en Android.
2. No afirmar que el alta se corrigió hasta verificar selección de catálogo y navegación completa.
3. Conservar datos locales; no reinstalar la app sin autorización.
4. Mantener cambios en ramas/PR. Pedir aprobación antes de nuevas migraciones o cambios remotos.

