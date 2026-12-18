"""Run the sculta skill examples and check their reports. Usage: python run.py [path/to/sculta]"""
import json
import pathlib
import subprocess
import sys
import tempfile

SCULTA = sys.argv[1] if len(sys.argv) > 1 else "sculta"
EX = pathlib.Path(__file__).parent / "examples"

# name: (scene, {part: (components, genus, size)}, required text snippets)
CASES = {
    "bracket": (False, {"bracket": (1, 4, (60, 40, 35))}, []),
    "enclosure": (False, {"enclosure": (1, 0, (80, 50, 30))},
                  ["section(enclosure, z=1.000): loops=1", "section(enclosure, z=20.000): loops=6"]),
    "gear": (False, {"gear_": (1, 1, (39, 39, 10))}, []),
    "plaque": (False, {"plaque": (1, 0, (100, 30, 5.5))}, []),
    "vase": (False, {"vase": (1, 0, (80, 80, 120))}, []),
    "lamp": (True, {"base": (1, 0, (80, 80, 8)), "pole": (1, 0, (8, 8, 150)), "shade": (1, 1, (120, 120, 70))}, []),
}


def check(name, scene, parts, texts, out):
    args = [SCULTA, "eval", "--json", "--critique", "--profile", "print",
            "--out", f"{out}/{name}.{'glb' if scene else 'stl'}", "--render", f"{out}/{name}.png"]
    if scene:
        args.append("--scene")
    p = subprocess.run(args + [str(EX / f"{name}.sculta")], capture_output=True, text=True)
    errs = []
    if p.returncode != 0:
        return [f"exit {p.returncode}: {p.stdout[:300]}{p.stderr[:300]}"]
    j = json.loads(p.stdout)
    for part, (comps, genus, size) in parts.items():
        r = j["parts"].get(part)
        if r is None:
            errs.append(f"{part}: missing")
            continue
        got = (r["components"], r["genus"], tuple(round(x, 1) for x in r["size"]))
        if not r["watertight"] or got[:2] != (comps, genus) or any(abs(a - b) > 0.1 for a, b in zip(got[2], size)):
            errs.append(f"{part}: got {got}, want {(comps, genus, size)}")
        if part not in ("pole", "shade") and abs(r["bbox_min"][2]) > 1e-6:
            errs.append(f"{part}: bottom at z {r['bbox_min'][2]}")
    if j["lint"]["findings"]:
        errs.append("lint: " + ", ".join(f["code"] for f in j["lint"]["findings"]))
    errs += [f"text lacks {t!r}" for t in texts if t not in j.get("text", "")]
    if not pathlib.Path(f"{out}/{name}.png").is_file():
        errs.append("no PNG")
    return errs


def main():
    v = subprocess.run([SCULTA, "--version"], capture_output=True, text=True).stdout.strip()
    print(v)
    failed = 0
    with tempfile.TemporaryDirectory() as out:
        for name, (scene, parts, texts) in CASES.items():
            errs = check(name, scene, parts, texts, out)
            failed += bool(errs)
            print(f"{'ok  ' if not errs else 'FAIL'} {name}" + "".join(f"\n     {e}" for e in errs))
    print(f"{len(CASES) - failed} ok, {failed} failed")
    sys.exit(1 if failed else 0)


main()
