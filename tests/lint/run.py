#!/usr/bin/env python3
"""Check of the lint skill: every command in its reference files runs, as written there, on
planted-bug files (must report the planted problem) and on clean files (must report nothing).

    python3 tests/lint/run.py [--npx]

Linux and Windows. A tool that is not installed is SKIPPED, not passed. --npx also runs the
npx-based tools (biome, html-validate, tsc, eslint); the first run downloads them into the npm
cache. Exit 0 = nothing failed.
"""
import os
import re
import shutil
import subprocess
import sys
import tempfile

WIN = os.name == "nt"
PY = sys.executable
NPX = "--npx" in sys.argv
results = []

FILES = {
    # Python
    "bad.py": "import os\n\n\ndef total(items):\n    return totl\n",
    "syntax.py": "def f(:\n    return 1\n",
    "star.py": "from tkinter import *\n\nroot = Tk()\nLabel(root, text='x').pack()\n",
    "clean.py": "import sys\n\n\ndef main(args):\n    return len(args)\n\n\nprint(main(sys.argv))\n",
    # JS / CSS / HTML / JSON
    "bad.js": "const a = { k: 1, k: 2 };\nfunction f(x) {\n  if (x == NaN) return 1;\n  return 2;\n  console.log('never');\n}\nconsole.log(a, f(1));\n",
    "syntax.js": "function f( { return 1 }\n",
    "clean.js": "const a = { k: 1 };\nconsole.log(a.k);\n",
    "clean.mjs": "export const a = 1;\n",
    "jsonc/tsconfig.json": "{\n  // comments are allowed here\n  \"compilerOptions\": { \"strict\": true }\n}\n",
    "bad.ts": "function add(a: number, b: number): number {\n  return a + b;\n}\nconst s: string = add(1, 2);\nconsole.log(s);\n",
    "bad.css": "body { colr: red; margin: 10pxx; }\n@mediaa screen { p { color: red; } }\n",
    "clean.css": "body {\n  color: red;\n  margin: 10px;\n}\n",
    "bad.html": "<!DOCTYPE html>\n<html>\n<head><title>x</title></head>\n<body>\n<p><div>block</div></p>\n"
                "<img src=\"a.png\">\n<div id=\"d\"></div><div id=\"d\"></div>\n<center>old</center>\n</body>\n</html>\n",
    "embedded.html": "<!DOCTYPE html>\n<html lang=\"en\">\n<head><title>t</title>\n<style>p { colr: red; }</style>\n</head>\n"
                     "<body><p>x</p>\n<script>const o = { k: 1, k: 2 }; console.log(o);</script>\n</body>\n</html>\n",
    "clean.html": "<!DOCTYPE html>\n<html lang=\"en\">\n<head><title>t</title></head>\n<body>\n<main>\n<h1>Title</h1>\n"
                  "<p>Text <a href=\"https://example.org/\">the example site</a></p>\n<img src=\"a.png\" alt=\"A\">\n</main>\n</body>\n</html>\n",
    "bad.json": "{ \"a\": 1, \"b\": 2, }\n",
    "clean.json": "{ \"a\": 1 }\n",
    "bom.json": "﻿{ \"a\": 1 }\n",
    # YAML / TOML / workflows
    "bad.yaml": "key: 1\nkey: 2\n",
    "syntax.yaml": "a: [1, 2\n",
    "clean.yaml": "a: 1\nb: [1, 2]\n",
    "bad.toml": "a = 1\na = 2\n",
    "clean.toml": "a = 1\n[t]\nb = 'x'\n",
    "bom.toml": "﻿a = 1\n",
    ".github/workflows/bad.yml": "on: push\njobs:\n  t:\n    runs-on: ubuntu-latest\n    steps:\n"
                                "      - run: echo \"${{ github.event.head_commit.message }}\"\n",
    # shell / PowerShell
    "bad.sh": "#!/bin/bash\ndir=$1\ncd $dir\nrm -rf $dir/*\n",
    "syntax.sh": "#!/bin/bash\nif true; then\necho x\n",
    "clean.sh": "#!/bin/bash\nset -eu\ndir=\"$1\"\ncd \"$dir\" || exit 1\nprintf '%s\\n' \"$dir\"\n",
    "bad.ps1": "function Get-Thing($Path) {\n    Get-ChildItem $Path | % { $_.Name }\n    Invoke-Expression \"Get-Item $Path\"\n}\n",
    "syntax.ps1": "function Broken {\n    if ($true) {\n        'missing brace'\n}\n",
    "clean.ps1": "function Get-Thing {\n    param([string]$Path)\n    Get-ChildItem -Path $Path | ForEach-Object { $_.Name }\n}\n",
}

