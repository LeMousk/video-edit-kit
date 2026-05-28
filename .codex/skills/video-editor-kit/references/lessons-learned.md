# Lessons Learned — Reglas operativas de renders reales

Estas reglas vienen de ediciones reales y evitan re-trabajo. Son genericas y
multiplataforma: donde hay sintaxis se da PowerShell (Windows) y/o bash (mac/Linux).
Aplicalas siempre; varias estan ademas como "reglas duras" en `SKILL.md` y `AGENTS.md`.

## 1. Entorno y binarios

- Detecta SIEMPRE rutas completas de ffmpeg/ffprobe; nunca invoques `ffmpeg` o
  `ffprobe` desnudos en produccion.
  - Windows: `scripts/Test-VideoEditorEnvironment.ps1` escribe `cache/env-report.json`
    con `ffmpeg_bin`, `ffprobe_bin`, `chrome_bin`, `prores_4444_alpha`, `pix_fmt`,
    `libass_available`, `transcription_provider`, `hyperframes_port_free`. Lee de ahi.
  - mac/Linux: descubre con `command -v ffmpeg` y guarda la ruta; verifica arquitectura.
- En Apple Silicon, un ffmpeg x86 (Homebrew Intel bajo Rosetta) puede NO codificar
  alfa correctamente. Usa el binario nativo (`/opt/homebrew/bin/ffmpeg`).
- Preflight de alfa (1 segundo), ANTES de todo el pipeline:
  `ffmpeg -f lavfi -i color=black:s=64x64:d=1 -vf format=yuva444p12le -c:v prores_ks -profile:v 4 -y test.mov`
  y comprueba que `pix_fmt` empieza por `yuva`. Un test de 1s revela el problema en 10s.
- Preflight de libass: `ffmpeg -filters` y busca `ass`. Si falta, NO uses el filtro
  `subtitles`/`ass`; renderiza subtitulos como overlay HTML (ver seccion 5).

## 2. Alfa y compositing (sin chapuzas)

- ProRes 4444 (`prores_ks -profile:v 4`): `yuva444p12le` al codificar, `yuva444p10le`
  desde la captura de frames PNG. NUNCA VP9/WebM para alfa (produce `yuv420p` sin alfa
  en muchos entornos).
- NUNCA screen blend (`blend=all_mode=screen`) como sustituto de alfa: tine de rosa/
  magenta los negros comprimidos del video base.
- NUNCA chroma key / fondo verde: los bordes CSS semi-transparentes crean fleje verde.
- HTML de overlays: `body { background: transparent }` SIEMPRE. `omitBackground` de
  Puppeteer no elimina un `background` CSS propio del documento.
- Verifica el `pix_fmt` de CADA overlay tras capturar, ANTES de compositar.
- Alfa correcto != contenido visible: tras codificar un overlay (sobre todo karaoke),
  extrae un frame en un momento activo y confirma que no esta vacio. Un `yuva444p` con
  frames transparentes es un bug de animacion (timeline pausado, fonts, mojibake).

## 3. Zoom temporal y efectos de video (FFmpeg 8.x)

- NUNCA uses `crop` con una expresion que dependa de `t` para zoom temporal: en
  FFmpeg 8.x `crop` no re-evalua por frame y el zoom queda congelado al valor inicial.
- Usa `zoompan` con la variable `in_time` (segundos del frame de input), `d=1` (fuerza
  re-evaluacion por frame) y `s=WxH:fps=N` igual a la salida:
  ```
  zoompan=z='1+if(between(in_time,T0,T1),P*P*(3-2*P)*DELTA,0)':d=1:s=WxH:fps=N
  ```
  con `P=max(0,min(1,(in_time-T0)/DUR))` para una curva smoothstep.
- `-ss` antes de `-i` (input seek) resetea PTS y el `t` de los filtros parte de 0 desde
  el frame saltado. Para diagnosticar efectos por tiempo usa `-i ... -ss X` o `select='eq(n,N)'`.
- Componer filtros: usa siempre array de argumentos + call operator; nunca interpoles
  strings con `-filter_complex` (las comillas anidadas son fragiles).

## 4. Cortes y audio

- NUNCA `-c copy` solo al cortar segmentos: re-codifica el audio `-c:a aac -b:a 192k`.
  Con copy puro los paquetes AAC se desincronizan y aparecen segundos de silencio.
- iPhone/movil .MOV (multi-stream: AAC estereo + spatial 4ch): pon `-ss`/`-to` ANTES
  de `-i` (input seek mas fiable) y usa `-map 0:a:0` para el primer stream de audio.
