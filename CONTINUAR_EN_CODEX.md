# Cultivo Control: continuidad en Codex

Repositorio: [ncanepaa/proyecto-apk-cultivo](https://github.com/ncanepaa/proyecto-apk-cultivo).

## Producto

Aplicación Android construida con Flutter para el seguimiento de plantas, actividades, espacios compartidos, catálogo varietal, clima, estadísticas y poscosecha. La interfaz disponible está en español.

## Trabajo actual

El PR #29 prepara unidades métricas e imperiales, mantiene los valores almacenados en métrico y conserva las fotos originales al finalizar un ciclo. CI valida los cambios antes de integrarlos.

## Consideraciones

- Algunas funciones requieren conexión a internet.
- El uso sin conexión se limita a capturar y sincronizar fotos y alturas.
- La aplicación requiere configuración del servicio y pruebas en un dispositivo Android antes de distribuirse.
- Mantener las credenciales fuera del repositorio y respaldar la firma de distribución.

Ver `docs/ESTADO.md` y `docs/RELEASE_CHECKLIST.md` para las funciones y pruebas de la aplicación.
