# Política de costos de Cultivo Control

Objetivo del producto: **no generar consumo facturable de IA**.

## IA
- El código sólo permite Gemini; el chat, extracción asistida y búsquedas de genética por IA quedan deshabilitados.
- `AI_ENABLED` y `AI_FREE_ONLY` deben estar ambos en `true` para habilitar el análisis fotográfico semanal.
- `AI_DAILY_ANALYSES_GLOBAL` y `AI_DAILY_ANALYSES_USER` deben ser enteros positivos; sin configuración, el backend falla cerrado.
- El análisis se admite como máximo una vez cada siete días por planta; el planificador toma hasta un trabajo por ejecución.
- Las fotografías quedan guardadas aunque la IA esté pausada y la cola podrá reintentarlas.
- **Importante:** los límites del código no garantizan por sí mismos que una cuenta de Google jamás sea facturada. Verificar antes de activar el servicio que el proyecto, modelo, región, límites y facturación de Gemini cumplan un régimen gratuito vigente. Si esa garantía no es verificable, dejar `AI_ENABLED=false`.
- Nunca añadir claves API dentro de Flutter ni de GitHub en archivos públicos.

## Otros servicios
- Supabase Free tiene límites de base de datos, almacenamiento y transferencia que deben consultarse en su documentación vigente. No habilitar un plan pago sin consentimiento del propietario.
- Firebase Cloud Messaging suele ofrecer el envío de mensajes sin cargo, pero necesita configuración Android/iOS.
- Open-Meteo ofrece servicios gratuitos sujetos a condiciones de uso; para uso comercial deben verificarse los términos y alternativas.
- GitHub Actions tiene límites de minutos, almacenamiento y artefactos según el plan.
- La publicación en tiendas puede requerir tasas propias.

## Riesgos y pendientes
- No hay evidencia de pruebas reales de llamadas a Gemini con facturación bloqueada ni de comportamiento de la cola con múltiples usuarios.
- No hay despliegue certificado ni compilación Flutter validada para la nueva funcionalidad.
- No suponer costo cero de Supabase cuando la cantidad de usuarios o archivos crezca.
