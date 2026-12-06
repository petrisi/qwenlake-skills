## Windows: install

Ask before installing. `winget install --id Gyan.FFmpeg -e`: the full build (ffmpeg 9.1 when
tested) with ffprobe, x264/x265, SVT-AV1, VP9, Opus, zscale, libplacebo, vidstab, libass and also
`libvmaf`. Check with `ffmpeg -version`.

ffmpeg 9 refuses an existing output under `-n` (or a closed stdin without `-y`): "File exists",
exit code -17. The file is still not replaced.

## Windows: PowerShell

- Filter graphs go in quotes as one string (no `\` line continuation; PowerShell continues lines
  with a backtick outside strings). Null output: `-f null -` or `-f null NUL`.
- **Variables before a colon need braces**: `"${af}:print_format=summary"`; `"$af:…"` is read as a
  drive-qualified variable and comes out empty.
- `grep` → `2>&1 | Select-String 'Integrated loudness' -Context 0,2`; whole output as text:
  `2>&1 | Out-String`.
- **Paths inside filters** (`subtitles=`, `vidstabdetect=result=`): forward slashes only (a
  backslash is an escape there: `out\x.trf` is silently mangled), best relative
  (`subtitles=burn.srt`). An absolute path needs the colon escaped and quoted inside the filter:
  `-vf "subtitles='C\:/Users/me/subs.srt'"` (or unquoted `C\\:`); `C:/…` and `C\:/…` fail with
  "Unable to parse original_size".
- libplacebo needs a Vulkan 1.2 GPU driver. Without one (VMs, remote sessions) it fails with
  "Instance API version 1.0.0 is lower than the minimum required…": use the zscale HDR recipe.

```powershell
New-Item -ItemType Directory -Force out | Out-Null
Set-Content list.txt "file 'part1.mp4'", "file 'part2.mp4'"      # concat list (UTF-8)
ffmpeg -nostdin -y -f concat -safe 0 -i list.txt -c copy out\joined-same.mp4
$dur = [double](ffprobe -v error -show_entries format=duration -of csv=p=0 in.mp4)
$videoK = [int](8 * 8192 * 0.97 / $dur - 96)                        # 8 MB limit, 96k audio
ffmpeg -nostdin -y -i in.mp4 -vf scale=-2:720 -c:v libx264 -b:v "${videoK}k" -pass 1 -passlogfile out\x264 -an -f null NUL
ffmpeg -nostdin -y -i in.mp4 -vf scale=-2:720 -c:v libx264 -b:v "${videoK}k" -pass 2 -passlogfile out\x264 -c:a aac -b:a 96k -movflags +faststart out\fits.mp4
```

Two-pass loudness (references/audio.md) in PowerShell:

```powershell
$log = ffmpeg -nostdin -i talk.wav -af loudnorm=I=-16:TP=-1.5:LRA=11:print_format=json -f null - 2>&1 | Out-String
$m = [regex]::Match($log, '(?s)\{\s*"input_i".*?\}').Value | ConvertFrom-Json
$af = "loudnorm=I=-16:TP=-1.5:LRA=11:measured_I=$($m.input_i):measured_TP=$($m.input_tp):measured_LRA=$($m.input_lra):measured_thresh=$($m.input_thresh):offset=$($m.target_offset):linear=true"
ffmpeg -nostdin -y -i talk.wav -af "${af}:print_format=summary" -ar 48000 out\talk-norm2.wav 2>&1 | Select-String 'Normalization Type|Output Integrated'
```

## Windows: GPU encoding

The build has `h264_nvenc`/`hevc_nvenc`/`av1_nvenc` (NVIDIA), `h264_qsv` (Intel), `h264_amf`
(AMD), `h264_mf` (Media Foundation) and `h264_d3d12va`. Which work depends on the GPU and driver:
test with a one-second encode,
`ffmpeg -nostdin -v error -f lavfi -i testsrc2=size=640x360 -t 1 -c:v h264_nvenc -f null -`.
Errors when the hardware or driver is missing: "Cannot load nvcuda.dll" (NVENC), "Error creating
a MFX session: -9" (QSV), "DLL amfrt64.dll failed to open" (AMF). `h264_mf` works even without a
GPU (Windows' own encoder), so it is not proof of hardware encoding.
