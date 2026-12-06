# Windows check of the image-processing skill: the recipes of SKILL.md and references/, written in
# PowerShell as platform/windows.md tells the agent to, run against generated fixtures and checked.
# The ```powershell blocks of platform/windows.md also run verbatim.
#
# Usage (PowerShell 7): pwsh tests/image-processing/run-windows.ps1 [-Out <folder>] [-Tools <folder>]
# Needs: ImageMagick 7 (winget ImageMagick.ImageMagick), libvips (libvips.libvips), cwebp
# (Google.Libwebp), jpegoptim (TimoKokkonen.Jpegoptim), exiftool (OliverBetz.ExifTool), Python with
# Pillow + pillow-heif (HEIC fixture). pngquant and potrace (official zips) are found under -Tools.
# Exit 0 = all passed.
param(
    [string]$Out = (Join-Path ([IO.Path]::GetTempPath()) "imgskill-$PID"),
    [string]$Tools = (Join-Path $HOME 'qwenlake-test\tools')
)
$ErrorActionPreference = 'Stop'
$skill = Join-Path $PSScriptRoot '..\..\skills\image-processing' | Resolve-Path
if (Test-Path $Tools) {
    $env:Path = ((Get-ChildItem -Recurse $Tools -Filter *.exe | ForEach-Object DirectoryName | Sort-Object -Unique) + $env:Path) -join ';'
}
New-Item -ItemType Directory -Force $Out | Out-Null
$script:results = @()

function Record([string]$name, [bool]$ok, [string]$detail = '') {
    $script:results += $ok
    Write-Host ("  {0}  {1}{2}" -f ($(if ($ok) { 'ok  ' } else { 'FAIL' })), $name, $(if ($ok) { '' } else { "  — $detail" }))
}
# Runs a recipe; passes when it throws nothing and the last native command exited 0.
function Step([string]$name, [scriptblock]$sb, [int[]]$okCodes = @(0)) {
    $global:LASTEXITCODE = 0
    try { $o = & $sb 2>&1 | Out-String; Record $name ($okCodes -contains $LASTEXITCODE) "exit $LASTEXITCODE $($o.Trim())" }
    catch { Record $name $false $_.Exception.Message }
}
function Size($p) {
    if (-not (Test-Path $p)) { return 0, 0 }
    $w, $h = (magick identify -format '%w %h ' $p).Split(' ')[0, 1]; [int]$w, [int]$h
}
function Fmt($p, $f) { if (Test-Path $p) { magick identify -format $f $p } }

function Fixtures($d) {
    New-Item -ItemType Directory -Force $d, "$d\big", "$d\frames" | Out-Null
    Push-Location $d
    try {
        # landscape photo whose EXIF says "rotate 90° CW" (Orientation 6)
        magick -size 1200x800 'gradient:#3366aa-#ffcc66' -fill white -draw 'circle 300,400 300,300' in.jpg
        exiftool -q -overwrite_original -Orientation=6 -n in.jpg
        magick -size 1000x600 plasma:fractal -seed 7 -bordercolor white -border 40 in.png
        magick -size 900x600 plasma:fractal -seed 3 -colorspace CMYK in-cmyk.jpg
        python -c "import sys; from PIL import Image; import pillow_heif; pillow_heif.register_heif_opener(); Image.linear_gradient('L').resize((640,480)).convert('RGB').save(sys.argv[1], quality=70)" in.heic
        magick -size 300x200 'xc:#88cc88' a.png; magick -size 300x200 'xc:#cc8888' b.png
        magick -size 1600x1000 'gradient:#224488-#88aacc' photo.jpg
        magick -size 400x200 xc:none -fill '#ffffff' -draw 'roundrectangle 0,0 399,199 30,30' -fill black -pointsize 60 -annotate +60+130 LOGO logo.png
        magick -size 3000x2000 gradient:green-yellow big\huge1.jpg; magick -size 2400x3600 gradient:navy-pink big\huge2.jpg
        foreach ($i in 1..8) { magick -size 64x64 xc:none -fill '#3a7' -draw "circle 32,32 32,$(4 + $i * 3)" ('frames\walk-{0:d2}.png' -f $i) }
        magick -size 16x16 xc:none -fill '#e33' -draw 'rectangle 4,4 11,11' -fill '#fff' -draw 'point 6,6' sprite.png
        magick -size 300x200 'xc:#996633' tile.png
        magick -size 512x512 xc:white -fill black -draw 'circle 256,256 256,60' icon.png
        Set-Content icon.svg '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><rect width="64" height="64" rx="12" fill="#2a6"/><circle cx="32" cy="32" r="16" fill="#fff"/></svg>'
        magick -size 900x700 'xc:#f4f4f4' -fill '#456' -draw 'rectangle 120,100 780,600' gen.png
        magick -size 800x600 gradient: in.tif; magick -size 4000x3000 gradient:gray20-gray80 huge.tif
        if ($LASTEXITCODE) { throw "fixtures failed ($LASTEXITCODE)" }
    } finally { Pop-Location }
}
function Section($name) { Write-Host "== $name"; $d = Join-Path $Out $name; Fixtures $d; Set-Location $d; $d }

