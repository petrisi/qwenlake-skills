## Linux: GNOME on Wayland (portal helper)

GNOME 49+ blocks every direct capture tool (`gnome-screenshot` included). The only scriptable
route is xdg-desktop-portal, wrapped by the bundled helper (`scripts/portal-capture.py` in this
skill's folder; needs `python3-gi`, preinstalled on GNOME):

```sh
H=<skill dir>/scripts/portal-capture.py
python3 "$H" screenshot -o "$QWENLAKE_ARTIFACTS/screen.png"          # whole screen, usually no dialog
python3 "$H" screenshot --interactive -o shot.png                    # GNOME's own picker (region/window/screen)
python3 "$H" screenshot --via-screencast -o shot.png                 # if the Screenshot portal is refused
python3 "$H" window-shot -o "$QWENLAKE_ARTIFACTS/window.png"         # one window (picker, see below)
python3 "$H" record -o "$QWENLAKE_ARTIFACTS/clip.mp4" --seconds 10   # screen; --window, --no-cursor, --fps 15
python3 "$H" record -o clip.webm --seconds 10 --audio system         # + what is playing (mic: --audio mic)
```

Outputs: `.mp4` (H.264, AAC audio), `.webm` (VP8, Opus), `.mkv` (H.264, Opus). Exit codes: 0 ok,
1 cancelled or denied, 2 error. `--timeout N` (default 120 s) is how long to wait for the user in a
dialog. `PORTAL_CAPTURE_DEBUG=1` prints what the portal returns (use it when something is refused).
Stop an open-ended recording (no `--seconds`) with `kill -INT <pid>` or `kill <pid>`; the file is
finalized.

How GNOME behaves (tested on GNOME 50, xdg-desktop-portal 1.21):

- **Screenshots** of the whole screen normally work without a dialog when requested from the
  user's terminal. If GNOME refuses, the helper falls back to a frame from screen casting.
- **Picking a screen or window** for `record`, `window-shot` and the fallback shows GNOME's picker.
  Tell the user in advance: *"a GNOME dialog will ask which window to share: pick X and tick
  'Remember this selection'."* The first two captures may each show the picker; after that the
  choice is reused silently until the window closes. Use `--reselect` to choose again.
- The helper registers the app ID `io.github.petrisi.qwenlake` (it creates a hidden
  `~/.local/share/applications/io.github.petrisi.qwenlake.desktop` once) so GNOME can remember
  choices. Permissions then appear in **Settings → Apps → qwenlake**, where the user can revoke them.
- A **denied** permission stays denied: the helper exits 1. Ask the user to allow it in Settings →
  Apps, or use `--interactive`.
- Window streams arrive at higher resolution than the screen with fractional scaling (e.g.
  3072×1728 at 125%): downscale before looking.
- `window-shot` and `--via-screencast` take about 0.5 s; the first call in a session can take a
  few seconds (portal and stream setup). They wait up to 10 s for the first frame: a minimized or
  hidden window may send none (error "no frame captured"). `PORTAL_CAPTURE_DEBUG=1` shows where
  the time goes.
- If a command waits with no output, a picker or permission dialog is probably open on screen:
  tell the user what to choose. A remembered window is forgotten when it closes, so the picker
  returns for a new window.
- Multiple monitors: untested. `record` and `--via-screencast` capture the monitor chosen in the
  picker; what the Screenshot portal returns with several monitors (all or one) is not verified.
- There is no way to get window positions on Wayland, so "capture window X without asking" is
  only possible with a remembered choice, or by running the app on a headless display.
- Recording needs GStreamer `pipewiresrc` and an encoder: Debian/Ubuntu
  `gstreamer1.0-pipewire gstreamer1.0-plugins-ugly` (x264, MP4) or `-plugins-good` (VP8, WebM);
  Fedora `pipewire-gstreamer gstreamer1-plugins-ugly-free`. Audio (`--audio`) uses `pulsesrc`
  (Debian/Ubuntu `gstreamer1.0-pulseaudio`; AAC for MP4 from `gstreamer1.0-libav`, otherwise Opus)
  through PipeWire's PulseAudio layer: `system` is the default output's monitor (`@DEFAULT_MONITOR@`),
  `mic` the default input.
- Desktops often lack ffmpeg but always have GStreamer where recording works. Review a recording
  without ffmpeg (one frame per second, 1280×720; then `read` the frames):
  `gst-launch-1.0 -q filesrc location=clip.mp4 ! decodebin ! videoconvert ! videorate ! video/x-raw,framerate=1/1 ! videoscale ! video/x-raw,width=1280,height=720 ! pngenc ! multifilesink location=frame-%03d.png`
  Duration: `gst-discoverer-1.0 clip.mp4 | grep Duration`.
- Interactive alternative for the user: Print Screen opens GNOME's screenshot UI (also screen
  recording); files go to `~/Pictures/Screenshots` and `~/Videos/Screencasts`.

