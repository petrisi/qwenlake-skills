---
name: screen-capture
description: Take screenshots and screen recordings of the desktop, a window, a screen region or a web page, on the user's real desktop (Wayland GNOME/KDE/wlroots, X11, Windows) or on headless test displays (Xvfb, headless Sway); convert recordings to MP4/WebM/GIF and check captures visually. Use for bug reports, visual checks, documentation images and demo clips. Not for terminal-UI (TUI) capture or recording, or automated UI test flows (see ui-testing), editing or organizing existing images (image-processing, photo-organization), or generating images (image-generation).
compatibility: Linux (Wayland or X11) and Windows. GNOME on Wayland needs xdg-desktop-portal and python3-gi (preinstalled on GNOME desktops); recording there also needs GStreamer with pipewiresrc.
metadata:
  platforms: linux, windows
  verified-linux: "2026-12-06"
  verified-windows: "2026-12-07"
  tags: screenshot, screen capture, screen recording, screencast, record screen, capture window, grab screen, wayland, x11, gnome, kde, sway, grim, portal, xvfb, headless display, gif, mp4, video clip, bug report, visual check
  sources: "xdg-desktop-portal docs (Screenshot, ScreenCast, host Registry), GNOME 50 behaviour tested 2026-12-06; grim, wf-recorder, maim, ImageMagick, FFmpeg, Chromium headless docs (checked 2026-12-06). Windows 11 23H2 desktop session, PowerShell 7.7, ffmpeg 9.1, Edge 158: tested 2026-12-07 (100 % display scaling only)"
---

# Screen capture

## 1. Decide what to capture

| Need | Best approach |
|---|---|
| What an app looks like for a check or bug report | capture **only that window**, or run the app on a **headless test display** |
| The user's whole desktop | ask first (privacy), then capture the screen |
| A web page (rendering, layout) | headless browser screenshot (section 6), not the desktop |
| A short demo or bug clip | screen or window **recording** (section 5) |
| A terminal UI | not this skill: use ui-testing (tmux capture, VHS) |

## 2. Privacy and consent

The real desktop can show mail, chats, passwords and other windows. Before capturing the user's
screen: say what you will capture and why, prefer a single window or a test display, and offer
to crop or redact (section 4). Never upload or share captures unless the user asks. Save captures
to the session artifacts folder (`$QWENLAKE_ARTIFACTS` when set; otherwise a temp folder), not into
the user's Pictures folder, and print `[artifact] <path>` so the user sees the image.

