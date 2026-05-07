# Pipeline Del Video Editor Kit

## 0. Entrada Y Carpeta Unica

1. El usuario colocara el video en `input/` y dara el nombre del archivo.
2. Crea una carpeta unica para el proyecto con `scripts/Initialize-VideoProject.ps1`:

```text
projects/YYYY-MM-DD_slug-elegido/
```

3. Elige `slug` ASCII seguro con la fecha actual y un nombre corto para el video. Ejemplo: `projects/2026-05-06_pitch-ia/`.
4. Crea esta estructura dentro de la carpeta:

```text
source/
transcripts/
edit/
edit/segments/
compositions/
hyperframes/
overlays/
renders/
renders/draft/
renders/final/
verify/
logs/
cache/
project.json
beats_plan.json
notes.md
```

5. Copia el video original a `source/` sin modificar el archivo en `input/`.
6. Todo output especifico del video debe quedar dentro de esa carpeta. Si una herramienta exige otra ubicacion, crea una copia/enlace temporal y documentalo en `notes.md`.
7. Antes de editar, pregunta una sola vez:
   - Si quiere subtitulos. Si si, que estilo prefiere: completos, karaoke, solo highlights o discretos.
   - Si hay algun comentario importante o confirmacion puntual sobre terminos/estilo que hayas detectado.
8. Despues de esa respuesta, no preguntes nada mas hasta HyperFrames salvo error bloqueante.
9. Si el usuario pide "solo corte", "sin animaciones", "solo limpieza" o equivalente, define `project.json.settings.mode = "cut-only"` y salta motion graphics.
10. Actualiza `project.json` al cerrar cada fase con `scripts/Update-ProjectState.ps1`.

## 1. Analisis Y Transcripcion

1. Identifica el video nombrado por el usuario en `input/`.
2. Detecta anchura, altura, duracion y FPS con `FFPROBE_BIN`.
3. Detecta metadata de rotacion (`displaymatrix/rotation`). Si el archivo esta almacenado horizontal con rotacion 90/270, usa la resolucion de display para `project.json.media` y normaliza a pixeles fisicos correctos antes de cortar/renderizar.
4. Calcula aspect ratio: `16:9`, `4:3`, `1:1` o `9:16`.
5. Lee `styles/aspect-ratios.md` para ese formato.
6. Guarda metadata de media en `project.json.media`.
7. Transcribe primero con ElevenLabs usando `ELEVENLABS_API_KEY`. Usa OpenAI solo como fallback si ElevenLabs no esta disponible o devuelve error.
8. En Windows, usa temporales de audio dentro de `projects/YYYY-MM-DD_slug/cache/`, `PYTHONIOENCODING=utf-8`, `FFMPEG_BIN` completo y `-map 0:a:0` al extraer audio para transcripcion.
9. Guarda transcripcion raw en `projects/YYYY-MM-DD_slug/transcripts/raw.json`.
10. Guarda version limpia en `projects/YYYY-MM-DD_slug/transcripts/clean.json`.
11. Registra proveedor, fallback, tiempo y coste estimado en `project.json`.

## 2. Corte Automatico

1. Analiza transcript para fillers, silencios de mas de 0.5s, retakes y tartamudeos.
2. Genera EDL en `projects/YYYY-MM-DD_slug/edit/edl.json`.
3. Corta segmentos con video copiado si es seguro y audio siempre recodificado: `-c:v copy -c:a aac -b:a 192k`. Si hay rotacion 90/270 o dimensiones almacenadas que no coinciden con display, re-encodea video para normalizar orientacion y resolucion.
4. Valida cada segmento con `silencedetect`; si hay silencio sospechoso, detente.
5. Guarda segmentos en `projects/YYYY-MM-DD_slug/edit/segments/`.
6. Concatena segmentos y guarda `projects/YYYY-MM-DD_slug/renders/edited.mp4`.
7. Valida duracion y audio del editado.
8. Si `mode = "cut-only"`, aplica subtitulos si se pidieron, genera `renders/draft/draft.mp4`, ejecuta verificacion y espera revision/entrega sin overlays.

## 3. Plan De Motion Graphics Y Efectos

1. Lee estilo, filosofia, triggers, perfiles y proyectos anteriores.
2. Identifica perfil por los primeros 15s del transcript limpio.
3. Aplica beats obligatorios del perfil, luego triggers adicionales.
4. Filtra por aspect ratio: sin cards laterales en `9:16`, anchos reducidos en `1:1`.
5. Mantiene minimo 2s entre beats salvo accents muy breves.
6. Asigna timestamps exactos desde `transcripts/clean.json`.
7. Anade efectos de video cuando aporten enfasis: `zoom-in`, `zoom-out`, `punch-in`, `speed-ramp-soft`, `reframe`, `freeze-emphasis`. Deben ser sutiles y no marear.
8. En modo `full`, incluye al menos un efecto de video real si existe una frase, dato o CTA que merezca enfasis. Si no aplicas efectos, escribe una razon explicita en `notes.md`.
9. Guarda `projects/YYYY-MM-DD_slug/beats_plan.json` antes de escribir HTMLs. Incluye beats, efectos, razones, timestamps, duraciones y rutas.
10. Decide sin preguntar salvo ambiguedad real.

## 4. Composiciones HyperFrames

Estructura obligatoria:

