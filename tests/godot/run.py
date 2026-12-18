"""Run the godot skill scenarios: import, check, build, playtest (headless and rendered), export.

Usage: python run.py [--godot BIN] [--dotnet-godot BIN] [--xvfb] [--only NAME,...] [--export] OUT_DIR
--xvfb wraps rendered runs in xvfb-run (Linux without a display).
--export also exports p2d with the installed templates.
--gut DIR copies GUT (addons/gut) into p2d and runs its tests.
--gdunit runs gdUnit4Net tests (pcs-gdunit overlaid on pcs) with dotnet test.
"""
import argparse
import json
import pathlib
import re
import shutil
import subprocess
import sys

HERE = pathlib.Path(__file__).parent
SCRIPTS = HERE.parent.parent / "skills" / "godot" / "scripts"

# name: [(scene, steps file)]
CASES = {
    "p2d": [("res://main.tscn", "steps.json"), ("res://level.tscn", "steps-level.json")],
    "p25d": [("res://main.tscn", "steps.json")],
    "p3d": [("res://main.tscn", "steps.json")],
    "pui": [("res://menu.tscn", "steps.json")],
    "pcs": [("res://Main.tscn", "steps.json")],
}
BUILD = {"p2d": ["res://tools/build_level.gd"]}
DOTNET = {"pcs"}


def run(cmd, cwd=None, timeout=300):
    p = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, timeout=timeout, encoding="utf-8", errors="replace")
    return p.returncode, p.stdout + p.stderr


