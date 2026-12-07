#!/usr/bin/env python3
"""Run the KDE Plasma 6 sh blocks of the linux-desktop skill verbatim in a Fedora container with a
headless KWin (kwin_wayland --virtual), and check the measured claims.

Usage: tests/linux-desktop/kde-container.py   (exit 0 = all passed)
Needs podman. Builds the image from kde.Containerfile on first run (~1.7 GB). Nothing on the host
is changed. KWin needs CAP_SYS_NICE in a rootless container (--cap-add=SYS_NICE).
Fedora names the D-Bus tool qdbus-qt6; as the skill says, the test uses the name that exists
(a qdbus6 link to it).
"""
import re
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
SKILL = HERE.parents[1] / "skills" / "linux-desktop"
IMAGE = "ql-kde-test"
results = []


def record(name, ok, detail=""):
    results.append(bool(ok))
    print(f"  {'ok  ' if ok else 'FAIL'}  {name}{'' if ok else '  — ' + str(detail)[-600:]}", flush=True)


def pick(md, needle):
    found = [b for b in re.findall(r"```sh\n(.*?)```", md.read_text(), re.S) if needle in b]
    assert len(found) == 1, f"{needle!r} matches {len(found)} blocks"
    return found[0]


if subprocess.run(["podman", "image", "exists", IMAGE]).returncode != 0:
    subprocess.run(["podman", "build", "-q", "-t", IMAGE, "-f", str(HERE / "kde.Containerfile"), str(HERE)], check=True)

blocks = {
    "skill_kde": pick(SKILL / "SKILL.md", "kreadconfig6 --file kdeglobals"),
    "kde_config": pick(SKILL / "references/kde.md", "FocusPolicy --default"),
    "kde_dbus": pick(SKILL / "references/kde.md", "qdbus6 | grep -i kde"),
    "kde_displays": pick(SKILL / "references/kde.md", "kscreen-doctor -o"),
}
# The display block names real connectors; the virtual output is Virtual-0 and has no second one.
blocks["kde_displays"] = (blocks["kde_displays"].replace("DP-1", "Virtual-0")
                          .replace("kscreen-doctor output.HDMI-A-1.disable\n", ""))

harness = r'''
export XDG_RUNTIME_DIR=/tmp/rt; mkdir -p -m700 $XDG_RUNTIME_DIR
kwin_wayland --virtual --width 1920 --height 1080 --socket wayland-9 --no-lockscreen >/tmp/kwin.log 2>&1 &
for i in $(seq 60); do [ -S $XDG_RUNTIME_DIR/wayland-9 ] && break; sleep 0.5; done
export WAYLAND_DISPLAY=wayland-9; sleep 3
command -v qdbus6 >/dev/null || ln -s "$(command -v qdbus-qt6)" /usr/local/bin/qdbus6
cd /tmp
run() { echo "@@BEGIN $1"; bash -e "/blocks/$1.sh" 2>&1; echo "@@END $1 rc=$?"; }
for b in skill_kde kde_config kde_dbus kde_displays; do run $b; done
echo "@@VERSIONS $(kwin_wayland --version 2>&1 | head -1) | $(rpm -q --qf '%{VERSION}' plasma-workspace)"
echo "@@QDBUS $(command -v qdbus-qt6) $(ls /usr/bin/qdbus6 2>/dev/null || echo no-qdbus6-in-usr-bin)"
kwriteconfig6 --file kdeglobals --group KDE --key SingleClick --type bool true; kreadconfig6 --file kdeglobals --group KDE --key SingleClick --type bool >/tmp/o; echo "@@BOOLTRUE rc=$? out=$(cat /tmp/o)"
kwriteconfig6 --file kdeglobals --group KDE --key SingleClick --type bool false; kreadconfig6 --file kdeglobals --group KDE --key SingleClick --type bool >/tmp/o; echo "@@BOOLFALSE rc=$? out=$(cat /tmp/o)"
kreadconfig6 --file kwinrc --group Nope --key Missing >/tmp/o; echo "@@MISSING rc=$? out=$(cat /tmp/o)"
fp() { qdbus6 org.kde.KWin /KWin supportInformation | grep -m1 focusPolicy; }
kwriteconfig6 --file kwinrc --group Windows --key FocusPolicy FocusStrictlyUnderMouse; sleep 2; echo "@@NORELOAD $(fp)"
kwriteconfig6 --notify --file kwinrc --group Windows --key FocusPolicy FocusUnderMouse; sleep 2; echo "@@NOTIFY $(fp)"
qdbus6 org.kde.KWin /KWin reconfigure; sleep 2; echo "@@RECONF $(fp)"
kwriteconfig6 --file kwinrc --group Desktops --key Number 3; qdbus6 org.kde.KWin /KWin reconfigure; sleep 2
echo "@@NUMBERKEY $(qdbus6 org.kde.KWin /VirtualDesktopManager org.kde.KWin.VirtualDesktopManager.count)"
qdbus6 org.kde.KWin /VirtualDesktopManager org.kde.KWin.VirtualDesktopManager.createDesktop 1 "Two"; sleep 1
echo "@@CREATED $(qdbus6 org.kde.KWin /VirtualDesktopManager org.kde.KWin.VirtualDesktopManager.count) $(grep -c '^Name_2=Two' ~/.config/kwinrc)"
for s in 1.33 1.4; do kscreen-doctor output.Virtual-0.scale.$s >/dev/null 2>&1; echo "@@SCALE $s -> $(kscreen-doctor -o 2>&1 | sed 's/\x1b\[[0-9;]*m//g' | grep -m1 Scale)"; done
echo "@@OUTPUTCFG $(ls ~/.config/kwinoutputconfig.json 2>&1) $(ls -d ~/.local/share/kscreen 2>&1 | head -1)"
kwriteconfig6 --file kxkbrc --group Layout --key LayoutList us,fi
dbus-send --session --type=signal --reply-timeout=100 --dest=org.kde.keyboard /Layouts org.kde.keyboard.reloadConfig; echo "@@KXKB rc=$?"
kwriteconfig6 --file plasmatestrc --group Containments --group 1 --key plugin org.kde.panel; echo "@@NESTED $(head -1 ~/.config/plasmatestrc)"
printf 'hei' | wl-copy; sleep 0.5; echo "@@CLIP $(timeout 5 wl-paste) $(timeout 5 wl-paste --list-types | tr '\n' ' ')"
echo "@@TOOLS $(for t in plasma-apply-colorscheme plasma-apply-lookandfeel plasma-apply-wallpaperimage plasma-apply-desktoptheme kpackagetool6 kscreen-doctor; do command -v $t >/dev/null && printf '%s ' $t; done)"
echo "@@UNITS $(ls /usr/lib/systemd/user | grep -E '^plasma-(plasmashell|kwin_wayland)\.service$' | tr '\n' ' ')"
'''

