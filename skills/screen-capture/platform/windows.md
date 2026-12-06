## Windows (not yet verified on a Windows machine)

Screenshot of the primary screen with PowerShell and .NET. Make the process DPI-aware first,
otherwise scaled displays (125%, 150%) give a cropped or blurry image:

```powershell
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -Namespace Win32 -Name Dpi -MemberDefinition '[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();'
[Win32.Dpi]::SetProcessDPIAware() | Out-Null
$b = [System.Windows.Forms.SystemInformation]::VirtualScreen      # all monitors; PrimaryScreen.Bounds for one
$bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($b.Left, $b.Top, 0, 0, $bmp.Size)
$out = Join-Path ($env:QWENLAKE_ARTIFACTS ?? $env:TEMP) 'screen.png'
$bmp.Save($out, [System.Drawing.Imaging.ImageFormat]::Png); $g.Dispose(); $bmp.Dispose()
"[artifact] $out"
```

- A region: pass its left/top and a smaller bitmap size to `CopyFromScreen`.
- One window: get its rectangle with `GetWindowRect` (user32, via `Add-Type`) from the process's
  `MainWindowHandle`, then capture that region. The window must be visible and not minimized.
- Runs only in an interactive desktop session; over SSH or as a service there is no screen
  (black or failed capture).
- Interactive: `Win+Shift+S` (Snipping Tool; `start ms-screenclip:`), `Win+PrtScn` saves to
  Pictures\Screenshots.

Recording with FFmpeg (`winget install Gyan.FFmpeg`):

```powershell
ffmpeg -f gdigrab -framerate 30 -i desktop -t 10 -c:v libx264 -preset veryfast -pix_fmt yuv420p clip.mp4
ffmpeg -f gdigrab -framerate 30 -i title="Untitled - Notepad" -t 10 -c:v libx264 -pix_fmt yuv420p window.mp4
# Desktop Duplication (faster, GPU): ffmpeg -filter_complex "ddagrab=0,hwdownload,format=bgra" -t 10 -c:v libx264 -pix_fmt yuv420p clip.mp4
```

Audio: the microphone through DirectShow, e.g. add `-f dshow -i audio="Microphone (Realtek Audio)"`
before the output options (list device names with `ffmpeg -list_devices true -f dshow -i dummy`).
System audio (what is playing) needs a capture device such as "Stereo Mix" (disabled by default;
enable it in Sound settings → Recording) or a virtual loopback driver; ask the user first.

Stop early with `q` in the FFmpeg console, or prefer `-t <seconds>`; a killed FFmpeg leaves a
broken MP4. Interactive alternative: Snipping Tool's recorder, Xbox Game Bar (`Win+Alt+R`).
Web pages: `msedge --headless --screenshot=C:\path\page.png --window-size=1280,800 https://example.org/`.
