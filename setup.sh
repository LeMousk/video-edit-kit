#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

echo ""
echo "== Preparing folders =="
mkdir -p input output/compositions projects styles brand/logo skills

if [ ! -f ".env" ] && [ -f ".env.example" ]; then
  cp .env.example .env
  echo "Created blank .env from .env.example"
fi

echo ""
echo "== Checking local tools =="
command -v ffmpeg >/dev/null || { echo "ffmpeg not found"; exit 1; }
command -v ffprobe >/dev/null || { echo "ffprobe not found"; exit 1; }
FFMPEG_BIN="$(command -v ffmpeg)"
FFPROBE_BIN="$(command -v ffprobe)"
echo "ffmpeg:  $FFMPEG_BIN"
echo "ffprobe: $FFPROBE_BIN"

echo ""
echo "== Testing ProRes 4444 alpha =="
TMP_DIR="${TMPDIR:-/tmp}"
ALPHA_TEST="$TMP_DIR/video_editor_alpha_test.mov"
"$FFMPEG_BIN" -f lavfi -i color=black:s=64x64:d=1 \
  -vf "format=yuva444p12le" \
  -c:v prores_ks -profile:v 4 \
  "$ALPHA_TEST" -y >/dev/null 2>&1
PIX_FMT="$("$FFPROBE_BIN" -v quiet -select_streams v:0 -show_entries stream=pix_fmt -of csv=p=0 "$ALPHA_TEST" || true)"
rm -f "$ALPHA_TEST"
case "$PIX_FMT" in
  yuva*) echo "alpha ok: $PIX_FMT" ;;
  *) echo "ProRes alpha test failed: $PIX_FMT"; exit 1 ;;
esac

if [ "${1:-}" = "--skip-install" ]; then
  echo "Skipping dependency installation."
  exit 0
fi

command -v git >/dev/null || { echo "git not found"; exit 1; }

echo ""
echo "== Installing third-party skills =="
if [ ! -d "skills/video-use" ]; then
  git clone https://github.com/browser-use/video-use skills/video-use
fi
if [ ! -d "skills/hyperframes" ]; then
  git clone https://github.com/heygen-com/hyperframes skills/hyperframes
fi

if command -v bun >/dev/null; then
  (cd skills/hyperframes && bun install)
elif command -v npm >/dev/null; then
  (cd skills/hyperframes && npm install)
else
  echo "Node/Bun not found. Install Node 22+ and Bun before using HyperFrames."
fi

# Apply hono SSR fix to HyperFrames Studio (avoids infinite load in Vite SSR).
VITE_CONFIG="skills/hyperframes/packages/studio/vite.config.ts"
if [ -f "$VITE_CONFIG" ] && ! grep -q "external.*hono" "$VITE_CONFIG"; then
  echo "== Applying hono/Vite SSR fix =="
  perl -0pi -e "s/plugins:\s*\[/ssr: { external: ['hono'] },\n    plugins: [/" "$VITE_CONFIG" \
    || echo "  (could not patch vite.config.ts automatically; add ssr.external=['hono'] by hand)"
fi

if command -v python3 >/dev/null && [ -f "skills/video-use/requirements.txt" ]; then
  python3 -m pip install -r skills/video-use/requirements.txt
elif command -v python >/dev/null && [ -f "skills/video-use/requirements.txt" ]; then
  python -m pip install -r skills/video-use/requirements.txt
else
  echo "Python not found or VideoUse requirements missing."
fi

echo ""
echo "== Done =="
echo "Open this folder in Codex/Claude. First conversation should configure user preferences."
