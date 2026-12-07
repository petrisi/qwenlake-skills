#!/usr/bin/env python3
"""Run every sh block of the data-wrangling skill verbatim, in order, against generated tricky data,
and check the outputs and the measured claims.
Usage: tests/data-wrangling/run.py [outdir]   (exit 0 = all passed)

Needs jq, mikefarah yq (as `yq`), kislyuk yq (/usr/bin/yq), duckdb (with network once for the excel
extension), mlr, csvkit, xmlstarlet, sqlite3, iconv, python3 with pandas, openpyxl, PyYAML.
"""
import csv
import datetime
import json
import os
import random
import re
import subprocess
import sys
import tempfile
from pathlib import Path

SKILL = Path(__file__).resolve().parents[2] / "skills" / "data-wrangling"
out = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(tempfile.mkdtemp())
out.mkdir(parents=True, exist_ok=True)
d = out / "work"
d.mkdir(exist_ok=True)
ENV = dict(os.environ, LEVEL="debug")
results = []


def sh(cmd, check=True, env=None):
    r = subprocess.run(["bash", "-c", cmd], cwd=d, capture_output=True, text=True, env=env or ENV)
    if check and r.returncode != 0:
        raise RuntimeError(f"{cmd}\n{r.stdout}{r.stderr}")
    return r


def record(name, ok, detail=""):
    results.append(bool(ok))
    print(f"  {'ok  ' if ok else 'FAIL'}  {name}{'' if ok else '  — ' + str(detail)[-500:]}", flush=True)


def csvrows(text):
    return list(csv.DictReader(text.splitlines()))


