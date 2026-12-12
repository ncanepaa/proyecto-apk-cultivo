# Estado de Cultivo Control

Actualizado: 12 de diciembre de 2026.

## Base técnica

- Aplicación Android desarrollada en Flutter con backend Supabase.
- Repositorio: [ncanepaa/proyecto-apk-cultivo](https://github.com/ncanepaa/proyecto-apk-cultivo).
- `main` incluye los PR #21–#27. Último commit: `3b4c0208040f21419422ba3ec6a0a41cceaa44cb`.
- CI del PR #27 completó con éxito las pruebas de SQL/RLS, lógica, `flutter analyze`, pruebas Flutter y compilación APK/AAB.
- Supabase `uweqpbsqoqzoabmkxpsr` ya tiene aplicadas las migraciones 0006–0008 y 0018. No volver a aplicarlas.

## Funciones disponibles

| Módulo | Estado actual |
|---|---|
| Plantas | Alta, lista, detalle, notas, fotos, mediciones, archivos y análisis programados. |
| Agenda | Vistas de mes, semana, día y agenda; actividades manuales, confirmación y reprogramación. |
| Productos | Biblioteca compartida: alta, búsqueda, edición y archivo. No lleva inventario ni calcula dosis. |
| Espacios | Miembros, invitaciones por código, roles editor/observador y administración de acceso. |
| Apariencia | Preferencia de tema por cuenta: sistema, claro u oscuro. |
| Asistente | Consulta datos registrados mediante función de Supabase. No modifica registros; requiere secretos y límites del proveedor. |
| Estadísticas | Indicadores y gráfico; exportación PDF. La exportación CSV está en desarrollo local y aún no está integrada. |
| Cuenta | Cierre de sesión con aviso de datos pendientes y eliminación con confirmación. Bloquea el borrado si quedan fotos sin sincronizar. |
| Fotos sin conexión | Fotos y alturas quedan en cola local y se sincronizan al recuperar conexión. Alta de plantas, actividades y consultas requieren internet. |
| Notificaciones | Centro, horarios y preferencias dentro de la app. Push real requiere Firebase configurado y prueba en dispositivo. |
| Poscosecha | Cierre explícito e informe PDF privado; falta validar el flujo completo en dispositivo. |

## Límites y trabajo pendiente

- `extract-guide` responde `410`: no existe carga de guías ni vista previa editable. No reactivar IA a demanda sin revisar costos y límites.
- Faltan preferencias completas de unidades/idioma y cola sin conexión para el resto de las operaciones.
- OAuth de Google, proveedor de IA, FCM y todos los flujos de Storage no se verificaron contra servicios reales.
- No hay clave estable de firma release. Un APK de CI no puede actualizar una instalación firmada con otra clave; no desinstalar ni borrar datos de la instalación original sin respaldo.
- Copias automáticas, proveedores, publicación iOS y funciones Firebase dependen de configuración externa.

## Criterio para declarar cierre

1. Probar en Android con cuenta de prueba alta, actividad, foto y sincronización; invitaciones, PDF y cierre de ciclo.
2. Verificar aislamiento RLS para cada rol y espacio.
3. Configurar y verificar OAuth, IA y FCM con límites de uso y costos.
4. Crear clave release y comprobar actualización conservando datos.
5. Completar unidades/idioma y operaciones sin conexión, o informar claramente qué requiere conexión.

