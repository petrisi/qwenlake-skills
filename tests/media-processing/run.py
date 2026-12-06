#!/usr/bin/env python3
"""Run every sh block of the media-processing skill verbatim, in order, against generated media,
and check the outputs with ffprobe/ffmpeg after each relevant block.
Usage: tests/media-processing/run.py [outdir]   (exit 0 = all passed)

Needs ffmpeg 8 (x264, x265, SVT-AV1, VP9, Opus, zscale, libplacebo, vidstab) and, for
references/hardware.md, a VA-API device at /dev/dri/renderD128 (skipped if missing).
"""
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

SKILL = Path(__file__).resolve().parents[2] / "skills" / "media-processing"
out = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(tempfile.mkdtemp())
out.mkdir(parents=True, exist_ok=True)
results = []
F = "ffmpeg -hide_banner -nostdin -y -v error"


def sh(cmd, cwd, check=True):
    r = subprocess.run(["bash", "-c", cmd], cwd=cwd, capture_output=True, text=True)
    if check and r.returncode != 0:
        raise RuntimeError(f"{cmd}\n{r.stdout}{r.stderr}")
    return r


def record(name, ok, detail=""):
    results.append(bool(ok))
    print(f"  {'ok  ' if ok else 'FAIL'}  {name}{'' if ok else '  — ' + str(detail)[-400:]}")


def probe(p):
    r = subprocess.run(["ffprobe", "-v", "error", "-show_format", "-show_streams", "-of", "json", str(p)], capture_output=True, text=True)
    return json.loads(r.stdout or "{}")


def streams(p, kind=None):
    return [s for s in probe(p).get("streams", []) if kind is None or s["codec_type"] == kind]


def dur(p):
    return float(probe(p).get("format", {}).get("duration", 0))


def lufs(p, cwd):
    r = sh(f"ffmpeg -nostdin -i {p} -af ebur128=framelog=quiet -f null - 2>&1 | grep -E '^ +I:' | tail -1", cwd)
    return float(r.stdout.split()[1])


def decodes(p, cwd):
    return sh(f"ffmpeg -nostdin -v error -i {p} -f null -", cwd, check=False).stderr.strip() == ""


def fixtures(d):
    d.mkdir(parents=True, exist_ok=True)
    seg = "[{i}:v]scale=1280:720,setsar=1,fps=30,format=yuv420p[v{i}]"
    srcs = ["testsrc2=size=1280x720:rate=30", "smptehdbars=size=1280x720:rate=30", "testsrc=size=1280x720:rate=30", "rgbtestsrc=size=1280x720:rate=30"]
    inputs = " ".join(f"-f lavfi -t 5 -i {s}" for s in srcs)
    graph = ";".join(seg.format(i=i) for i in range(4)) + ";[v0][v1][v2][v3]concat=n=4:v=1:a=0[v]"
    sh(f"{F} {inputs} -f lavfi -t 20 -i sine=f=440:sample_rate=48000 -filter_complex '{graph}' -map '[v]' -map 4:a -c:v libx264 -g 150 -c:a aac in.mp4", d)  # 20 s, 4 scenes, keyframes every 5 s
    (d / "subs.srt").write_text("1\n00:00:00,500 --> 00:00:04,000\nHello subtitles\n")
    sh(f"{F} -f lavfi -i testsrc2=size=320x240:rate=25 -f lavfi -i sine=f=440 -f lavfi -i sine=f=880 -i subs.srt -t 5 -map 0 -map 1 -map 2 -map 3 -c:v libx264 -c:a aac -c:s srt -metadata:s:a:0 language=eng -metadata:s:a:1 language=fin multi.mkv", d)
    sh(f"{F} -f lavfi -i sine=f=880:sample_rate=48000 -t 10 music.wav", d)
    for n, f in (("part1", 440), ("part2", 550)):
        sh(f"{F} -f lavfi -i testsrc2=size=640x360:rate=30 -f lavfi -i sine=f={f}:sample_rate=48000 -t 3 -c:v libx264 -c:a aac {n}.mp4", d)
    sh(f"{F} -f lavfi -i testsrc2=size=1280x720:rate=30 -f lavfi -i sine=f=440:sample_rate=48000 -t 3 -c:v libx264 -c:a aac a.mp4", d)
    sh(f"{F} -f lavfi -i testsrc=size=1920x1080:rate=25 -f lavfi -i sine=f=660:sample_rate=44100 -t 3 -c:v libx264 -c:a aac b.mp4", d)
    # quiet "speech": 1 s silence, 7 s tone+noise bursts, 2 s silence
    sh(f"{F} -f lavfi -i \"aevalsrc='if(between(t,1,8),(0.05*sin(2*PI*220*t)+0.02*(random(0)-0.5))*(0.6+0.4*sin(2*PI*1.5*t)),0)':s=48000:d=10\" -ac 2 talk.wav", d)
    sh(f"{F} -f lavfi -i testsrc2=size=640x360:rate=60 -t 4 -vf \"setpts='if(lt(T,2),PTS,PTS+(N-120)*0.5/TB/60)'\" -fps_mode vfr -c:v libx264 vfr.mp4", d)
    sh(f"{F} -f lavfi -i testsrc2=size=640x360:rate=30 -t 2 -c:v libx264 land.mp4 && {F} -display_rotation 90 -i land.mp4 -c copy rotated.mp4", d)
    sh(f"{F} -f lavfi -i testsrc2=size=1280x720:rate=30 -t 2 -vf \"zscale=tin=bt709:pin=bt709:min=bt709:rin=tv:t=arib-std-b67:p=bt2020:m=bt2020nc:r=tv,format=yuv420p10le\" -c:v libx265 -x265-params log-level=error:colorprim=bt2020:transfer=arib-std-b67:colormatrix=bt2020nc -tag:v hvc1 hdr.mp4", d)
    sh(f"{F} -f lavfi -i testsrc2=size=720x576:rate=50 -t 2 -vf tinterlace=mode=interleave_top,setfield=tff -c:v libx264 -flags +ilme+ildct interlaced.mp4", d)
    sh(f"{F} -f lavfi -i testsrc2=size=680x400:rate=30 -t 3 -vf \"crop=640:360:20+15*sin(n/2):20+12*cos(n/3)\" -c:v libx264 shaky.mp4", d)


