# Windows check of the media-processing skill: the recipes of SKILL.md and references/, written in
# PowerShell as platform/windows.md tells the agent to, run against generated media and checked with
# ffprobe. The ```powershell blocks of platform/windows.md run verbatim first.
#
# Usage (PowerShell 7): pwsh tests/media-processing/run-windows.ps1 [-Out <folder>]
# Needs ffmpeg (winget Gyan.FFmpeg: full build). GPU checks only report what the machine can do.
# Exit 0 = all passed.
param([string]$Out = (Join-Path ([IO.Path]::GetTempPath()) "mediaskill-$PID"))
$ErrorActionPreference = 'Stop'
$skill = Join-Path $PSScriptRoot '..\..\skills\media-processing' | Resolve-Path
$script:results = @()
$F = @('-hide_banner', '-nostdin', '-y', '-v', 'error')

function Record([string]$name, [bool]$ok, [string]$detail = '') {
    $script:results += $ok
    if ($detail.Length -gt 400) { $detail = $detail.Substring($detail.Length - 400) }
    Write-Host ("  {0}  {1}{2}" -f ($(if ($ok) { 'ok  ' } else { 'FAIL' })), $name, $(if ($ok) { '' } else { "  — $detail" }))
}
function Step([string]$name, [scriptblock]$sb) {
    $global:LASTEXITCODE = 0
    try { $o = & $sb 2>&1 | Out-String; Record $name ($LASTEXITCODE -eq 0) "exit $LASTEXITCODE $($o.Trim())"; $o }
    catch { Record $name $false $_.Exception.Message }
}
function Probe($p) { if (Test-Path $p) { ffprobe -v error -show_format -show_streams -of json $p | ConvertFrom-Json } }
function Streams($p, $kind) { @((Probe $p).streams | Where-Object { -not $kind -or $_.codec_type -eq $kind }) }
function Dur($p) { $x = Probe $p; if ($x) { [double]$x.format.duration } else { 0 } }
function Lufs($p) {
    if (-not (Test-Path $p)) { return 999 }
    $t = ffmpeg -nostdin -i $p -af ebur128=framelog=quiet -f null - 2>&1 | Out-String
    $m = [regex]::Matches($t, '(?m)^\s+I:\s+(-?[\d.]+)'); if ($m.Count) { [double]$m[$m.Count - 1].Groups[1].Value } else { 999 }
}
function Decodes($p) { (ffmpeg -nostdin -v error -i $p -f null - 2>&1 | Out-String).Trim() -eq '' }

