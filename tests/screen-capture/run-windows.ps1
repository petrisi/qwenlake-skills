# Windows check of the screen-capture skill. Must run in an interactive desktop session: over SSH use
#   & tests/run-in-session.ps1 -Script tests/screen-capture/run-windows.ps1 -Arguments '-Out <folder>'
# Needs ffmpeg (winget Gyan.FFmpeg), ImageMagick, Python with Pillow, Microsoft Edge, internet access
# (example.org). Opens its own test windows ("Capture Test" red, "Capture Cover" blue on top) and
# closes them. Each ```powershell block of platform/windows.md runs verbatim in a new pwsh, as
# qwenlake's shell runs commands. Exit 0 = all passed.
param([string]$Out = (Join-Path ([IO.Path]::GetTempPath()) "screenskill-$PID"))
$ErrorActionPreference = 'Stop'
$skill = (Join-Path $PSScriptRoot '..\..\skills\screen-capture' | Resolve-Path).Path
New-Item -ItemType Directory -Force $Out | Out-Null; Set-Location $Out
$art = Join-Path $Out 'artifacts'
$script:results = @()
function Record([string]$name, [bool]$ok, [string]$detail = '') {
    $script:results += $ok
    if ($detail.Length -gt 400) { $detail = $detail.Substring($detail.Length - 400) }
    Write-Output ("  {0}  {1}{2}" -f ($(if ($ok) { 'ok  ' } else { 'FAIL' })), $name, $(if ($ok) { '' } else { "  — $detail" }))
}
function Info($s) { Write-Output "  info  $s" }
function Stats($p) { if (Test-Path $p) { (magick $p -format '%w %h %[fx:standard_deviation] %[fx:mean.r] %[fx:mean.g] %[fx:mean.b]' info: 2>$null) -split ' ' } else { @(0, 0, 0, 0, 0, 0) } }
function Dur($p) { if (Test-Path $p) { [double](ffprobe -v error -show_entries format=duration -of csv=p=0 $p 2>$null) } else { 0 } }
function Frame($video, $png) { ffmpeg -hide_banner -v error -y -ss 1 -i $video -frames:v 1 -update 1 $png 2>$null }

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type @'
using System; using System.Runtime.InteropServices;
public static class U {
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
}
'@
[U]::SetProcessDPIAware() | Out-Null
function TestWindow($title, $colour, $x, $y, $w, $h, [switch]$Top) {
    $code = "Add-Type -AssemblyName System.Windows.Forms, System.Drawing; `$f = New-Object System.Windows.Forms.Form; `$f.Text = '$title'; `$f.BackColor = [System.Drawing.Color]::$colour; `$f.StartPosition = 'Manual'; `$f.Location = New-Object System.Drawing.Point $x, $y; `$f.Size = New-Object System.Drawing.Size $w, $h; `$f.TopMost = `$$([bool]$Top); [System.Windows.Forms.Application]::Run(`$f)"
    $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($code))
    $p = Start-Process pwsh -ArgumentList '-NoProfile', '-WindowStyle', 'Hidden', '-EncodedCommand', $enc -PassThru
    # pwsh started from a task can take 10+ s to show the form: wait for the window by its title.
    for ($n = 0; $n -lt 150; $n++) { $w = Get-Process -Id $p.Id -ErrorAction Ignore; if ($w.MainWindowTitle -eq $title) { break }; Start-Sleep -Milliseconds 200 }
    if ($w.MainWindowTitle -ne $title) { throw "test window '$title' did not appear" }
    $w
}
Write-Output "== session: user=$env:USERNAME session=$((Get-Process -Id $PID).SessionId) screen=$([System.Windows.Forms.SystemInformation]::VirtualScreen)"
function CloseTestWindows { Get-Process | Where-Object MainWindowTitle -in 'Capture Test', 'Capture Cover' | Stop-Process -ErrorAction Ignore }
CloseTestWindows    # leftovers of an interrupted run would be found by title
$target = TestWindow 'Capture Test' Red 200 200 641 401
$cover = TestWindow 'Capture Cover' Blue 500 300 600 400 -Top
Start-Sleep 1

