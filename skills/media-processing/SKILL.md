---
name: media-processing
description: Convert, shrink, trim, join and fix video and audio files with ffmpeg and ffprobe - make videos play everywhere (H.264/AAC MP4), cut accurately, join clips that don't match, extract or replace audio, keep all audio and subtitle tracks, fix audio that is too quiet or loud (podcast/EBU R128 loudness normalisation), make GIF/WebP/MP4 animations, thumbnails and contact sheets, add or burn in subtitles, fix rotation and variable frame rate, convert iPhone HDR to SDR, and use GPU encoding (VA-API, QSV, NVENC). Not for downloading media, editing photos (image-processing), organising photo/video libraries by date (photo-organization), or transcribing speech (speech-audio).
compatibility: ffmpeg 6+ (8.0 tested); ffprobe; optional mediainfo, VA-API drivers for GPU encoding.
metadata:
  platforms: linux, windows
  requires-bins: ffmpeg
  verified-linux: "2026-12-06"
  verified-windows: "2026-12-06"
  tags: ffmpeg, ffprobe, video, audio, convert video, compress video, shrink video, trim, cut, join, concat, merge videos, extract audio, mp3, m4a, mp4, mkv, webm, h264, hevc, av1, crf, gif, webp animation, thumbnail, contact sheet, subtitles, srt, burn subtitles, loudness, normalize audio, loudnorm, lufs, rotation, variable frame rate, hdr to sdr, tonemap, hardware encoding, vaapi, nvenc, qsv, screen recording
  sources: "FFmpeg 8.0 documentation (ffmpeg, ffmpeg-filters, ffmpeg-formats), EBU R128 / tech 3341; all recipes tested 2026-12-06 with ffmpeg 8.0.1 on Ubuntu 26.04 (Intel UHD 620, iHD 26.1). Windows 11 23H2, PowerShell 7.7: ffmpeg 9.1 full build (Gyan.FFmpeg), recipes tested in PowerShell 2026-12-06; GPU encoders only in a VM without a GPU"
---

# Media processing

## 1. Inspect first

```sh
ffprobe -v error -show_entries format=duration,size,bit_rate:stream=index,codec_type,codec_name,profile,width,height,pix_fmt,r_frame_rate,avg_frame_rate,sample_rate,channels,color_transfer:stream_tags=language:stream_side_data=rotation -of compact in.mp4
ffmpeg -nostdin -v error -i in.mp4 -f null - && echo "decodes cleanly"
```

