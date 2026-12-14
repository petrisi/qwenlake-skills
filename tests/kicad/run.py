#!/usr/bin/env python3
"""Check of the kicad skill: the commands in references/cli.md and install.md run as written on a copy
of KiCad's bundled pic_programmer demo, and give what the skill says they give.

    python3 tests/kicad/run.py [--kicad-cli PATH]

Linux and Windows. Needs KiCad 10 with its demos and the global library tables (references/install.md).
Model runs (an agent doing tasks with the skill) are judged with tests/kicad/judge.py.
Exit 0 = nothing failed.
"""
import glob, json, os, shutil, subprocess, sys, tempfile

WIN = os.name == "nt"
results = []


def find_cli():
    if "--kicad-cli" in sys.argv:
        return sys.argv[sys.argv.index("--kicad-cli") + 1]
    if WIN:
        for p in (os.path.expandvars(r"%LOCALAPPDATA%\Programs\KiCad\10.0\bin\kicad-cli.exe"), r"C:\Program Files\KiCad\10.0\bin\kicad-cli.exe"):
            if os.path.exists(p):
                return p
        return None
    return shutil.which("kicad-cli")


def record(name, ok, detail=""):
    results.append(ok)
    print(f"  {'ok  ' if ok else 'FAIL'} {name}" + ("" if ok else f"  — {detail.strip()[-400:]}"))


def main():
    kc = find_cli()
    if not kc:
        print("kicad-cli not found: install KiCad 10 (references/install.md)"); sys.exit(1)
    share = os.path.join(os.path.dirname(os.path.dirname(kc)), "share", "kicad") if WIN else "/usr/share/kicad"
    demo = os.path.join(share, "demos", "pic_programmer")
    d = os.path.join(tempfile.mkdtemp(prefix="kicad-skill-"), "pic_programmer")
    shutil.copytree(demo, d)
    print(f"kicad-cli {kc}\nproject  {d}")

    def run(*args):
        p = subprocess.run([kc, *args], cwd=d, capture_output=True, text=True, encoding="utf-8", errors="replace")
        return p.returncode, p.stdout + p.stderr

    rc, out = run("version")
    record("version is 10.x", out.strip().startswith("10."), out)

    cfg = os.path.join(os.environ["APPDATA"], "kicad", "10.0") if WIN else os.path.join(
        os.environ.get("XDG_CONFIG_HOME", os.path.expanduser("~/.config")), "kicad", "10.0")
    record("global fp-lib-table and sym-lib-table exist", all(os.path.exists(os.path.join(cfg, t)) for t in ("fp-lib-table", "sym-lib-table")), cfg)

    print("== checks")
    rc, out = run("sch", "erc", "--format", "json", "-o", "erc.json", "pic_programmer.kicad_sch")
    e = json.load(open(os.path.join(d, "erc.json"), encoding="utf-8"))
    n = sum(len(s["violations"]) for s in e["sheets"])
    record("ERC on the demo: 0 violations, exit 0", rc == 0 and n == 0, f"rc={rc} n={n} {out}")
    rc, out = run("pcb", "drc", "--format", "json", "--schematic-parity", "-o", "drc.json", "pic_programmer.kicad_pcb")
    j = json.load(open(os.path.join(d, "drc.json"), encoding="utf-8"))
    record("DRC with parity on the demo: 0/0/0, exit 0", rc == 0 and not (j["violations"] or j["unconnected_items"] or j["schematic_parity"]), out)

    # a half edit: the value changed in the schematic only
    sch = os.path.join(d, "pic_programmer.kicad_sch")
    s = open(sch, encoding="utf-8").read()
    i = s.index('(property "Reference" "R18"'); k = s.index('(property "Value" "220"', i)
    open(sch, "w", encoding="utf-8", newline="").write(s[:k] + '(property "Value" "330"' + s[k + len('(property "Value" "220"'):])
    rc, out = run("pcb", "drc", "--format", "json", "--schematic-parity", "-o", "drc2.json", "pic_programmer.kicad_pcb")
    j = json.load(open(os.path.join(d, "drc2.json"), encoding="utf-8"))
    record("parity reports a schematic-only value change (footprint_symbol_mismatch)", any(x["type"] == "footprint_symbol_mismatch" for x in j["schematic_parity"]), out)
    rc, out = run("pcb", "drc", "--exit-code-violations", "--schematic-parity", "-o", "drc3.rpt", "pic_programmer.kicad_pcb")
    record("--exit-code-violations: exit 5 when there are findings", rc == 5, f"rc={rc}")
    open(sch, "w", encoding="utf-8", newline="").write(s)

    print("== exports")
    rc, out = run("sch", "export", "netlist", "-o", "project.net", "pic_programmer.kicad_sch")
    record("netlist", rc == 0 and "PC-DATA-IN" in open(os.path.join(d, "project.net"), encoding="utf-8").read(), out)
    rc, out = run("sch", "export", "bom", "-o", "bom.csv", "pic_programmer.kicad_sch")
    record("BOM csv", rc == 0 and "R18" in open(os.path.join(d, "bom.csv"), encoding="utf-8").read(), out)
    rc, out = run("pcb", "export", "pos", "--format", "csv", "--units", "mm", "-o", "pos.csv", "pic_programmer.kicad_pcb")
    record("pick-and-place csv", rc == 0 and os.path.getsize(os.path.join(d, "pos.csv")) > 100, out)
    rc1, o1 = run("pcb", "export", "gerbers", "-o", "fab/", "pic_programmer.kicad_pcb")
    rc2, o2 = run("pcb", "export", "drill", "-o", "fab/", "pic_programmer.kicad_pcb")
    fab = [os.path.basename(f).lower() for f in glob.glob(os.path.join(d, "fab", "*"))]
    record("gerbers + drill in fab/", rc1 == 0 and rc2 == 0 and any("edge" in f for f in fab) and any(f.endswith(".drl") for f in fab), o1 + o2)
    rc, out = run("sch", "export", "pdf", "-o", "schematic.pdf", "pic_programmer.kicad_sch")
    record("schematic PDF", rc == 0 and open(os.path.join(d, "schematic.pdf"), "rb").read(4) == b"%PDF", out)
    rc, out = run("sch", "export", "svg", "-o", "svg/", "pic_programmer.kicad_sch")
    record("schematic SVG, one per sheet", rc == 0 and len(glob.glob(os.path.join(d, "svg", "*.svg"))) == 2, out)
    rc, out = run("pcb", "export", "step", "-o", "board.step", "pic_programmer.kicad_pcb")
    record("STEP (exit 2 = some 3D models not added; the file is still written)", rc in (0, 2) and "created" in out and os.path.getsize(os.path.join(d, "board.step")) > 10000, out)
    rc, out = run("pcb", "render", "--side", "top", "-w", "800", "--height", "450", "-o", "top.png", "pic_programmer.kicad_pcb")
    record("3D render to PNG (no display needed)", rc == 0 and open(os.path.join(d, "top.png"), "rb").read(8) == b"\x89PNG\r\n\x1a\n", out)
    rc, out = run("pcb", "drc", "--refill-zones", "--save-board", "-o", "refill.rpt", "pic_programmer.kicad_pcb")
    record("--refill-zones --save-board", rc == 0 and "Saved board" in out, out)

    failed = results.count(False)
    print(f"\n{results.count(True)} ok, {failed} failed")
    shutil.rmtree(os.path.dirname(d), ignore_errors=True)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