def blocks(md):
    return re.findall(r"```sh\n(.*?)```", md.read_text(), re.S)


def run_doc(name, md, d, after, skip=None):
    for i, b in enumerate(blocks(md), 1):
        if skip and skip(i):
            print(f"  skip  {name}: block {i}")
            continue
        r = sh("set -e\n" + b, d, check=False)
        record(f"{name}: block {i} runs verbatim", r.returncode == 0, r.stderr or r.stdout)
        if i in after:
            after[i](r)


d = out / "work"
fixtures(d)
o = d / "out"


def after_inspect(r):
    record("ffprobe shows all streams and 'decodes cleanly'", "codec_name=h264" in r.stdout and "codec_name=aac" in r.stdout and "decodes cleanly" in r.stdout, r.stdout[-300:])


def after_core(r):
    v = streams(o / "compatible.mp4", "video")[0]
    head = (o / "compatible.mp4").read_bytes()[:200000]
    record("compatible: h264 yuv420p + aac, moov before mdat (faststart)", v["codec_name"] == "h264" and v["pix_fmt"] == "yuv420p" and streams(o / "compatible.mp4", "audio")[0]["codec_name"] == "aac" and 0 <= head.find(b"moov") < head.find(b"mdat"))
    s = streams(o / "small.mp4", "video")[0]
    record(f"small: 720p, even width ({s['width']}x{s['height']}), smaller", s["height"] == 720 and s["width"] % 2 == 0 and (o / "small.mp4").stat().st_size < (o / "compatible.mp4").stat().st_size)
    record(f"exact cut: 3.00 s ({dur(o / 'cut.mp4'):.3f})", abs(dur(o / "cut.mp4") - 3.0) < 0.05)
    record(f"fast cut: starts at keyframe, ~10 s ({dur(o / 'cut-fast.mp4'):.2f})", 9.9 < dur(o / "cut-fast.mp4") < 10.6 and float(probe(o / "cut-fast.mp4")["format"].get("start_time", 0)) >= 0)
    record("audio.m4a is AAC copied, audio.mp3 is MP3", streams(o / "audio.m4a")[0]["codec_name"] == "aac" and streams(o / "audio.mp3")[0]["codec_name"] == "mp3")
    record(f"new audio: -shortest = 10 s ({dur(o / 'new-audio.mp4'):.2f})", abs(dur(o / "new-audio.mp4") - 10) < 0.2)
    record("silent: no audio stream", streams(o / "silent.mp4", "audio") == [])
    record(f"2x: 10 s ({dur(o / '2x.mp4'):.2f})", abs(dur(o / "2x.mp4") - 10) < 0.2)
    s = streams(o / "left-half.mp4", "video")[0]
    record(f"crop+scale: {s['width']}x{s['height']}", (s["width"], s["height"]) == (426, 480))
    kinds = [x["codec_type"] + ":" + x["codec_name"] for x in streams(o / "all-tracks.mp4")]
    record(f"-map 0: all tracks kept {kinds}", kinds.count("audio:aac") == 2 and "subtitle:mov_text" in kinds)


