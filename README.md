# Video Editor Kit

Repositorio base para instalar una skill de edicion de video con IA en un proyecto nuevo. El kit orquesta transcripcion, cortes, subtitulos, motion graphics HTML, render ProRes 4444 con alfa y verificacion final.

Esta version esta pensada para distribuirse limpia: no incluye API keys, estilos personales, logos, videos, renders ni historial de clientes. La primera conversacion despues de instalar debe configurar las preferencias visuales del usuario y crear `styles/client-style.md`.

## Que Incluye

- Skill Codex en `.codex/skills/video-editor-kit/`
- Instrucciones compatibles con agentes en `AGENTS.md`
- Estilos base en `styles/`
- Plantilla de captura en `templates/capture.js`
- Helpers PowerShell en `scripts/` (Initialize/Update/Test-Env) + helpers Python (`Render-FallbackBeat.py` fallback Pillow, `quick_validate.py`)
- Esquemas JSON en `schemas/` (project + beats_plan)
- Plantillas de subtitulos en `.codex/skills/video-editor-kit/assets/subtitle-templates/` (full, karaoke, highlights, discrete)
- Reglas de renders reales en `.codex/skills/video-editor-kit/references/lessons-learned.md`
- Setup para macOS/Linux (`setup.sh`) y Windows (`setup.ps1`)
- Carpetas vacias para `input/`, `output/`, `projects/` y `brand/logo/`

## Instalacion

Clona este repo dentro del proyecto donde quieras editar videos:

```bash
git clone <tu-repo> video-editor-kit
cd video-editor-kit
```

En macOS/Linux:

```bash
bash setup.sh
```

En Windows PowerShell:

```powershell
.\setup.ps1
```

El setup crea carpetas, verifica herramientas, clona `video-use` y `hyperframes` en `skills/`, instala dependencias cuando las herramientas estan disponibles y deja `.env.example` como plantilla. No escribe secretos.

## Primera Conversacion

Abre la carpeta en Codex o Claude Code y di algo como:

```text
Configura este Video Editor Kit para mi marca.
```

El agente debe hacer onboarding una pregunta a la vez:

1. Color principal
2. Color secundario
3. Estilo de edicion
4. Posicion habitual del hablante
5. Fondo de cards/animaciones
6. Logo opcional
7. Estilo de motion graphics

Al terminar, el agente guarda `styles/client-style.md`. Ese archivo queda ignorado por Git porque pertenece al usuario final.

## Editar Un Video

1. Pon el video raw en `input/`.
2. Pide al agente: `edita este video`.
3. El agente crea una carpeta unica en `projects/YYYY-MM-DD_slug/`.
4. Revisa las animaciones en HyperFrames cuando se abra.
5. Di `renderiza` para generar el final.

El resultado final queda en:

```text
projects/YYYY-MM-DD_slug/renders/final/final.mp4
```

## Secretos Y Privacidad

No subas nunca:

- `.env`
- videos en `input/`
- renders en `output/`
- carpetas reales de `projects/`
- logos de clientes en `brand/logo/`
- `styles/client-style.md`

El repo solo debe contener plantillas, reglas, scripts y placeholders.

## Requisitos

- FFmpeg y FFprobe accesibles en PATH
- Node 22+
- Bun
- Python 3 y pip o uv
- Chrome o Edge para la captura HTML
- Una API key de ElevenLabs u OpenAI cuando vayas a transcribir

## Estructura

```text
video-editor-kit/
  AGENTS.md
  README.md
  setup.sh
  setup.ps1
  .env.example
  .codex/skills/video-editor-kit/
  styles/
  templates/
  scripts/
  input/
  output/
  projects/
  brand/logo/
```

## Licencia

MIT, salvo las dependencias externas que mantienen sus propias licencias.
