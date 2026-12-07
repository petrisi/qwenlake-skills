#!/usr/bin/env python3
"""Run the GNOME sh blocks of the linux-desktop skill verbatim on the real GNOME Wayland session and
check the measured claims. Everything it changes is put back exactly as it was.

Usage: tests/linux-desktop/run.py [outdir]   (exit 0 = all passed)

Safety:
- Refuses to start if any file it would create already exists (nothing of the user's is overwritten).
- Records the exact dconf value (or "unset") of every key it touches and the bytes of
  ~/.config/mimeapps.list, then writes OUTDIR/restore.sh BEFORE changing anything; the same
  restore runs in a finally block. If the run is killed, run `sh OUTDIR/restore.sh`.
- Changes are visible briefly: dark mode flips, a test shortcut (Super+Alt+T) and a test XKB option
  (compose:ralt) exist for a few seconds. Display settings are only verified (gdctl -V), never applied.
Needs: GNOME 50 Wayland session, gdctl, gsettings, dconf, xdg-utils, desktop-file-utils, python3.
"""
import os
import re
import shlex
import subprocess
import sys
import tempfile
import time
from pathlib import Path

SKILL = Path(__file__).resolve().parents[2] / "skills" / "linux-desktop"
out = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(tempfile.mkdtemp(prefix="desktop-test-"))
out.mkdir(parents=True, exist_ok=True)
work = out / "work"
work.mkdir(exist_ok=True)
HOME = Path.home()
results = []

# Everything the run may create (exact paths; removed by name, never by pattern).
CREATED_FILES = [
    HOME / "bin/notes-sync",
    HOME / ".config/autostart/notes-sync.desktop",
    HOME / ".config/autostart/geoclue-demo-agent.desktop",
    HOME / ".local/bin/notes-viewer",
    HOME / ".config/systemd/user/notes-sync.service",
    HOME / ".config/systemd/user/graphical-session.target.wants/notes-sync.service",
    HOME / ".local/share/applications/notes-viewer.desktop",
    HOME / ".local/share/applications/mimeinfo.cache",
    HOME / ".cache/notes-viewer.log",
]
CREATED_DIRS = [  # removed only if they did not exist before and are empty afterwards
    HOME / ".config/systemd/user/graphical-session.target.wants",
    HOME / ".config/systemd/user",
    HOME / ".config/systemd",
    HOME / ".config/autostart",
    HOME / "bin",
]
KEYS = [
    "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings",
    "/org/gnome/desktop/interface/color-scheme",
    "/org/gnome/desktop/input-sources/xkb-options",
]
MIMEAPPS = HOME / ".config/mimeapps.list"
UNITS = ["notes-sync.service", "app-notes\\x2dsync@autostart.service"]


def sh(cmd, env=None, timeout=60):
    return subprocess.run(["bash", "-c", cmd], cwd=work, capture_output=True, text=True,
                          env=env or dict(os.environ), timeout=timeout)


def record(name, ok, detail=""):
    results.append(bool(ok))
    print(f"  {'ok  ' if ok else 'FAIL'}  {name}{'' if ok else '  — ' + str(detail)[-600:]}", flush=True)


def blocks(md, lang="sh"):
    return re.findall(rf"```{lang}\n(.*?)```", md.read_text(), re.S)


def pick(bl, needle):
    found = [b for b in bl if needle in b]
    assert len(found) == 1, f"{needle!r} matches {len(found)} blocks"
    return found[0]


def run(name, b, **kw):
    r = sh("set -e\n" + b, **kw)
    record(f"{name} runs verbatim", r.returncode == 0, r.stderr or r.stdout)
    return r


def dread(k):
    return subprocess.run(["dconf", "read", k], capture_output=True, text=True).stdout.strip()


# ---------------------------------------------------------------- preflight and restore script
if os.environ.get("XDG_SESSION_TYPE") != "wayland" or "GNOME" not in os.environ.get("XDG_CURRENT_DESKTOP", ""):
    sys.exit("needs a GNOME Wayland session")
existing = [str(p) for p in CREATED_FILES if p.exists()]
if existing:
    sys.exit(f"refusing to run: would overwrite {existing}")
dirs_before = {d: d.exists() for d in CREATED_DIRS}
saved = {k: dread(k) for k in KEYS}
mime_backup = out / "mimeapps.list.before"
mime_existed = MIMEAPPS.exists()
if mime_existed:
    mime_backup.write_bytes(MIMEAPPS.read_bytes())