# A clean result: exit 0 and no diagnostic lines (biome and html-validate exit 0 on warnings).
DIAG = re.compile(r"(?im)^\s*[×!]\s|\b(error|warning)\b")

RUST_BAD ="fn main() {\n    let v = vec![1, 2, 3];\n    let x = 5;\n    if v.len() == 0 { println!(\"empty\"); }\n}\n"
RUST_CLEAN = "fn main() {\n    let v: Vec<String> = std::env::args().collect();\n    if v.is_empty() {\n        println!(\"empty\");\n    }\n}\n"


def record(name, status, detail=""):
    results.append(status)
    detail = detail.strip().replace("\n", " | ")[-400:]
    print(f"  {status:5} {name}" + (f"  — {detail}" if status == "FAIL" and detail else ""))


def run(cmd, cwd, shell=False):
    p = subprocess.run(cmd, cwd=cwd, shell=shell, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=600)
    return p.returncode, p.stdout + p.stderr


def have(tool):
    return shutil.which(tool) is not None


def check(name, cmd, cwd, expect=None, clean=False, needs=None, shell=False):
    """expect: regex the output must match (planted problem). clean: output must have no findings."""
    if needs and not all(have(t) for t in needs):
        record(name, "SKIP", f"needs {needs}")
        return
    rc, out = run(cmd, cwd, shell)
    if clean:
        ok = rc == 0 and not DIAG.search(out)
    else:
        ok = rc != 0 and re.search(expect, out) is not None
    record(name, "ok" if ok else "FAIL", f"rc={rc} {out}")


def pwsh(script):
    exe = "pwsh" if have("pwsh") else ("powershell" if WIN else "pwsh")
    return [exe, "-NoProfile", "-NonInteractive", "-Command", script]