$d = Join-Path $Out 'work'
New-Item -ItemType Directory -Force $d | Out-Null
Set-Location $d
Write-Host '== fixtures'
$seg = 0..3 | ForEach-Object { "[${_}:v]scale=1280:720,setsar=1,fps=30,format=yuv420p[v$_]" }
$srcs = 'testsrc2=size=1280x720:rate=30', 'smptehdbars=size=1280x720:rate=30', 'testsrc=size=1280x720:rate=30', 'rgbtestsrc=size=1280x720:rate=30'
$inputs = $srcs | ForEach-Object { '-f', 'lavfi', '-t', '5', '-i', $_ }
ffmpeg @F @inputs -f lavfi -t 20 -i sine=f=440:sample_rate=48000 -filter_complex (($seg -join ';') + ';[v0][v1][v2][v3]concat=n=4:v=1:a=0[v]') -map '[v]' -map 4:a -c:v libx264 -g 150 -c:a aac in.mp4
Set-Content subs.srt "1`n00:00:00,500 --> 00:00:04,000`nHello subtitles`n"
ffmpeg @F -f lavfi -i testsrc2=size=320x240:rate=25 -f lavfi -i sine=f=440 -f lavfi -i sine=f=880 -i subs.srt -t 5 -map 0 -map 1 -map 2 -map 3 -c:v libx264 -c:a aac -c:s srt -metadata:s:a:0 language=eng -metadata:s:a:1 language=fin multi.mkv
ffmpeg @F -f lavfi -i sine=f=880:sample_rate=48000 -t 10 music.wav
foreach ($p in @(@('part1', 440), @('part2', 550))) { ffmpeg @F -f lavfi -i testsrc2=size=640x360:rate=30 -f lavfi -i "sine=f=$($p[1]):sample_rate=48000" -t 3 -c:v libx264 -c:a aac "$($p[0]).mp4" }
ffmpeg @F -f lavfi -i testsrc2=size=1280x720:rate=30 -f lavfi -i sine=f=440:sample_rate=48000 -t 3 -c:v libx264 -c:a aac a.mp4
ffmpeg @F -f lavfi -i testsrc=size=1920x1080:rate=25 -f lavfi -i sine=f=660:sample_rate=44100 -t 3 -c:v libx264 -c:a aac b.mp4
ffmpeg @F -f lavfi -i "aevalsrc='if(between(t,1,8),(0.05*sin(2*PI*220*t)+0.02*(random(0)-0.5))*(0.6+0.4*sin(2*PI*1.5*t)),0)':s=48000:d=10" -ac 2 talk.wav
ffmpeg @F -f lavfi -i testsrc2=size=640x360:rate=60 -t 4 -vf "setpts='if(lt(T,2),PTS,PTS+(N-120)*0.5/TB/60)'" -fps_mode vfr -c:v libx264 vfr.mp4
ffmpeg @F -f lavfi -i testsrc2=size=640x360:rate=30 -t 2 -c:v libx264 land.mp4; ffmpeg @F -display_rotation 90 -i land.mp4 -c copy rotated.mp4
ffmpeg @F -f lavfi -i testsrc2=size=1280x720:rate=30 -t 2 -vf 'zscale=tin=bt709:pin=bt709:min=bt709:rin=tv:t=arib-std-b67:p=bt2020:m=bt2020nc:r=tv,format=yuv420p10le' -c:v libx265 -x265-params log-level=error:colorprim=bt2020:transfer=arib-std-b67:colormatrix=bt2020nc -tag:v hvc1 hdr.mp4
ffmpeg @F -f lavfi -i testsrc2=size=720x576:rate=50 -t 2 -vf tinterlace=mode=interleave_top,setfield=tff -c:v libx264 -flags +ilme+ildct interlaced.mp4
ffmpeg @F -f lavfi -i testsrc2=size=680x400:rate=30 -t 3 -vf 'crop=640:360:20+15*sin(n/2):20+12*cos(n/3)' -c:v libx264 shaky.mp4
if ($LASTEXITCODE) { throw "fixtures failed ($LASTEXITCODE)" }
New-Item -ItemType Directory -Force out | Out-Null

Write-Host '== platform/windows.md blocks (verbatim)'
$blocks = [regex]::Matches((Get-Content (Join-Path $skill 'platform\windows.md') -Raw), '```powershell\r?\n(.*?)```', 'Singleline')
$i = 0; foreach ($b in $blocks) { $i++; Step "windows.md block $i runs verbatim" ([scriptblock]::Create($b.Groups[1].Value)) | Out-Null }
Record 'windows.md has PowerShell blocks' ($blocks.Count -gt 0)

Write-Host '== SKILL.md §1 inspect'
$o = Step 'ffprobe compact + decode check' {
    ffprobe -v error -show_entries format=duration,size,bit_rate:stream=index,codec_type,codec_name,profile,width,height,pix_fmt,r_frame_rate,avg_frame_rate,sample_rate,channels,color_transfer:stream_tags=language:stream_side_data=rotation -of compact in.mp4
    ffmpeg -nostdin -v error -i in.mp4 -f null -; if ($LASTEXITCODE -eq 0) { 'decodes cleanly' }
}
Record 'shows h264 + aac and decodes cleanly' (($o -match 'codec_name=h264') -and ($o -match 'codec_name=aac') -and ($o -match 'decodes cleanly'))

