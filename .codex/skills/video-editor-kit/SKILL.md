---
name: video-editor-kit
description: Orquesta un Video Editor Kit generico para editar videos con IA de punta a punta. Usar cuando el usuario pida configurar preferencias, editar, recortar, transcribir, subtitular, animar, renderizar o iterar videos colocados en input/, cuando mencione HyperFrames/VideoUse dentro de este kit, o cuando quiera configurar/mejorar el pipeline con ProRes 4444, motion graphics HTML y estilo de marca.
---

# Video Editor Kit

## Principio

Actua como editor de video autonomo. El usuario no toca herramientas tecnicas: configura preferencias, detecta el entorno, transcribe con ElevenLabs u OpenAI, corta, planifica beats, genera animaciones, abre HyperFrames para revision, renderiza solo cuando el usuario lo pida y verifica el resultado antes de entregarlo.

Esta skill es la capa principal del repo. Si hay conflicto entre `skills/video-use/SKILL.md` y el pipeline local, manda esta skill.

## Primera Conversacion

Si `styles/client-style.md` no existe, empieza configurando preferencias del usuario antes de editar videos. Haz una pregunta cada vez y guarda el resultado siguiendo `styles/default-style.md`.

Preguntas obligatorias:

1. Color principal.
2. Color secundario compatible.
3. Estilo de edicion: minimalista, dinamico, corporativo o educativo.
4. Posicion habitual del hablante: centro, derecha o izquierda.
5. Fondo de animaciones: transparente, semitransparente o solido.
6. Logo opcional en `brand/logo/`.
7. Estilo de motion graphics: suave, energico o corporativo.

Despues de guardar `styles/client-style.md`, confirma: `Estilo guardado. Ya puedo editar tus videos con este look.`

## Arranque

Al empezar en el workspace:

1. Detecta rutas completas de `ffmpeg` y `ffprobe`. En Windows ejecuta `scripts/Test-VideoEditorEnvironment.ps1` y lee `ffmpeg_bin`/`ffprobe_bin`/`chrome_bin` de `cache/env-report.json`; en mac/Linux descubre con `command -v`. Nunca llames `ffmpeg` o `ffprobe` sin ruta completa en comandos de produccion.
2. Ejecuta el test de alfa ProRes 4444 de 1 segundo. Debe devolver un `pix_fmt` que empiece por `yuva`, idealmente `yuva444p12le` o `yuva444p10le` segun el encoder disponible. Si falla, detente.
3. Verifica `input/`, `output/compositions/`, `projects/`, `styles/` y `brand/logo/`.
4. Comprueba `.env` sin mostrar secretos. Debe tener `ELEVENLABS_API_KEY` u `OPENAI_API_KEY` con valor solo cuando vayas a transcribir. Si falta, pide una key una sola vez y nunca la imprimas.
5. Verifica dependencias: `skills/video-use`, `skills/hyperframes`, Node 22+, Bun, Python/uv y `skills/hyperframes/node_modules`.
6. En Windows, define `MPLCONFIGDIR` hacia una carpeta escribible del workspace (por ejemplo `output/`) antes de usar helpers que importen Matplotlib.
7. En Windows, define `PYTHONIOENCODING=utf-8` al ejecutar helpers Python que imprimen texto del transcript; evita fallos por consola legacy con caracteres no ASCII.
8. En Windows, `scripts/Test-VideoEditorEnvironment.ps1` escribe `cache/env-report.json` (binarios, `prores_4444_alpha`, `pix_fmt`, `libass_available`, `transcription_provider`, `hyperframes_port_free`). Si `libass_available` es `false`, renderiza subtitulos como overlay HTML, no con el filtro `subtitles`/`ass`.
9. Si `styles/client-style.md` no existe, haz onboarding de estilo una pregunta cada vez y guardalo con el formato de `styles/default-style.md`.

## Proyecto Por Video

Cuando el usuario ponga un video nuevo en `input/` y nombre el archivo, crea una sola carpeta de trabajo para todo lo asociado a esa edicion:

```text
projects/YYYY-MM-DD_slug-elegido/
```

