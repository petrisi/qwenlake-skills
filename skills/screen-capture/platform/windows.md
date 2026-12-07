## Windows: where captures work

Only in an interactive desktop session. Over SSH, as a service or from a scheduled task that isn't
set to run in the user's session, capturing fails with "The handle is invalid". Python is `python`
on Windows (not `python3`) for the checks in section 4.

## Windows: screenshots (PowerShell, .NET)

Whole screen (all monitors). The process is made DPI-aware first, otherwise scaled displays (125 %,
150 %) give a cropped or blurry image (not verified here: the test machine ran at 100 %). The
artifacts folder may not exist yet:

```powershell
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -Namespace Win32 -Name Dpi -MemberDefinition '[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();'
[Win32.Dpi]::SetProcessDPIAware() | Out-Null
$dir = $env:QWENLAKE_ARTIFACTS ?? $env:TEMP; New-Item -ItemType Directory -Force $dir | Out-Null
$b = [System.Windows.Forms.SystemInformation]::VirtualScreen      # all monitors; PrimaryScreen.Bounds for one
$bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($b.Left, $b.Top, 0, 0, $bmp.Size)
$out = Join-Path $dir 'screen.png'
$bmp.Save($out, [System.Drawing.Imaging.ImageFormat]::Png); $g.Dispose(); $bmp.Dispose()
"[artifact] $out"
```

A region: pass its left/top and a smaller bitmap size to `CopyFromScreen`.

One window: `PrintWindow` with `PW_RENDERFULLCONTENT` (2) draws the window itself, even when other
windows cover it; copying its rectangle from the screen would include whatever lies on top. The
window rectangle includes an invisible resize border (black strips in the capture): crop to the
visible frame (`DWMWA_EXTENDED_FRAME_BOUNDS`) as below. A minimized window only gives a 160×28
stub: restore it first.

```powershell
$title = 'Capture Test'                       # part of the window title
Add-Type -AssemblyName System.Drawing
Add-Type -Namespace Win32 -Name Win -MemberDefinition '[DllImport("user32.dll")] public static extern bool SetProcessDPIAware(); [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r); [DllImport("dwmapi.dll")] public static extern int DwmGetWindowAttribute(IntPtr h, int a, out RECT r, int n); [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint f); public struct RECT { public int L, T, R, B; }'
[Win32.Win]::SetProcessDPIAware() | Out-Null
$h = (Get-Process | Where-Object MainWindowTitle -like "*$title*" | Select-Object -First 1).MainWindowHandle
$r = New-Object Win32.Win+RECT; [Win32.Win]::GetWindowRect($h, [ref]$r) | Out-Null
$v = New-Object Win32.Win+RECT; [Win32.Win]::DwmGetWindowAttribute($h, 9, [ref]$v, 16) | Out-Null   # visible frame
$bmp = New-Object System.Drawing.Bitmap ($r.R - $r.L), ($r.B - $r.T)
$g = [System.Drawing.Graphics]::FromImage($bmp); $hdc = $g.GetHdc()
[Win32.Win]::PrintWindow($h, $hdc, 2) | Out-Null; $g.ReleaseHdc($hdc); $g.Dispose()
$shot = $bmp.Clone((New-Object System.Drawing.Rectangle ($v.L - $r.L), ($v.T - $r.T), ($v.R - $v.L), ($v.B - $v.T)), $bmp.PixelFormat); $bmp.Dispose()
$dir = $env:QWENLAKE_ARTIFACTS ?? $env:TEMP; New-Item -ItemType Directory -Force $dir | Out-Null
$out = Join-Path $dir 'window.png'; $shot.Save($out, [System.Drawing.Imaging.ImageFormat]::Png); $shot.Dispose()
"[artifact] $out"
```

Interactive: `Win+Shift+S` (Snipping Tool; `start ms-screenclip:`), `Win+PrtScn` saves to
Pictures\Screenshots.

## Windows: recordings (FFmpeg)

`winget install Gyan.FFmpeg`. Screens and windows often have an odd width or height, which H.264
refuses ("height not divisible by 2"): keep the crop filter below.

```powershell
$dir = $env:QWENLAKE_ARTIFACTS ?? $env:TEMP; New-Item -ItemType Directory -Force $dir | Out-Null
ffmpeg -nostdin -y -v error -f gdigrab -framerate 30 -i desktop -t 5 -vf "crop=trunc(iw/2)*2:trunc(ih/2)*2" -c:v libx264 -preset veryfast -pix_fmt yuv420p "$dir\clip.mp4"
ffmpeg -nostdin -y -v error -f gdigrab -framerate 30 -i title="Capture Test" -t 3 -vf "crop=trunc(iw/2)*2:trunc(ih/2)*2" -c:v libx264 -pix_fmt yuv420p "$dir\window.mp4"
ffmpeg -nostdin -y -v error -filter_complex "ddagrab=0,hwdownload,format=bgra,crop=trunc(iw/2)*2:trunc(ih/2)*2" -t 3 -c:v libx264 -pix_fmt yuv420p "$dir\dda.mp4"
```

- `gdigrab -i title=…` needs the exact window title and records that window's own content, even
  when another window covers it. `ddagrab` (Desktop Duplication) is faster on real GPUs.
- **Always give `-t`.** A background recording can't be stopped with Ctrl+C, and a killed FFmpeg
  (`Stop-Process`) leaves an unplayable or empty file: measured with MP4, MKV and fragmented MP4
  alike (a mostly still screen gives so little data that it is all still buffered).
- Large screens record slowly in VMs and without a GPU (3810×1511 at 15 fps ran at about half
  speed): record a window or a region (`-offset_x`, `-offset_y`, `-video_size` before `-i`), or
  lower the frame rate.
- Audio: the microphone through DirectShow, e.g. add `-f dshow -i audio="Microphone (High Definition Audio Device)"`
  after the video input (names: `ffmpeg -list_devices true -f dshow -i dummy`). Only on the
  user's explicit request. System audio needs a capture device such as "Stereo Mix" (disabled by
  default) or a virtual loopback driver; ask the user first.

Interactive alternatives: Snipping Tool's recorder, Xbox Game Bar (`Win+Alt+R`).

## Windows: web pages

`msedge` is not on PATH in PowerShell (only Start-Process finds it): call it by its path. Edge
prints harmless `ERROR:` log lines; check for the file ("… bytes written to file").

**Always pass one reused `--user-data-dir`.** Without it every headless run starts a new profile,
and each new profile costs a failed Windows logon (Chromium tests the account for a blank
password): ten screenshots within 10 minutes locked the account under the default lockout policy,
which also blocks SSH. With the folder below, only its first use costs one.

```powershell
$dir = $env:QWENLAKE_ARTIFACTS ?? $env:TEMP; New-Item -ItemType Directory -Force $dir | Out-Null
& "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe" --headless --hide-scrollbars --window-size=1280,800 "--user-data-dir=$env:LOCALAPPDATA\qwenlake\edge-headless" "--screenshot=$dir\page.png" https://example.org/
```
