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
2. Detecta anchura, altura, duracion y FPS con ffprobe. En Windows lee las rutas de los binarios de `cache/env-report.json` (lo escribe `scripts/Test-VideoEditorEnvironment.ps1`); nunca invoques `ffmpeg`/`ffprobe` desnudos en produccion. Comprueba ademas `libass_available`: si es `false`, los subtitulos se renderizan como overlay HTML (no con el filtro `subtitles`/`ass`). Ver `references/lessons-learned.md`.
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
3. Corta segmentos con video copiado si es seguro y audio SIEMPRE recodificado: `-c:v copy -c:a aac -b:a 192k`. Nunca `-c copy` a secas (los paquetes AAC se desincronizan y aparece silencio). En `.MOV` de iPhone/movil (multi-stream: AAC + spatial 4ch) pon `-ss`/`-to` ANTES de `-i` y usa `-map 0:a:0`. Si hay rotacion 90/270 o dimensiones que no coinciden con display, re-encodea video para normalizar orientacion y resolucion.
4. Valida CADA segmento con `silencedetect` JUSTO despues de cortarlo, antes de concatenar (pipeline: cortar -> verificar audio -> concatenar). Si hay silencio sospechoso, detente.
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
7. Anade efectos de video cuando aporten enfasis: `zoom-in`, `zoom-out`, `punch-in`, `speed-ramp-soft`, `reframe`, `freeze-emphasis`. Deben ser sutiles y no marear. Para zoom temporal usa SIEMPRE `zoompan` con la variable `in_time` (`d=1`, `s=WxH:fps=N`, curva smoothstep); NUNCA `crop` con expresion `t`: en FFmpeg 8.x `crop` no re-evalua por frame y el zoom queda congelado. Recetas en `styles/effects-catalog.md` y `references/lessons-learned.md`.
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
- Subtitulos: usa `.codex/skills/video-editor-kit/assets/subtitle-templates/<estilo>.html` (`full`, `karaoke`, `highlights`, `discrete`) segun lo que pidio el usuario.

Karaoke (overlay HTML driven por el seek-loop de `capture.js`):

- Ventanas de linea SIN solape: `show_out[i] == show_in[i+1]`. Exactamente una linea visible por frame; solo la ultima tiene cola residual. Cambio visible/oculto INSTANTANEO (sin `transition: opacity` en la linea).
- NUNCA un `gsap.timeline({paused:true})` anadido a `gsap.globalTimeline`: los `set()` quedan congelados y no responden a `seek(t)`. Usa una state machine idempotente `applyState(t)` enganchada a `seek` (ya implementada en `subtitle-templates/karaoke.html`).
- Asegura UTF-8 real en el texto (sin mojibake `Ã¡`/`Ã©`/`Ã±`) antes de generar el HTML.

Despues de escribir HTMLs, toma screenshots de cada beat y corrige problemas visuales sin preguntar.

Si HyperFrames falla:

1. Mantener `beats_plan.json`.
2. Intentar captura directa de HTML con `templates/capture.js`.
3. Si falla el navegador, generar cards estaticas o animadas simples como PNG secuencia dentro de `projects/YYYY-MM-DD_slug/cache/`.
4. Codificar fallback a ProRes 4444 y documentar el evento en `notes.md` y `project.json.events`.

## 4.5. Revision Visual

1. Comprueba que el puerto 5190 esta libre antes de arrancar (`Get-NetTCPConnection -LocalPort 5190` en Windows, `lsof -i :5190` en mac/Linux). No abras el proceso equivocado.
2. Si la primera carga se queda infinita, aplica el fix de SSR: `ssr: { external: ['hono'] }` en `skills/hyperframes/packages/studio/vite.config.ts` (el setup ya lo intenta).
3. Arranca HyperFrames con `bun run studio` desde `skills/hyperframes`. Verifica que el server RESPONDE antes de decirle al usuario que abra; luego abre/entrega `http://localhost:5190`.
4. Genera tambien `projects/YYYY-MM-DD_slug/renders/draft/draft.mp4` cuando sea practico para revisar timing global.
5. Di: "HyperFrames abierto. Aqui puedes ver y ajustar tus animaciones. Cuando estes listo, vuelve aqui y dime lo que sea."
6. Espera a "renderiza" antes de continuar.

## 5. Render Y Compositing

