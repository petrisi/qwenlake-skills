# GPU encoding

GPU encoders are fast and use little CPU or battery, but give **lower quality per size** than
x264/x265 (example measurements, H.264 on an Intel UHD 620 vs x264 `-preset medium` at about the
same size: 1.3 dB lower PSNR on detailed content, 0.2 dB on simple test patterns). Use them for
speed (long recordings, many files, live), software encoders for the best quality per byte.

## What can this machine do?

```sh
ffmpeg -hide_banner -encoders 2>/dev/null | grep -E "vaapi|nvenc|qsv|amf|videotoolbox"   # built into ffmpeg
ls /dev/dri/ 2>/dev/null                                                                # Linux render nodes
ffmpeg -nostdin -v error -f lavfi -i testsrc2=size=640x360 -t 1 -vaapi_device /dev/dri/renderD128 -vf format=nv12,hwupload -c:v h264_vaapi -f null - && echo "VA-API H.264 works"
```

An encoder in ffmpeg's list says nothing about the hardware: **a test encode is the only real
check.** Examples: the NVIDIA Quadro P520 (GP108) has no video encoder at all, so `h264_nvenc`
fails; on Intel, Debian/Ubuntu's default `intel-media-va-driver` offers only low-power H.264
encoding on older GPUs, `intel-media-va-driver-non-free` adds HEVC, VP8 and MPEG-2
(`vainfo` lists `VAEntrypointEncSlice*` lines for what can be encoded).

## VA-API (Intel, AMD; Linux)

```sh
mkdir -p out
ffmpeg -nostdin -y -vaapi_device /dev/dri/renderD128 -i in.mp4 -vf "format=nv12,hwupload" -c:v h264_vaapi -qp 24 -c:a copy out/gpu-h264.mp4
ffmpeg -nostdin -y -hwaccel vaapi -hwaccel_device /dev/dri/renderD128 -hwaccel_output_format vaapi -i in.mp4 -vf "scale_vaapi=w=-2:h=720" -c:v h264_vaapi -qp 24 -c:a copy out/gpu-720p.mp4
ffmpeg -nostdin -y -vaapi_device /dev/dri/renderD128 -i in.mp4 -vf "format=nv12,hwupload" -c:v h264_vaapi -b:v 3M -maxrate 4M -c:a copy out/gpu-3mbit.mp4
```

- The first line encodes on the GPU (CPU decodes); the second keeps the whole pipeline on the GPU
  (decode, scale, encode): fastest, but CPU filters can't be used in between.
- Quality: `-qp` (lower = better, ~20-28) or a bitrate (`-b:v`, `-maxrate`). There is no `-crf`.
- With two GPUs (laptop iGPU + discrete), pick the render node of the right one:
  `ls -l /dev/dri/by-path/` maps PCI addresses (from `lspci`) to `renderD12x`.
- "Permission denied" on `/dev/dri/renderD128`: the user must be in group `render` (or `video`).
- `hevc_vaapi` "No usable encoding entrypoint found": the driver/GPU can't encode HEVC (see above).

## NVIDIA (NVENC), Intel QSV, others

```text
ffmpeg -nostdin -y -i in.mp4 -c:v h264_nvenc -preset p5 -cq 23 -c:a copy out.mp4        # NVIDIA, GTX 10xx+/RTX (not GP108)
ffmpeg -nostdin -y -i in.mp4 -c:v hevc_nvenc -preset p5 -cq 26 -tag:v hvc1 -c:a copy out.mp4
ffmpeg -nostdin -y -i in.mp4 -c:v av1_nvenc -preset p5 -cq 30 -c:a copy out.mp4          # RTX 40xx and newer
ffmpeg -nostdin -y -init_hw_device qsv=hw -filter_hw_device hw -i in.mp4 -vf "format=nv12,hwupload=extra_hw_frames=64" -c:v h264_qsv -global_quality 24 out.mp4
```

- NVENC needs the proprietary driver. Measured on an RTX 4090 and 5090 (driver 610.74, ffmpeg 9.1,
  Windows): H.264, HEVC and AV1 at 200+ fps for 1080p; 10 parallel encodes on one card all worked
  (no session limit reached at 10; older consumer drivers allowed only 3-5). With several cards, `-gpu 1`
  picks the second. At the same PSNR `h264_nvenc -preset p5` needed ~17 % more bitrate than x264
  `-preset medium`; `-preset p7 -tune hq -multipass fullres` closes most of the gap.
- QSV on Linux needs Intel's runtime: `libmfx-gen1.2` (Intel VPL) supports 11th-gen (Tiger Lake)
  GPUs and newer; the older Media SDK runtime isn't packaged in current Ubuntu. On older Intel
  GPUs use VA-API: same hardware. ("Failed to set value 'qsv=hw' for option 'init_hw_device'"
  = no runtime; "Error creating a MFX session: -9" = runtime present, GPU too old.)
- The QSV command is not tested here (no capable hardware); check with a test encode.
- Windows: `h264_nvenc`, `h264_qsv`, `h264_amf` (AMD); macOS: `h264_videotoolbox`.
