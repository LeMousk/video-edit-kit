#!/usr/bin/env python3
"""Render-FallbackBeat.py — Pillow-based fallback when Puppeteer fails.

Reads a single beat from a project's beats_plan.json (by id), renders a transparent
PNG sequence with text + a neutral default style, encodes to ProRes 4444 .mov.

Usage:
    python tools/Render-FallbackBeat.py --project projects/2026-05-06_foo --beat-id 03_triangle_b1

The beat's HTML is bypassed entirely — this is intentional: the fallback exists
because the browser path is broken. Output written to:
    <project>/cache/fallback/<beat-id>/frame_NNNN.png
    <project>/overlays/<beat-id>.mov

The agent should call this only after Puppeteer has failed twice for the same
beat, and must log the fallback usage to project.json.events.
"""

from __future__ import annotations
import argparse
import json
import shutil
import subprocess
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent

THEME = {
    "card_bg":   (10, 12, 16),
    "card_edge": (255, 255, 255),
    "text":      (245, 245, 245),
    "text_soft": (200, 200, 200),
    "accent":    (251, 191, 36),
}


def load_env_report() -> dict:
    p = REPO / "cache" / "env-report.json"
    if not p.exists():
        sys.exit("cache/env-report.json missing — run Test-VideoEditorEnvironment.ps1 first")
    return json.loads(p.read_text(encoding="utf-8"))


def find_font(weight: str = "bold") -> str | None:
    candidates = [
        Path(r"C:\Windows\Fonts\arialbd.ttf"),
        Path(r"C:\Windows\Fonts\segoeuib.ttf"),
        Path(r"C:\Windows\Fonts\arial.ttf"),
    ]
    for c in candidates:
        if c.exists():
            return str(c)
    return None


def render_frames(beat: dict, media: dict, fps: float, out_dir: Path) -> int:
    try:
        from PIL import Image, ImageDraw, ImageFont
    except ImportError:
        sys.exit("Pillow not installed. pip install -r tools/requirements.txt")

    W = int(media["effective_width"] if "effective_width" in media else media["width"])
    H = int(media["effective_height"] if "effective_height" in media else media["height"])

    duration = float(beat.get("duration", 3.0))
    total_frames = max(1, int(round(duration * fps)))

    title = (beat.get("title") or beat.get("text") or "").strip()
    subtitle = (beat.get("subtitle") or "").strip()
    eyebrow = (beat.get("label") or "").strip().upper()

    font_path = find_font()
    if not font_path:
        sys.exit("No usable font found in C:\\Windows\\Fonts")

    title_size = max(48, int(W * 0.06))
    sub_size = max(24, int(W * 0.025))
    eyebrow_size = max(20, int(W * 0.018))

    font_title = ImageFont.truetype(font_path, title_size)
    font_sub   = ImageFont.truetype(font_path, sub_size)
    font_eb    = ImageFont.truetype(font_path, eyebrow_size)

    out_dir.mkdir(parents=True, exist_ok=True)

    for f in range(total_frames):
        # Simple ease-in opacity over first 0.4s, hold rest
        t = f / fps
        if t < 0.4:
            alpha_factor = t / 0.4
        elif t > duration - 0.3:
            alpha_factor = max(0.0, (duration - t) / 0.3)
        else:
            alpha_factor = 1.0

        img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        draw = ImageDraw.Draw(img)

        # Card background (dark @ 60%)
        card_pad_x = int(W * 0.07)
        card_pad_y = int(H * 0.05)
        card_x0 = card_pad_x
        card_x1 = W - card_pad_x
        card_y0 = int(H * 0.32)
        card_y1 = int(H * 0.68)
        bg_alpha = int(round(0.60 * 255 * alpha_factor))
        draw.rounded_rectangle(
            [card_x0, card_y0, card_x1, card_y1],
            radius=24,
            fill=THEME["card_bg"] + (bg_alpha,),
            outline=THEME["card_edge"] + (int(46 * alpha_factor),),
            width=2,
        )

        cy = card_y0 + int((card_y1 - card_y0) * 0.20)

        if eyebrow:
            tw = draw.textlength(eyebrow, font=font_eb)
            draw.text(
                ((W - tw) / 2, cy),
                eyebrow,
                font=font_eb,
                fill=THEME["accent"] + (int(255 * alpha_factor),),
            )
            cy += eyebrow_size + 24

        if title:
            wrapped = wrap_text(title.upper(), font_title, draw, card_x1 - card_x0 - 48)
            for line in wrapped:
                tw = draw.textlength(line, font=font_title)
                draw.text(
                    ((W - tw) / 2, cy),
                    line,
                    font=font_title,
                    fill=THEME["text"] + (int(255 * alpha_factor),),
                )
                cy += int(title_size * 1.15)

        if subtitle:
            cy += 20
            wrapped = wrap_text(subtitle, font_sub, draw, card_x1 - card_x0 - 48)
            for line in wrapped:
                tw = draw.textlength(line, font=font_sub)
                draw.text(
                    ((W - tw) / 2, cy),
                    line,
                    font=font_sub,
                    fill=THEME["text_soft"] + (int(230 * alpha_factor),),
                )
                cy += int(sub_size * 1.3)

        img.save(out_dir / f"f{f:05d}.png", "PNG")

    return total_frames


