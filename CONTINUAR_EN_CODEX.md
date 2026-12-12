# Cultivo Control: estado para continuar en Codex

Fecha de actualización: 12 de diciembre de 2026.

## Repositorio y estado

- Repositorio: https://github.com/ncanepaa/proyecto-apk-cultivo
- Rama estable: `main`.
- `main` incluye los PR #21–#25. El commit actual es `95a0ae364754e553cac6635129549b2f95439555`.
- La CI completa del PR #25 pasó: seguridad SQL/RLS, lógica, `flutter analyze`, pruebas Flutter y compilación APK/AAB. La CI del commit de merge en `main` seguía en curso al actualizar este handoff.
- Ejecuciones: [CI del PR #25](https://github.com/ncanepaa/proyecto-apk-cultivo/actions/runs/49012632129) y [CI de main](https://github.com/ncanepaa/proyecto-apk-cultivo/actions/runs/49013459329).

## Cambios integrados

- PR #21: catálogo offline de bancos/variedades y validación de identidad del primer paso.
- PR #22: migración `0018_catalog_api_grants.sql`, prueba SQL de privilegios y ejecución en CI.
- PR #23: widget test que mantiene el botón Continuar visible con teclado abierto y confirma que los campos faltantes muestran validación.
- PR #24: handoff actualizado para Codex.
- PR #25: rutas del asistente/estadísticas, administración de miembros e invitaciones, apariencia por cuenta, vistas y alta de actividades del calendario, biblioteca de productos y exportación PDF de estadísticas.
- Supabase `uweqpbsqoqzoabmkxpsr`: migraciones 0006, 0007, 0008 y 0018 aplicadas. Comprobado que `authenticated` tiene permisos SQL de acuerdo con RLS y `anon` no tiene privilegios en las tablas del catálogo.

## Prueba manual en Android

- Emulador: AVD Pixel_7, Android 15.
- La instalación existente, anterior al PR #21, abrió Inicio y Mis plantas con una planta existente.
- Tras aplicar 0018, el formulario cargó el banco regional `Anfibio Cultivares` y la variedad `Anfibio CBD` desde el catálogo remoto.
- En esa versión antigua, el botón Continuar queda oculto con el teclado abierto. La prueba de widget añadida en PR #23 pasa para el código actual de `main`.
- No se guardó una planta de prueba. El emulador fue devuelto a Inicio.
- La firma del APK de CI difiere de la instalación existente; instalarlo como actualización no es compatible con esa firma. No desinstalar la app original ni borrar sus datos sin respaldo.

## Siguientes pasos

1. Validar el flujo de alta completo y las nuevas pantallas en un emulador con el APK de `main`, usando una cuenta y datos de prueba.
2. Preparar una firma estable de release antes de distribuir futuras actualizaciones. No incluir claves privadas en Git ni en Flutter.
3. Completar el modo sin conexión más allá de la cola de fotos; hoy la creación de plantas/actividades y las consultas requieren internet.
4. Agregar los módulos pendientes que siguen en `docs/ESTADO.md` (por ejemplo, CSV, guía manual editable y configuración completa de unidades/idioma).
5. Mantener los datos de usuario, fotos y colas offline. Evitar reinstalar la instalación original hasta disponer de una actualización firmada con la misma clave o un respaldo verificado.

