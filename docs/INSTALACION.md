# Instalación para desarrollo

## Requisitos

- Flutter estable y Android SDK.
- Proyecto de backend configurado para la aplicación.
- Un dispositivo o emulador Android para revisar permisos y flujos.

## Preparar y compilar

```powershell
cd app
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

La aplicación necesita la URL del servicio y la clave pública de cliente como configuración de compilación. Definirlas en el entorno de desarrollo o en el proveedor de CI; no guardar claves privadas en el código ni en el APK.

## Antes de distribuir

Completar `docs/RELEASE_CHECKLIST.md`. Revisar los permisos de cámara y almacenamiento, probar la sincronización y verificar la actualización firmada sin perder datos. Mantener una copia de respaldo de la clave de distribución fuera del repositorio.