# ---------------------------------------------------------------------------------------------
# platform/windows.md blocks first, verbatim: they include setup (PATH for libvips) the rest needs.
$blocks = [regex]::Matches((Get-Content (Join-Path $skill 'platform\windows.md') -Raw), '```powershell\r?\n(.*?)```', 'Singleline')
$d = Section 'platform/windows.md blocks (verbatim)'
$i = 0
foreach ($b in $blocks) { $i++; Step "windows.md block $i runs verbatim" ([scriptblock]::Create($b.Groups[1].Value)) }
Record 'windows.md has PowerShell blocks' ($blocks.Count -gt 0)

$d = Section 'core (SKILL.md §3)'
Step 'mkdir out' { New-Item -ItemType Directory -Force out | Out-Null }
Step 'fit inside, never enlarge' { magick in.jpg -auto-orient -resize '1600x1600>' -quality 85 out\fit.jpg }
Step 'fill + crop (^ needs no quoting in PowerShell)' { magick in.jpg -auto-orient -resize 512x512^ -gravity center -extent 512x512 out\square.jpg }
Step 'resize 50%' { magick in.png -resize 50% out\half.png }
Step 'crop' { magick in.png -crop 800x400+120+60 +repage out\crop.png }
Step 'trim' { magick in.png -fuzz 8% -trim +repage out\trimmed.png }
Step 'rotate' { magick in.jpg -rotate 90 out\rotated.jpg }
Step 'convert by extension (WebP)' { magick in.png out\in.webp }
Step 'flatten transparency' { magick in.png -background white -alpha remove -alpha off out\flat.jpg }
Step 'CMYK → sRGB' { magick in-cmyk.jpg -colorspace sRGB out\srgb.jpg }
Step 'HEIC → JPEG (built-in decoder)' { magick in.heic -quality 90 out\from-heic.jpg }
Step 'mogrify batch, *.jpg expanded by ImageMagick' { New-Item -ItemType Directory -Force batch | Out-Null; magick mogrify -path batch -auto-orient -resize '1600x1600>' -quality 85 *.jpg }
Step 'ForEach-Object batch (windows.md)' { New-Item -ItemType Directory -Force each | Out-Null; Get-ChildItem *.jpg | ForEach-Object { magick $_.FullName -auto-orient -resize '1600x1600>' "each\$($_.Name)" } }
Step 'vipsthumbnail batch (absolute -o)' { vipsthumbnail (Get-ChildItem big\*.jpg).FullName --size 1600x1600 -o "$PWD\out\%s.jpg[Q=85,strip]" }
$w, $h = Size out\fit.jpg; Record 'auto-orient: EXIF-rotated landscape becomes portrait' ($h -gt $w) "${w}x$h"
Record 'fill + crop gives 512x512' ("$(Size out\square.jpg)" -eq '512 512')
Record 'crop 800x400' ("$(Size out\crop.png)" -eq '800 400')
Record 'trim removed the border' ((Size out\trimmed.png)[0] -lt (Size in.png)[0])
Record 'CMYK → sRGB' ((Fmt out\srgb.jpg '%[colorspace]') -eq 'sRGB')
Record 'HEIC read' ("$(Size out\from-heic.jpg)" -eq '640 480')
Record 'flattened JPEG has no alpha' ((Fmt out\flat.jpg '%A') -in 'False', 'Undefined')
Record 'mogrify wrote batch\, originals untouched' ((Test-Path batch\in.jpg) -and (Test-Path batch\in-cmyk.jpg) -and "$(Size in.jpg)" -eq '1200 800')
Record 'ForEach batch wrote each\' ((Get-ChildItem each\*.jpg).Count -eq 3)
Record 'vipsthumbnail ≤1600 px' (((Size out\huge1.jpg) + (Size out\huge2.jpg) | Measure-Object -Maximum).Maximum -le 1600)
$r = vipsthumbnail 'big\*.jpg' --size 800 -o "$PWD\out\glob-%s.jpg" 2>&1 | Out-String
Record "vipsthumbnail does NOT expand a quoted *.jpg itself (pass Get-ChildItem paths)" ($LASTEXITCODE -ne 0) "exit $LASTEXITCODE $r"