media_before = sh("dconf dump /org/gnome/settings-daemon/plugins/media-keys/").stdout

lines = ["#!/bin/sh", "# Puts back everything tests/linux-desktop/run.py may have changed."]
for u in UNITS:
    lines.append(f"systemctl --user disable --now {shlex.quote(u)} 2>/dev/null")
for k, v in saved.items():
    lines.append(f"dconf write {k} {shlex.quote(v)}" if v else f"dconf reset {k}")
for n in range(10):  # shortcut paths that were empty before the run
    cp = f"/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom{n}/"
    if not sh(f"dconf dump {cp}").stdout.strip():
        lines.append(f"dconf reset -f {cp}")
if mime_existed:
    lines.append(f"cp {shlex.quote(str(mime_backup))} {shlex.quote(str(MIMEAPPS))}")
else:
    lines.append(f"rm -f -- {shlex.quote(str(MIMEAPPS))}")
for f in CREATED_FILES:
    lines.append(f"rm -f -- {shlex.quote(str(f))}")
for d, was in dirs_before.items():
    if not was:
        lines.append(f"rmdir -- {shlex.quote(str(d))} 2>/dev/null")
lines.append("systemctl --user daemon-reload")
restore = out / "restore.sh"
restore.write_text("\n".join(lines) + "\n")
print(f"restore script: {restore}")


def restore_all():
    sh(f"sh {shlex.quote(str(restore))}")
    after = {k: dread(k) for k in KEYS}
    left = [str(p) for p in CREATED_FILES if p.exists()] + [str(d) for d, was in dirs_before.items() if not was and d.exists()]
    mime_ok = (MIMEAPPS.read_bytes() == mime_backup.read_bytes()) if mime_existed else not MIMEAPPS.exists()
    media_after = sh("dconf dump /org/gnome/settings-daemon/plugins/media-keys/").stdout
    record("(restore) dconf keys, mimeapps.list, shortcuts exactly as before; no files left",
           after == saved and not left and mime_ok and media_after == media_before,
           f"keys {saved} -> {after}; left {left}; mime {mime_ok}; media same {media_after == media_before}")