def fixtures():
    (d / "api.json").write_text(json.dumps({"items": [
        {"id": 1, "name": "kahvi", "owner": "Säätiö", "price": 12.5, "tags": ["juoma", "kuuma"]},
        {"id": 2, "name": "tee", "owner": "Säätiö", "price": 4, "tags": ["juoma"]},
        {"id": 3, "name": "lahja", "owner": "Kauppa Oy", "price": None},
        {"id": 4, "name": "kirja", "owner": "Kauppa Oy", "price": 20, "tags": ["paperi"]},
    ]}, ensure_ascii=False, indent=2))
    with open(d / "app.ndjson", "w") as f:
        for i, lvl in enumerate(["info", "error", "info", "warn", "error", "error"]):
            f.write(json.dumps({"ts": f"2026-12-07T10:0{i}:00", "level": lvl, "msg": "disk full" if lvl == "error" and i % 2 else f"m{i}"}) + "\n")
    (d / "ci.yaml").write_text("""# CI for the app
name: ci
on:            # GitHub Actions trigger
  push:
    branches: [main]
env:
  LEVEL: info
jobs:
  build:
    runs-on: ubuntu-latest   # keep in sync with release.yml
    steps:
      - uses: actions/checkout@v4
""")
    rows = [{"id": 1, "name": "plain", "note": "ok"}, {"id": 2, "name": "tab\there", "note": "line1\nline2"}, {"id": 3, "name": 'quote "q", comma', "note": "back\\slash"}]
    with open(d / "j.csv", "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["id", "name", "note"])
        for r in rows:
            w.writerow([r["id"], r["name"], r["note"]])
    bank = "Kirjauspäivä;Saaja/Maksaja;Määrä;Viesti\n6.12.2026;Kauppa Oy;-12,50;ruoka\n5.12.2026;Työnantaja Oy;2 345,67;palkka\n1.12.2026;Säätiö;-1 000,00;\"lahjoitus; vuosi\"\n"
    (d / "pankki.csv").write_bytes(bank.encode("cp1252"))
    (d / "customers.csv").write_text("name,email\nAino,aino@example.fi\nBertta, BERTTA@example.fi \nCelsius,c@example.fi\n")
    (d / "orders.csv").write_text("order_id,email,amount\n1,aino@example.fi,10\n2,bertta@example.fi,25.5\n3,Bertta@Example.fi,4.5\n4,nobody@example.fi,99\n")
    random.seed(1)
    t = datetime.datetime(2026, 12, 6, 10, 0, 0)
    with open(d / "access.log", "w") as f:
        for i in range(600):
            t += datetime.timedelta(seconds=random.randint(1, 30))
            st = random.choice([200] * 12 + [304, 404, 500, 502])
            path = random.choice(["/", "/api/items", "/api/items?id=5", "/login", "/static/app.js"])
            ua = random.choice(['Mozilla/5.0 (X11; Linux x86_64) "quoted"', "curl/8.5.0", "-"])
            f.write(f'192.168.1.{random.randint(2,250)} - - [{t.strftime("%d/%b/%Y:%H:%M:%S")} +0200] "GET {path} HTTP/1.1" {st} {random.randint(100,5000)} "-" "{ua}"\n')
    (d / "feed.xml").write_text('<?xml version="1.0"?>\n<feed xmlns="http://www.w3.org/2005/Atom"><entry><title>Eka</title><updated>2026-12-01T10:00:00Z</updated></entry><entry><title>Toka</title><updated>2026-12-02T10:00:00Z</updated></entry></feed>\n')
    import openpyxl
    wb = openpyxl.Workbook()
    ws = wb.active
    ws.title = "Myynti"
    ws.append(["Päivä", "Tuote", "Määrä", "Hinta"])
    ws.append([datetime.date(2026, 12, 1), "kahvi", 3, 2.5])
    ws.append([datetime.date(2026, 12, 2), "tee", 1, 1.75])
    ws["E1"] = "Summa"
    ws["E2"] = "=C2*D2"
    wb.create_sheet("Muut").append(["x"])
    wb.save(d / "myynti.xlsx")


def blocks(md):
    return re.findall(r"```sh\n(.*?)```", md.read_text(), re.S)


def run(name, b):
    r = sh("set -e\n" + b, check=False)
    record(f"{name} runs verbatim", r.returncode == 0, r.stderr or r.stdout)
    return r


fixtures()
S = blocks(SKILL / "SKILL.md")

print("== SKILL.md: jq", flush=True)
r = run("jq block", S[0])
lines = r.stdout.splitlines()
record("@tsv rows with // default for a null price", "3\tlahja\t0" in lines, lines[:4])
items = (d / "items.csv").read_text().splitlines()
record("CSV with header and quoting", items[0] == '"id","name"' and items[1] == '1,"kahvi"', items[:2])
record("--arg/--argjson selected the one Säätiö item >= 10", r.stdout.count('"owner": "Säätiö"') == 1, r.stdout[:300])
vat = json.loads((d / "api-vat.json").read_text())
record(f"|= update with rounding (12.5 * 1.24 = {vat['items'][0]['price']}; 4 * 1.24 = {vat['items'][1]['price']})", vat["items"][0]["price"] == 15.5 and vat["items"][1]["price"] == 4.96, vat["items"][:2])
record("NDJSON: 3 error lines counted", "\n3\n" in "\n" + r.stdout, r.stdout)
record("tags counted with ? for missing arrays", re.search(r"2 juoma", r.stdout) is not None, r.stdout[-200:])
big = sh("echo '{\"id\": 12345678901234567890}' > big.json; jq -c .id big.json; jq -c '.id + 0' big.json").stdout.split()
record(f"(claim) big int kept when passed through, rounded by arithmetic {big}", big == ["12345678901234567890", "12345678901234567000"])
sh("cp api.json t.json; jq '.items' t.json > t.json || true")
record("(claim) jq … f > f leaves an empty file", (d / "t.json").stat().st_size == 0)

print("== SKILL.md: YAML", flush=True)
r = run("yaml block", S[1])
ci = (d / "ci.yaml").read_text()
record("yq read runs-on", r.stdout.splitlines()[0] == "ubuntu-latest", r.stdout[:100])
record("yq -i edited, comments kept", "timeout-minutes: 30" in ci and "# keep in sync with release.yml" in ci and "# GitHub Actions trigger" in ci, ci)
record("strenv() took the environment value", "LEVEL: debug" in ci, ci)
py = (d / "ci-py.yaml").read_text()
record("kislyuk yq: edit applied, comments lost", "timeout-minutes: 30" in py and "#" not in py, py)
pyy = sh("""printf 'country: no\\non: push\\nmode: 0644\\n' > n.yaml; python3 -c "import yaml; print(yaml.safe_load(open('n.yaml')))"; yq -o json -I0 n.yaml""").stdout.splitlines()
record(f"(claim) PyYAML: no → False, on → True key, 0644 → 420; yq keeps them {pyy}", pyy[0] == "{'country': False, True: 'push', 'mode': 420}" and '"country":"no"' in pyy[1] and '"on":"push"' in pyy[1])

print("== SKILL.md: CSV/TSV", flush=True)
r = run("csv block", S[2])
outl = r.stdout
record("sniffed CSV with quoted commas and newlines: 3 rows", re.search(r"^count_star\(\)\n3$", outl, re.M) is not None, outl[:200])
record("TSV written with backslash escapes", "tab\\there\tline1\\nline2" in (d / "j-out.tsv").read_text())
pk = csvrows(outl[outl.index("pvm,summa"):].split("\n\n")[0])
record(f"bank export: dates and amounts {[(x['pvm'], x['summa']) for x in pk]}", [(x["pvm"], x["summa"]) for x in pk] == [("2026-12-06", "-12.50"), ("2026-12-05", "2345.67"), ("2026-12-01", "-1000.00")] and pk[2]["Viesti"] == "lahjoitus; vuosi")
record("Parquet written", (d / "j.parquet").stat().st_size > 0)
(d / "euro.csv").write_bytes("tuote;hinta\nkahvi;2,50 €\n".encode("cp1252"))
lat = sh("duckdb -csv -c \"select * from read_csv('euro.csv', delim=';', encoding='latin-1')\"", check=False)
record("(claim) encoding='latin-1' rejects the Windows-1252 € byte", lat.returncode != 0 and "not latin-1 encoded" in lat.stdout + lat.stderr, lat.stdout + lat.stderr)
fix = sh("iconv -f WINDOWS-1252 -t UTF-8 euro.csv | duckdb -csv -c \"select hinta from read_csv('/dev/stdin', delim=';')\"").stdout
record("iconv first: € read correctly", "2,50 €" in fix, fix)
nod = sh("duckdb -csv -c \"select column_type from (describe select * from read_csv('pankki-utf8.csv', delim=';', decimal_separator=','))\" | sed -n 4p").stdout.strip()
record(f"(claim) decimal_separator=',' with thousands separator leaves text ({nod})", nod == "VARCHAR")
(d / "q.tsv").write_text('id\tcomment\n1\t"quoted start\n2\tplain\n3\t5" pipe\n')
tsv = sh("""python3 -c "
import csv, pandas as pd
print(len(list(csv.reader(open('q.tsv', newline=''), delimiter='\\t'))) - 1, len(list(csv.reader(open('q.tsv', newline=''), delimiter='\\t', quoting=csv.QUOTE_NONE))) - 1, len(pd.read_csv('q.tsv', sep='\\t')), len(pd.read_csv('q.tsv', sep='\\t', quoting=3)))" """).stdout.split()
record(f"(claim) Python csv/pandas swallow TSV rows after a leading quote; QUOTE_NONE fixes {tsv}", tsv == ["1", "3", "1", "3"])
ag = sh("duckdb -c \"select range from range(5000)\" | wc -l", env=dict(ENV, DUCKDB_AGENT_MODE="1")).stdout.strip()
full = sh("duckdb -csv -c \"select range from range(5000)\" | wc -l", env=dict(ENV, DUCKDB_AGENT_MODE="1")).stdout.strip()
record(f"(claim) DuckDB agent mode cuts redirected output ({ag} lines) while -csv keeps all ({full})", int(ag) < 100 and full == "5001")
plain = sh("duckdb -no-agent -c \"select range from range(1500)\" | tail -2", env={k: v for k, v in ENV.items() if k not in ("AI_AGENT", "CLAUDECODE")}).stdout
record(f"(claim) default table output piped shows 40 of 1500 rows ({' '.join(plain.split())})", "1500 rows" in plain and "40 shown" in plain)

print("== references/recipes.md", flush=True)
R = blocks(SKILL / "references/recipes.md")
r = run("recipes: API → CSV report", R[0])
grp = {x["owner"]: (x["n"], float(x["total"])) for x in csvrows(r.stdout)}
record(f"report grouped by owner {grp}", grp == {"Säätiö": ("2", 16.5), "Kauppa Oy": ("2", 20.0)}, r.stdout)
r = run("recipes: merge exports", R[1])
m = r.stdout
record("join on trimmed lower-case email (Bertta: 2 orders, 30.0)", re.search(r"^Bertta,2,30\.0$", m, re.M) is not None, m)
record("anti join lists the orphan order", "nobody@example.fi" in m, m)
r = run("recipes: files for Excel", R[2])
b = (d / "report-excel-bom.csv").read_bytes()
record("Excel file: BOM + ; separator", b.startswith(b"\xef\xbb\xbf") and b";" in b.splitlines()[0])
r = run("recipes: conversions", R[3])
rep = json.loads((d / "report.json").read_text())
record(f"CSV → JSON → CSV round trip ({len(rep)} records), YAML, Parquet", len(rep) == 4 and (d / "back.csv").read_text().splitlines()[0] == "id,name,owner,price" and (d / "report.yaml").exists() and "kahvi" in r.stdout, r.stdout[:200])
r = run("recipes: sqlite", R[4])
sq = {row[0]: row[1] for row in csv.reader(r.stdout.splitlines())}
record(f"sqlite import + query {sq}", sq == {"Säätiö": "2", "Kauppa Oy": "2"}, r.stdout)

print("== references/logs.md", flush=True)
L = blocks(SKILL / "references/logs.md")
r = run("logs: access log", L[0])
hrs = [x for x in r.stdout.splitlines() if x.startswith("2026-12-06")]
tot = sum(int(x.split(",")[1]) for x in hrs)
record(f"errors per hour in UTC: {len(hrs)} hours, {tot} requests", tot == 600 and hrs[0].startswith("2026-12-06 08:00:00+00"), r.stdout[:300])
record("top 404 paths listed (query string removed)", re.search(r"^/(api/items|login|static/app\.js)?,\d+$", r.stdout, re.M) is not None and "?id=" not in r.stdout, r.stdout[-200:])
r = run("logs: journald", L[1])
record("journald JSON read (lines written)", (d / "journal.json").stat().st_size > 0)
r = run("logs: NDJSON", L[2])
record("NDJSON errors grouped, DuckDB read_json per minute", "disk full" in r.stdout and "minute,level" in r.stdout, r.stdout)

print("== references/xml-and-excel.md", flush=True)
X = blocks(SKILL / "references/xml-and-excel.md")
r = run("xml", X[0])
record("namespace query + edit + structure + XML → JSON", "Eka\t2026-12-01T10:00:00Z" in r.stdout and "Uusi otsikko" in (d / "feed-new.xml").read_text() and "feed/entry/title" in r.stdout and r.stdout.strip().endswith("2"), r.stdout)
naive = sh("xmlstarlet sel -t -v '//entry/title' feed.xml", check=False)
naive_n = sh("xmlstarlet sel -t -v '//entry/title' -n feed.xml", check=False)
record(f"(claim) without the namespace: nothing; exit 1, or 0 with -n ({naive.returncode}, {naive_n.returncode})", naive.stdout.strip() == "" and naive_n.stdout.strip() == "" and naive.returncode == 1 and naive_n.returncode == 0)
r = run("xlsx in", X[1])
record("sheet names, CSV, DuckDB and pandas read the sheet", "Muut" in r.stdout and "kahvi" in (d / "myynti.csv").read_text() and r.stdout.count("kahvi") >= 2, r.stdout[-400:])
row = (d / "myynti.csv").read_text().splitlines()[1]
record(f"(claim) formula cell empty in a script-written file ({row})", row.endswith(","))
r = run("xlsx out", X[2])
back = sh("in2csv report.xlsx | wc -l; in2csv report-duck.xlsx | wc -l").stdout.split()
record(f"xlsx written by pandas and DuckDB, read back ({back})", back == ["5", "5"] and "4 rows written" in r.stdout)

print(f"checks: {sum(results)} ok, {len(results) - sum(results)} failed   (outputs: {out})")
sys.exit(0 if all(results) else 1)
