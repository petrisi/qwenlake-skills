## Linux: install

| Family | Packages |
|---|---|
| Debian, Ubuntu | `ffmpeg` (includes ffprobe, x264, x265, SVT-AV1, VP9, Opus, zscale, libplacebo, vidstab); optional `mediainfo`; GPU: `vainfo` + `intel-media-va-driver-non-free` (Intel, full encoding; the default `intel-media-va-driver` lacks HEVC encoding on older GPUs) or `mesa-va-drivers` (AMD) |
| Fedora | `ffmpeg` from RPM Fusion (Fedora's own `ffmpeg-free` lacks the x264/x265 encoders); `libva-intel-media-driver` |
| Arch | `ffmpeg`, `intel-media-driver` or `libva-mesa-driver` |

Ask before installing. `ffmpeg -version` shows the version and `--enable-…` build options;
`ffmpeg -hide_banner -filters | grep NAME` whether a filter exists (Ubuntu's build has no
`libvmaf`).

## Linux: notes

- Snap/Flatpak ffmpeg builds can't see files outside the home folder or `/dev/dri`: use the
  distribution package for GPU work.
- Long encodes: run them in the background with a log
  (`ffmpeg -nostdin -y … > out/encode.log 2>&1 &`) and watch the log; `-progress out/p.txt`
  writes machine-readable progress (`out_time=`, `progress=end`).
- `nice -n 10 ffmpeg …` keeps the desktop responsive during long software encodes.
