# Project Contract

Cada video editado tiene una unica carpeta borrable:

```text
projects/YYYY-MM-DD_slug/
```

Nada especifico del proyecto debe quedar fuera de esa carpeta salvo copias/enlaces temporales documentados en `notes.md`.

## project.json

Crear al iniciar y actualizar al terminar cada fase.

```json
{
  "id": "2026-05-06_slug",
  "created_at": "2026-05-06T18:30:00-04:00",
  "source": {
    "input_file": "input/video.mp4",
    "project_copy": "source/video.mp4",
    "hash": null
  },
  "settings": {
    "mode": "full",
    "subtitles": {
      "enabled": true,
      "style": "karaoke"
    },
    "transcription_provider": "elevenlabs",
    "openai_fallback_used": false
  },
  "media": {
    "width": null,
    "height": null,
    "fps": null,
    "duration": null,
    "aspect": null
  },
  "paths": {
    "raw_transcript": "transcripts/raw.json",
    "clean_transcript": "transcripts/clean.json",
    "edl": "edit/edl.json",
    "beats_plan": "beats_plan.json",
    "draft": "renders/draft/draft.mp4",
    "final": "renders/final/final.mp4"
  },
  "metrics": {
    "api_cost_estimate_usd": 0,
    "transcription_seconds": 0,
    "cut_seconds": 0,
    "render_seconds": 0,
    "raw_duration": 0,
    "edited_duration": 0,
    "final_duration": 0
  },
  "events": [],
  "checklist": {}
}
```

## beats_plan.json

Guardar antes de generar HTMLs. Es la fuente de verdad para iteraciones.

```json
{
  "project_id": "2026-05-06_slug",
  "video_effects": [
    {
      "id": "fx_01",
      "type": "zoom-in",
      "start": 12.4,
      "duration": 1.2,
      "intensity": 1.08,
      "reason": "Destacar frase clave"
    }
  ],
  "beats": [
    {
      "id": "beat_01",
      "type": "stat-card",
      "start": 3.2,
      "duration": 4.0,
      "text": "90%",
      "position": "safe-right",
      "html": "compositions/beat_01.html",
      "overlay": "overlays/beat_01.mov",
      "reason": "Dato fuerte mencionado en transcript",
      "requires_logo": false
    }
  ]
}
```

## Subtitle Policy

Pregunta inicial:

```text
Quieres subtitulos? Si si, cual prefieres: completos, karaoke, solo highlights o discretos?
```

- `completos`: subtitulos legibles de todo el video.
- `karaoke`: palabra o grupo corto resaltado al ritmo del habla.
- `solo highlights`: solo frases clave.
- `discretos`: subtitulos pequenos y sobrios.

## Draft Vs Final

- `renders/draft/draft.mp4`: rapido, menor calidad, para revisar timing y presencia visual.
- `renders/final/final.mp4`: alta calidad despues de revision.

## Checklist Final

Marcar en `project.json.checklist`:

- `duration_verified`
- `audio_present`
- `silence_checked`
- `overlays_present`
- `alpha_verified`
- `subtitles_synced_or_disabled`
- `video_effects_applied_or_skipped_reason`
- `three_frames_extracted`
- `codec_verified`
- `all_project_files_inside_folder`
- `temporary_paths_documented`

## HyperFrames Fallback

Si HyperFrames no arranca o no renderiza:

1. Mantener `beats_plan.json`.
2. Crear cards simples desde `assets/beat-template.html` o PNG/Pillow.
3. Capturar overlays con `templates/capture.js` si el navegador funciona.
4. Si tampoco funciona captura HTML, generar PNG secuencias simples y codificarlas a ProRes 4444.
5. Documentar fallback en `notes.md` y `project.json.events`.
