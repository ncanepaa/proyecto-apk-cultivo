# Cultivo Control — control de publicación

## Cambios incorporados en la rama de cierre
- Inicio Google, navegación Inicio/Mis plantas/Calendario/Poscosecha/Perfil, seguimiento por planta.
- Asistente de alta con fotografía cenital y altura, cola offline y evolución de altura.
- Comparador de imágenes, observaciones y mediciones interiores manuales.
- Calendario mensual/agenda con filtro por planta.
- Alertas exteriores anticipadas de clima (lluvia, UV, temperaturas, viento, tormentas); seguimiento por planta.
- Notificaciones generales y por planta, segundo recordatorio, horas de descanso.
- Recordatorios opcionales para comprar productos; **sin inventario de envases**.
- Poscosecha y cierre irreversible con PDF privado, previsualización, verificación del servidor y limpieza posterior.
- Bloqueo local opcional por autenticación del teléfono.

## Despliegue requerido para que funcione la APK
1. Confirmar una copia de seguridad del proyecto Supabase y la versión de sus migraciones.
2. Aplicar las migraciones presentes en `supabase/migrations` por orden ascendente:
   0009, 0010, 0011, 0012, 0013, 0014, 0015, 0016, 0017, además de
   cualquier 0001–0007 que aún falte. **No duplicar migraciones existentes.**
3. Desplegar la función `finalize-cycle` y actualizar `fetch-weather`,
   `send-notifications`, `daily-maintenance`, `analyze-photo` y funciones compartidas.
4. Asegurar `SUPABASE_URL`, clave pública de la app, `SUPABASE_SERVICE_ROLE_KEY`
   y secreto de cron (solo en backend, nunca dentro de Flutter).
5. Confirmar autenticación Google y URL de redirección `cultivocontrol://login-callback`.
6. Mantener `AI_ENABLED=false` hasta verificar límites, política y facturación
   del proveedor en régimen estrictamente gratuito.
7. Confirmar acceso RLS de cada usuario y que las fotos e informes estén en
   buckets privados, nunca públicos.
8. Compilar una APK release con credenciales públicas del proyecto,
   instalar en Android y probar alta, sesión, foto offline, vuelta de conexión,
   historial, notificaciones y poscosecha.
9. **Antes de activar cierre irreversible en producción:** probarlo sobre una planta
   descartable, abrir y descargar el PDF, comprobar fotos/alturas completas,
   simular fallo de Storage y verificar que el PDF no se borra ni cambia.

## Condiciones que no deben darse por hechas
- Un resultado verde en CI no sustituye un dispositivo Android real ni los permisos
  biométricos, Google Sign-In y push reales.
- Una migración que pasa en PostgreSQL de prueba puede requerir adaptación
  al esquema histórico o extensiones reales del proyecto conectado.
- La cola local es persistente, pero requiere mantener datos de la app y espacio
  en el teléfono; no garantiza recuperación de capturas nunca sincronizadas si
  el usuario desinstala la aplicación o pierde el dispositivo.
- No se promete costo cero del hosting al superar las cuotas gratuitas.
- No se deben activar servicios pagos ni habilitar Gemini facturable.
- Las limpiezas de fotos sólo ocurren al cerrar un cultivo de manera explícita
  y tras verificar el informe final.

## Historial irreversible
El PDF contiene imágenes pequeñas intencionalmente. La previsualización y
confirmación son obligatorias. Las actividades no realizadas conservan sus
estados reales. La app no permite corregir después del cierre.