- Valida CADA segmento con `silencedetect` justo despues de cortarlo, antes de
  concatenar. Pipeline obligatorio: cortar -> verificar audio -> concatenar.
- Videos de movil pueden venir almacenados horizontales con metadata de rotacion
  (90/270). Detecta `rotation`/`displaymatrix`, usa dimensiones EFECTIVAS (display) y
  normaliza orientacion antes de cortar/componer; no `-c:v copy` si conserva la
  orientacion incorrecta.

## 5. Subtitulos karaoke (overlay HTML driven por seek-loop)

- Render como overlay HTML capturado con Puppeteer; no dependas de libass.
- Ventanas de linea SIN solape: `show_out[i] === show_in[i+1]`. Exactamente una linea
  visible por frame. Solo la ultima linea tiene cola residual (+0.30s).
- El cambio visible/oculto de cada linea debe ser INSTANTANEO: sin `transition: opacity`
  en `.ka-line`.
- NUNCA un `gsap.timeline({paused:true})` anadido a `gsap.globalTimeline` para overlays
  driven por seek-loop: los `set()` quedan congelados y no responden a
  `globalTimeline.seek(t)`. Usa una state machine idempotente `applyState(t)` enganchada
  a `seek` (ver `assets/subtitle-templates/karaoke.html`).
- UTF-8: si el transcript tiene mojibake (`Ã¡`, `Ã©`, `Ã±`), reinterpreta cp1252 -> utf8
  ANTES de generar el HTML. El HTML resultante debe contener los acentos reales.

## 6. Composicion de imagen

- No disenes a ciegas: usa el estilo del usuario (`styles/client-style.md`) o, si no
  existe, la paleta neutra de `styles/default-style.md`. Pregunta el fondo de las cards
  (transparente / semi-transparente / solido) en el onboarding.
- En 9:16 separa subtitulos (zona alta de la franja inferior) y cards de info (zona
  baja), con hueco de ~25% del alto del frame. Ver `styles/aspect-ratios.md`.
- Nunca cubras la cara del hablante. Nunca hardcodees 1920x1080: toma `WxH`/`FPS` de
  ffprobe (o de `project.json.media`) en cada fase.

## 7. HyperFrames y revision

- Antes de abrir `http://localhost:5190`, verifica que proceso ocupa el puerto
  (`Get-NetTCPConnection -LocalPort 5190` en Windows, `lsof -i :5190` en mac/Linux).
  No abras la app equivocada.
- Carga infinita por `hono` en el SSR de Vite: anade `ssr: { external: ['hono'] }` a
  `skills/hyperframes/packages/studio/vite.config.ts`. Verifica que el server responde
  ANTES de decirle al usuario que abra.
- Fallback de captura: si Puppeteer falla 2 veces para el mismo beat, usa
  `scripts/Render-FallbackBeat.py` (Pillow -> PNG transparente -> ProRes 4444) y registra
  el evento en `project.json.events`.

## 8. Verificacion antes de entregar

- Nunca declares "listo" o "abierto" sin haberlo comprobado de verdad.
- 6a, checklist booleano en `project.json.checklist`: duracion, audio presente,
  silencios revisados, overlays presentes, alfa, codec, frames extraidos.
- 6b, REVISION VISUAL OBLIGATORIA: extrae >= 6 frames del final cubriendo el pico de
  cada efecto/zoom, 1 frame de control FUERA de toda ventana de efecto, 2-3 momentos de
  karaoke denso, y el primer y ultimo beat. Abre/lee cada frame y comparalo con la
  expectativa. El checklist booleano NO detecta efectos no renderizados, overlays
  vacios, mojibake ni karaoke solapado. Solo entrega si el checklist esta verde Y la
  revision visual pasa.

## Causas raiz (resumen)

| Causa | Antidoto |
|---|---|
| No testear antes de usar en el pipeline completo | Preflights de 1s (alfa, libass); probar el comando en un caso minimo |
| No validar outputs intermedios | Verificar pix_fmt / silencedetect / frames tras cada paso |
| Asumir compatibilidad de entorno | env-report.json + verificar arquitectura, version y filtros |
| Disenar sin preferencias del usuario | Onboarding de estilo + paleta neutra por defecto |
| Tecnica equivocada para alfa | ProRes 4444; nunca screen blend, chroma ni VP9 |
| Reglas de composicion vagas | Zonas seguras por aspect ratio + separacion subs/cards |