**Sandboxed tools** (snap, Flatpak; e.g. Ubuntu's Chromium and Firefox are snaps) cannot write to
hidden folders such as `~/.local/share/...` (the artifacts folder) and have a private `/tmp`.
Let them write to a visible folder in the home directory, then move the file:
`d=$(mktemp -d -p "$HOME" capture-XXXX)` … write to `$d/…` …
`mkdir -p "$QWENLAKE_ARTIFACTS" && mv "$d"/* "$QWENLAKE_ARTIFACTS"/ && rmdir "$d"`.
(The artifacts folder may not exist yet: create it with `mkdir -p` before moving files into it.)
Check with `readlink -f "$(command -v chromium)"` (a `/snap/` path means snap).

## 3. Pick the method for the environment

The system line of the prompt gives the OS and, on Linux, the session type (wayland/x11/none) and
desktop. On Linux, check if unsure: `echo "$XDG_SESSION_TYPE $XDG_CURRENT_DESKTOP $WAYLAND_DISPLAY $DISPLAY"`.

| Environment | Screenshot | Recording |
|---|---|---|
| GNOME on Wayland | portal helper `scripts/portal-capture.py` | same helper (`record`) |
| KDE Plasma on Wayland | `spectacle -b -n` (or the portal helper) | portal helper, or Spectacle's recorder |
| wlroots (Sway, Hyprland, river) | `grim` (+ `slurp` for regions) | `wf-recorder` |
| X11 (any desktop, Xvfb) | `maim` / `import` / `scrot` | `ffmpeg -f x11grab` |
| Headless test display | Xvfb + `maim`, or headless Sway + `grim` | `ffmpeg -f x11grab` / `wf-recorder` |
| Windows | PowerShell .NET capture | `ffmpeg -f gdigrab` / `ddagrab` |
| Web page | headless Chromium / Firefox | browser automation (ui-testing) |

Commands, installation and pitfalls for this OS follow below. Tools like `grim`, `scrot`,
`import` and `gnome-screenshot` do **not** work on GNOME or KDE Wayland sessions: don't try them
there.

## 4. Check and post-process every capture

1. **Check it is real**: the file exists, has the expected size, and is not blank (all one colour
   means a failed capture, e.g. a black frame from a protected or minimized window):
   `python3 -c "from PIL import Image; im=Image.open('shot.png'); print(im.size, im.convert('RGB').getextrema())"`
   — each channel's (min, max) close together means blank. With ImageMagick:
   `magick identify -format '%wx%h %[fx:standard_deviation]\n' shot.png` (near 0 = blank).
2. **Look at it** with `read` before describing it; downscale first if it is large (HiDPI and
   window streams can be 3000+ px wide): ImageMagick `magick in.png -resize '1600x1600>' small.png`
   (ImageMagick 6: `convert`), or without ImageMagick (often not installed on desktops):
   `python3 -c "from PIL import Image; im=Image.open('in.png'); im.thumbnail((1600,1600)); im.save('small.png')"`.
3. **Crop** to what matters: `magick in.png -crop 800x400+120+60 +repage out.png`.
4. **Redact** before sharing: `magick in.png -fill black -draw "rectangle 100,200 600,240" out.png`.
5. **Compare** before/after: `magick before.png after.png +append side-by-side.png`; pixel diff
   with `magick compare -metric AE a.png b.png diff.png` (larger workflows: ui-testing).

## 5. Recordings

- **Container and codec**: MP4 with H.264 and `yuv420p` pixels plays everywhere; WebM (VP8/VP9)
  is the open alternative. Width and height must be even for H.264.
- **Length and size**: keep clips short (5–30 s). 15–30 fps is enough for UI; lower the frame rate
  and scale down to shrink files.
- **Cursor**: include it for demos and bug reports, hide it for clean documentation shots.
- **Audio**: usually not wanted. "System" audio (what is playing) is harmless; the **microphone
  records the room**: only with the user's explicit request. Commands per environment are in the
  platform notes.
- **Stop cleanly**: recorders finalize the file on SIGINT/Ctrl+C or after a duration flag. A killed
  recorder (SIGKILL, a timeout that kills) leaves **nothing usable in any container**: measured after
  4 s, MP4, MKV and fragmented MP4 were all empty or unreadable (the encoder still held everything).
  Give a duration (`-t`, `--seconds`), or run long recordings as a background job and stop them
  with SIGINT (`kill -INT <pid>`), never `kill -9`.
- **Odd sizes**: H.264 needs an even width and height ("width not divisible by 2"); window and region
  sizes are often odd. With ffmpeg add `-vf "crop=trunc(iw/2)*2:trunc(ih/2)*2"` (tested with
  x11grab and gdigrab).
- **Converting** (trim, GIF, smaller MP4 below) needs **ffmpeg**, which many desktops lack; ask the
  user before installing it (packages in the platform notes). Reviewing frames works without it.
- **Review a recording**: you cannot watch video. Extract frames and look at them:
  `ffmpeg -i clip.mp4 -vf fps=1,scale=1280:-2 frame-%03d.png` (one frame per second), or a single
  moment with `ffmpeg -ss 3.5 -i clip.mp4 -frames:v 1 at-3.5s.png`.
- **Trim**: `ffmpeg -ss 2 -to 9 -i in.mp4 -c copy out.mp4` (fast, cuts at keyframes), or re-encode
  for exact cuts: `ffmpeg -ss 2 -to 9 -i in.mp4 -c:v libx264 -pix_fmt yuv420p out.mp4`.
- **GIF** (for issues and chat; keep under ~10 s and ~800 px wide):
  `ffmpeg -i in.mp4 -vf "fps=10,scale=800:-1:flags=lanczos,split[a][b];[a]palettegen[p];[b][p]paletteuse" out.gif`
- **Smaller MP4**: `ffmpeg -i in.mp4 -vf "scale=1280:-2,fps=24" -c:v libx264 -crf 28 -preset slow -pix_fmt yuv420p -an small.mp4`

## 6. Web pages

For how a page renders, use a headless browser instead of the desktop: exact size, no other
windows, repeatable.

```sh
chromium --headless --hide-scrollbars --window-size=1280,800 --screenshot=/path/page.png "https://example.org/"
# google-chrome / chromium-browser / msedge accept the same flags; full-page and element
# screenshots, clicks and waits belong to ui-testing (Playwright).
```

Local files: use a `file:///absolute/path.html` URL. Fonts and emoji depend on what is installed.
Snap or Flatpak browser (Ubuntu's default Chromium): it cannot write into the artifacts folder or
see the host `/tmp`, so write to a visible home folder and move the file (section 2):

```sh
d=$(mktemp -d -p "$HOME" capture-XXXX)
chromium --headless --hide-scrollbars --window-size=1280,800 --screenshot="$d/page.png" "https://example.org/" \
  && mkdir -p "$QWENLAKE_ARTIFACTS" && mv "$d/page.png" "$QWENLAKE_ARTIFACTS/page.png"; rmdir "$d"
test -s "$QWENLAKE_ARTIFACTS/page.png" && echo "saved" || echo "screenshot FAILED"
```

Check the file, not the exit status: Chromium exits 0 even when it cannot write the screenshot.
Snap prints harmless mount-namespace warnings on stderr; success also shows as a "bytes written to
file" line.

## 7. Verification checklist

- The capture shows the intended window/region (looked at with `read`).
- No unrelated private content; cropped or redacted if shared.
- Recordings play: duration and size as expected (`ffprobe -v error -show_entries format=duration -of csv=p=0 clip.mp4`),
  and sampled frames look right.
- Files are in the artifacts folder and reported with `[artifact] <path>`.