def after_join(r):
    record(f"concat demuxer (same format): 6 s ({dur(o / 'joined-same.mp4'):.2f})", abs(dur(o / "joined-same.mp4") - 6) < 0.15 and decodes("out/joined-same.mp4", d))
    s = streams(o / "joined.mp4", "video")[0]
    record(f"concat filter (mismatched): 6 s 1280x720, decodes cleanly ({dur(o / 'joined.mp4'):.2f})", abs(dur(o / "joined.mp4") - 6) < 0.15 and (s["width"], s["height"]) == (1280, 720) and decodes("out/joined.mp4", d))
    bad = sh(f"{F} -f concat -i bad.txt -c copy bad.mp4; ffmpeg -nostdin -v error -i bad.mp4 -f null - 2>&1 | head -2", d, check=False) if (d / "bad.txt").write_text("file 'a.mp4'\nfile 'b.mp4'\n") else None
    record("(claim) demuxer with mismatched clips: broken output", "non monotonically" in bad.stdout or abs(dur(d / "bad.mp4") - 6) > 0.3, bad.stdout)


def after_loud(r):
    v = lufs("out/talk-norm.wav", d)
    record(f"one-pass loudnorm → {v} LUFS (target -16), 48 kHz", abs(v + 16) <= 1.0 and streams(o / "talk-norm.wav")[0]["sample_rate"] == "48000")
    raw = sh(f"{F} -i talk.wav -af loudnorm=I=-16 raw.wav", d) and streams(d / "raw.wav")[0]["sample_rate"]
    record(f"(claim) loudnorm without -ar gives {raw} Hz", raw == "192000")


def misc_claims():
    sh(f"{F} -f lavfi -i testsrc2 -t 1 exists.mp4", d)
    before = (d / "exists.mp4").stat().st_mtime_ns
    r = sh("ffmpeg -hide_banner -nostdin -n -f lavfi -i testsrc2=size=320x240 -t 1 exists.mp4", d, check=False)
    major = int(re.search(r"ffmpeg version n?(\d+)", sh("ffmpeg -version", d).stdout)[1])
    record(f"(claim) -n with existing output: not replaced; exit {r.returncode} (ffmpeg {major}: 8 exits 0, 9 errors)", (d / "exists.mp4").stat().st_mtime_ns == before and ((r.returncode == 0) == (major < 9)), r.returncode)
    r = sh("sleep 6 | timeout 3 ffmpeg -hide_banner -f lavfi -i testsrc2=size=320x240 -t 1 exists.mp4", d, check=False)
    record("(claim) without -y/-n and open stdin: waits (killed by timeout)", r.returncode == 124, r.returncode)
    r = sh(f"{F} -i in.mp4 -t 1 -vf scale=-1:361 -c:v libx264 odd.mp4", d, check=False)
    record("(claim) odd height fails with libx264", r.returncode != 0 and "divisible by 2" in r.stderr)
    r = sh(f"{F} -i multi.mkv -c copy default.mp4", d) and [x["codec_type"] for x in streams(d / "default.mp4")]
    record(f"(claim) default mapping keeps one video + one audio {r}", r == ["video", "audio"])


print("== SKILL.md")
run_doc("skill", SKILL / "SKILL.md", d, {1: after_inspect, 2: after_core, 3: after_join, 4: after_loud})
misc_claims()

print("== references/web-and-sharing.md")


def after_fit(r):
    size = (o / "fits.mp4").stat().st_size / 1048576
    record(f"two-pass fits the 8 MB limit ({size:.2f} MB)", 6.0 < size <= 8.0)