$d = Section 'compose (SKILL.md §4)'
New-Item -ItemType Directory -Force out | Out-Null
Step 'side by side' { magick a.png b.png +append out\side-by-side.png }
Step "montage with '%f' labels, *.png expanded by ImageMagick" { magick montage -label '%f' *.png -tile 4x -geometry 256x256+8+8 -background '#eeeeee' out\sheet.png }
Step "watermark with '(' ')' (windows.md)" { magick photo.jpg '(' logo.png -resize 20% ')' -gravity southeast -geometry +20+20 -composite out\marked.jpg }
Step 'caption with a Windows font (-font Arial)' { magick photo.jpg -gravity south -font Arial -pointsize 36 -fill white -stroke black -strokewidth 1 -annotate +0+30 'Caption' out\caption.jpg }
Step 'colour key → transparency' { magick in.png -fuzz 10% -transparent white out\cutout.png }
Record 'side-by-side 600x200' ("$(Size out\side-by-side.png)" -eq '600 200')
Record 'watermark keeps photo size' ("$(Size out\marked.jpg)" -eq '1600 1000')
magick montage *.png -tile 4x -geometry 256x256+8+8 -background '#eeeeee' nolabel.png
Record 'contact sheet has labels' ((Size out\sheet.png)[1] -gt (Size nolabel.png)[1])
Record 'cutout has alpha' ((Fmt out\cutout.png '%A') -in 'True', 'Blend')
$fonts = magick -list font | Select-String '^\s*Font: Arial$'
Record "'magick -list font | Select-String Font:' lists Arial" ([bool]$fonts)

$d = Section 'PowerShell pitfalls'
New-Item -ItemType Directory -Force out | Out-Null
# PowerShell 7 passes an unquoted comma list to a native program as one argument (windows.md: commas need no quotes).
$argv = python -c 'import sys; print(sys.argv[1:])' -modulate 100,112 out.png
Record "unquoted 100,112 reaches a program as one argument ($argv)" ($argv -eq "['-modulate', '100,112', 'out.png']")
magick in.png -modulate 100,112 out\comma.png 2>&1 | Out-Null
Record 'magick -modulate 100,112 unquoted works' ($LASTEXITCODE -eq 0)
# An unquoted '#' starts a comment: the rest of the line is gone.
$r = magick -size 10x10 xc:white -fill #ff0000 out\hash.png 2>&1 | Out-String
Record 'unquoted #colour cuts the line (comment)' (-not (Test-Path out\hash.png)) $r
# Native stderr with 2>&1: PSNR is printed on stderr; capture it as text.
$psnr = (magick compare -metric PSNR in.png out\comma.png null: 2>&1 | Out-String).Trim()
Record "PSNR captured with 2>&1 | Out-String ($psnr)" ($psnr -match '^[\d.]+ ')

