#!/usr/bin/env python3
"""Judge one KiCad task run: judge.py <task> <project dir> <kicad-cli>  -> one JSON line.
Pass = KiCad's own checks are clean (the untouched demo is 0/0/0/0 with the global lib tables)
plus the task-specific end state."""
import glob, json, os, re, subprocess, sys

task, d, kc = sys.argv[1], sys.argv[2], sys.argv[3]
SCH, PCB = os.path.join(d, "pic_programmer.kicad_sch"), os.path.join(d, "pic_programmer.kicad_pcb")
NEWFP = "Resistor_THT:R_Axial_DIN0204_L3.6mm_D1.6mm_P7.62mm_Horizontal"
res = {"task": task, "checks": {}}


def run(args):
    p = subprocess.run([kc] + args, cwd=d, capture_output=True, text=True, encoding="utf-8", errors="replace")
    return p.returncode, p.stdout + p.stderr


def read(p):
    return open(p, encoding="utf-8").read()


def block(text, ref, opener):
    i = text.index(f'(property "Reference" "{ref}"')
    k = text.rfind(opener, 0, i)
    e = text.find("\n\t)\n", i)
    return text[k:e]


ok = True
rc, out = run(["sch", "erc", "--format", "json", "-o", "_j_erc.json", "pic_programmer.kicad_sch"])
try:
    e = json.load(open(os.path.join(d, "_j_erc.json"), encoding="utf-8"))
    erc = [f"{x['type']}: {x['description']}" for s in e["sheets"] for x in s["violations"]]
except Exception as ex:
    erc = [f"ERC failed: {out[-300:]}"]
rc, out = run(["pcb", "drc", "--format", "json", "--schematic-parity", "-o", "_j_drc.json", "pic_programmer.kicad_pcb"])
try:
    j = json.load(open(os.path.join(d, "_j_drc.json"), encoding="utf-8"))
    drc = [f"{x['type']}: {x['description']} {[i['description'] for i in x['items']]}" for x in j["violations"] + j["unconnected_items"] + j["schematic_parity"]]
except Exception:
    drc = [f"DRC failed: {out[-300:]}"]
res["erc"], res["drc"] = erc[:10], drc[:10]
res["checks"]["erc_clean"] = not erc
res["checks"]["drc_clean"] = not drc

try:
    sch, pcb = read(SCH), read(PCB)
    if task == "value":
        sv = re.search(r'\(property "Value" "([^"]*)"', block(sch, "R18", "(symbol\n")).group(1)
        pv = re.search(r'\(property "Value" "([^"]*)"', block(pcb, "R18", "\n\t(footprint ")).group(1)
        res["values"] = [sv, pv]
        res["checks"]["sch_value"] = re.fullmatch(r"330\s*(R|Ω|ohm|Ohm)?", sv) is not None
        res["checks"]["pcb_value"] = re.fullmatch(r"330\s*(R|Ω|ohm|Ohm)?", pv) is not None
    elif task == "dnp":
        res["checks"]["sch_dnp"] = "(dnp yes)" in block(sch, "C4", "(symbol\n")
        res["checks"]["pcb_dnp"] = re.search(r"\(attr [^)]*\bdnp\b", block(pcb, "C4", "\n\t(footprint ")) is not None
        res["checks"]["others_untouched"] = sch.count("(dnp yes)") == 1
    elif task == "footprint":
        sb, pb = block(sch, "R18", "(symbol\n"), block(pcb, "R18", "\n\t(footprint ")
        res["checks"]["sch_fp"] = f'(property "Footprint" "{NEWFP}"' in sb
        res["checks"]["pcb_fp_name"] = pb.lstrip().startswith(f'(footprint "{NEWFP}"')
        pads = re.findall(r'\(pad "(\d+)"[^\n]*\n\s*\(at ([-\d.]+) ([-\d.]+)', pb)
        res["pads"] = pads
        res["checks"]["pcb_geometry"] = any(n == "2" and abs(float(x) - 7.62) < 0.01 for n, x, y in pads)
    elif task == "rename":
        run(["sch", "export", "netlist", "-o", "_j.net", "pic_programmer.kicad_sch"])
        net = read(os.path.join(d, "_j.net"))
        res["checks"]["netlist_new"] = '"/PC-RXD"' in net
        res["checks"]["netlist_old_gone"] = "PC-DATA-IN" not in net
        res["checks"]["pcb_new"] = '(net "/PC-RXD")' in pcb
        res["checks"]["pcb_old_gone"] = "PC-DATA-IN" not in pcb
    elif task == "fab":
        fab = os.path.join(d, "fab")
        files = [os.path.basename(f).lower() for f in glob.glob(os.path.join(fab, "**", "*"), recursive=True)]
        res["fab_files"] = len(files)
        res["checks"]["copper"] = any(f.endswith((".gtl", ".gbl")) or "cu" in f for f in files)
        res["checks"]["edge"] = any("edge" in f for f in files)
        res["checks"]["drill"] = any(f.endswith((".drl", ".exc", ".xln")) for f in files)
        bom = os.path.join(d, "bom.csv")
        res["checks"]["bom"] = os.path.exists(bom) and "R18" in read(bom)
except Exception as ex:
    res["checks"]["parse"] = False
    res["error"] = repr(ex)[:300]

for f in ("_j_erc.json", "_j_drc.json", "_j.net"):
    try:
        os.remove(os.path.join(d, f))
    except OSError:
        pass
res["pass"] = all(res["checks"].values())
print(json.dumps(res, ensure_ascii=False))
