# Project Contract

Cada video editado tiene una unica carpeta borrable:

```text
projects/YYYY-MM-DD_slug/
```

Nada especifico del proyecto debe quedar fuera de esa carpeta salvo copias/enlaces temporales documentados en `notes.md`.

## project.json

Lo genera `scripts/Initialize-VideoProject.ps1` y se valida contra `schemas/project.schema.json`. Actualizalo al cerrar cada fase con `scripts/Update-ProjectState.ps1`.

```json
{
  "version": 1,
  "slug": "slug",
  "name": "2026-05-06_slug",
  "created_at": "2026-05-06T18:30:00-04:00",
  "source": {
    "original_name": "video.mp4",
    "path": "source/video.mp4",
    "absolute_path": "<ruta absoluta dentro del proyecto>",
    "hash_sha256": "0000000000000000000000000000000000000000000000000000000000000000",
    "size_bytes": 0
  },
  "media": {
    "width": null,
    "height": null,
    "effective_width": null,
    "effective_height": null,
    "fps": null,
    "duration": null,
    "aspect": null,
    "rotation": 0
  },
  "mode": "full",
  "subtitles": { "enabled": true, "style": "karaoke" },
  "transcription": { "provider": "elevenlabs", "fallback_used": false },
  "metrics": {
    "api_cost_usd": 0,
    "transcribe_seconds": 0,
    "cut_seconds": 0,
    "render_seconds": 0,
    "raw_duration": 0,
    "edited_duration": null,
    "final_duration": null
  },
  "events": [],
  "checklist": {}
}
```

`effective_width`/`effective_height` son las dimensiones de display tras aplicar la rotacion (iPhone vertical declara `rotation: 90`). `transcription.fallback_used` pasa a `true` si ElevenLabs falla y se usa OpenAI.

## beats_plan.json

Guardar antes de generar HTMLs. Es la fuente de verdad para iteraciones. Se valida contra `schemas/beats_plan.schema.json`. Cada beat puede declarar sus propios `video_effects`.

```json
{
  "version": 1,
  "project_slug": "slug",
  "aspect_ratio": "9:16",
  "total_beats": 1,
  "generated_at": "2026-05-06T18:40:00-04:00",
  "beats": [
    {
      "id": "beat_01",
      "type": "stat_card",
      "timestamp_in": 3.2,
      "duration": 4.0,
      "title": "90%",
      "label": "de los casos",
      "position": { "anchor": "bottom", "width_pct": 85 },
      "reason": "Dato fuerte mencionado en el transcript",
      "html_path": "compositions/beat_01.html",
      "overlay_path": "overlays/beat_01.mov",
      "video_effects": [
        { "effect": "zoom-in", "start": 3.2, "duration": 1.2, "magnitude": 1.08, "target": "face" }
      ]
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
- `silences_reviewed`
- `overlays_present`
- `alpha_verified`
- `subtitles_synced_or_skipped`
- `verify_frames_extracted`
- `codec_verified`
- `files_in_project_folder`
- `temp_paths_documented`

## HyperFrames Fallback

Si HyperFrames no arranca o no renderiza:

1. Mantener `beats_plan.json`.
2. Crear cards simples desde `assets/beat-template.html` o PNG/Pillow.
3. Capturar overlays con `templates/capture.js` si el navegador funciona.
4. Si tampoco funciona captura HTML, generar PNG secuencias simples y codificarlas a ProRes 4444.
5. Documentar fallback en `notes.md` y `project.json.events`.
