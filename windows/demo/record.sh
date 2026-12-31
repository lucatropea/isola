#!/bin/bash
# Records the README clips on Linux: bash windows/demo/record.sh
# Needs: npm ci in windows/app, plus xvfb, picom, feh, xsetroot (x11-xserver-utils), xdotool, ffmpeg, gifsicle and python3 with Pillow.
set -euo pipefail
cd "$(dirname "$0")"
media="$(cd ../../docs/media && pwd)"
export DEMO_SCALE=1.5 DEMO_OUT
DEMO_OUT="$(mktemp -d)"
trap 'rm -rf "$DEMO_OUT"' EXIT

electron=../app/node_modules/electron/dist/electron
xvfb-run -a -s "-screen 0 1920x1200x24" bash -c "
  picom --backend xrender --config /dev/null >/dev/null 2>&1 &
  sleep 1
  '$electron' --no-sandbox --disable-gpu --enable-transparent-visuals --force-device-scale-factor=$DEMO_SCALE record.js
"

gif() { # clip, crop (w:h:x:y in screen pixels), width, colors
  [ -f "$DEMO_OUT/$1.mkv" ] || return 0
  ffmpeg -y -loglevel error -i "$DEMO_OUT/$1.mkv" -vf "trim=start=0.5,setpts=PTS-STARTPTS,crop=$2,fps=20,scale=$3:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=$4:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle" "$DEMO_OUT/$1.gif"
  gifsicle -O3 --lossy=35 "$DEMO_OUT/$1.gif" -o "$media/$1.gif"
  ls -l "$media/$1.gif"
}
gif music 1200:510:360:0 840 200
gif ask 1000:640:560:210 760 160
gif capture 1440:900:240:300 840 200
gif teleprompter 1200:510:360:0 840 160
gif widgets 1200:510:360:0 840 200
gif move 1920:560:0:0 900 160
if [ -f "$DEMO_OUT/editor.png" ]; then cp "$DEMO_OUT/editor.png" "$media/editor.png"; fi
[ -n "${KEEP_CLIPS:-}" ] && cp "$DEMO_OUT"/*.mkv "$KEEP_CLIPS"/ || true