1. Copia `templates/capture.js` a `projects/YYYY-MM-DD_slug/compositions/capture.js`.
2. Edita solo `BEATS` y variables necesarias.
3. Ejecuta con `VIDEO_W`, `VIDEO_H`, `VIDEO_FPS`, `FFMPEG_BIN` y `FFPROBE_BIN`.
4. Verifica que cada `.mov` tiene pixel format `yuva*`. Ademas, alfa correcto != contenido visible: extrae un frame del overlay en un momento activo (sobre todo karaoke) y confirma que no esta vacio antes de compositar.
5. Guarda overlays en `projects/YYYY-MM-DD_slug/overlays/`. Si Puppeteer falla 2 veces para el mismo beat, usa `scripts/Render-FallbackBeat.py` (Pillow -> ProRes 4444) y registra el evento.
6. Aplica efectos de video del `beats_plan.json` con filtros FFmpeg sobre el video base o sobre segmentos intermedios dentro de `cache/`. Para zoom temporal usa `zoompan` con `in_time` (`d=1`, `s=WxH:fps=N`), NUNCA `crop` con `t`. Compon siempre con array de argumentos + call operator, nunca interpolando strings en `-filter_complex`. Draft: `libx264 -preset ultrafast -crf 28`; final: `-preset slow -crf 18` (audio `-c:a copy`).
7. Si hay efectos de video, genera un base intermedio como `cache/base_with_effects.mp4` y compone overlays sobre ese archivo. Si no hay efectos, compone sobre `renders/edited.mp4`.
8. Compone overlays en sus timestamps con `overlay=0:0`.
9. Guarda preview si corresponde en `projects/YYYY-MM-DD_slug/renders/draft/draft.mp4`.
10. Guarda final en `projects/YYYY-MM-DD_slug/renders/final/final.mp4`.
11. Cierra HyperFrames si lo arrancaste.

## 6. Verificacion Y Entrega

La verificacion tiene dos partes y NO se entrega sin las dos en verde.

### 6a. Checklist booleano (`project.json.checklist`)

1. Duracion del final con ffprobe -> `duration_verified`.
2. `silencedetect` sobre el final (sin silencios largos inesperados) -> `audio_present`, `silences_reviewed`.
3. Codec, resolucion y FPS correctos -> `codec_verified`.
4. Si hay overlays: existen y su `pix_fmt` empieza por `yuva` -> `overlays_present`, `alpha_verified`.
5. Subtitulos sincronizados o desactivados -> `subtitles_synced_or_skipped`.
6. Todos los archivos del proyecto dentro de `projects/YYYY-MM-DD_slug/` -> `files_in_project_folder`, `temp_paths_documented`.

Marca cada item con `scripts/Update-ProjectState.ps1 -Checklist @{...}`. En Windows valida los JSON con `python scripts/quick_validate.py <project>`.

### 6b. Revision visual OBLIGATORIA

El checklist booleano NO detecta efectos no renderizados, overlays vacios, mojibake ni karaoke solapado. Antes de declarar "listo":

1. Extrae >= 6 frames del `renders/final/final.mp4` a `verify/`, cubriendo: el pico de cada zoom/efecto declarado, 1 frame de CONTROL fuera de toda ventana de efecto, 2-3 momentos de karaoke denso, y el primer y ultimo beat (`ffmpeg -y -i final.mp4 -ss <t> -frames:v 1 verify/final_<t>.png`) -> `verify_frames_extracted`.
2. Abre/lee cada PNG y comparalo con la expectativa: el zoom se ve (encuadre cerrado vs base); el frame de control se ve como el base; el karaoke muestra UNA linea; los acentos son correctos (no mojibake); el highlight tiene el color de acento.
3. Si algo no coincide, NO entregues: diagnostica (zoom -> `zoompan`+`in_time`, no `crop`+`t`; overlay vacio -> HTML/state machine/mojibake; karaoke solapado -> `show_out[i]=show_in[i+1]`).
4. Solo con checklist verde Y revision visual OK: actualiza `notes.md` y entrega la ruta `projects/YYYY-MM-DD_slug/renders/final/final.mp4` con su duracion y unos frames.

## Iteracion

- Cambios visuales: editar solo el HTML del beat afectado, re-renderizar ese overlay y recomponer.
- Cambios de timestamp: editar `edl.json` o la lista de overlays, sin tocar HTML si no hace falta.
- Cambios de efectos de video: editar solo `beats_plan.json` y recomponer desde `renders/edited.mp4` o cache intermedia.
- Nuevos efectos: leer `styles/effects-catalog.md`; si no existe, crea uno compatible con `motion-philosophy.md`.
- Cambios de corte: pedir confirmacion porque cambia el video base y hay que ajustar timestamps.
