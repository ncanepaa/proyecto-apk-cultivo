# Seguridad: qué se verificó y qué no

Verificado con pruebas automáticas contra PostgreSQL 16 (`supabase/tests/run_tests.sh`):
- Un usuario ajeno no ve plantas, espacios ni archivos de otro espacio, ni puede escribir en ellos.
- Observador: solo lectura. Editor: escribe, pero no elimina. Solo administradores eliminan/recuperan.
- Nadie se asigna rol de administrador; el último administrador no puede irse.
- El cliente no puede crear análisis de IA, alertas, clima, historial ni auditoría (solo el backend).
- No se puede falsear el usuario responsable de una actividad ni crear actividades ya «realizadas».
- Invitaciones: token guardado solo como hash, un solo uso, atado al correo.
- Eliminación de cuenta traspasa o elimina espacios sin dejar datos huérfanos.

No verificado todavía: pruebas contra un Supabase real (Auth y Storage reales difieren de la simulación local), pruebas de penetración, y la app compilada.
Las claves privadas (Anthropic, service_role, FCM) solo existen como secretos del backend; la app lleva únicamente la clave `anon`.
Nota: el límite de reintentos del login y la política de contraseñas se configuran en el panel de Supabase.
