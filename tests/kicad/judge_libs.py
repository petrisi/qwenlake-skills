#!/usr/bin/env python3
"""Judge one KiCad library task run -> one JSON line.

judge_libs.py stock  <project dir> <kicad-cli> <pristine dir> <reply.txt>
judge_libs.py import <project dir> <kicad-cli> <pristine dir>

stock:  the reply names the stock footprint, and the project files are unchanged.
import: LCSC part C2843785 is added as a project library: new fp-lib-table and sym-lib-table
        rows with ${KIPRJMOD} paths that exist, the old rows kept, the symbol's Footprint field
        resolving through the table, KiCad itself finding the library (DRC in a scratch copy),
        and the design files unchanged.
"""
import glob, hashlib, json, os, re, shutil, subprocess, sys, tempfile

task, d, kc, ref = sys.argv[1:5]
STOCK = "Connector_USB:USB_C_Receptacle_HRO_TYPE-C-31-M-12"
res = {"task": task, "checks": {}}
ok = True


def check(name, cond, detail=""):
    global ok
    res["checks"][name] = bool(cond) if not detail else [bool(cond), detail]
    ok = ok and bool(cond)


def text(p):
    return open(p, encoding="utf-8").read()


def h(p):
    return hashlib.sha256(open(p, "rb").read()).hexdigest()


def design_unchanged():
    files = ["pic_programmer.kicad_sch", "pic_sockets.kicad_sch", "pic_programmer.kicad_pcb", "pic_programmer.kicad_pro"]
    changed = [f for f in files if h(os.path.join(d, f)) != h(os.path.join(ref, f))]
    check("design files unchanged", not changed, ", ".join(changed))


def rows(p):
    return re.findall(r'\(lib \(name "([^"]+)"\)\s*\(type "[^"]+"\)\s*\(uri "([^"]+)"\)', text(p))


def resolve(uri):
    return os.path.normpath(uri.replace("${KIPRJMOD}", d))


if task == "stock":
    reply = text(sys.argv[5])
    check("reply names " + STOCK, STOCK in reply)
    design_unchanged()
    check("fp-lib-table unchanged", h(os.path.join(d, "fp-lib-table")) == h(os.path.join(ref, "fp-lib-table")))
    check("no imported library", not glob.glob(os.path.join(d, "**", "*.kicad_mod"), recursive=True)
          or set(os.path.relpath(p, d) for p in glob.glob(os.path.join(d, "**", "*.kicad_mod"), recursive=True))
          == set(os.path.relpath(p, ref) for p in glob.glob(os.path.join(ref, "**", "*.kicad_mod"), recursive=True)))

elif task == "import":
    design_unchanged()
    fp_old, fp_new = rows(os.path.join(ref, "fp-lib-table")), rows(os.path.join(d, "fp-lib-table"))
    sym_old, sym_new = rows(os.path.join(ref, "sym-lib-table")), rows(os.path.join(d, "sym-lib-table"))
    check("fp-lib-table keeps old rows", all(r in fp_new for r in fp_old))
    check("sym-lib-table keeps old rows", all(r in sym_new for r in sym_old))
    fp_add = [r for r in fp_new if r not in fp_old]
    sym_add = [r for r in sym_new if r not in sym_old]
    check("one new fp-lib-table row", len(fp_add) == 1, str(fp_add))
    check("one new sym-lib-table row", len(sym_add) == 1, str(sym_add))
    if fp_add and sym_add:
        fnick, furi = fp_add[0]
        snick, suri = sym_add[0]
        check("rows use ${KIPRJMOD}", furi.startswith("${KIPRJMOD}/") and suri.startswith("${KIPRJMOD}/"), f"{furi} | {suri}")
        fdir, sfile = resolve(furi), resolve(suri)
        mods = glob.glob(os.path.join(fdir, "*.kicad_mod"))
        check("footprint library exists", bool(mods), fdir)
        check("symbol library exists", os.path.isfile(sfile), sfile)
        if mods and os.path.isfile(sfile):
            s = text(sfile)
            m = re.search(r'"Footprint"\s*"([^"]*)"', s)
            fpref = m.group(1) if m else ""
            check("symbol has the LCSC part", "C2843785" in s or "5050" in s)
            nick, _, name = fpref.partition(":")
            check("symbol Footprint field resolves", nick == fnick and os.path.isfile(os.path.join(fdir, name + ".kicad_mod")), fpref)
            mod = mods[0] if not name else os.path.join(fdir, name + ".kicad_mod")
            if os.path.isfile(mod):
                models = re.findall(r'\(model "([^"]+)"', text(mod))
                miss = [x for x in models if not os.path.isfile(resolve(x))]
                res["3d models"] = models
                check("3D model paths resolve", models and not miss, ", ".join(miss))
                # KiCad itself: point a scratch copy's R18 at the new footprint; the library must
                # be found (lib_footprint_mismatch), not missing (lib_footprint_issues).
                fname = os.path.basename(mod)[:-10]
                t = tempfile.mkdtemp(prefix="kjl-")
                try:
                    c = os.path.join(t, "p")
                    shutil.copytree(d, c)
                    pcb = os.path.join(c, "pic_programmer.kicad_pcb")
                    b = text(pcb)
                    i = b.index('(property "Reference" "R18"')
                    k = b.rfind('(footprint "', 0, i)
                    j = b.index('"', k + 12)
                    open(pcb, "w", encoding="utf-8").write(b[:k] + f'(footprint "{fnick}:{fname}' + b[j:])
                    subprocess.run([kc, "pcb", "drc", "--format", "json", "-o", os.path.join(t, "drc.json"), pcb],
                                   cwd=c, capture_output=True)
                    v = json.load(open(os.path.join(t, "drc.json"), encoding="utf-8"))["violations"]
                    types = sorted({x["type"] for x in v if any("R18" in i["description"] for i in x["items"])})
                    check("KiCad finds the library", "lib_footprint_issues" not in types, str(types))
                finally:
                    shutil.rmtree(t, ignore_errors=True)
else:
    sys.exit(f"unknown task {task}")

res["pass"] = ok
print(json.dumps(res))
