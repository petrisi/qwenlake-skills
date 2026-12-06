# Audio

## Two-pass loudness normalisation (linear gain)

Pass 1 measures; pass 2 applies a fixed gain with those values (`linear=true`), so music
dynamics are untouched. Falls back to dynamic mode when the target can't be reached without
exceeding the true-peak limit (then raise TP or lower I).

```sh
mkdir -p out
ffmpeg -nostdin -i talk.wav -af loudnorm=I=-16:TP=-1.5:LRA=11:print_format=json -f null - 2>&1 | sed -n '/^{/,/^}/p' > out/loudness.json
AF=$(python3 -c "import json; j=json.load(open('out/loudness.json')); print('loudnorm=I=-16:TP=-1.5:LRA=11:measured_I=%s:measured_TP=%s:measured_LRA=%s:measured_thresh=%s:offset=%s:linear=true' % (j['input_i'], j['input_tp'], j['input_lra'], j['input_thresh'], j['target_offset']))")
ffmpeg -nostdin -y -i talk.wav -af "$AF:print_format=summary" -ar 48000 out/talk-norm2.wav 2>&1 | grep -E "Normalization Type|Output Integrated"
ffmpeg -nostdin -i out/talk-norm2.wav -af ebur128=framelog=quiet -f null - 2>&1 | grep -A2 "Integrated loudness"
```

"Normalization Type: Linear" confirms linear gain ("Dynamic" = fell back). The measured values
belong to that one file: applying them to other audio gives wrong levels. For a video, keep the
picture: `-i in.mp4 -af "$AF" -ar 48000 -c:v copy -c:a aac -b:a 160k`.

## Silence

```sh
ffmpeg -nostdin -i talk.wav -af silencedetect=noise=-40dB:d=0.5 -f null - 2>&1 | grep -E "silence_(start|end)"
ffmpeg -nostdin -y -i talk.wav -af "silenceremove=start_periods=1:start_threshold=-40dB,areverse,silenceremove=start_periods=1:start_threshold=-40dB,areverse" out/trimmed.wav
```

The second line trims silence at the start and the end only (reverse, trim the start again,
reverse back); pauses inside stay.

## Channels, rates, formats

```sh
ffmpeg -nostdin -y -i talk.wav -ac 1 -ar 16000 out/mono16k.wav          # speech recognition input
ffmpeg -nostdin -y -i talk.wav -af "pan=mono|c0=c0" out/left-only.wav     # keep the left channel
ffmpeg -nostdin -y -i talk.wav -c:a flac out/talk.flac                    # lossless, ~half of WAV
ffmpeg -nostdin -y -i talk.wav -c:a libopus -b:a 48k out/talk.opus        # voice, very small
ffmpeg -nostdin -y -i talk.wav -c:a libmp3lame -q:a 2 out/talk.mp3        # VBR ~190 kbit/s, plays everywhere
ffmpeg -nostdin -y -i talk.wav -af "afade=t=in:d=1,afade=t=out:st=8:d=2" out/faded.wav
```

- A mono recording with sound on one side only (a stereo file from one mic): `pan=mono|c0=c0`
  (or `c1` for the right).
- `-q:a` for MP3 is VBR (0 best, 9 smallest); `-b:a` gives constant bitrate.
- `sox` (package `sox`) handles audio-only conversions too, but has no EBU R128 loudness
  measurement: use ffmpeg for loudness targets.