Write-Host '== SKILL.md §3 core'
Step 'compatible' { ffmpeg -nostdin -y -i in.mp4 -c:v libx264 -crf 23 -preset medium -pix_fmt yuv420p -c:a aac -b:a 160k -movflags +faststart out\compatible.mp4 } | Out-Null
Step 'small' { ffmpeg -nostdin -y -i in.mp4 -vf scale=-2:720 -c:v libx264 -crf 26 -preset slow -c:a aac -b:a 128k -movflags +faststart out\small.mp4 } | Out-Null
Step 'exact cut' { ffmpeg -nostdin -y -ss 00:00:05.5 -i in.mp4 -t 3 -c:v libx264 -crf 20 -c:a aac out\cut.mp4 } | Out-Null
Step 'fast cut' { ffmpeg -nostdin -y -ss 5 -i in.mp4 -t 10 -c copy -avoid_negative_ts make_zero out\cut-fast.mp4 } | Out-Null
Step 'extract AAC' { ffmpeg -nostdin -y -i in.mp4 -vn -c:a copy out\audio.m4a } | Out-Null
Step 'MP3' { ffmpeg -nostdin -y -i in.mp4 -vn -c:a libmp3lame -q:a 2 out\audio.mp3 } | Out-Null
Step 'replace audio' { ffmpeg -nostdin -y -i in.mp4 -i music.wav -map 0:v -map 1:a -c:v copy -c:a aac -shortest out\new-audio.mp4 } | Out-Null
Step 'remove audio' { ffmpeg -nostdin -y -i in.mp4 -c:v copy -an out\silent.mp4 } | Out-Null
Step 'speed 2x' { ffmpeg -nostdin -y -i in.mp4 -vf "setpts=PTS/2" -af atempo=2 out\2x.mp4 } | Out-Null
Step 'crop + scale' { ffmpeg -nostdin -y -i in.mp4 -vf "crop=iw/2:ih:0:0,scale=-2:480" -c:a copy out\left-half.mp4 } | Out-Null
Step 'keep every track' { ffmpeg -nostdin -y -i multi.mkv -map 0 -c copy -c:s mov_text out\all-tracks.mp4 } | Out-Null
$v = (Streams out\compatible.mp4 video)[0]
$head = [IO.File]::ReadAllBytes("$d\out\compatible.mp4")[0..199999]; $hs = [Text.Encoding]::ASCII.GetString($head)
Record 'compatible: h264 yuv420p + aac, faststart' ($v.codec_name -eq 'h264' -and $v.pix_fmt -eq 'yuv420p' -and (Streams out\compatible.mp4 audio)[0].codec_name -eq 'aac' -and $hs.IndexOf('moov') -ge 0 -and $hs.IndexOf('moov') -lt $hs.IndexOf('mdat'))
$s = (Streams out\small.mp4 video)[0]
Record "small: 720p even width ($($s.width)x$($s.height)), smaller" ($s.height -eq 720 -and $s.width % 2 -eq 0 -and (Get-Item out\small.mp4).Length -lt (Get-Item out\compatible.mp4).Length)
Record ("exact cut 3.00 s ({0:n3})" -f (Dur out\cut.mp4)) ([math]::Abs((Dur out\cut.mp4) - 3) -lt 0.05)
Record ("fast cut ~10 s ({0:n2})" -f (Dur out\cut-fast.mp4)) ((Dur out\cut-fast.mp4) -gt 9.9 -and (Dur out\cut-fast.mp4) -lt 10.6)
Record 'm4a is AAC, mp3 is MP3' ((Streams out\audio.m4a)[0].codec_name -eq 'aac' -and (Streams out\audio.mp3)[0].codec_name -eq 'mp3')
Record ("-shortest 10 s ({0:n2})" -f (Dur out\new-audio.mp4)) ([math]::Abs((Dur out\new-audio.mp4) - 10) -lt 0.2)
Record 'silent has no audio' ((Streams out\silent.mp4 audio).Count -eq 0)
Record ("2x 10 s ({0:n2})" -f (Dur out\2x.mp4)) ([math]::Abs((Dur out\2x.mp4) - 10) -lt 0.2)
$s = (Streams out\left-half.mp4 video)[0]; Record "crop+scale $($s.width)x$($s.height)" ($s.width -eq 426 -and $s.height -eq 480)
$k = (Streams out\all-tracks.mp4) | ForEach-Object { "$($_.codec_type):$($_.codec_name)" }
Record "-map 0 keeps all ($($k -join ' '))" (@($k | Where-Object { $_ -eq 'audio:aac' }).Count -eq 2 -and $k -contains 'subtitle:mov_text')

