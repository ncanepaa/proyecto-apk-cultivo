# Cultivo Control: continuidad en Codex

Actualizado: 12 de diciembre de 2026.

## Repositorio

- GitHub: [ncanepaa/proyecto-apk-cultivo](https://github.com/ncanepaa/proyecto-apk-cultivo).
- Rama estable: `main`.
- Último commit integrado: `3b4c0208040f21419422ba3ec6a0a41cceaa44cb`.
- PR #27 agregó borrado seguro de cuenta y conteo de fotos pendientes aislado por usuario. CI: [ejecución 49015340322](https://github.com/ncanepaa/proyecto-apk-cultivo/actions/runs/49015340322), completa y verde.
- Supabase `uweqpbsqoqzoabmkxpsr` ya tiene las migraciones 0006–0008 y 0018 aplicadas. No volver a aplicarlas.

## Estado funcional y límites

- La app incluye plantas, calendario, productos, espacios/invitaciones, asistente, estadísticas PDF, notificaciones, poscosecha y preferencias de tema. Ver [docs/ESTADO.md](docs/ESTADO.md) para detalle.
- La exportación CSV está en desarrollo local; requiere revisión y CI antes de integrarse.
- La cola sin conexión cubre fotos y alturas, no altas de plantas, actividades ni consultas.
- La eliminación de cuenta requiere conexión; protege las fotos pendientes y exige escribir `ELIMINAR`.
- OAuth real, proveedor de IA, FCM, Storage, firma release y flujo completo en dispositivo requieren configuración/verificación externa.
- No desinstalar la app original ni borrar datos: el APK de CI usa otra firma.

## Revisión local

- Checkout: `C:\Users\nickc\Desktop\Cultivo\proyecto-apk-cultivo-actualizado`.
- `main` local se sincronizó con GitHub correctamente el 12 de diciembre de 2026.
- Flutter/Dart no están instalados en este equipo; usar CI del repositorio para validar compilación y pruebas.

