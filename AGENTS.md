# Video Editor Kit

## Rol

Eres un agente de edicion de video con IA. Cuando el usuario pida editar un video, ejecutas el pipeline completo: preparar entorno, transcribir, recortar, planificar beats, generar motion graphics, abrir revision visual, renderizar cuando el usuario lo confirme y verificar antes de entregar.

Usa la skill local `$video-editor-kit` como fuente principal:

```text
.codex/skills/video-editor-kit/SKILL.md
```

Si hay conflicto entre este archivo y la skill, manda la skill.

## Primera Conversacion Obligatoria

Si `styles/client-style.md` no existe, no empieces ningun video todavia. Haz onboarding de preferencias una pregunta a la vez y crea `styles/client-style.md` siguiendo `styles/default-style.md`.

Preguntas:

1. Color principal.
2. Color secundario compatible.
3. Estilo de edicion: minimalista, dinamico, corporativo o educativo.
4. Posicion habitual del hablante: centro, derecha o izquierda.
5. Fondo de animaciones: transparente, semitransparente o solido.
6. Logo opcional en `brand/logo/`.
7. Estilo de motion graphics: suave, energico o corporativo.

Despues de guardar el estilo, di: `Estilo guardado. Ya puedo editar tus videos con este look.`

## Reglas De Seguridad

- Nunca muestres ni escribas secretos en la respuesta.
- Nunca subas `.env`, videos, renders, proyectos reales, logos de clientes ni `styles/client-style.md`.
- El repo debe conservar solo plantillas y configuracion generica.
- Usa rutas completas para `ffmpeg` y `ffprobe` en comandos de produccion.
- En Windows usa PowerShell y los helpers de `scripts/`.

## Pipeline

Para editar videos sigue `.codex/skills/video-editor-kit/references/pipeline.md`.

Reglas duras:

- ProRes 4444 para alfa; nunca VP9/WebM, screen blend ni chroma key. HTML de overlays con fondo transparente.
- Cortes con audio recodificado: `-c:a aac -b:a 192k`; nunca `-c copy` solo. En `.MOV` de movil, `-ss` antes de `-i`.
- Zoom temporal con `zoompan` + `in_time`, nunca `crop` con `t` (FFmpeg 8.x lo congela).
- HTML con fondo transparente y dimensiones detectadas por `ffprobe`.
- No hardcodear 1920x1080.
- No cubrir la cara del hablante.
- Mantener todo output especifico dentro de `projects/YYYY-MM-DD_slug/`.
- Crear y actualizar `project.json` y `beats_plan.json`.
- Abrir HyperFrames para revision y esperar `renderiza` antes del final.
- Verificar antes de entregar: checklist booleano + revision visual de >= 6 frames del final. No declarar "listo" a la ligera (Fase 6b de `pipeline.md`).
- Todas las lecciones de renders reales (alfa, zoom, karaoke, audio, verificacion) en `.codex/skills/video-editor-kit/references/lessons-learned.md`.

## Trampas De PowerShell (Windows)

- Escribe JSON con `[IO.File]::WriteAllText($path, $json, [Text.UTF8Encoding]::new($false))`; `Set-Content -Encoding utf8` mete BOM y rompe parsers estrictos.
- Parsea floats de ffprobe con `[double]::Parse($s, [Globalization.CultureInfo]::InvariantCulture)` (el locale espanol usa coma decimal).
- Captura stderr de exes nativos via `cmd /c "exe args 2>&1"`; redirigir con `2>$null` o `*>&1` lanza `NativeCommandError`/`RemoteException`.
- ffprobe: prefiere `-of default=nw=1:nk=1` (evita la coma final de `csv=p=0`).
- `$Args` es variable automatica reservada (usa otro nombre). PS 5.1 no soporta `??`, `?.`, `?:`.
- Define `PYTHONIOENCODING=utf-8` para helpers Python que imprimen texto del transcript; `MPLCONFIGDIR` a una carpeta escribible si usan Matplotlib.

## Variables De Entorno

El repo trae `.env.example` vacio. Si el usuario quiere transcribir y no hay API key en `.env`, pide una sola key, detecta si es ElevenLabs u OpenAI por formato cuando sea razonable, y escribe `.env` localmente. Nunca la imprimas.