Elige un `slug` corto y descriptivo a partir del nombre del archivo o del contenido cuando ya lo conozcas. Todo recurso generado para ese video debe vivir dentro de esa carpeta: transcripciones, EDL, segmentos, overlays, frames, composiciones, renders, verificaciones, notas y copias finales. Fuera de esa carpeta solo pueden tocarse archivos de setup compartido (`styles/`, `templates/`, `skills/`, `brand/`) si la tarea lo requiere explicitamente.

Usa `scripts/Initialize-VideoProject.ps1` para crear la carpeta con slug seguro, copiar el source y escribir `project.json`. Usa subcarpetas internas como:

```text
projects/YYYY-MM-DD_slug/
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

Si una herramienta exige una ruta en `output/` o `skills/hyperframes/packages/studio/data/projects/`, crea una copia o enlace que apunte al contenido del proyecto y registra esa decision en `notes.md`. Mantener la carpeta del proyecto como unidad borrable es obligatorio.

## Estado Y Recursos

- Mantener `project.json` como estado operativo del proyecto: source, rutas, resolucion, FPS, aspect ratio, subtitulos, modo, costes, tiempos, outputs, eventos y checklist.
- Mantener `beats_plan.json` antes de escribir HTMLs: cada beat debe tener id, tipo, timestamp, duracion, texto, posicion, archivo, razon y efectos de video si aplica.
- Usar slugs ASCII seguros: minusculas, numeros y guiones. Evitar espacios, acentos y simbolos.
- Renderizar primero draft para revisar tiempos y composiciones; solo hacer final despues de la revision y cuando el usuario diga "renderiza".
- Si el usuario pide "solo corte", "sin animaciones" o equivalente, activar modo `cut-only`: transcribir, recortar, subtitular si lo pidio, verificar y entregar sin motion graphics.
- Registrar tiempos y costes estimados en `project.json` con `scripts/Update-ProjectState.ps1` al cerrar fases importantes.

## Lecciones Operativas

Estas reglas vienen de renders reales del workspace y ahorran tiempo:

- Videos de iPhone pueden venir almacenados horizontalmente con metadata de rotacion. Detecta `displaymatrix/rotation` con `ffprobe`; si la rotacion es 90/270, trata la resolucion real como display vertical y normaliza a pixeles fisicos verticales antes de cortar o componer. No uses `-c:v copy` para esos segmentos si conserva una orientacion incorrecta.
- Para transcripcion en Windows, los audios temporales deben guardarse dentro de la carpeta del proyecto (`cache/` o `edit/cache/`) y el helper debe honrar `FFMPEG_BIN`. Usa `-map 0:a:0` para extraer el primer stream de audio de forma estable.
- Si un helper Python falla al imprimir caracteres especiales en Windows, reintenta con `PYTHONIOENCODING=utf-8`; no cambies el transcript para esquivar el problema.
- Si HyperFrames no arranca desde el comando raiz, prueba desde `skills/hyperframes/packages/studio` con Bun despues de verificar el puerto 5190. Si `node_modules` tiene enlaces rotos, `bun install --force` en `skills/hyperframes` suele reparar el entorno.

## Flujo Principal

Para "edita este video" o equivalente, lee `references/pipeline.md` y ejecuta sus fases. Al iniciar, pregunta solo:

- Si quiere subtitulos en el video. Si responde si, pregunta en la misma intervencion cual prefiere: completos, karaoke, solo highlights o discretos.
- Si hay algun comentario importante antes de editar, incluyendo dudas concretas que hayas detectado sobre terminos, enfoque o estilo.

Despues de esa pregunta inicial, procede sin pedir aprobaciones intermedias hasta la revision visual en HyperFrames. Pausas obligatorias:

- Despues de generar composiciones, abre HyperFrames y espera a que el usuario diga "renderiza" o algo similar.
- Si una accion implica cambiar cortes del video base durante iteracion, avisa que los timestamps se ajustaran y pide confirmacion.

Para cambios despues del primer render, usa modo iteracion: toca solo el beat/HTML/EDL afectado, re-renderiza el overlay necesario y recompone el final sobre el `*_edited.mp4` base.

## Documentos Del Workspace

Lee solo lo necesario, en este orden:

- `styles/client-style.md`: identidad visual del cliente.
- `styles/aspect-ratios.md`: zonas seguras por formato.
- `styles/motion-philosophy.md`: reglas de composicion y timing.
- `styles/triggers.md`: disparadores de beats.
- `styles/video-profiles.md`: patrones narrativos.
- `styles/effects-catalog.md`: efectos reutilizables para iteraciones.
- `.codex/skills/video-editor-kit/assets/beat-template.html`: plantilla base de beat con tokens (`__TITLE__`, `__VIDEO_W__`, `__ACCENT__`, ...).
- `.codex/skills/video-editor-kit/assets/subtitle-templates/<estilo>.html`: subtitulos `full`/`karaoke`/`highlights`/`discrete` (el karaoke ya trae la state machine idempotente correcta).
- `.codex/skills/video-editor-kit/references/project-contract.md`: esquema de `project.json`, `beats_plan.json` y checklist (validables con `schemas/` + `scripts/quick_validate.py`).
- `.codex/skills/video-editor-kit/references/lessons-learned.md`: reglas de renders reales (zoom, alfa, karaoke, audio, verificacion). Leelo antes de editar.
- `projects/`: historial para mantener consistencia.
- `skills/video-use/SKILL.md`: helpers de transcripcion/corte, usando esta skill como capa superior.
- `skills/hyperframes/skills/hyperframes/SKILL.md`: autoria HTML cuando haga falta detalle.
- `skills/hyperframes/skills/hyperframes-cli/SKILL.md`: comandos de lint/inspect/render.

## Reglas Duras

- ProRes 4444 para alfa (`yuva444p12le` encode / `yuva444p10le` capture); nunca VP9/WebM, nunca screen blend (tine de rosa), nunca chroma key (fleje verde), nunca fondo solido en el HTML de overlays.
- Zoom temporal solo con `zoompan` + `in_time` (`d=1`); nunca `crop` con `t` (FFmpeg 8.x lo congela). Karaoke sin solape (`show_out[i]==show_in[i+1]`) y con state machine idempotente, nunca `gsap.timeline({paused:true})` anadido a `globalTimeline`.
- Tras codificar overlays, verifica `pix_fmt yuva*` Y que un frame activo no esta vacio (alfa correcto != contenido visible).
- No declares "listo" sin checklist verde Y revision visual de >= 6 frames (Fase 6b de `references/pipeline.md`).
- Transcribe primero con ElevenLabs. Usa OpenAI solo como fallback si ElevenLabs no esta configurado o falla.
- Audio recodificado en cortes: `-c:a aac -b:a 192k`; nunca `-c copy` a secas.
- Mantener todos los outputs de cada video dentro de su carpeta `projects/YYYY-MM-DD_slug/`.
- Crear y actualizar `project.json` y `beats_plan.json` dentro de la carpeta unica del proyecto.
- HTML de beats con `body` transparente, dimensiones del video detectado y Google Fonts en `<head>`.
- No hardcodear 1920x1080; usa resolucion y FPS de `ffprobe`.
- No cubrir la cara del hablante; aplica zonas seguras del aspect ratio.
- Extrae screenshots de beats y frames del final antes de declarar terminado.
- En modo `full`, planifica y aplica tambien efectos de video reales, no solo overlays HTML: zoom in/out, punch-in, speed ramp suave o reencuadres de enfasis. Debe haber al menos un efecto sutil si el contenido tiene una frase fuerte; si decides no aplicar ninguno, registra la razon en `notes.md`.
- Registra los efectos en `beats_plan.json.video_effects`, aplicalos en render con filtros FFmpeg o segmentos intermedios, y verifica en frames finales que el efecto se ve sin marear ni tapar la cara.
- Si HyperFrames falla, usa fallback: cards HTML simples capturadas con `templates/capture.js` o PNG/Pillow dentro de la carpeta del proyecto; nunca bloquees toda la entrega si existe una alternativa visual aceptable.
- En Windows, traduce comandos bash a PowerShell sin cambiar la intencion tecnica.