def main():
    d = tempfile.mkdtemp(prefix="lint-skill-")
    for rel, text in FILES.items():
        p = os.path.join(d, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "w", encoding="utf-8", newline="\n") as f:
            f.write(text)
    print(f"fixtures in {d}")

    print("== python.md")
    ruff = ["ruff", "check", "--no-cache", "--select", "E9,F", "--ignore", "F403,F405", "--output-format", "concise"]
    check("ruff errors-only: undefined name", ruff + ["bad.py"], d, r"F821", needs=["ruff"])
    check("ruff errors-only: syntax", ruff + ["syntax.py"], d, r"invalid-syntax|E999", needs=["ruff"])
    check("ruff errors-only: star import is quiet", ruff + ["star.py"], d, clean=True, needs=["ruff"])
    check("ruff errors-only: clean", ruff + ["clean.py"], d, clean=True, needs=["ruff"])
    has_pyflakes = run([PY, "-c", "import pyflakes"], d)[0] == 0
    if has_pyflakes:
        check("pyflakes: undefined name", [PY, "-m", "pyflakes", "bad.py"], d, r"undefined name 'totl'")
        check("pyflakes: clean", [PY, "-m", "pyflakes", "clean.py"], d, clean=True)
    else:
        record("pyflakes", "SKIP", "module not installed")
    comp = [PY, "-c", "import sys; compile(open(sys.argv[1],'rb').read(), sys.argv[1], 'exec')"]
    check("compile(): syntax", comp + ["syntax.py"], d, r"SyntaxError")
    check("compile(): clean", comp + ["clean.py"], d, clean=True)
    left = [x for x in ("__pycache__", ".ruff_cache") if os.path.exists(os.path.join(d, x))]
    record("no __pycache__ or .ruff_cache left in the folder", "ok" if not left else "FAIL", str(left))

    print("== web.md")
    check("node --check: syntax", ["node", "--check", "syntax.js"], d, r"SyntaxError", needs=["node"])
    check("node --check: clean", ["node", "--check", "clean.js"], d, clean=True, needs=["node"])
    check("node --check: clean .mjs", ["node", "--check", "clean.mjs"], d, clean=True, needs=["node"])
    if NPX and have("npx"):
        npx = ["npx.cmd" if WIN else "npx"]
        biome = npx + ["--yes", "@biomejs/biome@2", "lint", "--reporter=concise", "--max-diagnostics=none"]
        check("biome: js", biome + ["bad.js"], d, r"noDuplicateObjectKeys.*|useIsNan|noUnreachable")
        check("biome: js syntax", biome + ["syntax.js"], d, r"parse")
        check("biome: css", biome + ["bad.css"], d, r"noUnknownProperty")
        check("biome: css in html", biome + ["embedded.html"], d, r"noUnknownProperty")
        check("biome: js in html", biome + ["embedded.html"], d, r"noDuplicateObjectKeys")
        check("biome: json syntax", biome + ["bad.json"], d, r"parse")
        check("biome: clean", biome + ["clean.js", "clean.css", "clean.json", "clean.html", "jsonc/tsconfig.json"], d, clean=True)
        nv = run(["node", "--version"], d)[1].strip().lstrip("v").split(".")
        major, minor = int(nv[0]), int(nv[1])
        hv = "html-validate@11" if (major == 22 and minor >= 22) or (major == 24 and minor >= 8) or major > 24 else "html-validate@9"
        hvc = npx + ["--yes", hv, "--preset", "standard,a11y", "-f", "text"]
        check(f"{hv}: misnesting", hvc + ["bad.html"], d, r"close-order|no-implicit-close|element-permitted-content")
        check(f"{hv}: duplicate id", hvc + ["bad.html"], d, r"no-dup-id")
        check(f"{hv}: missing alt", hvc + ["bad.html"], d, r"wcag/h37")
        check(f"{hv}: deprecated", hvc + ["bad.html"], d, r"deprecated")
        check(f"{hv}: clean", hvc + ["clean.html"], d, clean=True)
        os.makedirs(os.path.join(d, "pages"), exist_ok=True)
        shutil.copy(os.path.join(d, "bad.html"), os.path.join(d, "pages", "bad.html"))
        check(f"{hv}: forward-slash path", hvc + ["pages/bad.html"], d, r"no-dup-id")
        tsc = npx + ["--yes", "-p", "typescript@7", "tsc", "--noEmit", "--pretty", "false"]
        check("tsc: type error", tsc + ["bad.ts"], d, r"TS2322")
        rc, out = run(npx + ["--no", "--", "eslint", "--version"], d)
        record("npx --no: no download outside a project", "ok" if rc != 0 else "FAIL", out)
    else:
        record("npx tools (biome, html-validate, tsc)", "SKIP", "run with --npx")

    print("== data.md")
    jsonc = [PY, "-c", "import sys,json; json.load(open(sys.argv[1],encoding='utf-8-sig'))"]
    check("json: syntax", jsonc + ["bad.json"], d, r"line 1 column")
    check("json: clean", jsonc + ["clean.json"], d, clean=True)
    check("json: BOM is not an error", jsonc + ["bom.json"], d, clean=True)
    yl = ["yamllint", "-d", "relaxed", "-f", "parsable"]
    check("yamllint relaxed: duplicate key", yl + ["bad.yaml"], d, r"key-duplicates", needs=["yamllint"])
    check("yamllint relaxed: clean", yl + ["clean.yaml"], d, clean=True, needs=["yamllint"])
    if run([PY, "-c", "import yaml"], d)[0] == 0:
        yc = [PY, "-c", "import sys,yaml; yaml.safe_load(open(sys.argv[1],encoding='utf-8-sig'))"]
        check("pyyaml: syntax", yc + ["syntax.yaml"], d, r"line \d+")
        check("pyyaml: clean", yc + ["clean.yaml"], d, clean=True)
        rc, _ = run(yc + ["bad.yaml"], d)
        record("pyyaml: misses duplicate keys (as documented)", "ok" if rc == 0 else "FAIL")
    else:
        record("pyyaml", "SKIP", "module not installed")
    check("actionlint: script injection", ["actionlint", "-oneline", ".github/workflows/bad.yml"], d, r"untrusted", needs=["actionlint"])
    tc = [PY, "-c", "import sys,tomllib; tomllib.loads(open(sys.argv[1],encoding='utf-8-sig').read())"]
    check("tomllib: duplicate key", tc + ["bad.toml"], d, r"line 2")
    check("tomllib: clean", tc + ["clean.toml"], d, clean=True)
    check("tomllib: BOM is not an error", tc + ["bom.toml"], d, clean=True)

    print("== shell.md")
    check("shellcheck: unquoted, cd", ["shellcheck", "-f", "gcc", "bad.sh"], d, r"SC2164", needs=["shellcheck"])
    check("shellcheck: clean", ["shellcheck", "-f", "gcc", "clean.sh"], d, clean=True, needs=["shellcheck"])
    check("bash -n: syntax", ["bash", "-n", "syntax.sh"], d, r"syntax error", needs=["bash"])
    check("bash -n: clean", ["bash", "-n", "clean.sh"], d, clean=True, needs=["bash"])
    if have("pwsh") or WIN:
        fmt = '| ForEach-Object { "$($_.ScriptName):$($_.Line): $($_.Severity) $($_.RuleName): $($_.Message)" }'
        has_pssa = run(pwsh("if (Get-Module -ListAvailable PSScriptAnalyzer) { exit 0 } else { exit 1 }"), d)[0] == 0
        if has_pssa:
            def pssa(f):  # the documented command; exit 1 when it printed anything, like a linter
                return pwsh(f'$o = Invoke-ScriptAnalyzer -Path .\\{f} {fmt}; $o; if ($o) {{ exit 1 }}')
            check("PSScriptAnalyzer: Invoke-Expression", pssa("bad.ps1"), d, r"PSAvoidUsingInvokeExpression")
            check("PSScriptAnalyzer: parse error", pssa("syntax.ps1"), d, r"ParseError")
            check("PSScriptAnalyzer: clean", pssa("clean.ps1"), d, clean=True)
        else:
            record("PSScriptAnalyzer", "SKIP", "module not installed")

        def parser(f):
            return pwsh('$e = $null; $null = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path .\\'
                        + f + ').Path, [ref]$null, [ref]$e); $e | ForEach-Object { "$($_.Extent.StartLineNumber): $($_.Message)" }; if ($e) { exit 1 }')
        check("PowerShell parser: syntax", parser("syntax.ps1"), d, r"Missing closing")
        check("PowerShell parser: clean", parser("clean.ps1"), d, clean=True)
    else:
        record("PowerShell", "SKIP", "pwsh not installed")

    print("== rust.md")
    if have("cargo") and run(["cargo", "clippy", "--version"], d)[0] == 0:
        for name, src in (("bad", RUST_BAD), ("clean", RUST_CLEAN)):
            c = os.path.join(d, f"rs_{name}")
            run(["cargo", "new", "-q", "--vcs", "none", c], d)
            with open(os.path.join(c, "src", "main.rs"), "w", encoding="utf-8") as f:
                f.write(src)
        rc, out = run(["cargo", "clippy", "--all-targets", "--message-format", "short"], os.path.join(d, "rs_bad"))
        record("clippy: warnings with exit 0 (as documented)", "ok" if rc == 0 and "is_empty" in out else "FAIL", out)
        rc, out = run(["cargo", "clippy", "--all-targets", "--message-format", "short"], os.path.join(d, "rs_clean"))
        record("clippy: clean", "ok" if rc == 0 and "warning" not in out else "FAIL", out)
    else:
        record("clippy", "SKIP", "cargo clippy not available")

    failed = results.count("FAIL")
    print(f"\n{results.count('ok')} ok, {failed} failed, {results.count('SKIP')} skipped")
    shutil.rmtree(d, ignore_errors=True)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