def after_anim(r):
    n = int(sh("ffprobe -v error -count_frames -select_streams v -show_entries stream=nb_read_frames -of csv=p=0 out/clip.gif", d).stdout.strip())
    sizes = {f: (o / f).stat().st_size // 1024 for f in ("clip.gif", "clip.webp", "clip.mp4")}
    record(f"animations: GIF {n} frames (4 s at 12 fps); sizes KiB {sizes}", n == 48 and sizes["clip.mp4"] < sizes["clip.gif"])


def after_thumbs(r):
    s = streams(o / "sheet.png")[0]
    scenes = len(list((o / "scenes").glob("*.jpg")))
    record(f"contact sheet 1600x360, thumbs written, {scenes} scene frames (3 cuts)", (s["width"], s["height"]) == (1600, 360) and (o / "thumb.jpg").exists() and (o / "best.jpg").exists() and scenes == 3)


def after_subs(r):
    s = streams(o / "soft-subs.mp4", "subtitle")
    record("soft subtitles: mov_text in MP4 with language, SRT in MKV", s and s[0]["codec_name"] == "mov_text" and s[0].get("tags", {}).get("language") == "eng" and streams(o / "soft-subs.mkv", "subtitle")[0]["codec_name"] == "subrip")
    sh(f"{F} -ss 2 -i out/burned.mp4 -frames:v 1 -update 1 b.png && {F} -ss 2 -i in.mp4 -frames:v 1 -update 1 a.png", d)
    p = sh("ffmpeg -nostdin -i b.png -i a.png -lavfi psnr -f null - 2>&1 | grep -oE 'average:[0-9.inf]+'", d).stdout
    record(f"burned subtitles change the picture ({p.strip()})", "inf" not in p and float(p.split(":")[1]) < 45)
    record("extracted SRT has the text", "Hello subtitles" in (o / "extracted.srt").read_text())
    r2 = sh(f"mkdir -p 'subs dir' && cp subs.srt \"subs dir/it's: here.srt\" && {F} -i in.mp4 -t 1 -vf \"subtitles=subs dir/it's: here.srt\" naive.mp4", d, check=False)
    record("(claim) subtitles= with ' and : in the path fails", r2.returncode != 0)


run_doc("web", SKILL / "references/web-and-sharing.md", d, {1: after_fit, 2: after_anim, 3: after_thumbs, 4: after_subs})

print("== references/codecs-and-quality.md")


def after_codecs(r):
    h = streams(o / "hevc.mp4", "video")[0]
    record("HEVC with hvc1 tag", h["codec_name"] == "hevc" and h["codec_tag_string"] == "hvc1")
    record("AV1 + Opus WebM, VP9 + Opus WebM", streams(o / "av1.webm", "video")[0]["codec_name"] == "av1" and streams(o / "vp9.webm", "video")[0]["codec_name"] == "vp9" and streams(o / "vp9.webm", "audio")[0]["codec_name"] == "opus")


def after_cfr(r):
    v, s = streams(d / "vfr.mp4", "video")[0], streams(o / "cfr.mp4", "video")[0]
    record(f"VFR source {v['r_frame_rate']} vs {v['avg_frame_rate']} → CFR {s['r_frame_rate']} = {s['avg_frame_rate']}", v["r_frame_rate"] != v["avg_frame_rate"] and s["r_frame_rate"] == s["avg_frame_rate"] == "30/1")


def after_rot(r):
    c = streams(o / "rotation-cleared.mp4", "video")[0]
    rot = [x.get("rotation") for x in c.get("side_data_list", []) if "rotation" in x]
    record(f"rotation flag cleared without re-encode ({rot})", rot in ([], [0]))
    rs = [x.get("rotation") for x in streams(o / "rotation-set.mp4", "video")[0].get("side_data_list", []) if "rotation" in x]
    record(f"rotation flag set without re-encode ({rs})", rs == [90])
    t = streams(o / "turned.mp4", "video")[0]
    record(f"transpose turns 1280x720 → {t['width']}x{t['height']}", (t["width"], t["height"]) == (720, 1280))


def after_hdr(r):
    for f in ("sdr.mp4", "sdr-placebo.mp4"):
        s = streams(o / f, "video")[0]
        record(f"{f}: bt709 tags, yuv420p", s.get("color_transfer") == "bt709" and s.get("color_primaries") == "bt709" and s["pix_fmt"] == "yuv420p", s)
    # tonemapped colours are saturated: mean saturation clearly above a naive conversion
    sh(f"{F} -i hdr.mp4 -c:v libx264 -pix_fmt yuv420p naive-hdr.mp4", d)
    def sat(f):
        x = sh(f"ffmpeg -nostdin -i {f} -vf signalstats,metadata=print:key=lavfi.signalstats.SATAVG:file=- -f null - 2>/dev/null | grep -oE 'SATAVG=[0-9.]+' | tail -1", d).stdout
        return float(x.split("=")[1])
    a, b = sat("naive-hdr.mp4"), sat("out/sdr.mp4")
    record(f"(claim) naive conversion is washed out: saturation {a:.1f} vs tonemapped {b:.1f}", b > a * 1.3)
    sh(f"{F} -i hdr.mp4 -c copy -bsf:v hevc_metadata=transfer_characteristics=2:colour_primaries=2:matrix_coefficients=2 untagged.mp4", d)
    chain = "zscale=t=linear:npl=100,format=gbrpf32le,zscale=p=bt709,tonemap=hable:desat=0,zscale=t=bt709:m=bt709:r=tv,format=yuv420p"
    bad = sh(f"{F} -i untagged.mp4 -vf '{chain}' u-bad.mp4", d, check=False)
    good = sh(f"{F} -i untagged.mp4 -vf 'setparams=color_trc=arib-std-b67:color_primaries=bt2020:colorspace=bt2020nc,{chain}' u-good.mp4", d, check=False)
    record("(claim) untagged HDR: 'no path between colorspaces'; setparams prefix fixes it", "no path between colorspaces" in bad.stderr and good.returncode == 0 and streams(d / "u-good.mp4", "video")[0].get("color_transfer") == "bt709")


def after_problems(r):
    record("deinterlaced, denoised, stabilised written; cropdetect printed a crop", all((o / f).exists() for f in ("deinterlaced.mp4", "denoised.mp4", "stable.mp4")) and "crop=" in r.stdout, r.stdout)
    sh(f"{F} -f lavfi -i 'color=black:s=640x360,drawbox=x=0:y=80:w=640:h=200:c=white:t=fill' -t 1 bars.mp4", d)
    exact = sh("ffmpeg -nostdin -i bars.mp4 -vf cropdetect=round=2 -f null - 2>&1 | grep -o 'crop=[0-9:]*' | tail -1", d).stdout.strip()
    record(f"cropdetect=round=2 exact ({exact})", exact == "crop=640:200:0:80")


run_doc("codecs", SKILL / "references/codecs-and-quality.md", d, {1: after_codecs, 2: after_cfr, 3: after_rot, 4: after_hdr, 5: after_problems})

print("== references/audio.md")


def after_two_pass(r):
    v = lufs("out/talk-norm2.wav", d)
    record(f"two-pass loudnorm → {v} LUFS, reported Linear", abs(v + 16) <= 0.7 and "Linear" in r.stdout, r.stdout)


def after_silence(r):
    record(f"silence detected; trimmed {dur(o / 'trimmed.wav'):.2f} s < 10 s", "silence_end" in r.stdout and 6.0 < dur(o / "trimmed.wav") < 9.0, r.stdout)


def after_formats(r):
    m = streams(o / "mono16k.wav")[0]
    record("mono 16 kHz, left-only mono, flac/opus/mp3 written", m["channels"] == 1 and m["sample_rate"] == "16000" and streams(o / "left-only.wav")[0]["channels"] == 1 and all((o / f).exists() for f in ("talk.flac", "talk.opus", "talk.mp3", "faded.wav")))


run_doc("audio", SKILL / "references/audio.md", d, {1: after_two_pass, 2: after_silence, 3: after_formats})

print("== references/hardware.md")
if os.path.exists("/dev/dri/renderD128"):
    def after_hw(r):
        br = int(probe(o / "gpu-3mbit.mp4")["format"]["bit_rate"])
        record(f"GPU H.264 (VA-API), full-GPU 720p, bitrate under the 4M cap ({br // 1000} kbit/s)", streams(o / "gpu-h264.mp4", "video")[0]["codec_name"] == "h264" and streams(o / "gpu-720p.mp4", "video")[0]["height"] == 720 and 0 < br <= 4.5e6)
    run_doc("hardware", SKILL / "references/hardware.md", d, {2: after_hw})
else:
    print("  skip  hardware: no /dev/dri/renderD128")

print(f"checks: {sum(results)} ok, {len(results) - sum(results)} failed   (outputs: {out})")
sys.exit(0 if all(results) else 1)
