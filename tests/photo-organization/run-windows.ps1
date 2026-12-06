# Windows check of the photo-organization skill: the recipes of SKILL.md and references/, written in
# PowerShell as platform/windows.md tells the agent to, against a generated phone dump, album,
# archive and Takeout export; the ```powershell blocks of platform/windows.md run verbatim on a dump
# with non-ASCII names.
#
# Usage (PowerShell 7): pwsh tests/photo-organization/run-windows.ps1 [-Out <folder>]
# Needs exiftool (winget OliverBetz.ExifTool), ImageMagick 7, ffmpeg, Python with Pillow and
# pillow-heif (HEIC fixtures); tzdata is installed into the user's Python by the Takeout check.
# Writes only inside -Out. Exit 0 = all passed.
param([string]$Out = (Join-Path ([IO.Path]::GetTempPath()) "photoskill-$PID"))
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)   # as qwenlake's shell does
$skill = (Join-Path $PSScriptRoot '..\..\skills\photo-organization' | Resolve-Path).Path
$script:results = @()

function Record([string]$name, [bool]$ok, [string]$detail = '') {
    $script:results += $ok
    if ($detail.Length -gt 300) { $detail = $detail.Substring($detail.Length - 300) }
    Write-Host ("  {0}  {1}{2}" -f ($(if ($ok) { 'ok  ' } else { 'FAIL' })), $name, $(if ($ok) { '' } else { "  — $detail" }))
}
function Step([string]$name, [scriptblock]$sb, [int[]]$okCodes = @(0)) {
    $global:LASTEXITCODE = 0
    try { $o = & $sb 2>&1 | Out-String; Record $name ($okCodes -contains $LASTEXITCODE) "exit $LASTEXITCODE $($o.Trim())"; $o }
    catch { Record $name $false $_.Exception.Message }
}
function Tag($path, [string[]]$names, [switch]$Utc) {
    Set-Content -Path "$env:TEMP\tag-args.txt" -Value $path -Encoding utf8NoBOM
    $a = @('-j', '-charset', 'FileName=utf8') + $(if ($Utc) { '-api', 'QuickTimeUTC' }) + ($names | ForEach-Object { "-$_" }) + @('-@', "$env:TEMP\tag-args.txt")
    $j = exiftool @a 2>$null | Out-String
    if ($j.Trim()) { ($j | ConvertFrom-Json)[0] } else { [pscustomobject]@{} }
}
function Files($p) { if (Test-Path $p) { @(Get-ChildItem -Recurse -File $p | ForEach-Object { $_.FullName.Substring((Resolve-Path $p).Path.Length + 1).Replace('\', '/') } | Sort-Object) } else { @() } }
function Photo($out) { magick -size 1600x1200 'gradient:#246-#fc8' -fill '#363' -draw 'ellipse 500,900 400,200 0,360' -fill '#ffd' -draw 'circle 1200,300 1200,200' -fill '#432' -draw 'rectangle 900,600 1100,1200' -attenuate 0.4 +noise Gaussian $out }
function Heic($out, $colour, $w = 800, $h = 600) { python -c "import sys; from PIL import Image; import pillow_heif; pillow_heif.register_heif_opener(); Image.new('RGB', ($w, $h), sys.argv[2]).save(sys.argv[1])" $out $colour }
function Video($out, $when) { $m = if ($when) { @('-metadata', "creation_time=$when") } else { @() }; ffmpeg -hide_banner -loglevel error -y -f lavfi -i testsrc=size=160x120:rate=5 -t 1 @m -c:v libx264 -pix_fmt yuv420p $out }
$ex = @('-q', '-overwrite_original')

function PhoneDump($d) {
    New-Item -ItemType Directory -Force $d, "$d\sub" | Out-Null; Push-Location $d
    Photo p1.jpg; exiftool @ex '-DateTimeOriginal=2023:01:05 14:22:33' '-CreateDate=2023:01:05 14:22:33' '-OffsetTimeOriginal=+02:00' -Model=Phone '-GPSLatitude=1.5' -GPSLatitudeRef=N '-GPSLongitude=1.5' -GPSLongitudeRef=E p1.jpg
    Heic IMG_0001.HEIC red; exiftool @ex '-DateTimeOriginal=2023:01:05 14:22:35' IMG_0001.HEIC
    Set-Content IMG_0001.aae '<?xml version="1.0"?><plist version="1.0"><dict><key>adjustmentFormatVersion</key><integer>1</integer></dict></plist>'
    Video IMG_0001.MOV '2023-01-05T12:22:34Z'
    magick -size 800x600 gradient:green-black IMG_0002.JPG; exiftool @ex '-DateTimeOriginal=2023:01:05 15:00:00' IMG_0002.JPG
    Video IMG_0002.MOV '2023-01-05T13:00:01Z'
    magick -size 300x200 xc:gray Screenshot_20230105-142233.png; magick -size 300x200 xc:tan PXL_20230105_122233123.jpg
    magick p1.jpg -resize 50% -quality 70 -strip IMG-20230106-WA0002.jpg
    Video VID-20230107-WA0003.mp4 $null
    magick -size 300x200 xc:olive nodate.jpg; (Get-Item nodate.jpg).LastWriteTime = [datetime]'2021-07-01 10:00'
    magick -size 300x200 xc:red burst_a.jpg; magick -size 300x200 xc:blue burst_b.jpg; exiftool @ex '-DateTimeOriginal=2023:02:01 10:00:00' burst_a.jpg burst_b.jpg
    Copy-Item p1.jpg sub\p1-copy.jpg
    Pop-Location
}

$d = Join-Path $Out 'work'; New-Item -ItemType Directory -Force $d | Out-Null; Set-Location $d
Write-Host '== fixtures'
PhoneDump "$d\dump"; PhoneDump "$d\phone"
foreach ($s in 'share', 'album') {
    New-Item -ItemType Directory -Force $s | Out-Null; Push-Location $s
    magick -size 300x200 xc:red s1.jpg; exiftool @ex '-GPSLatitude=60.17' -GPSLatitudeRef=N '-GPSLongitude=24.94' -GPSLongitudeRef=E -XMP:City=Helsinki -Model=Phone -SerialNumber=123 -Orientation=6 -n s1.jpg
    Video s2.mov $null; exiftool @ex '-UserData:GPSCoordinates=60.17 24.94' s2.mov
    Pop-Location
}
Set-Content track.gpx '<?xml version="1.0"?><gpx version="1.1" creator="t" xmlns="http://www.topografix.com/GPX/1/1"><trk><trkseg><trkpt lat="60.1600" lon="24.9300"><time>2023-01-05T12:00:00Z</time></trkpt><trkpt lat="60.1700" lon="24.9500"><time>2023-01-05T13:30:00Z</time></trkpt></trkseg></trk></gpx>'
New-Item -ItemType Directory -Force archive, incoming | Out-Null
Photo archive\old.jpg; Copy-Item archive\old.jpg incoming\old-again.jpg; magick archive\old.jpg -resize 40% -quality 60 incoming\IMG-20200101-WA0001.jpg; magick -size 400x300 xc:purple incoming\new.jpg
$t = "$d\Takeout\Google Photos\Photos from 2023"; New-Item -ItemType Directory -Force $t | Out-Null
function J($title, $ts, [double]$lat, [double]$lon, $name) { Set-Content -LiteralPath "$t\$name" (@{ title = $title; photoTakenTime = @{ timestamp = "$ts" }; geoData = @{ latitude = $lat; longitude = $lon } } | ConvertTo-Json) }
magick -size 64x64 xc:red "$t\IMG_0005.jpg"; magick -size 64x64 xc:blue "$t\IMG_0005(1).jpg"
J 'IMG_0005.jpg' 1673094153 60.1699 24.9384 'IMG_0005.jpg.supplemental-metadata.json'
J 'IMG_0005.jpg' 1673180553 (-33.86) 151.21 'IMG_0005.jpg.supplemental-metadata(1).json'
$long = 'Screenshot_20230105-142233_Some Very Long Application Name.png'
magick -size 64x64 xc:gray "$t\$long"; J $long 1672921353 0.0 0.0 (($long + '.supplemental-metadata').Substring(0, 46) + '.json')
Heic "$t\IMG_0007.HEIC" green 64 64; Video "$t\IMG_0007.MP4" $null; J 'IMG_0007.HEIC' 1673000000 60.2 24.9 'IMG_0007.HEIC.supplemental-metadata.json'
magick -size 64x64 xc:navy "$t\cam.jpg"; exiftool @ex '-DateTimeOriginal=2023:01:01 09:00:00' "$t\cam.jpg"; J 'cam.jpg' 1700000000 1.0 1.0 'cam.jpg.supplemental-metadata.json'
Set-Content "$t\metadata.json" '{"title":"Trip"}'
magick -size 64x64 xc:teal "$t\Äitienpäivä.jpg"; J 'Äitienpäivä.jpg' 1683450000 60.1 24.9 'Äitienpäivä.jpg.supplemental-metadata.json'
$nDump = (Files dump).Count

# ---------------------------------------------------------------------------------------------
Write-Host '== platform/windows.md blocks (verbatim) on a dump with non-ASCII names'
$w = Join-Path $Out 'win'; New-Item -ItemType Directory -Force "$w\dump\Ålands resa" | Out-Null; Set-Location $w
Push-Location dump
Photo 'Äiti ja isä.jpg'; Photo '日本の写真.jpg'; Photo 'bird 🐦.jpg'; Photo plain.jpg
Set-Content args.tmp 'Äiti ja isä.jpg', '日本の写真.jpg', 'bird 🐦.jpg', 'plain.jpg' -Encoding utf8NoBOM
exiftool -charset FileName=utf8 @ex '-DateTimeOriginal=2023:01:05 14:22:33' -@ args.tmp; Remove-Item args.tmp
magick -size 64x64 xc:navy 'Ålands resa\Mökki.JPG'; Set-Content a.tmp 'Ålands resa\Mökki.JPG' -Encoding utf8NoBOM; exiftool -charset FileName=utf8 @ex '-DateTimeOriginal=2023:03:03 10:00:00' -@ a.tmp; Remove-Item a.tmp
Video 'Ålands resa\Mökki.MOV' '2023-03-03T08:00:01Z'
magick -size 64x64 xc:olive 'päiväys puuttuu.jpg'; (Get-Item 'päiväys puuttuu.jpg').LastWriteTime = [datetime]'2021-07-01 10:00'
Copy-Item plain.jpg 'kopio ö.jpg'
Set-Content notes.txt 'not a photo'
Pop-Location
$blocks = [regex]::Matches((Get-Content (Join-Path $skill 'platform\windows.md') -Raw), '```powershell\r?\n(.*?)```', 'Singleline')
$outs = @(); $i = 0
foreach ($b in $blocks) { $i++; if ($b.Groups[1].Value -match 'Takeout') { continue }; $outs += Step "windows.md block $i runs verbatim" ([scriptblock]::Create($b.Groups[1].Value)) }
Record 'windows.md has PowerShell blocks' ($blocks.Count -ge 2)
$got = Files sorted
Record "argfile sort: all 8 media files copied, notes.txt left ($($got.Count))" ($got.Count -eq 8)
Record 'checksums: same content' (($outs -join "`n") -match 'same content')
Record 'Live pair with non-ASCII name shares one name' (($got -contains '2023/03/20230303_100000.jpg') -and ($got -contains '2023/03/20230303_100000.mov')) ($got -join ' ')
Record 'undated non-ASCII file sorted by file time (2021/07)' (@($got | Where-Object { $_ -like '2021/07/*' }).Count -eq 1)
Record 'dry run plan has one line per file (UTF-8 names)' ((Select-String -Path plan.txt -Pattern '-->' -Encoding utf8).Count -eq 8 -and (Get-Content plan.txt -Raw -Encoding utf8) -match 'Äiti ja isä')
Record 'exact-dupes.txt groups the copy with a non-ASCII name' ((Get-Content exact-dupes.txt -Raw -Encoding utf8) -match 'kopio ö\.jpg')
$scan = Files sorted-r
# What -r does with the same folder (the windows.md claims): without -charset, names in output are
# short or garbled; with -charset FileName=utf8, accented names are skipped.
$plainPlan = exiftool -r -ext+ aae -d 'x/%Y%m%d_%H%M%S%%-c.%%le' '-testname<FileModifyDate' '-testname<DateTimeOriginal' dump 2>&1 | Out-String
Record "(claim) -r without -charset: plan shows short/garbled names" ($plainPlan -match '~\d\.' -or $plainPlan -match [char]0xFFFD) $plainPlan
exiftool -charset FileName=utf8 -r -o sorted-r/ -d 'sorted-r/%Y/%m/%Y%m%d_%H%M%S%%-c.%%le' '-FileName<FileModifyDate' '-FileName<DateTimeOriginal' dump 2>&1 | Out-Null
Record "(claim) -r with -charset FileName=utf8 misses files ($((Files sorted-r).Count) of 8)" ((Files sorted-r).Count -lt 8)
# PowerShell splits '-Tag=a.b' at the dot for native programs: quote the whole argument.
$argv = python -c 'import sys; print(sys.argv[1:])' -csv=takeout.csv '-csv=takeout.csv'
Record "(claim) -csv=takeout.csv splits, quoted does not ($argv)" ($argv -eq "['-csv=takeout', '.csv', '-csv=takeout.csv']")
# Non-ASCII tag values: the windows.md argfile block keeps them; on the command line they turn into '?'.
$k = Tag "$w\dump\plain.jpg" 'XMP-dc:Subject', 'IPTC:Keywords'
Record "windows.md argfile block stored non-ASCII keywords ($($k.Subject -join ',') / $($k.Keywords -join ','))" (($k.Subject -join ',') -match 'Mökki' -and ($k.Subject -join ',') -match '日本' -and ($k.Keywords -join ',') -match 'Mökki')
exiftool -q -overwrite_original '-XMP-dc:Subject=Mökki' dump\plain.jpg
Record "(claim) non-ASCII value on the command line is mangled ($((Tag "$w\dump\plain.jpg" 'XMP-dc:Subject').Subject))" ((Tag "$w\dump\plain.jpg" 'XMP-dc:Subject').Subject -ne 'Mökki')

# ---------------------------------------------------------------------------------------------
Set-Location $d
Write-Host '== SKILL.md §2 inspect'
$o = Step 'table, per year, undated, types' {
    exiftool -r -T -FileName -FileType -DateTimeOriginal -CreateDate -OffsetTimeOriginal -Model -GPSPosition dump | Select-Object -First 20
    exiftool -r -q -q -d %Y -p '$DateTimeOriginal' dump | Group-Object | Select-Object Count, Name
    exiftool -r -q -q -if 'not $DateTimeOriginal and (not $CreateDate or $CreateDate =~ /^0000/)' -p '$Directory/$FileName' dump
    Get-ChildItem -Recurse -File dump | Group-Object Extension | Select-Object Count, Name
}
Record 'undated files listed (nodate, screenshot, WhatsApp)' ($o -match 'nodate\.jpg' -and $o -match 'Screenshot_' -and $o -match 'WA0003')

Write-Host '== SKILL.md §4 fill dates'
Step 'names with date and time' { exiftool -q -overwrite_original -ext jpg -ext png -ext heic -if 'not $DateTimeOriginal and $FileName =~ /20\d{6}[_-]?\d{6}/' '-DateTimeOriginal<FileName' -r dump } -okCodes 0 | Out-Null
Step 'WhatsApp at noon' { exiftool -q -overwrite_original -ext jpg -if 'not $DateTimeOriginal and $FileName =~ /-WA\d+/' '-DateTimeOriginal<${FileName;s/.*?(20\d\d[01]\d[0-3]\d).*/$1/} 12:00:00' -r dump } | Out-Null
Step 'WhatsApp video' { exiftool -q -overwrite_original -api QuickTimeUTC -ext mp4 -ext mov -if '(not $CreateDate or $CreateDate =~ /^0000/) and $FileName =~ /20\d{6}/' '-QuickTime:CreateDate<${FileName;s/.*?(20\d\d[01]\d[0-3]\d).*/$1/} 12:00:00' -r dump } | Out-Null
Record 'Screenshot_…-142233 → 14:22:33' ((Tag dump\Screenshot_20230105-142233.png DateTimeOriginal).DateTimeOriginal -eq '2023:01:05 14:22:33')
Record 'PXL_…_122233123 → 12:22:33' ((Tag dump\PXL_20230105_122233123.jpg DateTimeOriginal).DateTimeOriginal -eq '2023:01:05 12:22:33')
Record 'WhatsApp name → noon' ((Tag dump\IMG-20230106-WA0002.jpg DateTimeOriginal).DateTimeOriginal -eq '2023:01:06 12:00:00')
$v = (Tag dump\VID-20230107-WA0003.mp4 'QuickTime:CreateDate' -Utc).CreateDate
Record "WhatsApp video dated ($v)" ("$v" -like '2023:01:07 12:00:00*')
Record 'existing date untouched' ((Tag dump\p1.jpg DateTimeOriginal).DateTimeOriginal -eq '2023:01:05 14:22:33')
exiftool -q -q -if '$Model eq "none"' -p '$FileName' dump\p1.jpg; Record "-if with no match exits 2 ($LASTEXITCODE)" ($LASTEXITCODE -eq 2)

Write-Host '== SKILL.md §5 rename and sort (ASCII names: -r works)'
Step 'dry run' { exiftool -r -api QuickTimeUTC -ext+ aae -d 'sorted/%Y/%m/%Y%m%d_%H%M%S%%-c.%%le' '-testname<FileModifyDate' '-testname<CreateDate' '-testname<DateTimeOriginal' -tagsfromfile '%d%f.HEIC' '-testname<DateTimeOriginal' -tagsfromfile '%d%f.JPG' '-testname<DateTimeOriginal' dump > plan.txt 2>$null } | Out-Null
Step 'copy' { exiftool -r -api QuickTimeUTC -ext+ aae -o sorted/ -d 'sorted/%Y/%m/%Y%m%d_%H%M%S%%-c.%%le' '-FileName<FileModifyDate' '-FileName<CreateDate' '-FileName<DateTimeOriginal' -tagsfromfile '%d%f.HEIC' '-FileName<DateTimeOriginal' -tagsfromfile '%d%f.JPG' '-FileName<DateTimeOriginal' dump 2> sort-warnings.txt } | Out-Null
$got = Files sorted
$h1 = Get-ChildItem -Recurse -File dump | Get-FileHash | ForEach-Object Hash | Sort-Object
$h2 = Get-ChildItem -Recurse -File sorted | Get-FileHash | ForEach-Object Hash | Sort-Object
Record "nothing lost: $nDump → $($got.Count)" ($got.Count -eq $nDump)
Record 'byte-identical copies' (-not (Compare-Object $h1 $h2))
Record 'all extensions lower-case' (-not ($got | Where-Object { [IO.Path]::GetExtension($_) -cne [IO.Path]::GetExtension($_).ToLower() }))
Record 'Live Photo HEIC + MOV + AAE share one name' (@('2023/01/20230105_142235.heic', '2023/01/20230105_142235.mov', '2023/01/20230105_142235.aae' | Where-Object { $got -notcontains $_ }).Count -eq 0) ($got -join ' ')
Record 'JPG + MOV pair share one name' (($got -contains '2023/01/20230105_150000.jpg') -and ($got -contains '2023/01/20230105_150000.mov'))
Record 'burst gets -1' (($got -contains '2023/02/20230201_100000.jpg') -and ($got -contains '2023/02/20230201_100000-1.jpg'))
Record 'undated → 2021/07' (@($got | Where-Object { $_ -like '2021/07/*' }).Count -ge 1)
Record "plan has one line per file" ((Select-String -Path plan.txt -Pattern '-->').Count -eq $nDump)

Write-Host '== SKILL.md §6 fix dates'
Step 'shift and set' {
    exiftool -q -overwrite_original '-AllDates+=1:00' -ext jpg -ext heic -r dump
    exiftool -q -overwrite_original -api QuickTimeUTC '-QuickTime:Time:All+=1:00' -ext mov -ext mp4 -r dump
    exiftool -q -overwrite_original '-AllDates-=0:0:0 0:15:30' dump/IMG_0002.JPG
    exiftool -q -overwrite_original '-FileModifyDate<DateTimeOriginal' -ext jpg -r dump
} | Out-Null
$p = Tag dump\p1.jpg DateTimeOriginal, FileModifyDate
Record "p1 +1:00 ($($p.DateTimeOriginal)), file time set" ($p.DateTimeOriginal -eq '2023:01:05 15:22:33' -and "$($p.FileModifyDate)" -like '2023:01:05 15:22:33*')
Record 'IMG_0002 → 15:44:30' ((Tag dump\IMG_0002.JPG DateTimeOriginal).DateTimeOriginal -eq '2023:01:05 15:44:30')
$vq = @(exiftool -a -s -s -s -QuickTime:Time:All dump\IMG_0001.MOV | Where-Object { $_ })
Record "video: all QuickTime dates shifted ($(@($vq | Where-Object { $_ -match '13:22:34' }).Count) of $($vq.Count))" (-not ($vq | Where-Object { $_ -notmatch '13:22:34' }))

Write-Host '== SKILL.md §7 location'
Step 'strip and geotag' {
    exiftool -q -overwrite_original -location:all= share/
    exiftool -q -overwrite_original -all= --icc_profile:all -tagsfromfile '@' -Orientation share/
    exiftool -r -a -G1 -s -location:all share/
    exiftool -q -overwrite_original -geotag track.gpx '-geotime<${DateTimeOriginal}+02:00' -ext jpg -r dump
} | Out-Null
$left = exiftool -r -a -G1 -s -location:all share | Out-String
Record 'share: no location left' ($left -notmatch 'GPS' -and $left -notmatch 'City') $left
$s1 = Tag share\s1.jpg Orientation, Model
Record 'orientation kept, camera removed' ($s1.Orientation -eq 'Rotate 90 CW' -and -not $s1.Model)
Record 'geotag: p1 gets the track position' ("$((Tag dump\p1.jpg GPSLatitude).GPSLatitude)" -like '60 deg*')
Record 'geotag: off-track photo untagged' (-not (Tag dump\burst_a.jpg GPSLatitude).GPSLatitude)
$bare = pwsh -NoProfile -Command 'exiftool -q -overwrite_original -all= -tagsfromfile @ -Orientation share/s1.jpg; "exit=$LASTEXITCODE"' 2>&1 | Out-String
Record "(claim) unquoted -tagsfromfile @ fails in PowerShell; '@' works" ($bare -notmatch 'exit=0') $bare

Write-Host '== SKILL.md §8 duplicates'
$o = Step 'exact (Get-FileHash) + near-dupes.py' {
    Get-ChildItem -Recurse -File dump | Get-FileHash | Group-Object Hash | Where-Object Count -gt 1 | ForEach-Object { $_.Group.Path; '' } | Set-Content exact-dupes.txt
    python "$skill\scripts\near-dupes.py" dump
}
$ed = Get-Content exact-dupes.txt -Raw
Record 'exact: p1 and sub\p1-copy grouped' ($ed -match 'p1\.jpg' -and $ed -match 'p1-copy\.jpg')
Record 'near-dupes: messenger copy grouped with the original' ($o -match '(?s)keep .*p1(-copy)?\.jpg.*dup .*IMG-20230106-WA0002\.jpg') $o

Write-Host '== SKILL.md §9 keywords'
Step 'keywords and rating' {
    exiftool -q -overwrite_original -sep ', ' '-XMP-dc:Subject+=Holiday, Beach' '-IPTC:Keywords+=Holiday, Beach' -codedcharacterset=utf8 dump/IMG_0002.JPG
    exiftool -q -overwrite_original -XMP:Rating=4 dump/IMG_0002.JPG
} | Out-Null
$k = Tag dump\IMG_0002.JPG 'XMP-dc:Subject', 'IPTC:Keywords', 'XMP:Rating'
Record 'XMP + IPTC keywords, rating 4' (($k.Subject -join ',') -eq 'Holiday,Beach' -and ($k.Keywords -join ',') -eq 'Holiday,Beach' -and $k.Rating -eq 4)

Write-Host '== references/recipes.md'
Step 'phone dump → library' {
    Copy-Item phone work-r -Recurse
    exiftool -q -overwrite_original -ext jpg -ext png -ext heic -if 'not $DateTimeOriginal and $FileName =~ /20\d{6}[_-]?\d{6}/' '-DateTimeOriginal<FileName' -r work-r
    exiftool -q -overwrite_original -ext jpg -if 'not $DateTimeOriginal and $FileName =~ /-WA\d+/' '-DateTimeOriginal<${FileName;s/.*?(20\d\d[01]\d[0-3]\d).*/$1/} 12:00:00' -r work-r
    exiftool -r -api QuickTimeUTC -ext+ aae -d 'library/%Y/%m/%Y%m%d_%H%M%S%%-c.%%le' '-testname<FileModifyDate' '-testname<CreateDate' '-testname<DateTimeOriginal' -tagsfromfile '%d%f.HEIC' '-testname<DateTimeOriginal' -tagsfromfile '%d%f.JPG' '-testname<DateTimeOriginal' work-r > import-log.txt 2>$null
    exiftool -r -api QuickTimeUTC -ext+ aae -o library/ -d 'library/%Y/%m/%Y%m%d_%H%M%S%%-c.%%le' '-FileName<FileModifyDate' '-FileName<CreateDate' '-FileName<DateTimeOriginal' -tagsfromfile '%d%f.HEIC' '-FileName<DateTimeOriginal' -tagsfromfile '%d%f.JPG' '-FileName<DateTimeOriginal' work-r 2> import-warnings.txt
} | Out-Null
Record "work-r and library counts equal ($((Files work-r).Count)/$((Files library).Count)); phone untouched" ((Files work-r).Count -eq (Files library).Count -and -not (Tag phone\Screenshot_20230105-142233.png DateTimeOriginal).DateTimeOriginal)
Step 'share album' {
    New-Item -ItemType Directory -Force share2 | Out-Null; Copy-Item album\* share2\
    exiftool -q -overwrite_original -all= --icc_profile:all -tagsfromfile '@' -Orientation -ext jpg -ext jpeg -ext heic -ext png share2
    exiftool -q -overwrite_original -location:all= share2
} | Out-Null
$left = exiftool -r -a -G1 -s -location:all -Model -SerialNumber share2 | Out-String
Record 'shared album: no location or camera data' ($left -notmatch 'GPS|Model|Serial') $left
$o = Step 'merge: archive copies by hash, near-dupes' {
    $inArchive = Get-ChildItem -Recurse -File archive | Get-FileHash | ForEach-Object Hash
    New-Item -ItemType Directory -Force already-in-archive | Out-Null
    Get-ChildItem -Recurse -File incoming | Where-Object { $inArchive -contains (Get-FileHash $_.FullName).Hash } | Move-Item -Destination already-in-archive
    python "$skill\scripts\near-dupes.py" incoming archive | Set-Content near.txt
}
Record "exact copy moved aside ($((Files already-in-archive) -join ' ')), archive untouched" (((Files already-in-archive) -join ' ') -eq 'old-again.jpg' -and ((Files archive) -join ' ') -eq 'old.jpg')
Record 'messenger copy of an archive photo reported' ((Get-Content near.txt -Raw) -match 'IMG-20200101-WA0001\.jpg' -and (Get-Content near.txt -Raw) -match 'old\.jpg')

Write-Host '== references/exports.md (Takeout)'
$r = python "$skill\scripts\takeout-to-csv.py" --tz Europe/Helsinki Takeout 2>&1 | Out-String
$hasTz = (python -c 'import tzdata' 2>&1 | Out-String) -notmatch 'No module'
if (-not $hasTz) { Record 'without tzdata: clear error naming tzdata' ($r -match 'tzdata' -and $r -match '\+02:00') $r; python -m pip install --user --quiet tzdata 2>&1 | Out-Null }
$tb = ($blocks | Where-Object { $_.Groups[1].Value -match 'Takeout' } | Select-Object -First 1).Groups[1].Value.Replace('<skill dir>', $skill)
Step 'windows.md Takeout block runs verbatim' ([scriptblock]::Create($tb)) | Out-Null
$o = Step 'still undated' { exiftool -r -q -q -if 'not $DateTimeOriginal and (not $CreateDate or $CreateDate =~ /^0000/)' -p '$Directory/$FileName' --ext json Takeout } -okCodes 0, 2
$a = Tag "$t\IMG_0005.jpg" DateTimeOriginal, OffsetTimeOriginal
Record "UTC → Helsinki local + offset ($($a.DateTimeOriginal) $($a.OffsetTimeOriginal))" ($a.DateTimeOriginal -eq '2023:01:07 14:22:33' -and $a.OffsetTimeOriginal -eq '+02:00')
$b = Tag "$t\IMG_0005(1).jpg" DateTimeOriginal, GPSLatitudeRef
Record '(1) duplicate matched to its own sidecar' ($b.DateTimeOriginal -eq '2023:01:08 14:22:33' -and $b.GPSLatitudeRef -eq 'South')
$c = Tag "$t\$long" DateTimeOriginal, GPSLatitude
Record 'cut-off sidecar matched by title; 0,0 skipped' ($c.DateTimeOriginal -eq '2023:01:05 14:22:33' -and -not $c.GPSLatitude)
Record 'Live Photo video gets the photo time' ("$((Tag "$t\IMG_0007.MP4" 'QuickTime:CreateDate' -Utc).CreateDate)" -like '2023:01:06 12:13:20*')
Record 'camera date kept' ((Tag "$t\cam.jpg" DateTimeOriginal).DateTimeOriginal -eq '2023:01:01 09:00:00')
$ae = (Tag "$t\Äitienpäivä.jpg" DateTimeOriginal).DateTimeOriginal
Record "non-ASCII media name in Takeout dated ($ae)" ($ae -eq '2023:05:07 12:00:00')
Record 'nothing left undated' ($o.Trim() -eq '') $o

Write-Host '== scripts/near-dupes.py distances (SKILL.md §8 claims)'
$nd = Join-Path $d 'near'; New-Item -ItemType Directory -Force $nd | Out-Null; Push-Location $nd
Photo photo.jpg; magick photo.jpg -resize 50% -quality 70 -strip messenger.jpg; magick photo.jpg -modulate '110,130' edited.jpg
magick photo.jpg -crop 1400x1050+100+75 +repage crop10.jpg
python -c "import sys; from PIL import Image; import pillow_heif; pillow_heif.register_heif_opener(); im = Image.open('photo.jpg'); im.resize((im.width * 6 // 10, im.height * 6 // 10)).save('photo.heic')"
magick -size 1600x1200 'gradient:#622-#8cf' -fill '#336' -draw 'circle 400,400 400,100' other.jpg
magick -size 1600x1200 'gradient:#246-#fc8' -fill '#363' -draw 'ellipse 1100,300 400,200 0,360' similar-scene.jpg
Pop-Location
$dist = python -c @"
import importlib.util, sys, pathlib, json
spec = importlib.util.spec_from_file_location('nd', sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
d = pathlib.Path(sys.argv[2]); base = m.dhash(d / 'photo.jpg')[0]
print(json.dumps({f.name: (m.dhash(f)[0] ^ base).bit_count() for f in sorted(d.iterdir())}))
"@ "$skill\scripts\near-dupes.py" $nd | ConvertFrom-Json
Record "distances $($dist | ConvertTo-Json -Compress)" ($dist.'messenger.jpg' -le 2 -and $dist.'edited.jpg' -le 4 -and $dist.'crop10.jpg' -le 12 -and $dist.'photo.heic' -le 6 -and $dist.'other.jpg' -ge 20 -and $dist.'similar-scene.jpg' -ge 20)

Write-Host '== Explorer columns (platform/windows.md claim)'
$shell = New-Object -ComObject Shell.Application
function Column($file, $name) {
    $f = $shell.Namespace((Split-Path $file)); $item = $f.ParseName((Split-Path $file -Leaf))
    $idx = (0..320 | Where-Object { $f.GetDetailsOf($null, $_) -eq $name } | Select-Object -First 1)
    if ($null -ne $idx) { ($f.GetDetailsOf($item, $idx) -replace '[^\x20-\x7E]', '') }
}
$taken = Column "$d\dump\IMG_0002.JPG" 'Date taken'
Record "Explorer 'Date taken' = DateTimeOriginal ($taken)" ($taken -match '1/5/2023 3:44|5\.1\.2023 15\.44|2023-01-05 15:44|05/01/2023 15:44')
$media = Column "$d\dump\IMG_0002.MOV" 'Media created'
$utc = (Tag "$d\dump\IMG_0002.MOV" 'QuickTime:CreateDate').CreateDate
$local = ([datetime]::ParseExact($utc, 'yyyy:MM:dd HH:mm:ss', $null).ToLocalTime()).ToString((Get-Culture).DateTimeFormat.ShortTimePattern) -replace '[^\x20-\x7E]', ''
Record "Explorer 'Media created' = QuickTime CreateDate (UTC $utc) in local time ($media, expect $local)" ($media -match [regex]::Escape($local))

Set-Location $Out
$okn = ($script:results | Where-Object { $_ }).Count
Write-Host "checks: $okn ok, $($script:results.Count - $okn) failed   (outputs: $Out)"
exit $(if ($script:results -contains $false) { 1 } else { 0 })