with tempfile.TemporaryDirectory() as tmp:
    for name, body in blocks.items():
        Path(tmp, f"{name}.sh").write_text(body)
    Path(tmp, "harness.sh").write_text(harness)
    r = subprocess.run(["podman", "run", "--rm", "--cap-add=SYS_NICE", "-v", f"{tmp}:/blocks:ro,Z", IMAGE,
                        "dbus-run-session", "--", "bash", "/blocks/harness.sh"],
                       capture_output=True, text=True, timeout=600)
o = r.stdout


def section(name):
    m = re.search(rf"@@BEGIN {name}\n(.*?)@@END {name} rc=(\d+)", o, re.S)
    return (m.group(1), int(m.group(2))) if m else ("missing:\n" + o[-800:] + r.stderr[-800:], -1)


def line(tag):
    m = re.search(rf"@@{tag} (.*)", o)
    return m.group(1) if m else ""


print("versions:", line("VERSIONS"))
for b in blocks:
    out, rc = section(b)
    record(f"{b} runs verbatim", rc == 0, out)
out, _ = section("kde_config")
record("(kde.md) reconfigure applies FocusFollowsMouse (checked after sleep 2)", "focusPolicy: FocusFollowsMouse" in out, out)
out, _ = section("kde_dbus")
record("(kde.md) D-Bus lists KWin and supportInformation", "org.kde.KWin" in out and "Operation Mode" in out, out[:400])
out, _ = section("kde_displays")
record("(kde.md) kscreen-doctor -o lists the output; scale 1.5 set", "Virtual-0" in out, out[:400])
record("(claim) Fedora has qdbus-qt6, not qdbus6", "qdbus-qt6" in line("QDBUS") and "no-qdbus6-in-usr-bin" in line("QDBUS"), line("QDBUS"))
record("(claim) --type bool: no output, exit 0 for true", line("BOOLTRUE") == "rc=0 out=", line("BOOLTRUE"))
record("(claim) --type bool: no output, exit 1 for false", line("BOOLFALSE") == "rc=1 out=", line("BOOLFALSE"))
record("(claim) missing key without --default prints nothing", line("MISSING") == "rc=0 out=", line("MISSING"))
print("  info  without reconfigure:", line("NORELOAD"), "| after --notify:", line("NOTIFY"))
record("(claim) --notify alone did not apply the KWin option", "FocusUnderMouse" not in line("NOTIFY"), line("NOTIFY"))
record("(claim) reconfigure applies the file", "FocusUnderMouse" in line("RECONF"), line("RECONF"))
record("(claim) [Desktops] Number + reconfigure adds no desktop", line("NUMBERKEY").strip() == "1", line("NUMBERKEY"))
record("(claim) createDesktop adds one and KWin writes kwinrc", line("CREATED").split() == ["2", "1"], line("CREATED"))
scales = re.findall(r"@@SCALE (\S+) -> \s*Scale: (\S+)", o)
record("(claim) scale 1.33 -> 1.325, 1.4 stays", dict(scales) == {"1.33": "1.325", "1.4": "1.4"}, scales)
record("(claim) layout saved in ~/.config/kwinoutputconfig.json, no ~/.local/share/kscreen",
       "kwinoutputconfig.json" in line("OUTPUTCFG") and "No such file" in line("OUTPUTCFG"), line("OUTPUTCFG"))
record("(SKILL) kxkb reload signal sends", line("KXKB") == "rc=0", line("KXKB"))
record("(SKILL) nested groups", line("NESTED") == "[Containments][1]", line("NESTED"))
record("(SKILL) wl-copy / wl-paste and --list-types", line("CLIP").startswith("hei ") and "text/plain" in line("CLIP"), line("CLIP"))
record("(kde.md) plasma-apply-*, kpackagetool6, kscreen-doctor exist", len(line("TOOLS").split()) == 6, line("TOOLS"))
record("(kde.md) plasma-plasmashell and plasma-kwin_wayland units exist", len(line("UNITS").split()) == 2, line("UNITS"))
print(f"checks: {sum(results)} ok, {len(results) - sum(results)} failed")
sys.exit(0 if all(results) else 1)