$d = Section 'web (references/web-optimization.md)'
New-Item -ItemType Directory -Force out, opt | Out-Null
Step 'JPEG for the web' { magick in.jpg -auto-orient -resize '1600x1600>' -strip -quality 82 -sampling-factor 4:2:0 -interlace JPEG out\in.jpg }
Step 'jpegoptim into opt\ (PowerShell passes *.jpg as a list)' { jpegoptim --strip-all --all-progressive --max=82 --dest=opt (Get-ChildItem *.jpg).Name }
Step 'pngquant (exit 98/99 = skipped, not an error)' { pngquant --quality=65-85 --skip-if-larger --output out\icon.png icon.png } -okCodes 0, 98, 99
Step 'cwebp' { cwebp -quiet -q 80 in.png -o out\in.webp }
Step 'AVIF with magick (no avifenc in winget)' { magick in.png -quality 60 out\in.avif }
Record 'jpegoptim wrote opt\photo.jpg, kept the original' ((Test-Path opt\photo.jpg) -and (Test-Path photo.jpg))
New-Item -ItemType Directory -Force opt2 | Out-Null
$jr = jpegoptim --dest=opt2 '*.jpg' 2>&1 | Out-String
Record 'jpegoptim expands a quoted *.jpg itself (windows.md)' ($jr -match 'photo\.jpg') $jr
Record 'WebP and AVIF smaller than PNG' (((Get-Item out\in.webp).Length -lt (Get-Item in.png).Length) -and ((Get-Item out\in.avif).Length -lt (Get-Item in.png).Length))
# Exit codes as windows.md states them for this build: PSNR/AE 0 identical, 1 different; SSIM 1 either way.
$codes = foreach ($m in 'PSNR', 'AE', 'SSIM') { foreach ($b in 'in.png', 'out\in.webp') { magick compare -metric $m in.png $b null: 2>&1 | Out-Null; "$m=$LASTEXITCODE" } }
Record "compare exit codes as documented ($($codes -join ' '))" (($codes -join ' ') -eq 'PSNR=0 PSNR=1 AE=0 AE=1 SSIM=1 SSIM=1')

$d = Section 'game assets (references/game-assets.md)'
New-Item -ItemType Directory -Force out | Out-Null
Step 'frames → sheet (frames\walk-*.png expanded by ImageMagick)' { magick montage frames\walk-*.png -tile 8x -geometry +0+0 -background none out\walk-sheet.png }
Step 'sheet → frames' { magick out\walk-sheet.png -crop 64x64 +repage frames\split-%02d.png }
Step 'pixel art 4x' { magick sprite.png -filter point -resize 400% out\sprite-4x.png }
Step 'pad to power of two' { magick tile.png -gravity center -background none -extent 512x512 out\tile-512.png }
Step 'animated GIF' { magick -delay 8 -loop 0 -dispose previous frames\walk-*.png out\walk.gif }
Step 'animated WebP' { magick -delay 8 -loop 0 frames\walk-*.png -define webp:lossless=true out\walk.webp }
Record 'sheet 512x64' ("$(Size out\walk-sheet.png)" -eq '512 64')
Record 'sliced into 8 frames' ((Get-ChildItem frames\split-*.png).Count -eq 8)
Record 'pixel art 64x64' ("$(Size out\sprite-4x.png)" -eq '64 64')
Record 'GIF has 8 frames' ((magick identify out\walk.gif).Count -eq 8)

