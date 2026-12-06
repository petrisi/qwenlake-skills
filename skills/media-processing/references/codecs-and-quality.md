# Codecs, quality and problem sources

## Quality settings per encoder

| Encoder | Quality option (default) | Typical range | Notes |
|---|---|---|---|
| `libx264` (H.264) | `-crf 23` | 18 (near lossless) - 28 | plays everywhere; `-preset` ultrafast…veryslow |
| `libx265` (HEVC) | `-crf 28` | 22-32 | ~same quality as x264 CRF-6 at smaller size; add `-tag:v hvc1` for Apple players |
| `libsvtav1` (AV1) | `-crf 35` | 25-45 | `-preset 6-8` (lower = slower/smaller); browsers, new phones |
| `libvpx-vp9` (VP9) | `-crf 31 -b:v 0` | 15-40 | `-b:v 0` needed for constant quality up to ffmpeg 7 (default with `-crf` in 8; harmless); WebM with Opus |
| `aac` (audio) | `-b:a 128k` | 96-192k | MP4/M4A |
| `libopus` (audio) | `-b:a 96k` | 32k voice - 160k | WebM/MKV/Ogg; best quality per bit |

Pixel format: add `-pix_fmt yuv420p` when the source is 10-bit, 4:2:2 or 4:4:4 (screen
recorders, phones) and the result must play in browsers, QuickTime or older TVs.

```sh
mkdir -p out
ffmpeg -nostdin -y -i in.mp4 -c:v libx265 -crf 28 -preset medium -tag:v hvc1 -c:a copy out/hevc.mp4
ffmpeg -nostdin -y -i in.mp4 -c:v libsvtav1 -crf 35 -preset 8 -c:a libopus -b:a 96k out/av1.webm
ffmpeg -nostdin -y -i in.mp4 -c:v libvpx-vp9 -crf 31 -b:v 0 -row-mt 1 -c:a libopus -b:a 96k out/vp9.webm
```

## Variable frame rate (phones, screen recordings)

`r_frame_rate` ≠ `avg_frame_rate` in ffprobe. Editors and some players drift audio out of sync or
stutter. Convert to constant frame rate:

```sh
ffmpeg -nostdin -y -i vfr.mp4 -fps_mode cfr -r 30 -c:v libx264 -crf 20 -c:a aac out/cfr.mp4
```

(`-vsync` is the deprecated name of `-fps_mode` and prints a warning in ffmpeg 8.)

## Rotation

Phones store rotation as metadata (ffprobe `rotation=90` or `-90`). Re-encoding applies it (the
output is upright, e.g. 360x640, without the flag); `-c copy` keeps the flag. To fix a wrong flag
without re-encoding, set it as an input option:

```sh
ffmpeg -nostdin -y -display_rotation 0 -i rotated.mp4 -c copy out/rotation-cleared.mp4
ffmpeg -nostdin -y -display_rotation 90 -i in.mp4 -c copy out/rotation-set.mp4      # set a flag (90 = counter-clockwise)
ffmpeg -nostdin -y -i in.mp4 -vf "transpose=1" -c:v libx264 -crf 20 -c:a copy out/turned.mp4   # turn the pixels 90° clockwise
```

`transpose` on a file that has a rotation flag turns it twice (the flag is applied first): add
`-noautorotate` before `-i` to work on the stored pixels only.

## HDR (iPhone HLG, HDR10) → SDR

Signs: `color_transfer=arib-std-b67` (HLG) or `smpte2084` (PQ), `bt2020`, 10-bit. Converted
without tone mapping, real HDR footage looks **washed out and grey** (measured on SDR converted to
HLG: saturation 39 vs 65 tone-mapped), and the file keeps HDR tags that confuse players.

```sh
ffmpeg -nostdin -y -i hdr.mp4 -vf "zscale=t=linear:npl=100,format=gbrpf32le,zscale=p=bt709,tonemap=hable:desat=0,zscale=t=bt709:m=bt709:r=tv,format=yuv420p" -c:v libx264 -crf 20 -c:a copy out/sdr.mp4
ffmpeg -nostdin -y -i hdr.mp4 -vf "libplacebo=colorspace=bt709:color_primaries=bt709:color_trc=bt709:range=tv:format=yuv420p" -c:v libx264 -crf 20 -c:a copy out/sdr-placebo.mp4
```

- Check the result: tags must read `bt709` (ffprobe) and a frame should look natural. `hable` is
  slightly dark; `tonemap=mobius` keeps more brightness. libplacebo gives the best result where it
  runs: it needs Vulkan 1.2, which Linux provides without a GPU through Mesa's CPU driver
  (lavapipe, package `mesa-vulkan-drivers`); elsewhere (Windows VMs, remote sessions) it fails
  with "Instance API version 1.0.0 is lower than the minimum required": use the zscale line.
- zscale needs to know the input's colours: "no path between colorspaces" means the input is
  untagged (ffprobe shows `unknown`). Tag the frames first by putting
  `setparams=color_trc=arib-std-b67:color_primaries=bt2020:colorspace=bt2020nc,` (HLG; PQ:
  `color_trc=smpte2084`) at the start of the filter chain. Giving zscale only `tin/pin/min` is not
  enough (its outputs still default to the unknown input values).
- Dolby Vision from iPhones (profile 8.4) has an HLG base layer, so the same recipe is reported to
  work (not tested here: check a frame).

## Problem sources

```sh
ffmpeg -nostdin -y -i interlaced.mp4 -vf bwdif -c:v libx264 -crf 20 -c:a copy out/deinterlaced.mp4   # TV/camcorder "comb" lines
ffmpeg -nostdin -y -i in.mp4 -vf hqdn3d -c:v libx264 -crf 20 -c:a copy out/denoised.mp4
ffmpeg -nostdin -i in.mp4 -vf cropdetect=round=2 -t 5 -f null - 2>&1 | grep -o "crop=[0-9:]*" | tail -1   # find black bars (round=2: exact; default rounds to 16)
ffmpeg -nostdin -y -i shaky.mp4 -vf vidstabdetect=result=out/transforms.trf -f null -
ffmpeg -nostdin -y -i shaky.mp4 -vf vidstabtransform=input=out/transforms.trf:smoothing=10,unsharp=5:5:0.8 -c:v libx264 -crf 20 -c:a copy out/stable.mp4
```
