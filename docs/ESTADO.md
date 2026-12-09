# Estado real del proyecto (actualizado 2026-12-08)

Leyenda: ✅ implementado y verificado · 🟡 implementado, sin verificar en ejecución · ⛔ no implementado · 🔒 bloqueado por acceso externo

| Módulo | Estado | Evidencia / nota |
|---|---|---|
| Esquema SQL (27 entidades, claves, índices, restricciones) | ✅ | Aplicado en PostgreSQL 16; `supabase/tests/run_tests.sh` |
| RLS por rol (admin/editor/observador), aislamiento entre espacios | ✅ | ~55 pruebas automatizadas pasan (ajeno no ve ni escribe, observador no escribe, no se falsea el responsable) |
| Reglas de riego: nace pendiente, confirmación con usuario/hora, corrección, reprogramación con validación de restricciones, vencidas | ✅ | Pruebas SQL |
| Foto principal = última; al borrar vuelve la anterior; recordatorio semanal | ✅ | Pruebas SQL |
| Historial de modificaciones y auditoría | ✅ | Pruebas SQL |
| Invitaciones (token hasheado, un solo uso), eliminación de cuenta | ✅ | Pruebas SQL |
| Storage privado con políticas por espacio | ✅ | Pruebas SQL (con simulación de `storage.objects`) |
| Confirmación de guías (nada llega al calendario sin confirmar) | ✅ | Pruebas SQL |
| Reglas de alertas climáticas y validación de respuestas de IA | ✅ | 15 pruebas Node |
| Edge Functions (analyze-photo, extract-guide, assistant-chat, fetch-weather, send-notifications, daily-maintenance) | 🟡 | Sintaxis verificada; **no ejecutadas** contra Supabase, Anthropic, Open-Meteo ni FCM reales |
| App Flutter (login, inicio, plantas, detalle, foto, calendario, asistente, estadísticas, notificaciones, ubicación/clima) | 🟡 | ~1.400 líneas escritas; **no compiladas**: el entorno no tiene Flutter/Dart y no puede descargarlo |
| Proveedor de IA intercambiable (Gemini gratis por defecto / Anthropic) | 🟡 | Conversión de mensajes y lectura de JSON con 3 pruebas; **llamadas reales a Gemini no probadas**, modelo por defecto a confirmar |
| Ícono y logo | ✅ | `app/assets/icon.png` |
| **APK / AAB** | 🔒 | Se compilan con GitHub Actions (`.github/workflows/build.yml`) |
| Notificaciones push reales | 🔒 | Requiere proyecto Firebase propio |
| Login con Google / Apple | 🔒 | Requiere credenciales OAuth propias |
| iOS distribuible | 🔒 | Requiere Mac, cuenta Apple Developer y APNs |
| Pantalla de bienvenida (splash) animada | ⛔ | Pendiente |
| Gestión de productos (pantalla), carga/confirmación de tablas (pantalla de vista previa editable) | ⛔ | Backend y SQL listos; falta la UI |
| Compartir plantas / administrar miembros (pantalla) | ⛔ | RPC `create_invite`/`accept_invite` listos; falta la UI |
| Perfil y ajustes (horarios de notificación, unidades, etc.) | ⛔ | Tablas listas; falta la UI |
| Comparación lado a lado, timelapse | ⛔ | Pendiente |
| Calendario diario y semanal | ⛔ | Solo vistas Mes y Agenda |
| Exportación PDF/CSV | ⛔ | Pendiente |
| Consulta por voz | ⛔ | Pendiente |
| Funcionamiento sin conexión con cola de sincronización | ⛔ | Hoy la app requiere conexión (el clima cae al último registro guardado) |
| Copias de seguridad automáticas | 🔒 | Se activan en el plan de Supabase (ver COSTOS.md) |

**Nada de lo marcado 🟡 debe considerarse terminado hasta compilarse y probarse en un dispositivo.**