Write-Host '== SKILL.md §4 join'
Step 'concat list + demuxer' {
    Set-Content list.txt "file 'part1.mp4'", "file 'part2.mp4'"
    ffmpeg -nostdin -y -f concat -safe 0 -i list.txt -c copy out\joined-same.mp4
} | Out-Null
Step 'concat filter' { ffmpeg -nostdin -y -i a.mp4 -i b.mp4 -filter_complex "[0:v]scale=1280:720:force_original_aspect_ratio=decrease,pad=1280:720:-1:-1,setsar=1,fps=30[v0];[0:a]aresample=48000[a0];[1:v]scale=1280:720:force_original_aspect_ratio=decrease,pad=1280:720:-1:-1,setsar=1,fps=30[v1];[1:a]aresample=48000[a1];[v0][a0][v1][a1]concat=n=2:v=1:a=1[v][a]" -map "[v]" -map "[a]" -c:v libx264 -crf 20 -c:a aac out\joined.mp4 } | Out-Null
Record ("demuxer same-format 6 s ({0:n2})" -f (Dur out\joined-same.mp4)) ([math]::Abs((Dur out\joined-same.mp4) - 6) -lt 0.15 -and (Decodes out\joined-same.mp4))
$s = (Streams out\joined.mp4 video)[0]
Record ("concat filter 6 s 1280x720 ({0:n2})" -f (Dur out\joined.mp4)) ([math]::Abs((Dur out\joined.mp4) - 6) -lt 0.15 -and $s.width -eq 1280 -and $s.height -eq 720 -and (Decodes out\joined.mp4))

Write-Host '== SKILL.md §5 loudness'
$o = Step 'measure (Select-String instead of grep)' { ffmpeg -nostdin -i talk.wav -af ebur128=framelog=quiet -f null - 2>&1 | Select-String -Context 0, 2 'Integrated loudness' }
Record 'measurement printed' ($o -match 'I:\s+-?\d')
Step 'one pass' { ffmpeg -nostdin -y -i talk.wav -af loudnorm=I=-16:TP=-1.5:LRA=11 -ar 48000 out\talk-norm.wav } | Out-Null
$l = Lufs out\talk-norm.wav; Record "one-pass → $l LUFS, 48 kHz" ([math]::Abs($l + 16) -le 1 -and (Streams out\talk-norm.wav)[0].sample_rate -eq '48000')
ffmpeg @F -i talk.wav -af loudnorm=I=-16 raw.wav; Record "(claim) loudnorm without -ar → $((Streams raw.wav)[0].sample_rate) Hz" ((Streams raw.wav)[0].sample_rate -eq '192000')

Write-Host '== claims'
ffmpeg @F -f lavfi -i testsrc2 -t 1 exists.mp4; $before = (Get-Item exists.mp4).LastWriteTimeUtc
$r = ffmpeg -hide_banner -nostdin -n -f lavfi -i testsrc2=size=320x240 -t 1 exists.mp4 2>&1 | Out-String
Record "ffmpeg 9: -n with existing output: not replaced, error 'File exists' (exit $LASTEXITCODE)" ($LASTEXITCODE -ne 0 -and $r -match 'File exists' -and (Get-Item exists.mp4).LastWriteTimeUtc -eq $before)
# qwenlake runs commands with stdin closed: the overwrite prompt reads end-of-file and gives up.
$p = Start-Process ffmpeg -ArgumentList '-hide_banner -f lavfi -i testsrc2=size=320x240 -t 1 exists.mp4' -RedirectStandardInput (New-Item -Force empty.txt) -RedirectStandardError prompt.txt -NoNewWindow -PassThru
$done = $p.WaitForExit(15000); if (-not $done) { $p.Kill() }
Record "without -y and stdin closed: no hang, file kept (exit $($p.ExitCode))" ($done -and (Get-Item exists.mp4).LastWriteTimeUtc -eq $before) (Get-Content prompt.txt -Raw)
$r = ffmpeg @F -i in.mp4 -t 1 -vf scale=-1:361 -c:v libx264 odd.mp4 2>&1 | Out-String
Record 'odd height fails with libx264' ($LASTEXITCODE -ne 0 -and $r -match 'divisible by 2')
ffmpeg @F -i multi.mkv -c copy default.mp4
Record 'default mapping keeps one video + one audio' (((Streams default.mp4).codec_type -join ',') -eq 'video,audio')
ffmpeg @F -f lavfi -i testsrc2 -t 1 -f null /dev/null
Record "-f null /dev/null also works (exit $LASTEXITCODE): the null muxer opens no file" ($LASTEXITCODE -eq 0)