def wrap_text(text: str, font, draw, max_width: int) -> list[str]:
    words = text.split()
    lines: list[str] = []
    cur: list[str] = []
    for w in words:
        trial = " ".join(cur + [w])
        if draw.textlength(trial, font=font) <= max_width or not cur:
            cur.append(w)
        else:
            lines.append(" ".join(cur))
            cur = [w]
    if cur:
        lines.append(" ".join(cur))
    return lines


def encode_prores(frames_dir: Path, out_path: Path, fps: float, ffmpeg_bin: str) -> None:
    out_path.parent.mkdir(parents=True, exist_ok=True)
    cmd = [
        ffmpeg_bin, "-y",
        "-framerate", str(fps),
        "-i", str(frames_dir / "f%05d.png"),
        "-c:v", "prores_ks", "-profile:v", "4",
        "-pix_fmt", "yuva444p10le",
        "-an",
        str(out_path),
    ]
    subprocess.run(cmd, check=True, capture_output=True)


def main() -> int:
    p = argparse.ArgumentParser()
    p.add_argument("--project", required=True, help="Path to project folder")
    p.add_argument("--beat-id", required=True, help="ID of the beat to render")
    p.add_argument("--keep-frames", action="store_true", help="Keep PNG frames after encoding")
    args = p.parse_args()

    project_dir = Path(args.project).resolve()
    if not project_dir.exists():
        sys.exit(f"Project not found: {project_dir}")

    project = json.loads((project_dir / "project.json").read_text(encoding="utf-8"))
    beats_plan = json.loads((project_dir / "beats_plan.json").read_text(encoding="utf-8"))

    beat = next((b for b in beats_plan["beats"] if b["id"] == args.beat_id), None)
    if not beat:
        sys.exit(f"Beat id not found: {args.beat_id}")

    media = project["media"]
    fps = float(media["fps"])

    frames_dir = project_dir / "cache" / "fallback" / args.beat_id
    if frames_dir.exists():
        shutil.rmtree(frames_dir)

    print(f"Rendering {args.beat_id} (Pillow fallback, {beat.get('duration', 3.0)}s)...")
    n = render_frames(beat, media, fps, frames_dir)
    print(f"  {n} frames written to {frames_dir}")

    env_report = load_env_report()
    out_path = project_dir / "overlays" / f"{args.beat_id}.mov"
    print(f"  Encoding ProRes 4444 -> {out_path}")
    encode_prores(frames_dir, out_path, fps, env_report["ffmpeg_bin"])

    if not args.keep_frames:
        shutil.rmtree(frames_dir, ignore_errors=True)

    print(f"  Done. Remember to log the fallback in project.json.events.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