## Linux: KDE Plasma on Wayland

```sh
spectacle -b -n -f -o screen.png     # -b background, -n no notification; -f full screen
spectacle -b -n -a -o window.png     # active window
spectacle -b -n -m -o monitor.png    # current monitor
spectacle -b -n -r -o region.png     # user drags a region
```

The portal helper also works on KDE (xdg-desktop-portal-kde), including `record --audio`. KDE may
ask once to allow screenshots for the calling app.

## Linux: wlroots compositors (Sway, Hyprland, river, labwc)

```sh
grim screen.png                                   # all outputs
grim -o HDMI-A-1 monitor.png                      # one output (names: swaymsg -t get_outputs / hyprctl monitors)
grim -g "$(slurp)" region.png                     # user drags a region
# one window, geometry from the compositor:
grim -g "$(swaymsg -t get_tree | jq -r '.. | select(.focused?) | .rect | "\(.x),\(.y) \(.width)x\(.height)"')" window.png
grim -g "$(hyprctl -j activewindow | jq -r '"\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"')" window.png
wf-recorder -f clip.mp4 -c libx264 -p preset=veryfast        # Ctrl+C / kill -INT to stop
wf-recorder -g "$(slurp)" -f region.mp4                      # region; -a for default audio source
```

Packages: `grim slurp wf-recorder jq`. On wlroots desktops the portal backend is
`xdg-desktop-portal-wlr` if a portal is needed.

## Linux: X11 sessions

```sh
maim screen.png                                   # whole screen
maim -i "$(xdotool getactivewindow)" window.png   # active window (includes border)
maim -i "$(xdotool search --name 'Title' | head -1)" window.png
maim -g 800x400+100+50 region.png                 # WxH+X+Y
maim -s region.png                                # user selects
import -window root screen.png                    # ImageMagick alternative
scrot -o screen.png                               # another alternative
ffmpeg -f x11grab -video_size 1920x1080 -framerate 30 -i "$DISPLAY" -t 10 \
  -vf "crop=trunc(iw/2)*2:trunc(ih/2)*2" -c:v libx264 -preset veryfast -pix_fmt yuv420p clip.mp4
# region: -video_size 801x601 -i "$DISPLAY+100,50" (the crop keeps odd sizes encodable); audio: add -f pulse -i default
```

Packages: `maim xdotool imagemagick scrot ffmpeg`. Screen size: `xdpyinfo | grep dimensions`.

## Linux: headless test displays

Use these to capture an app without touching the user's desktop (CI, containers, SSH sessions).

```sh
# X11: virtual framebuffer
Xvfb :99 -screen 0 1280x800x24 -nolisten tcp & export DISPLAY=:99
my-app &  sleep 2
maim "$QWENLAKE_ARTIFACTS/app.png"
# or simply: xvfb-run -a -s "-screen 0 1280x800x24" sh -c 'my-app & sleep 2; maim app.png'

# Wayland: headless Sway (no GPU needed)
export XDG_RUNTIME_DIR=$(mktemp -d)
printf 'output HEADLESS-1 resolution 1280x800\nexec my-app\n' > /tmp/sway.conf
WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=pixman sway -c /tmp/sway.conf &
sleep 2; export WAYLAND_DISPLAY=wayland-1   # check: ls "$XDG_RUNTIME_DIR"
grim "$QWENLAKE_ARTIFACTS/app.png"
```

Packages: Debian/Ubuntu `xvfb` (provides `xvfb-run`); `sway grim`. Wait until the window exists
(`xdotool search --sync --name Title`, or poll `swaymsg -t get_tree`) instead of fixed sleeps when
timing matters. Stop the display afterwards (`kill %1` or the PID).

## Linux: installing tools

Install only what the detected environment needs, and ask before installing.

| Family | Install |
|---|---|
| Debian, Ubuntu | `sudo apt install maim xdotool imagemagick ffmpeg` (X11) · `grim slurp wf-recorder` (wlroots) · `xvfb` |
| Fedora | `sudo dnf install maim xdotool ImageMagick ffmpeg-free grim slurp wf-recorder xorg-x11-server-Xvfb` |
| Arch | `sudo pacman -S maim xdotool imagemagick ffmpeg grim slurp wf-recorder xorg-server-xvfb` |

ffmpeg alone (for converting and trimming recordings): `sudo apt install ffmpeg` /
`sudo dnf install ffmpeg-free` / `sudo pacman -S ffmpeg`.
