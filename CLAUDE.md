# Video Editor Kit

Lee `AGENTS.md` y usa las mismas reglas. La fuente principal del pipeline esta en:

```text
.codex/skills/video-editor-kit/SKILL.md
.codex/skills/video-editor-kit/references/pipeline.md
.codex/skills/video-editor-kit/references/lessons-learned.md   <- reglas de renders reales
```

En la primera conversacion, si no existe `styles/client-style.md`, configura las
preferencias del usuario una pregunta a la vez antes de editar videos.

## Reglas absolutas (nunca)

- Nunca invoques `ffmpeg`/`ffprobe` desnudos en produccion: en Windows lee las rutas de `cache/env-report.json`.
- Nunca `-c copy` solo al cortar; recodifica audio `-c:a aac -b:a 192k`.
- Nunca VP9/WebM para alfa; usa ProRes 4444 (`yuva444p12le` encode / `yuva444p10le` capture). Nunca screen blend ni chroma key. Nunca fondo solido en HTML de overlays (`body { background: transparent }`).
- Nunca `crop` con expresion `t` para zoom temporal (FFmpeg 8.x no re-evalua por frame): usa `zoompan` con `in_time`.
- Nunca ventanas de karaoke solapadas (`show_out[i] == show_in[i+1]`); ni `gsap.timeline({paused:true})` anadido a `globalTimeline` (usa una state machine idempotente).
- Nunca hardcodees 1920x1080 ni cubras la cara del hablante.
- Nunca declares "listo" sin checklist verde Y revision visual de >= 6 frames (Fase 6b).
- Manten todo lo especifico del proyecto dentro de `projects/YYYY-MM-DD_slug/`.

## Bugs conocidos / gotchas

Detalle y antidotos en `.codex/skills/video-editor-kit/references/lessons-learned.md`.
En Windows, ver tambien las trampas de PowerShell en `AGENTS.md` (UTF-8 sin BOM, locale
de coma decimal, stderr de exes nativos, `-of default=nw=1:nk=1`).