try:
    S = blocks(SKILL / "SKILL.md")
    G = blocks(SKILL / "references/gnome.md")
    TR = blocks(SKILL / "references/troubleshooting.md")

    # 1. identify
    r = run("1 identify", pick(S, "loginctl show-session"))
    record("(1) loginctl finds the wayland session without XDG_SESSION_ID", "Type=wayland" in r.stdout and "GNOME Shell 50" in r.stdout, r.stdout)

    # 1. gsettings without the session bus: warning, exit 0, nothing changes
    r = sh("env -i /usr/bin/gsettings set org.gnome.desktop.interface color-scheme \"'prefer-dark'\"")
    record("(claim) gsettings set without the bus exits 0 and changes nothing",
           r.returncode == 0 and "failed to commit" in r.stderr and dread(KEYS[1]) == saved[KEYS[1]], (r.returncode, r.stderr))
    uid = os.getuid()
    r = sh(f"env -i HOME={HOME} XDG_RUNTIME_DIR=/run/user/{uid} /usr/bin/gsettings set org.gnome.desktop.interface color-scheme \"'prefer-dark'\"")
    changed = dread(KEYS[1]) == "'prefer-dark'"
    sh("gsettings set org.gnome.desktop.interface color-scheme " + shlex.quote(saved[KEYS[1]] or "'default'"))
    record("(claim) with XDG_RUNTIME_DIR set it works (dark mode flipped and back)", r.returncode == 0 and changed, r.stderr)

    # 2. read settings
    r = run("2 gnome read", pick(S, "gsettings range"))
    record("(2) range lists prefer-dark; backup file written", "'prefer-dark'" in r.stdout and (work / "interface-backup.ini").stat().st_size > 0, r.stdout)
    r = sh("gsettings get org.gnome.settings-daemon.plugins.media-keys.custom-keybinding name")
    record("(claim) relocatable schema without a path is an error", "relocatable" in r.stderr, r.stderr)
    if not dread("/org/gnome/desktop/interface/clock-show-seconds"):
        r = sh("gsettings get org.gnome.desktop.interface clock-show-seconds")
        record("(claim) dconf read is empty for a never-changed key while gsettings shows the default", r.stdout.strip() == "false", r.stdout)

    # 3. custom shortcut, add and remove
    r = run("3 shortcut add", pick(S, "name='Terminal'"))
    lst = dread(KEYS[0])
    path = re.search(r"(/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom\d+/)", lst)
    ok = path and sh(f"gsettings get org.gnome.settings-daemon.plugins.media-keys.custom-keybinding:{path.group(1)} binding").stdout.strip() == "'<Super><Alt>t'"
    record("(3) shortcut is in the list with its binding", ok and "is free" in r.stdout, (lst, r.stdout))
    if path:
        p = path.group(1)
        r = run("3 shortcut remove", f"p={shlex.quote(p)}\n" + pick(S, "dconf reset -f"))
        record("(3) removed: list key back to its earlier state, path reset", dread(KEYS[0]) == saved[KEYS[0]] and not sh(f"dconf dump {p}").stdout.strip(), dread(KEYS[0]))

    # 4. autostart
    r = run("4 autostart list", pick(S, "list-dependencies xdg-desktop-autostart.target | head"))
    record("(4) generated autostart units listed", "@autostart.service" in r.stdout, r.stdout)
    marker = out / "notes-sync.marker"
    (HOME / "bin").mkdir(exist_ok=True)
    script = HOME / "bin/notes-sync"
    script.write_text(f"#!/bin/sh\necho \"ran $$\" >> {shlex.quote(str(marker))}\nexec sleep 300\n")
    r = sh("mkdir -p ~/.config/autostart && printf '[Desktop Entry]\\nType=Application\\nName=x\\nExec=sh -c \\x27sleep 1\\x27\\n' > ~/.config/autostart/notes-sync.desktop && desktop-file-validate ~/.config/autostart/notes-sync.desktop")
    record("(claim) desktop-file-validate rejects shell quoting in Exec", r.returncode != 0 and "reserved character" in r.stdout + r.stderr, r.stdout + r.stderr)
    (HOME / ".config/autostart/notes-sync.desktop").unlink()
    script.chmod(0o755)
    r = run("4 autostart create", pick(S, "notes-sync.desktop <<"))
    record("(4) new entry becomes a unit after daemon-reload", "app-notes\\x2dsync@autostart.service" in r.stdout, r.stdout)
    sh("systemctl --user start 'app-notes\\x2dsync@autostart.service'")
    time.sleep(2)
    st = sh("systemctl --user is-active 'app-notes\\x2dsync@autostart.service'").stdout.strip()
    record("(4) starting the unit runs Exec", marker.exists() and st == "active", (st, marker.exists()))
    sh("systemctl --user stop 'app-notes\\x2dsync@autostart.service'")
    deps = lambda: sh("systemctl --user list-dependencies xdg-desktop-autostart.target").stdout
    unit_name = "geoclue\\x2ddemo\\x2dagent"
    before = unit_name in deps()
    hidden = HOME / ".config/autostart/geoclue-demo-agent.desktop"
    hidden.write_text(Path("/etc/xdg/autostart/geoclue-demo-agent.desktop").read_text() + "X-GNOME-Autostart-enabled=false\n")
    sh("systemctl --user daemon-reload")
    still = unit_name in deps()
    hidden.write_text(Path("/etc/xdg/autostart/geoclue-demo-agent.desktop").read_text() + "Hidden=true\n")
    sh("systemctl --user daemon-reload")
    gone = unit_name not in deps()
    hidden.unlink()
    sh("systemctl --user daemon-reload")
    back = unit_name in deps()
    record("(claim) Hidden=true removes a system autostart unit; X-GNOME-Autostart-enabled=false does not",
           before and still and gone and back, (before, still, gone, back))

    # 4. user service from the ini block
    unit = HOME / ".config/systemd/user/notes-sync.service"
    unit.parent.mkdir(parents=True, exist_ok=True)
    ini = blocks(SKILL / "SKILL.md", "ini")[0]
    unit.write_text("\n".join(l for l in ini.splitlines() if not l.startswith("#")) + "\n")
    r = sh("systemctl --user daemon-reload && systemctl --user enable --now notes-sync.service && sleep 1 && systemctl --user is-active notes-sync.service")
    envr = sh("systemctl --user show-environment | grep -E 'WAYLAND|DISPLAY'")
    record("(4) graphical-session service enables and runs", r.stdout.strip().endswith("active"), r.stdout + r.stderr)
    record("(4) user manager has WAYLAND_DISPLAY and DISPLAY", "WAYLAND_DISPLAY=" in envr.stdout and "DISPLAY=" in envr.stdout, envr.stdout)
    sh("systemctl --user disable --now notes-sync.service")

    # 5. displays: read; verify-only claims
    r = run("5 gdctl show", pick(S, "gdctl show "))
    record("(5) gdctl shows monitors and modes", "Logical monitor" in r.stdout and "Modes" in r.stdout, r.stdout[:300])
    mon = re.search(r"Monitor (\S+) ", r.stdout).group(1)
    r = sh(f"gdctl set -V --logical-monitor --primary --monitor {mon} --scale 7")
    record("(claim) gdctl -V rejects a bad layout with exit 1", r.returncode == 1 and "Failed to create configuration" in r.stdout + r.stderr, (r.returncode, r.stdout, r.stderr))
    r = sh(f"gdctl set -V -v --logical-monitor --primary --monitor {mon} --scale 1.4")
    record("(claim) gdctl rounds scale 1.4 to a supported one silently", "Scale: 1.333" in r.stdout, r.stdout)
    r = sh("gdctl show -v | grep -m3 -E 'Supported scales|Preferred scale'")
    record("(5) supported scales listed", "Supported scales" in r.stdout, r.stdout)

    # 6. input
    r = run("6 input read", pick(S, "input-sources sources"))
    record("(6) input sources read", "xkb" in r.stdout, r.stdout)
    cur = sh("gsettings get org.gnome.desktop.input-sources xkb-options").stdout.strip()
    sh("""python3 -c 'import ast,subprocess,sys; l=ast.literal_eval(sys.argv[1].replace("@as ","")); l.append("compose:ralt"); subprocess.run(["gsettings","set","org.gnome.desktop.input-sources","xkb-options",str(l)])' """ + shlex.quote(cur))
    added = "compose:ralt" in sh("gsettings get org.gnome.desktop.input-sources xkb-options").stdout
    sh(f"dconf write {KEYS[2]} {shlex.quote(saved[KEYS[2]])}" if saved[KEYS[2]] else f"dconf reset {KEYS[2]}")
    record("(6) read-modify-write of xkb-options works and is undone", added and dread(KEYS[2]) == saved[KEYS[2]])
    r = sh("grep -cE 'caps:|compose:|ctrl:' /usr/share/X11/xkb/rules/evdev.lst")
    record("(6) xkb option names found in evdev.lst", int(r.stdout.strip() or 0) > 20, r.stdout)

    # 7. default apps
    (work / "report.pdf").write_bytes(b"%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj 2 0 obj<</Type/Pages/Kids[]/Count 0>>endobj\ntrailer<</Root 1 0 R>>\n%%EOF\n")
    r = run("7 default apps query", pick(S, "xdg-mime query filetype"))
    record("(7) pdf type and default app found", "application/pdf" in r.stdout and ".desktop" in r.stdout, r.stdout)
    log = HOME / ".cache/notes-viewer.log"
    r = run("7 own launcher + URL handler", pick(S, "notes-viewer.desktop <<"))
    for _ in range(20):
        if log.exists():
            break
        time.sleep(0.5)
    record("(7) xdg-open notes://today runs the new handler", log.exists() and "notes://today" in log.read_text(), r.stdout + r.stderr)
    r = sh("grep -n 'x-scheme-handler/notes' ~/.config/mimeapps.list")
    record("(claim) xdg-mime default writes ~/.config/mimeapps.list", r.returncode == 0, r.stdout)

    # references
    r = run("gnome.md extensions", pick(G, "gnome-extensions list"))
    record("(gnome.md) extensions listed, info works", "Name:" in r.stdout and "@" in r.stdout, r.stdout[:300])
    r = run("gnome.md dconf dump", pick(G, "dconf dump / >"))
    record("(gnome.md) dumps written", (work / "all-dconf.ini").stat().st_size > 0, "")
    r = sh("curl -s -m 20 'https://extensions.gnome.org/extension-info/?uuid=dash-to-panel@jderose9.github.com&shell_version=50'")
    record("(gnome.md) extension-info returns a relative download_url", '"download_url": "/download-extension/' in r.stdout, r.stdout[:200])
    r = run("troubleshooting.md logs", pick(TR, "journalctl --user -b -u"))
    record("(troubleshooting.md) shell journal readable", r.returncode == 0, r.stderr)
finally:
    restore_all()

print(f"checks: {sum(results)} ok, {len(results) - sum(results)} failed   (outputs: {out})")
sys.exit(0 if all(results) else 1)
