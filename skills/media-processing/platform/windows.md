## Windows (unverified)

- Install: `winget install Gyan.FFmpeg` (full build with ffprobe; adds to PATH, new terminal
  needed). Check with `ffmpeg -version`.
- PowerShell: quote filter graphs with single quotes (`-vf 'scale=-2:720'`); inside them `'`
  is doubled. In cmd.exe use double quotes and `^` for line continuation; `%` in output
  patterns (`%03d.jpg`) must be `%%` inside .bat files.
- `-f null -` works; `/dev/null` does not: use `NUL` for two-pass logs (`-f null NUL`).
- Paths in filters (`subtitles=`, `vidstabdetect=result=`): the drive colon must be escaped
  (`C\:/Users/me/subs.srt`), so prefer copying the file to the working folder and using a plain
  relative name.
- GPU encoders: `h264_nvenc`/`hevc_nvenc` (NVIDIA), `h264_qsv` (Intel, no extra runtime needed on
  Windows), `h264_amf` (AMD). Test with a one-second encode first (references/hardware.md).