Look for: every stream (several audio tracks? subtitles?), `pix_fmt` (`yuv420p` plays everywhere;
`yuv444p`/`yuv420p10le` from screen recorders and phones often don't), **variable frame rate**
(`r_frame_rate` ≠ `avg_frame_rate`, typical of phones and screen recordings), `rotation`, and
`color_transfer` `arib-std-b67` (HLG) or `smpte2084` (PQ) = HDR.

## 2. Rules that prevent the usual failures

- **Options go before the file they apply to**: before `-i` = input options (`-ss` fast seek,
  `-f`, `-r` for raw input), after the last input = output options. Misplaced options are ignored
  or change meaning.
- **Always `-nostdin` and `-y` (overwrite) or `-n` (never).** Without them ffmpeg asks "Overwrite?
  [y/N]" and an agent's command **hangs** when stdin stays open. With `-n` or `-nostdin`, an
  existing output is **not replaced**; ffmpeg 8 (Ubuntu 26.04) **still exits 0**, ffmpeg 9 exits
  with an error ("File exists"). Check the file's time/size, not only the exit status.
- **Copy or re-encode**: `-c copy` is instant and lossless but cuts only at keyframes and fails
  when the codec doesn't fit the container ("codec not currently supported in container").
  Re-encode when cutting precisely, resizing, filtering, or changing codec.
- **Tracks**: without `-map` ffmpeg keeps **one** video and **one** audio stream and drops other
  audio tracks and subtitles silently. Keep everything with `-map 0`; MP4 needs `-c:s mov_text`
  for subtitles (SRT/ASS fit MKV).
- **Sizes must be even** for H.264/HEVC/AV1 in 4:2:0 ("height not divisible by 2"): scale with
  `-2` (`scale=-2:720`), not `-1`.
- Write to a new file, never onto the input. `-v error` keeps output readable; drop it when
  debugging.

## 3. Core recipes

```sh
mkdir -p out
ffmpeg -nostdin -y -i in.mp4 -c:v libx264 -crf 23 -preset medium -pix_fmt yuv420p -c:a aac -b:a 160k -movflags +faststart out/compatible.mp4   # plays everywhere
ffmpeg -nostdin -y -i in.mp4 -vf scale=-2:720 -c:v libx264 -crf 26 -preset slow -c:a aac -b:a 128k -movflags +faststart out/small.mp4           # smaller
ffmpeg -nostdin -y -ss 00:00:05.5 -i in.mp4 -t 3 -c:v libx264 -crf 20 -c:a aac out/cut.mp4      # exact cut: 5.5 s, 3 s long
ffmpeg -nostdin -y -ss 5 -i in.mp4 -t 10 -c copy -avoid_negative_ts make_zero out/cut-fast.mp4  # instant, starts at a keyframe
ffmpeg -nostdin -y -i in.mp4 -vn -c:a copy out/audio.m4a                     # extract AAC as-is (.m4a, not .mp3)
ffmpeg -nostdin -y -i in.mp4 -vn -c:a libmp3lame -q:a 2 out/audio.mp3        # or re-encode to MP3
ffmpeg -nostdin -y -i in.mp4 -i music.wav -map 0:v -map 1:a -c:v copy -c:a aac -shortest out/new-audio.mp4   # replace audio
ffmpeg -nostdin -y -i in.mp4 -c:v copy -an out/silent.mp4                    # remove audio
ffmpeg -nostdin -y -i in.mp4 -vf "setpts=PTS/2" -af atempo=2 out/2x.mp4      # speed 2x (atempo 0.5-100 in one step)
ffmpeg -nostdin -y -i in.mp4 -vf "crop=iw/2:ih:0:0,scale=-2:480" -c:a copy out/left-half.mp4
ffmpeg -nostdin -y -i multi.mkv -map 0 -c copy -c:s mov_text out/all-tracks.mp4   # keep every track
```

- Trimming: `-ss` before `-i` seeks fast; with re-encoding the cut is still frame-accurate. With
  `-c copy` the output starts at the keyframe before the requested time (measured: 0.5 s early,
  3.13 s instead of 3.00 s). `-t` = duration; `-to` = end time (input time when `-ss` is after
  `-i`).
- Cutting a part **out**: cut the pieces before and after, then join (section 4).
- CRF: lower = better and bigger; +6 roughly halves the size. Ranges per encoder in
  references/codecs-and-quality.md. `-preset slower` = smaller at the same quality, more time.

## 4. Joining clips

Same codec, size, frame rate and audio format (e.g. parts from one camera): concat demuxer, no
re-encode. Anything else: concat filter, which normalises each input first.

```sh
printf "file '%s'\n" part1.mp4 part2.mp4 > list.txt
ffmpeg -nostdin -y -f concat -safe 0 -i list.txt -c copy out/joined-same.mp4
ffmpeg -nostdin -y -i a.mp4 -i b.mp4 -filter_complex \
  "[0:v]scale=1280:720:force_original_aspect_ratio=decrease,pad=1280:720:-1:-1,setsar=1,fps=30[v0];[0:a]aresample=48000[a0];\
   [1:v]scale=1280:720:force_original_aspect_ratio=decrease,pad=1280:720:-1:-1,setsar=1,fps=30[v1];[1:a]aresample=48000[a1];\
   [v0][a0][v1][a1]concat=n=2:v=1:a=1[v][a]" -map "[v]" -map "[a]" -c:v libx264 -crf 20 -c:a aac out/joined.mp4
```

- The demuxer with **mismatched** clips exits 0 but writes a broken file (measured: wrong duration,
  "non monotonically increasing dts", the second clip in the first one's size). Compare the clips
  with ffprobe first.
- `-safe 0` is needed for absolute paths and names with spaces or quotes ("Unsafe file name").
  In the list, a `'` in a name is written `'\''`.
- Every input of the concat filter needs audio: add silence for clips without
  (`-f lavfi -t 5 -i anullsrc=r=48000:cl=stereo`).

## 5. Audio loudness

```sh
ffmpeg -nostdin -i talk.wav -af ebur128=framelog=quiet -f null - 2>&1 | grep -A2 "Integrated loudness"   # measure
ffmpeg -nostdin -y -i talk.wav -af loudnorm=I=-16:TP=-1.5:LRA=11 -ar 48000 out/talk-norm.wav             # one pass
```

- Targets: podcasts/voice **-16 LUFS** (stereo), streaming music about -14, broadcast (EBU R128)
  -23; true peak -1.5 to -1 dBTP.
- **`loudnorm` resamples to 192 kHz**: always add `-ar 48000` (or 44100).
- One pass adjusts gain dynamically (can pump on music). For exact, linear gain use two passes:
  references/audio.md.
- Other audio tasks (silence trimming, channels, sample rates, noise): references/audio.md.

## 6. Checking results

- `ffprobe` the output: codecs, size, duration (compare with what was asked), all expected
  streams; `ffmpeg -nostdin -v error -i out.mp4 -f null -` must print nothing.
- Quality vs the source: `ffmpeg -nostdin -i out.mp4 -i src.mp4 -lavfi psnr -f null -` (same size
  and frame count; Ubuntu's ffmpeg has `psnr`/`ssim`, not `libvmaf`).
- Look at it: `ffmpeg -nostdin -y -ss 3 -i out.mp4 -frames:v 1 -update 1 frame.png`, then read the
  image (colours, rotation, subtitles, black borders).
- Report file sizes before/after and what changed.

## 7. More

- `references/web-and-sharing.md` — size limits for sharing, GIF/WebP/MP4 animations, thumbnails,
  contact sheets, subtitles (soft and burned in).
- `references/codecs-and-quality.md` — CRF per encoder, H.264/HEVC/AV1/VP9, rotation, variable
  frame rate, HDR → SDR, deinterlace, stabilise, denoise.
- `references/audio.md` — two-pass loudness, silence, channels, formats, sox.
- `references/hardware.md` — GPU encoding: what the GPU can do, VA-API/QSV/NVENC commands, quality.