Write-Output '== platform/windows.md blocks (verbatim, each in a new pwsh)'
$blocks = [regex]::Matches((Get-Content (Join-Path $skill 'platform\windows.md') -Raw), '```powershell\r?\n(.*?)```', 'Singleline')
$i = 0
foreach ($b in $blocks) {
    $i++
    $env:QWENLAKE_ARTIFACTS = $art
    $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($b.Groups[1].Value))
    $o = pwsh -NoProfile -NonInteractive -EncodedCommand $enc 2>&1 | Out-String; $code = $LASTEXITCODE
    Record "windows.md block $i runs verbatim" ($code -eq 0 -and $o -cnotmatch 'Exception|error:|Error opening') "exit $code $o"     # Edge's ERROR: log lines are noise
}
Record 'windows.md has PowerShell blocks' ($blocks.Count -ge 4)
$vs = [System.Windows.Forms.SystemInformation]::VirtualScreen
$s = Stats "$art\screen.png"
Record "screen.png $($s[0])x$($s[1]) = virtual screen, not blank (sd $($s[2]))" ([int]$s[0] -eq $vs.Width -and [int]$s[1] -eq $vs.Height -and [double]$s[2] -gt 0.02)
$s = Stats "$art\window.png"
Record "window.png: the covered red window itself (r=$($s[3]) b=$($s[5]))" ([double]$s[3] -gt 0.5 -and [double]$s[5] -lt 0.2)
$border = foreach ($g in 'East', 'South') { magick "$art\window.png" -gravity $g -crop "$(if ($g -eq 'East') { '3x100%' } else { '100%x3' })+0+0" -format '%[fx:mean]' info: }
Record "window.png has no black border strips (right/bottom mean $($border -join ' / '))" (-not ($border | Where-Object { [double]$_ -lt 0.15 }))
Record ("clip.mp4 {0:n1} s (asked 5), window.mp4 {1:n1} s, dda.mp4 {2:n1} s (asked 3)" -f (Dur "$art\clip.mp4"), (Dur "$art\window.mp4"), (Dur "$art\dda.mp4")) ((Dur "$art\clip.mp4") -gt 4.5 -and (Dur "$art\window.mp4") -gt 2.5 -and (Dur "$art\dda.mp4") -gt 2.5)
Frame "$art\window.mp4" win-frame.png; $s = Stats win-frame.png
Record "gdigrab title= records the window's own content, not the cover (r=$($s[3]) b=$($s[5]))" ([double]$s[3] -gt 0.5 -and [double]$s[5] -lt 0.2)
$s = Stats "$art\page.png"
Record "page.png $($s[0])x$($s[1]), not blank (sd $($s[2]))" ([int]$s[0] -eq 1280 -and [int]$s[1] -eq 800 -and [double]$s[2] -gt 0.02)

Write-Output '== claims'
$h = $target.MainWindowHandle
$r = New-Object U+RECT; [U]::GetWindowRect($h, [ref]$r) | Out-Null
$bmp = New-Object System.Drawing.Bitmap ($r.R - $r.L), ($r.B - $r.T); $g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($r.L, $r.T, 0, 0, $bmp.Size); $g.Dispose(); $bmp.Save("$Out\win-copy.png"); $bmp.Dispose()
$s = Stats win-copy.png
Record "CopyFromScreen of the window's rectangle includes the cover (b=$($s[5]))" ([double]$s[5] -gt 0.2)
[U]::ShowWindow($h, 6) | Out-Null; for ($n = 0; $n -lt 50 -and -not [U]::IsIconic($h); $n++) { Start-Sleep -Milliseconds 100 }; Start-Sleep 1
$enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes(($blocks[1].Groups[1].Value).Replace("'window.png'", "'window-min.png'")))
$env:QWENLAKE_ARTIFACTS = $art; pwsh -NoProfile -EncodedCommand $enc 2>&1 | Out-Null
$s = Stats "$art\window-min.png"
Record "minimized window gives only a $($s[0])x$($s[1]) stub" ([int]$s[0] -le 200 -and [int]$s[1] -le 60)
[U]::ShowWindow($h, 9) | Out-Null; Start-Sleep 1
$o = ffmpeg -nostdin -y -v error -f gdigrab -framerate 15 -i desktop -t 1 -c:v libx264 -pix_fmt yuv420p odd.mp4 2>&1 | Out-String
Record "without the crop filter an odd-sized screen fails ($($vs.Width)x$($vs.Height): $(($o.Trim() -split "`n" | Select-String 'divisible' | Select-Object -First 1)))" (($vs.Height % 2 -eq 0 -and $vs.Width % 2 -eq 0) -or $o -match 'divisible by 2')
$crop = 'crop=trunc(iw/2)*2:trunc(ih/2)*2'
$p = Start-Process ffmpeg -ArgumentList '-hide_banner', '-v', 'error', '-y', '-f', 'gdigrab', '-framerate', '15', '-i', 'desktop', '-vf', $crop, '-c:v', 'libx264', '-preset', 'veryfast', '-pix_fmt', 'yuv420p', 'killed.mp4' -PassThru -WindowStyle Hidden
Start-Sleep 8; if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }; Start-Sleep 1
Record "a killed recording is unplayable (killed.mp4 duration '$(Dur killed.mp4)')" ((Dur killed.mp4) -eq 0)
$o = ffmpeg -nostdin -y -v error -f gdigrab -framerate 15 -i desktop -f dshow -i 'audio=Microphone (High Definition Audio Device)' -t 2 -vf $crop -c:v libx264 -pix_fmt yuv420p -c:a aac with-mic.mp4 2>&1 | Out-String
$st = (ffprobe -v error -show_entries stream=codec_type -of csv=p=0 with-mic.mp4 2>$null) -join ','
Record "desktop + dshow microphone ($st)" ($st -eq 'video,audio') $o
Record 'msedge is not on PATH in PowerShell' (-not (Get-Command msedge -ErrorAction Ignore))
Record "python3 is not a real command on Windows ($((Get-Command python3 -ErrorAction Ignore).Source))" (-not (Get-Command python3 -ErrorAction Ignore) -or (Get-Command python3).Source -like '*WindowsApps*')
$py = python -c "from PIL import Image; im=Image.open(r'$art\screen.png'); print(im.size, im.convert('RGB').getextrema())" 2>&1
Record "python blank check: $py" ($LASTEXITCODE -eq 0)

CloseTestWindows
$okn = ($script:results | Where-Object { $_ }).Count
Write-Output "checks: $okn ok, $($script:results.Count - $okn) failed   (outputs: $Out)"
exit $(if ($script:results -contains $false) { 1 } else { 0 })