$d = Section 'icons (references/icons.md)'
New-Item -ItemType Directory -Force out | Out-Null
Step 'SVG → 1024 PNG with magick (built-in librsvg; no rsvg-convert in winget)' { magick -background none -density 1536 icon.svg -resize 1024x1024 out\icon-1024.png }
Step 'size set (foreach)' { foreach ($s in 16, 32, 48, 64, 128, 256, 512) { magick out\icon-1024.png -resize "${s}x$s" "out\icon-$s.png" } }
Step "multi-size ICO (comma list quoted)" { magick out\icon-1024.png -define 'icon:auto-resize=256,128,64,48,32,16' out\favicon.ico }
Step 'apple-touch-icon' { magick out\icon-1024.png -resize 180x180 out\apple-touch-icon.png }
Step 'PNG → SVG with potrace' { magick logo.png -alpha remove -threshold 50% out\logo.pbm; potrace -s out\logo.pbm -o out\logo.svg }
Record 'SVG rendered at 1024' ("$(Size out\icon-1024.png)" -eq '1024 1024')
Record 'SVG kept transparency' ((Fmt out\icon-1024.png '%A') -in 'True', 'Blend')
Record 'size set 16..512' (@(16, 32, 48, 64, 128, 256, 512 | Where-Object { "$(Size "out\icon-$_.png")" -ne "$_ $_" }).Count -eq 0)
Record 'favicon.ico holds 6 sizes' ((magick identify out\favicon.ico).Count -eq 6)
Record 'potrace produced paths' ((Get-Content out\logo.svg -Raw) -match '<path')

$d = Section 'photos (references/photos.md)'
New-Item -ItemType Directory -Force out | Out-Null
Step 'levels' { magick in.jpg -auto-orient -auto-level out\levels.jpg }
Step 'white balance' { magick in.jpg -auto-orient -white-balance out\wb.jpg }
Step "modulate (comma quoted)" { magick in.jpg -auto-orient -auto-gamma -modulate '100,112' out\punchy.jpg }
Step 'clahe' { magick in.jpg -auto-orient -clahe 25x25%+128+2 out\local-contrast.jpg }
Step 'enhance' { magick in.jpg -auto-orient -enhance out\denoised.jpg }
Step 'sharpen after resize' { magick in.jpg -auto-orient -resize '2000x2000>' -unsharp 0x0.8+0.8+0.02 out\sharp.jpg }
Step 'generated: trim' { magick gen.png -fuzz 6% -trim +repage out\trimmed.png }
Step 'generated: og card' { magick gen.png -resize 1200x630^ -gravity center -extent 1200x630 out\og-card.png }
Step 'generated: square pad' { magick gen.png -resize 1080x1080 -background '#ffffff' -gravity center -extent 1080x1080 out\square-pad.png }
Step 'generated: webp, stripped' { magick gen.png -strip -quality 80 out\gen.webp }
foreach ($f in 'levels', 'wb', 'punchy', 'local-contrast', 'denoised', 'sharp') { $w, $h = Size "out\$f.jpg"; Record "photo $f auto-oriented" ($h -gt $w) "${w}x$h" }
Record 'og card 1200x630, square 1080' ("$(Size out\og-card.png)" -eq '1200 630' -and "$(Size out\square-pad.png)" -eq '1080 1080')

$d = Section 'Windows build facts'
$pol = magick -list policy | Out-String
Record 'no security policy in the Windows build' ($pol.Trim() -eq '' -or $pol -notmatch 'rights') $pol
Step 'no 32,000 px side limit' { magick -size 40000x10 xc:red out-wide.png }
Step 'vips handles a big image' { vips black big.png 20000 20000 }
$fl = magick -list format | Out-String
Record 'HEIC read-only, AVIF read+write' (($fl -match 'HEIC\s+HEIC\s+r--') -and ($fl -match 'AVIF\s+HEIC\s+rw')) ''
$r = magick -density 72 'xc:white' out-test.pdf 2>&1 | Out-String; magick out-test.pdf out-pdf.png 2>&1 | Out-Null
Record "PDF read needs Ghostscript (not installed: fails)" ($LASTEXITCODE -ne 0 -or (Get-Command gswin64c -ErrorAction SilentlyContinue)) ''
Record 'convert.exe is the Windows filesystem tool' ((Get-Command convert.exe).Source -like '*\System32\convert.exe')

Set-Location $Out
$ok = ($script:results | Where-Object { $_ }).Count
Write-Host "checks: $ok ok, $($script:results.Count - $ok) failed   (outputs: $Out)"
exit $(if ($script:results -contains $false) { 1 } else { 0 })
