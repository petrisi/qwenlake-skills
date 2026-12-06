# Web and sharing

## Fit a size limit (chat apps, issue trackers, e-mail)

Work out the video bitrate from the limit and the duration, then encode in two passes so the size
lands close to it (CRF can't promise a size).

```sh
mkdir -p out
LIMIT_MB=8; AUDIO_K=96
DUR=$(ffprobe -v error -show_entries format=duration -of csv=p=0 in.mp4)
VIDEO_K=$(python3 -c "print(int($LIMIT_MB*8192*0.97/$DUR - $AUDIO_K))")   # 3 % muxing margin
ffmpeg -nostdin -y -i in.mp4 -vf scale=-2:720 -c:v libx264 -preset medium -b:v ${VIDEO_K}k -pass 1 -passlogfile out/x264 -an -f null /dev/null
ffmpeg -nostdin -y -i in.mp4 -vf scale=-2:720 -c:v libx264 -preset medium -b:v ${VIDEO_K}k -pass 2 -passlogfile out/x264 -c:a aac -b:a ${AUDIO_K}k -movflags +faststart out/fits.mp4
```

Simple content (screen recordings, slides) may come out well under the limit: the encoder
doesn't waste bits it doesn't need. If the result is far below the limit and visibly worse than
wanted, encode with CRF instead and step it (e.g. 23, 26, 29) until the size fits. If `VIDEO_K` comes out below ~300 for 720p, lower the
resolution (`scale=-2:480`) or the frame rate (`fps=15` for screen recordings) instead of
starving the encoder.

## Animations: GIF, WebP, MP4

```sh
ffmpeg -nostdin -y -ss 2 -t 4 -i in.mp4 -vf "fps=12,scale=480:-1:flags=lanczos,split[a][b];[a]palettegen=stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4" -loop 0 out/clip.gif
ffmpeg -nostdin -y -ss 2 -t 4 -i in.mp4 -vf "fps=12,scale=480:-1" -c:v libwebp -q:v 70 -loop 0 -an out/clip.webp
ffmpeg -nostdin -y -ss 2 -t 4 -i in.mp4 -vf "fps=12,scale=480:-2" -c:v libx264 -crf 26 -pix_fmt yuv420p -an -movflags +faststart out/clip.mp4
```

- GIF without its own palette (`palettegen`/`paletteuse`) gets a fixed 256-colour palette:
  visible dither noise on flat colours. With it, clean colours but often a bigger file.
- Measured on a 3 s test clip: GIF 300-490 KB, WebP 200 KB, MP4 70 KB. Where the target accepts
  video (GitHub, most chats, web pages via `<video autoplay muted loop>`), MP4 is far smaller.

## Thumbnails and contact sheets

```sh
ffmpeg -nostdin -y -ss 00:00:03 -i in.mp4 -frames:v 1 -update 1 out/thumb.jpg                     # frame at 3 s
ffmpeg -nostdin -y -i in.mp4 -vf "thumbnail=100,scale=640:-1" -frames:v 1 -update 1 out/best.jpg  # representative frame
ffmpeg -nostdin -y -i in.mp4 -vf "fps=1/2,scale=320:-1,tile=5x2" -frames:v 1 -update 1 out/sheet.png   # one frame per 2 s, 5x2 grid
mkdir -p out/scenes && ffmpeg -nostdin -y -i in.mp4 -vf "select='gt(scene,0.3)',scale=640:-1" -fps_mode vfr out/scenes/%03d.jpg
```

- `-update 1` (or `%03d` in the name) for image outputs; without it ffmpeg 8 warns that the
  name has no frame-number pattern.
- `tile=CxR` needs C×R frames: pick `fps` from the duration (`fps=10/DURATION` for 10 frames).
- Scene threshold 0.3 suits cuts in edited video; lower (0.1) for screen recordings.

## Subtitles

```sh
ffmpeg -nostdin -y -i in.mp4 -i subs.srt -map 0 -map 1 -c copy -c:s mov_text -metadata:s:s:0 language=eng out/soft-subs.mp4   # switchable
ffmpeg -nostdin -y -i in.mp4 -i subs.srt -map 0 -map 1 -c copy out/soft-subs.mkv                                              # MKV keeps SRT
cp subs.srt burn.srt && ffmpeg -nostdin -y -i in.mp4 -vf "subtitles=burn.srt:force_style='FontSize=24,Outline=2'" -c:a copy out/burned.mp4
ffmpeg -nostdin -y -i out/soft-subs.mkv -map 0:s:0 out/extracted.srt                                                          # subtitles out
```

- Burned-in subtitles (`subtitles=` filter) are part of the picture: always visible, need a
  re-encode. The filter's file name is parsed twice (filter graph, then option): spaces, `'`, `:`
  and `\` break it ("Error opening output files: Invalid argument"). Copy the file to a plain name
  in the working folder as above; on Windows also avoid the drive letter (`C\:`).
- Soft subtitles: MP4 only takes `mov_text`; MKV takes SRT/ASS as they are.
- Subtitle timing off by a constant: `-itsoffset 1.5 -i subs.srt` (before that input).