```text
skills/hyperframes/packages/studio/data/projects/<nombre>/
  index.html
  compositions/
    beat_01.html
    beat_02.html
projects/YYYY-MM-DD_slug/compositions/
  index.html
  beat_01.html
  beat_02.html
```

El directorio de HyperFrames puede ser una copia o enlace desde `projects/YYYY-MM-DD_slug/hyperframes/`, pero la fuente durable debe quedar dentro de la carpeta unica del proyecto.

Reglas HTML:

- `html, body { margin: 0; width: VIDEO_Wpx; height: VIDEO_Hpx; background: transparent !important; overflow: hidden; }`
- Incluir Google Fonts.
- Animaciones con `forwards`.
- Blur por ratio: `16:9` 20px, `9:16` 8px, `1:1` 12px.
- Logo desde `brand/logo/` si existe, sin distorsionar (`object-fit: contain`).
- Usa `.codex/skills/video-editor-kit/assets/beat-template.html` como base visual para cards, stats, highlights y CTAs. Sustituye placeholders por valores reales de resolucion, safe area, blur, textos y logo.

Despues de escribir HTMLs, toma screenshots de cada beat y corrige problemas visuales sin preguntar.

Si HyperFrames falla:

1. Mantener `beats_plan.json`.
2. Intentar captura directa de HTML con `templates/capture.js`.
3. Si falla el navegador, generar cards estaticas o animadas simples como PNG secuencia dentro de `projects/YYYY-MM-DD_slug/cache/`.
4. Codificar fallback a ProRes 4444 y documentar el evento en `notes.md` y `project.json.events`.

## 4.5. Revision Visual

1. Comprueba puerto 5190 antes de arrancar.
2. Arranca HyperFrames con `bun run studio` desde `skills/hyperframes`.
3. Abre o entrega `http://localhost:5190`.
4. Genera tambien `projects/YYYY-MM-DD_slug/renders/draft/draft.mp4` cuando sea practico para revisar timing global.
5. Di: "HyperFrames abierto. Aqui puedes ver y ajustar tus animaciones. Cuando estes listo, vuelve aqui y dime lo que sea."
6. Espera a "renderiza" antes de continuar.

## 5. Render Y Compositing

1. Copia `templates/capture.js` a `projects/YYYY-MM-DD_slug/compositions/capture.js`.
2. Edita solo `BEATS` y variables necesarias.
3. Ejecuta con `VIDEO_W`, `VIDEO_H`, `VIDEO_FPS`, `FFMPEG_BIN` y `FFPROBE_BIN`.
4. Verifica que cada `.mov` tiene pixel format `yuva*`.
5. Guarda overlays en `projects/YYYY-MM-DD_slug/overlays/`.
6. Aplica efectos de video del `beats_plan.json` con filtros FFmpeg sobre el video base o sobre segmentos intermedios dentro de `cache/`. Ejemplos: zoom suave para destacar una frase, punch-in corto en un dato, zoom-out para cierre.
7. Si hay efectos de video, genera un base intermedio como `cache/base_with_effects.mp4` y compone overlays sobre ese archivo. Si no hay efectos, compone sobre `renders/edited.mp4`.
8. Compone overlays en sus timestamps con `overlay=0:0`.
9. Guarda preview si corresponde en `projects/YYYY-MM-DD_slug/renders/draft/draft.mp4`.
10. Guarda final en `projects/YYYY-MM-DD_slug/renders/final/final.mp4`.
11. Cierra HyperFrames si lo arrancaste.

## 6. Verificacion Y Entrega

1. Verifica duracion del final con `ffprobe`.
2. Ejecuta `silencedetect` sobre el final.
3. Extrae 3 frames representativos a `projects/YYYY-MM-DD_slug/verify/frame_%d.png`.
4. Verifica codec, resolucion, FPS y que el archivo final tiene audio.
5. Si hay overlays, verifica que existen y que sus pix_fmt empiezan por `yuva`.
6. Si hay subtitulos, verifica que estan sincronizados o documenta desajuste residual.
7. Confirma que todos los archivos especificos del proyecto estan dentro de `projects/YYYY-MM-DD_slug/`.
8. Marca checklist en `project.json.checklist`: `duration_verified`, `audio_present`, `silence_checked`, `overlays_present`, `alpha_verified`, `subtitles_synced_or_disabled`, `video_effects_applied_or_skipped_reason`, `three_frames_extracted`, `codec_verified`, `all_project_files_inside_folder`, `temporary_paths_documented`.
9. Actualiza `notes.md` con decisiones, rutas temporales, costes/tiempos y resultado.
10. Entrega la ruta `projects/YYYY-MM-DD_slug/renders/final/final.mp4` con duracion.

## Iteracion

- Cambios visuales: editar solo el HTML del beat afectado, re-renderizar ese overlay y recomponer.
- Cambios de timestamp: editar `edl.json` o la lista de overlays, sin tocar HTML si no hace falta.
- Cambios de efectos de video: editar solo `beats_plan.json` y recomponer desde `renders/edited.mp4` o cache intermedia.
- Nuevos efectos: leer `styles/effects-catalog.md`; si no existe, crea uno compatible con `motion-philosophy.md`.
- Cambios de corte: pedir confirmacion porque cambia el video base y hay que ajustar timestamps.
