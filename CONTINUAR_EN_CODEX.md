# Cultivo Control: estado para continuar en Codex

Fecha de actualización: 12 de diciembre de 2026.

## Repositorio y estado

- Repositorio: https://github.com/ncanepaa/proyecto-apk-cultivo
- Rama estable: `main`.
- `main` incluye los PR #21, #22 y #23. El commit actual es `82c2e0ebebdf821c02e90b3f81718f0c6c77c3ad`.
- El CI de ese commit pasó en base de datos, lógica, análisis Flutter, pruebas Flutter, preparación del NDK y compilación APK/AAB.
- El artefacto Android de `main` está en https://github.com/ncanepaa/proyecto-apk-cultivo/actions/runs/49007113560. Su descarga vence el 12 de marzo de 2027.

## Cambios integrados

- PR #21: catálogo offline de bancos/variedades y validación de identidad del primer paso.
- PR #22: migración `0018_catalog_api_grants.sql`, prueba SQL de privilegios y ejecución en CI.
- PR #23: widget test que mantiene el botón Continuar visible con teclado abierto y confirma que los campos faltantes muestran validación.
- Supabase `uweqpbsqoqzoabmkxpsr`: migraciones 0006, 0007, 0008 y 0018 aplicadas. Comprobado que `authenticated` tiene permisos SQL de acuerdo con RLS y `anon` no tiene privilegios en las tablas del catálogo.

## Prueba manual en Android

- Emulador: AVD Pixel_7, Android 15.
- La instalación existente, anterior al PR #21, abrió Inicio y Mis plantas con una planta existente.
- Tras aplicar 0018, el formulario cargó el banco regional `Anfibio Cultivares` y la variedad `Anfibio CBD` desde el catálogo remoto.
- En esa versión antigua, el botón Continuar queda oculto con el teclado abierto. La prueba de widget añadida en PR #23 pasa para el código actual de `main`.
- No se guardó una planta de prueba. El emulador fue devuelto a Inicio.
- La firma del APK de CI difiere de la instalación existente; instalarlo como actualización no es compatible con esa firma. No desinstalar la app original ni borrar sus datos sin respaldo.

## Siguientes pasos

1. Validar el flujo completo de alta en un emulador con el build de `main`, incluida la progresión al paso 2 y el guardado con datos de prueba.
2. Preparar una firma estable de release antes de distribuir futuras actualizaciones. No incluir claves privadas en Git ni en Flutter.
3. Continuar cambios en ramas y PRs, con CI. Revisar las migraciones remotas antes de proponer otras.
4. Mantener los datos de usuario, fotos y colas offline. Evitar reinstalar la instalación original hasta disponer de una actualización firmada con la misma clave o un respaldo verificado.
