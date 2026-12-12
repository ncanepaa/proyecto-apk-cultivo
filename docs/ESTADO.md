# Estado de Cultivo Control

Actualizado: 12 de diciembre de 2026.

## Base técnica

- Aplicación Android en Flutter y backend Supabase.
- Repositorio: [ncanepaa/proyecto-apk-cultivo](https://github.com/ncanepaa/proyecto-apk-cultivo).
- `main` incluye los PR #21–#25; commit actual: `95a0ae364754e553cac6635129549b2f95439555`.
- La CI del PR #25 completó con éxito pruebas SQL/RLS, lógica, `flutter analyze`, pruebas Flutter y generación APK/AAB. La CI del commit de merge en `main` seguía en curso al actualizar este documento.
- El proyecto Supabase ya tiene aplicadas las migraciones 0006–0008 y 0018. No volver a aplicarlas.

## Funciones disponibles en el código

| Módulo | Estado actual |
|---|---|
| Plantas | Alta, lista, detalle, notas, fotos, mediciones, archivos y análisis programados. |
| Agenda | Mes, semana, día y agenda; alta manual de actividades, confirmación y reprogramación. |
| Productos | Biblioteca compartida por espacio: alta, búsqueda, edición y archivo. No incluye inventario ni calcula dosis. |
| Espacios | Lista de miembros, invitaciones por correo con código, roles de editor/observador y retiro de accesos. El código se comparte manualmente. |
| Apariencia | Preferencia por cuenta: sistema, claro u oscuro. |
| Asistente | Ruta y pantalla conectadas; responde mediante la función de Supabase con datos registrados. No modifica registros. La disponibilidad real depende de los secretos/límites del proveedor. |
| Estadísticas | Indicadores y gráfico; exportación PDF del resumen. CSV todavía pendiente. |
| Fotos sin conexión | Las fotos y alturas se guardan localmente y se sincronizan al recuperar conexión. El alta de plantas, actividades y consultas todavía requiere internet. |
| Notificaciones | Centro, horarios y preferencias en la app. Push real requiere configurar Firebase y probar en un dispositivo. |
| Poscosecha | Cierre explícito e informe PDF privado; requiere validar el flujo completo en dispositivo antes de uso real. |

## Límites y trabajo pendiente

- El endpoint `extract-guide` responde `410` intencionalmente. No hay carga de guías ni vista previa editable en la app; no reactivar extracción de IA a demanda sin revisar límites y costos.
- Falta exportación CSV, completar preferencias de unidades/idioma, modo sin conexión para el resto de las operaciones y validar en dispositivo el flujo completo de alta/compartir/PDF.
- No se verificaron contra servicios reales OAuth de Google, proveedor de IA, notificaciones FCM ni todos los flujos de Storage.
- No hay firma estable de release configurada. El APK de CI no puede actualizar la instalación existente con otra firma; no desinstalar esa instalación sin respaldo.
- Copias automáticas, credenciales de proveedores, publicación iOS y funciones de Firebase dependen de servicios y configuración externa; CI no demuestra que estén habilitados.

## Criterio para declarar cierre

1. Probar en Android, con una cuenta de prueba, alta de planta, actividad, foto, sincronización, invitación a otro usuario, PDF y cierre de ciclo.
2. Comprobar RLS para cada rol y que los datos continúen aislados entre espacios.
3. Configurar y verificar OAuth, IA y FCM con sus límites de uso y costos.
4. Crear una clave de firma de release y comprobar una actualización conservando los datos de la instalación.
5. Cerrar los pendientes de exportación, unidades/idioma y comportamiento sin conexión o documentar explícitamente que requieren conexión.