def real_errors(log):
    """ERROR lines, without the 4.8 shutdown error that follows a finished --import/--export
    (those runs may also abort at exit: 134/-6 on Linux, 0xC0000005 on Windows)."""
    return [l for l in log.splitlines() if l.startswith("ERROR:") and 'Parameter "singleton" is null' not in l]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("out")
    ap.add_argument("--godot", default="godot")
    ap.add_argument("--dotnet-godot")
    ap.add_argument("--xvfb", action="store_true")
    ap.add_argument("--only")
    ap.add_argument("--export", action="store_true")
    ap.add_argument("--gut", help="path to GUT's addons/gut folder; runs p2d's GUT tests")
    ap.add_argument("--gdunit", action="store_true", help="run pcs's gdUnit4Net tests with dotnet test")
    a = ap.parse_args()
    out = pathlib.Path(a.out).resolve()
    out.mkdir(parents=True, exist_ok=True)
    names = a.only.split(",") if a.only else list(CASES)
    fails = []

    def check(label, ok, detail=""):
        print(f"{'ok  ' if ok else 'FAIL'} {label}" + (f"\n{detail[-1500:]}" if not ok and detail else ""))
        if not ok:
            fails.append(label)

    for name in names:
        if name in DOTNET and not a.dotnet_godot:
            print(f"skip {name}: no --dotnet-godot")
            continue
        godot = a.dotnet_godot if name in DOTNET else a.godot
        proj = out / name
        if proj.exists():
            shutil.rmtree(proj)
        shutil.copytree(HERE / name, proj)
        for f in proj.glob("steps*.json"):
            f.write_text(f.read_text().replace("SHOT_DIR", out.as_posix()))
        g = [godot, "--path", str(proj)]
        if name == "p2d":
            if a.gut:
                shutil.copytree(a.gut, proj / "addons" / "gut")
            else:
                shutil.rmtree(proj / "test")
        if name in DOTNET:
            rc, log = run(["dotnet", "build"], cwd=proj)
            check(f"{name} dotnet build", rc == 0, log)
        rc, log = run(g + ["--headless", "--import"])
        check(f"{name} import (exit {rc})", not real_errors(log) and (proj / ".godot" / "imported").is_dir(), log)
        for b in BUILD.get(name, []):
            rc, log = run(g + ["--headless", "-s", b])
            check(f"{name} build {b}", rc == 0 and "RID allocations" not in log, log)
        rc, log = run(g + ["--headless", "-s", str(SCRIPTS / "check.gd")])
        check(f"{name} check.gd", rc == 0 and "0 failed" in log, log)
        for scene, steps in CASES[name]:
            pt = ["--fixed-fps", "60", "-s", str(SCRIPTS / "playtest.gd"), "--", "--scene", scene, "--steps", str(proj / steps)]
            rc, log = run(g + ["--headless"] + pt)
            check(f"{name} {scene} headless", rc == 0, log)
            rendered = (["xvfb-run", "-a", "-s", "-screen 0 1920x1080x24"] if a.xvfb else []) + g + pt
            rc, log = run(rendered)
            shots = [json.loads(m) for m in re.findall(r"^PLAYTEST (\{.*\"shot\".*\})$", log, re.M)]
            check(f"{name} {scene} rendered ({len(shots)} shots)", rc == 0 and all(s["ok"] for s in shots), log)
            for line in re.findall(r"^PLAYTEST .*\"read\".*$", log, re.M):
                print("     ", line)

    if "p2d" in names and a.gut:
        junit = out / "gut-junit.xml"
        rc, log = run([a.godot, "--path", str(out / "p2d"), "--headless", "-s", "res://addons/gut/gut_cmdln.gd",
                       "-gdir=res://test", "-gexit", f"-gjunit_xml_file={junit.as_posix()}"])
        check("GUT tests", rc == 0 and junit.exists() and 'failures="0"' in junit.read_text(), log)
        print("     ", " ".join(l.strip() for l in log.splitlines() if re.search(r"^(Passing|Failing|Tests|Asserts)", l.strip())))

    if "pcs" in names and a.gdunit and a.dotnet_godot:
        proj = out / "pcs-gdunit"
        if proj.exists():
            shutil.rmtree(proj)
        shutil.copytree(out / "pcs", proj, ignore=shutil.ignore_patterns(".godot"))
        shutil.copytree(HERE / "pcs-gdunit", proj, dirs_exist_ok=True)
        (proj / ".runsettings").write_text(
            "<RunSettings><RunConfiguration><EnvironmentVariables>"
            f"<GODOT_BIN>{pathlib.Path(a.dotnet_godot).resolve()}</GODOT_BIN>"
            "</EnvironmentVariables></RunConfiguration>"
            "<GdUnit4><Parameters>--headless</Parameters></GdUnit4></RunSettings>")
        rc, log = run(["dotnet", "test", "--settings", ".runsettings"], cwd=proj, timeout=600)
        check("gdUnit4Net tests", rc == 0 and re.search(r"Passed:\s+2", log) is not None, log)

    if "p2d" in names:
        bad = out / "p2d" / "bad.gd"
        bad.write_text("extends Node\nfunc f(:\n")
        rc, log = run([a.godot, "--path", str(out / "p2d"), "--headless", "-s", str(SCRIPTS / "check.gd")])
        check("check.gd reports a parse error", rc == 1 and "CHECK FAIL res://bad.gd" in log, log)
        bad.unlink()

    if a.export:
        proj = out / "p2d"
        (proj / "export_presets.cfg").write_text((HERE / "export_presets.cfg").read_text())
        build = proj / "build"
        build.mkdir(exist_ok=True)
        preset = "Windows" if sys.platform == "win32" else "Linux"
        exe = build / ("p2d.exe" if sys.platform == "win32" else "p2d.x86_64")
        rc, log = run([a.godot, "--path", str(proj), "--headless", "--export-release", preset, str(exe)], timeout=600)
        check(f"export {preset} (exit {rc})", exe.exists() and not real_errors(log), log)
        if exe.exists():
            rc, log = run([str(exe), "--headless", "--quit-after", "120"])
            check("exported game runs", rc == 0, log)
        if "pcs" in names and a.dotnet_godot:
            proj = out / "pcs"
            (proj / "export_presets.cfg").write_text((HERE / "export_presets.cfg").read_text())
            exe = proj / "build" / ("pcs.exe" if sys.platform == "win32" else "pcs.x86_64")
            exe.parent.mkdir(exist_ok=True)
            rc, log = run([a.dotnet_godot, "--path", str(proj), "--headless", "--export-release", preset, str(exe)], timeout=900)
            data = list(exe.parent.glob("data_Pcs_*"))
            check(f"C# export {preset} (exit {rc}, +{[d.name for d in data]})", exe.exists() and data and not real_errors(log), log)
            if exe.exists():
                rc, log = run([str(exe), "--headless", "--quit-after", "120"])
                check("exported C# game runs", rc == 0, log)

    print(f"\n{len(fails)} failed" + (": " + ", ".join(fails) if fails else ""))
    sys.exit(1 if fails else 0)


main()
