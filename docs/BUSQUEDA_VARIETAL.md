# Búsqueda inteligente de variedades (feature 0005)

## Comportamiento

En «Nueva planta», al completar «Banco de semillas» y «Variedad», la app lanza una búsqueda con pausa de 1,6 segundos, o el usuario puede pulsar «Buscar características automáticamente».

La función `extract-variety` utiliza **Google Search Grounding** (Gemini API), busca información de la variedad en la web, exige coincidencia de banco/variedad y devuelve campos con evidencia y las fuentes encontradas. Si no hay fuentes o la coincidencia no es fiable, no inventa una ficha: el usuario sigue pudiendo cargar el formulario manualmente.

La app muestra una revisión editable con evidencia y enlaces de fuentes. Solo se almacena la selección confirmada junto a la planta (campos `seed_bank` y `variety_info`). Ninguna búsqueda escribe en la base por sí sola.

**Límites:** el texto y las fuentes son producidos por la integración de Google Search; puede haber ambigüedades o errores. El usuario debe revisar las fuentes antes de confirmar. No se ha probado todavía una búsqueda real contra el proyecto remoto.

## Instalación en tu Supabase real

1. En SQL Editor, ejecutar **una sola vez** `supabase/migrations/0005_variety_info.sql`; agrega dos columnas, sin borrar ni alterar registros previos. Las migraciones 0001 a 0004 siguen siendo necesarias en orden (ver `docs/INSTALACION.md`).
2. En Supabase Dashboard → **Edge Functions → Secrets**, configurar `GEMINI_API_KEY` solo en el backend; no ponerla en GitHub Secrets de compilación ni en Flutter.
3. Desplegar la función con Supabase CLI autenticada y vinculada al proyecto:

   ```bash
   supabase link --project-ref uweqpbsqoqzoabmkxpsr
   supabase functions deploy extract-variety
   ```

4. Fusionar PR, generar APK desde GitHub Actions e instalar nueva versión en el emulador.
5. Probar variedades reales y revisar que las fuentes coincidan **antes** de guardar. Verificar `seed_bank` y `variety_info` con SQL Editor.

La disponibilidad y tarifas de Google Search Grounding dependen del modelo, cuenta y cuota de Gemini. Confirmar soporte y facturación en Google AI Studio. Puede fijarse `GEMINI_SEARCH_MODEL` en Secrets para usar un modelo con grounding compatible; por defecto se usa `gemini-2.5-flash`.

## Validación recomendada

- Búsqueda con banco y variedad exactos → datos + fuentes + revisión editable.
- Búsqueda con nombre ambiguo o inexistente → no se guardan datos inventados.
- Sin API Key/cuota / función no desplegada → mensaje claro, formulario manual disponible.
- Cambiar banco o variedad después de una búsqueda → repetir revisión antes de usar la información antigua.
- Guardar y consultar registro en `public.plants`; verificar que el campo JSON conserve fuentes y evidencia.

## Pendiente después de MVP

Biblioteca compartida y deduplicada de fichas: requiere moderación/estados de verificación, versionado de fuentes y reglas de acceso; no se implementa en este PR.