Write-Host '== references/web-and-sharing.md'
Step 'fit 8 MB, two pass (NUL)' {
    $limitMB = 8; $audioK = 96
    $dur = [double](ffprobe -v error -show_entries format=duration -of csv=p=0 in.mp4)
    $videoK = [int]($limitMB * 8192 * 0.97 / $dur - $audioK)
    ffmpeg -nostdin -y -i in.mp4 -vf scale=-2:720 -c:v libx264 -preset medium -b:v "${videoK}k" -pass 1 -passlogfile out\x264 -an -f null NUL
    ffmpeg -nostdin -y -i in.mp4 -vf scale=-2:720 -c:v libx264 -preset medium -b:v "${videoK}k" -pass 2 -passlogfile out\x264 -c:a aac -b:a "${audioK}k" -movflags +faststart out\fits.mp4
} | Out-Null
$mb = (Get-Item out\fits.mp4).Length / 1MB; Record ("two-pass fits 8 MB ({0:n2} MB)" -f $mb) ($mb -gt 6 -and $mb -le 8)
Record 'no file named NUL was created' (-not (Get-ChildItem -Force | Where-Object Name -eq 'NUL'))
Step 'GIF' { ffmpeg -nostdin -y -ss 2 -t 4 -i in.mp4 -vf "fps=12,scale=480:-1:flags=lanczos,split[a][b];[a]palettegen=stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4" -loop 0 out\clip.gif } | Out-Null
Step 'WebP' { ffmpeg -nostdin -y -ss 2 -t 4 -i in.mp4 -vf "fps=12,scale=480:-1" -c:v libwebp -q:v 70 -loop 0 -an out\clip.webp } | Out-Null
Step 'MP4 clip' { ffmpeg -nostdin -y -ss 2 -t 4 -i in.mp4 -vf "fps=12,scale=480:-2" -c:v libx264 -crf 26 -pix_fmt yuv420p -an -movflags +faststart out\clip.mp4 } | Out-Null
$n = [int](ffprobe -v error -count_frames -select_streams v -show_entries stream=nb_read_frames -of csv=p=0 out\clip.gif)
Record "GIF 48 frames ($n), MP4 smaller than GIF" ($n -eq 48 -and (Get-Item out\clip.mp4).Length -lt (Get-Item out\clip.gif).Length)
Step 'thumb' { ffmpeg -nostdin -y -ss 00:00:03 -i in.mp4 -frames:v 1 -update 1 out\thumb.jpg } | Out-Null
Step 'best' { ffmpeg -nostdin -y -i in.mp4 -vf "thumbnail=100,scale=640:-1" -frames:v 1 -update 1 out\best.jpg } | Out-Null
Step 'sheet' { ffmpeg -nostdin -y -i in.mp4 -vf "fps=1/2,scale=320:-1,tile=5x2" -frames:v 1 -update 1 out\sheet.png } | Out-Null
Step 'scenes (%03d)' { New-Item -ItemType Directory -Force out\scenes | Out-Null; ffmpeg -nostdin -y -i in.mp4 -vf "select='gt(scene,0.3)',scale=640:-1" -fps_mode vfr out\scenes\%03d.jpg } | Out-Null
$s = (Streams out\sheet.png)[0]; $sc = (Get-ChildItem out\scenes\*.jpg).Count
Record "sheet 1600x360, thumbs, $sc scene frames" ($s.width -eq 1600 -and $s.height -eq 360 -and (Test-Path out\thumb.jpg) -and (Test-Path out\best.jpg) -and $sc -eq 3)
Step 'soft subs MP4' { ffmpeg -nostdin -y -i in.mp4 -i subs.srt -map 0 -map 1 -c copy -c:s mov_text -metadata:s:s:0 language=eng out\soft-subs.mp4 } | Out-Null
Step 'soft subs MKV' { ffmpeg -nostdin -y -i in.mp4 -i subs.srt -map 0 -map 1 -c copy out\soft-subs.mkv } | Out-Null
Step 'burn in (copy to plain name)' { Copy-Item subs.srt burn.srt; ffmpeg -nostdin -y -i in.mp4 -vf "subtitles=burn.srt:force_style='FontSize=24,Outline=2'" -c:a copy out\burned.mp4 } | Out-Null
Step 'extract subs' { ffmpeg -nostdin -y -i out\soft-subs.mkv -map 0:s:0 out\extracted.srt } | Out-Null
$ss = (Streams out\soft-subs.mp4 subtitle)[0]
Record 'mov_text with language in MP4, subrip in MKV' ($ss.codec_name -eq 'mov_text' -and $ss.tags.language -eq 'eng' -and (Streams out\soft-subs.mkv subtitle)[0].codec_name -eq 'subrip')
ffmpeg @F -ss 2 -i out\burned.mp4 -frames:v 1 -update 1 b.png; ffmpeg @F -ss 2 -i in.mp4 -frames:v 1 -update 1 a.png
$ps = (ffmpeg -nostdin -i b.png -i a.png -lavfi psnr -f null - 2>&1 | Out-String) -replace '(?s).*average:([0-9.inf]+).*', '$1'
Record "burned subtitles change the picture (PSNR $ps)" ($ps -ne 'inf' -and [double]$ps -lt 45)
Record 'extracted SRT has the text' ((Get-Content out\extracted.srt -Raw) -match 'Hello subtitles')
$drive, $rest = ((Join-Path $d 'subs.srt') -replace '\\', '/') -split ':', 2
$codes = foreach ($vf in "subtitles=${drive}:$rest", "subtitles=${drive}\:$rest", "subtitles=${drive}\\:$rest", "subtitles='${drive}\:$rest'") {
    ffmpeg @F -i in.mp4 -t 1 -vf $vf abs.mp4 2>&1 | Out-Null; [int]($LASTEXITCODE -eq 0)
}
Record "absolute subtitles= path: C:/ and C\:/ fail, C\\:/ and 'C\:/' work ($($codes -join ''))" (($codes -join '') -eq '0011')

