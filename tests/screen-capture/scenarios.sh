#!/usr/bin/env bash
# Runs inside the test container. Each scenario writes files to /out; check.py validates them.
set -uo pipefail
cd /out
log() { echo "== $*"; }
ok=0; fail=0
run() { local name="$1"; shift; if "$@" >"/out/$name.log" 2>&1; then echo "  ok    $name"; ok=$((ok+1)); else echo "  FAIL  $name (see $name.log)"; fail=$((fail+1)); fi; }

# ------------------------------------------------------------------ X11 (Xvfb)
log "X11: Xvfb :99 1280x800"
Xvfb :99 -screen 0 1280x800x24 -nolisten tcp &>/out/xvfb.log &
export DISPLAY=:99
for _ in $(seq 50); do xdpyinfo >/dev/null 2>&1 && break; sleep 0.1; done
xterm -geometry 60x12+40+40 -fa Monospace -fs 14 -bg white -fg black -title capture-target \
  -e 'echo "HELLO FROM X11"; echo "screen-capture test"; sleep 60' &
for _ in $(seq 50); do xdotool search --name capture-target >/dev/null 2>&1 && break; sleep 0.1; done
sleep 1
run x11-import-root   import -window root x11-import-root.png
run x11-maim-root     maim x11-maim-root.png
run x11-scrot-root    scrot -o x11-scrot-root.png
WID=$(xdotool search --name capture-target | head -1)
run x11-import-window import -window "$WID" x11-import-window.png
run x11-maim-window   maim -i "$WID" x11-maim-window.png
run x11-maim-region   maim -g 400x200+40+40 x11-maim-region.png
run x11-ffmpeg-record ffmpeg -loglevel error -y -f x11grab -video_size 1280x800 -framerate 15 -i :99 -t 2 \
  -vf "crop=trunc(iw/2)*2:trunc(ih/2)*2" -c:v libx264 -preset veryfast -pix_fmt yuv420p x11-record.mp4
run x11-ffmpeg-odd    ffmpeg -loglevel error -y -f x11grab -video_size 801x601 -framerate 15 -i :99+10,10 -t 2 \
  -vf "crop=trunc(iw/2)*2:trunc(ih/2)*2" -c:v libx264 -preset veryfast -pix_fmt yuv420p x11-record-odd.mp4
run x11-ffmpeg-gif    bash -c 'ffmpeg -loglevel error -y -i x11-record.mp4 -vf "fps=10,scale=640:-1:flags=lanczos,split[a][b];[a]palettegen[p];[b][p]paletteuse" x11-record.gif'

# ------------------------------------------------------------------ wlroots (headless Sway)
log "wlroots: headless sway"
export XDG_RUNTIME_DIR=/tmp/xdg; mkdir -p -m 700 "$XDG_RUNTIME_DIR"
cat > /tmp/sway.conf <<'EOF'
output HEADLESS-1 resolution 1280x800 bg #335577 solid_color
default_border normal
exec foot --title=capture-target --override=font=monospace:size=14 sh -c 'echo "HELLO FROM WAYLAND"; sleep 60'
EOF
unset DISPLAY
WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=pixman sway -c /tmp/sway.conf &>/out/sway.log &
for _ in $(seq 100); do ls "$XDG_RUNTIME_DIR"/wayland-* >/dev/null 2>&1 && break; sleep 0.1; done
export WAYLAND_DISPLAY=$(basename "$(ls "$XDG_RUNTIME_DIR"/wayland-* | grep -v lock | head -1)")
export SWAYSOCK=$(ls "$XDG_RUNTIME_DIR"/sway-ipc.* | head -1)
for _ in $(seq 50); do swaymsg -t get_tree 2>/dev/null | grep -q capture-target && break; sleep 0.2; done
sleep 1
run wl-grim-root      grim wl-grim-root.png
GEOM=$(swaymsg -t get_tree | jq -r '.. | select(.name? == "capture-target") | .rect | "\(.x),\(.y) \(.width)x\(.height)"' | head -1)
echo "window geometry: $GEOM" > /out/wl-geometry.txt
run wl-grim-window    grim -g "$GEOM" wl-grim-window.png
run wl-grim-output    grim -o HEADLESS-1 wl-grim-output.png
run wl-wf-recorder    bash -c 'wf-recorder -y -f wl-record.mp4 -c libx264 -p preset=veryfast >/out/wf.log 2>&1 & pid=$!; sleep 3; kill -INT $pid; wait $pid; test -s wl-record.mp4'

# ------------------------------------------------------------------ web page (headless Chromium)
log "web: headless chromium"
cat > /tmp/page.html <<'EOF'
<!doctype html><html><body style="font:32px sans-serif;background:#fffbe6;margin:40px">
<h1>HELLO FROM CHROMIUM</h1><p>screen-capture test page</p></body></html>
EOF
# --no-sandbox only because the test container lacks user namespaces for Chromium's sandbox.
run web-chromium chromium --headless --no-sandbox --disable-gpu --hide-scrollbars \
  --window-size=1024,600 --screenshot=/out/web-chromium.png file:///tmp/page.html

# ------------------------------------------------------------------ post-processing (SKILL.md §4, §5)
log "post-processing"
run post-resize  magick x11-import-root.png -resize '640x640>' post-small.png
run post-crop    magick x11-import-root.png -crop 400x200+40+40 +repage post-crop.png
run post-redact  magick x11-import-root.png -fill black -draw "rectangle 40,40 400,80" post-redact.png
run post-append  magick x11-maim-region.png post-crop.png +append post-side.png
run post-compare bash -c 'magick compare -metric AE x11-import-root.png post-redact.png post-diff.png 2>post-ae.txt; test -s post-diff.png'
run post-frames  ffmpeg -loglevel error -y -i x11-record.mp4 -vf fps=1,scale=640:-2 post-frame-%03d.png
run post-single  ffmpeg -loglevel error -y -ss 1.0 -i x11-record.mp4 -frames:v 1 post-at1s.png
run post-trim    ffmpeg -loglevel error -y -ss 0.5 -to 1.5 -i x11-record.mp4 -c:v libx264 -pix_fmt yuv420p post-trim.mp4
run post-small   ffmpeg -loglevel error -y -i x11-record.mp4 -vf "scale=640:-2,fps=10" -c:v libx264 -crf 28 -preset slow -pix_fmt yuv420p -an post-smaller.mp4
run post-ffprobe bash -c 'd=$(ffprobe -v error -show_entries format=duration -of csv=p=0 post-trim.mp4); echo "$d"; python3 -c "import sys; d=float(sys.argv[1]); sys.exit(0 if 0.8<d<1.3 else 1)" "$d"'

echo "scenarios: $ok ok, $fail failed"
[ "$fail" -eq 0 ]