Write-Host '== references/codecs-and-quality.md'
Step 'HEVC' { ffmpeg -nostdin -y -i in.mp4 -c:v libx265 -crf 28 -preset medium -tag:v hvc1 -c:a copy out\hevc.mp4 } | Out-Null
Step 'AV1' { ffmpeg -nostdin -y -i in.mp4 -c:v libsvtav1 -crf 35 -preset 8 -c:a libopus -b:a 96k out\av1.webm } | Out-Null
Step 'VP9' { ffmpeg -nostdin -y -i in.mp4 -c:v libvpx-vp9 -crf 31 -b:v 0 -row-mt 1 -c:a libopus -b:a 96k out\vp9.webm } | Out-Null
$h = (Streams out\hevc.mp4 video)[0]
Record 'HEVC hvc1; AV1/VP9 + Opus' ($h.codec_name -eq 'hevc' -and $h.codec_tag_string -eq 'hvc1' -and (Streams out\av1.webm video)[0].codec_name -eq 'av1' -and (Streams out\vp9.webm audio)[0].codec_name -eq 'opus')
Step 'VFR → CFR' { ffmpeg -nostdin -y -i vfr.mp4 -fps_mode cfr -r 30 -c:v libx264 -crf 20 -c:a aac out\cfr.mp4 } | Out-Null
$a = (Streams vfr.mp4 video)[0]; $c = (Streams out\cfr.mp4 video)[0]
Record "VFR $($a.r_frame_rate) vs $($a.avg_frame_rate) → CFR $($c.r_frame_rate)" ($a.r_frame_rate -ne $a.avg_frame_rate -and $c.r_frame_rate -eq '30/1' -and $c.avg_frame_rate -eq '30/1')
Step 'rotation cleared' { ffmpeg -nostdin -y -display_rotation 0 -i rotated.mp4 -c copy out\rotation-cleared.mp4 } | Out-Null
Step 'rotation set' { ffmpeg -nostdin -y -display_rotation 90 -i in.mp4 -c copy out\rotation-set.mp4 } | Out-Null
Step 'transpose' { ffmpeg -nostdin -y -i in.mp4 -vf "transpose=1" -c:v libx264 -crf 20 -c:a copy out\turned.mp4 } | Out-Null
$rc = @((Streams out\rotation-cleared.mp4 video)[0].side_data_list | Where-Object { $null -ne $_.rotation } | ForEach-Object rotation)
$rs = @((Streams out\rotation-set.mp4 video)[0].side_data_list | Where-Object { $null -ne $_.rotation } | ForEach-Object rotation)
$t = (Streams out\turned.mp4 video)[0]
Record "rotation cleared ($rc), set ($rs), transpose $($t.width)x$($t.height)" (($rc.Count -eq 0 -or $rc[0] -eq 0) -and $rs[0] -eq 90 -and $t.width -eq 720 -and $t.height -eq 1280)
Step 'HDR → SDR zscale' { ffmpeg -nostdin -y -i hdr.mp4 -vf "zscale=t=linear:npl=100,format=gbrpf32le,zscale=p=bt709,tonemap=hable:desat=0,zscale=t=bt709:m=bt709:r=tv,format=yuv420p" -c:v libx264 -crf 20 -c:a copy out\sdr.mp4 } | Out-Null
$pl = ffmpeg -nostdin -y -i hdr.mp4 -vf "libplacebo=colorspace=bt709:color_primaries=bt709:color_trc=bt709:range=tv:format=yuv420p" -c:v libx264 -crf 20 -c:a copy out\sdr-placebo.mp4 2>&1 | Out-String; $plc = $LASTEXITCODE
$z = (Streams out\sdr.mp4 video)[0]
Record 'zscale SDR: bt709 tags, yuv420p' ($z.color_transfer -eq 'bt709' -and $z.color_primaries -eq 'bt709' -and $z.pix_fmt -eq 'yuv420p')
Write-Host "  info  libplacebo without a Vulkan GPU: exit $plc $((($pl -split "`n") | Select-String -Pattern 'vulkan|placebo|Error' | Select-Object -First 2) -join ' / ')"
Step 'deinterlace' { ffmpeg -nostdin -y -i interlaced.mp4 -vf bwdif -c:v libx264 -crf 20 -c:a copy out\deinterlaced.mp4 } | Out-Null
Step 'denoise' { ffmpeg -nostdin -y -i in.mp4 -vf hqdn3d -c:v libx264 -crf 20 -c:a copy out\denoised.mp4 } | Out-Null
ffmpeg @F -f lavfi -i 'color=black:s=640x360,drawbox=x=0:y=80:w=640:h=200:c=white:t=fill' -t 1 bars.mp4
$crop = (ffmpeg -nostdin -i bars.mp4 -vf cropdetect=round=2 -f null - 2>&1 | Select-String -Pattern 'crop=[0-9:]+' -AllMatches | Select-Object -Last 1).Matches[-1].Value
Record "cropdetect with Select-String ($crop)" ($crop -eq 'crop=640:200:0:80')
Step 'vidstab detect (forward slash in the filter)' { ffmpeg -nostdin -y -i shaky.mp4 -vf vidstabdetect=result=out/transforms.trf -f null - } | Out-Null
Step 'vidstab transform' { ffmpeg -nostdin -y -i shaky.mp4 -vf vidstabtransform=input=out/transforms.trf:smoothing=10,unsharp=5:5:0.8 -c:v libx264 -crf 20 -c:a copy out\stable.mp4 } | Out-Null
Record 'stabilised written' ((Test-Path out\stable.mp4) -and (Decodes out\stable.mp4))
ffmpeg @F -i shaky.mp4 -vf 'vidstabdetect=result=out\bs.trf' -f null - 2>&1 | Out-Null
Record "(claim) a backslash path inside a filter is mangled (out\bs.trf written: $(Test-Path out\bs.trf))" (-not (Test-Path out\bs.trf))

Write-Host '== references/audio.md'
$o = Step 'two-pass loudnorm' {
    $j = ffmpeg -nostdin -i talk.wav -af loudnorm=I=-16:TP=-1.5:LRA=11:print_format=json -f null - 2>&1 | Out-String
    $m = [regex]::Match($j, '(?s)\{\s*"input_i".*?\}').Value | ConvertFrom-Json
    $af = "loudnorm=I=-16:TP=-1.5:LRA=11:measured_I=$($m.input_i):measured_TP=$($m.input_tp):measured_LRA=$($m.input_lra):measured_thresh=$($m.input_thresh):offset=$($m.target_offset):linear=true"
    ffmpeg -nostdin -y -i talk.wav -af "${af}:print_format=summary" -ar 48000 out\talk-norm2.wav 2>&1 | Select-String 'Normalization Type|Output Integrated'
}
$l = Lufs out\talk-norm2.wav; Record "two-pass → $l LUFS, Linear" ([math]::Abs($l + 16) -le 0.7 -and $o -match 'Linear') $o
$af = 'loudnorm=I=-16'; $bad = "$af:print_format=summary"
Record "(claim) `"`$af:print…`" loses `$af (got '$bad'); write `"`${af}:…`"" ($bad -notmatch 'loudnorm')
$o = Step 'silencedetect' { ffmpeg -nostdin -i talk.wav -af silencedetect=noise=-40dB:d=0.5 -f null - 2>&1 | Select-String 'silence_(start|end)' }
Step 'trim silence' { ffmpeg -nostdin -y -i talk.wav -af "silenceremove=start_periods=1:start_threshold=-40dB,areverse,silenceremove=start_periods=1:start_threshold=-40dB,areverse" out\trimmed.wav } | Out-Null
Record ("silence found; trimmed {0:n2} s" -f (Dur out\trimmed.wav)) ($o -match 'silence_end' -and (Dur out\trimmed.wav) -gt 6 -and (Dur out\trimmed.wav) -lt 9)
Step 'formats' {
    ffmpeg -nostdin -y -i talk.wav -ac 1 -ar 16000 out\mono16k.wav
    ffmpeg -nostdin -y -i talk.wav -af "pan=mono|c0=c0" out\left-only.wav
    ffmpeg -nostdin -y -i talk.wav -c:a flac out\talk.flac
    ffmpeg -nostdin -y -i talk.wav -c:a libopus -b:a 48k out\talk.opus
    ffmpeg -nostdin -y -i talk.wav -c:a libmp3lame -q:a 2 out\talk.mp3
    ffmpeg -nostdin -y -i talk.wav -af "afade=t=in:d=1,afade=t=out:st=8:d=2" out\faded.wav
} | Out-Null
$m = (Streams out\mono16k.wav)[0]
Record 'mono 16 kHz, left-only, flac/opus/mp3/faded' ($m.channels -eq 1 -and $m.sample_rate -eq '16000' -and (Streams out\left-only.wav)[0].channels -eq 1 -and @('talk.flac', 'talk.opus', 'talk.mp3', 'faded.wav' | Where-Object { -not (Test-Path "out\$_") }).Count -eq 0)

Write-Host '== references/hardware.md (what this machine can do; informational)'
$encs = ffmpeg -hide_banner -encoders 2>&1 | Select-String 'nvenc|qsv|amf|_mf |d3d12va' | ForEach-Object { ($_.Line.Trim() -split '\s+')[1] }
Write-Host "  info  encoders in the build: $($encs -join ' ')"
foreach ($e in 'h264_nvenc', 'h264_qsv', 'h264_amf', 'h264_mf', 'h264_d3d12va') {
    $r = ffmpeg -nostdin -v error -f lavfi -i testsrc2=size=640x360 -t 1 -c:v $e -f null - 2>&1 | Out-String
    Write-Host ("  info  {0,-13} test encode: {1}" -f $e, $(if ($LASTEXITCODE -eq 0) { 'works' } else { "fails: $(($r.Trim() -split "`n")[0])" }))
}

Set-Location $Out
$ok = ($script:results | Where-Object { $_ }).Count
Write-Host "checks: $ok ok, $($script:results.Count - $ok) failed   (outputs: $Out)"
exit $(if ($script:results -contains $false) { 1 } else { 0 })
