---
name: data-wrangling
description: Query, clean, convert and join data files from the command line - JSON (jq), YAML (yq; which yq is installed matters), CSV and TSV (DuckDB SQL, Miller, csvkit), Excel exports (xlsx, Finnish/European CSV with semicolons, decimal commas, Windows-1252), NDJSON, XML (xmlstarlet) and logs (nginx/Apache access logs, journald JSON, application JSON logs). Covers safe in-place edits, quoting and escaping, encodings, number and date formats, large files, exporting complete results, and checking that no rows were lost. Not for charts or reports (use a charting or document tool), databases as services, or editing photos or media.
compatibility: jq 1.7+ (1.8.1 tested); DuckDB 1.x/2.x (2.0.1 tested); Miller 6; csvkit 2; mikefarah yq v4 (4.54 tested); xmlstarlet; Python 3 with pandas as a fallback.
metadata:
  platforms: linux, windows
  requires-bins: jq|duckdb|mlr|python3
  requires-bins-windows: jq|duckdb|mlr|python
  verified-linux: "2026-12-07"
  verified-windows: "2026-12-07"
  tags: jq, yq, yaml, json, ndjson, jsonl, csv, tsv, excel, xlsx, duckdb, sql on csv, miller, mlr, csvkit, csvlook, sqlite, pandas, join csv, merge csv, filter json, convert json to csv, convert csv to json, encoding, utf-8, windows-1252, bom, decimal comma, semicolon csv, bank export, parquet, xml, xmlstarlet, xpath, namespace, logs, nginx log, access log, journalctl, log parsing, errors per hour
  sources: "jq 1.8.1 manual, DuckDB 2.0 docs (read_csv, agent mode), Miller 6 docs, mikefarah yq v4 docs, PyYAML 6.0.3, xmlstarlet 1.6.1; all recipes tested 2026-12-07 on Ubuntu 26.04; Windows 11 23H2, PowerShell 7.7: jq 1.8.2, yq 4.54.3, DuckDB 2.0.1, Miller 6.23.1 (winget), csvkit and pandas tested 2026-12-07"
---

# Data wrangling

## 1. Rules that prevent data loss

- **Never redirect onto the input**: `jq '…' f.json > f.json` empties the file first (measured: 0
  bytes). Write to a new file and move it: `jq '…' f.json > f.json.tmp && mv f.json.tmp f.json`.
  Keep the original until the result is checked.
- **Never split CSV with `cut`, `awk -F,` or `split(',')`**: quoted commas and line breaks inside
  fields break rows. Use a CSV-aware tool (DuckDB, Miller, csvkit, Python `csv`).
- **Know the format before reading**: encoding (`file data.csv`), separator (`head -3`), header,
  decimal separator, date format. Guessing wrong gives plausible but wrong numbers.
- **Count before and after** every step (rows in, rows out, rows dropped) and say so in the report.
- **DuckDB cuts output that isn't going to a terminal**: the default table shows 40 rows
  ("1500 rows (40 shown)"), and in agent mode (DuckDB 2: on when `AI_AGENT`, `CLAUDECODE` or similar
  variables are set) a Markdown table cut to the first and last 20 rows of results over 1000 rows or
  10 KB. Never save query output by redirecting the default output: use `COPY … TO`, or an explicit
  output mode (`-csv`, `-json`), which also switches agent mode off.

## 2. Pick the tool

| Task | Tool |
|---|---|
| Look at, filter, reshape JSON / NDJSON | `jq` |
| Read or edit YAML (keep comments) | `yq` (mikefarah, Go) - check with `yq --version` |
| SQL on CSV/TSV/JSON/Parquet/xlsx files, joins, group by, big files | `duckdb` |
| Stream records: CSV ↔ TSV ↔ JSON, sort, stats, joins without SQL | `mlr` (Miller) |
| Quick look, statistics, xlsx → CSV | `csvlook`, `csvstat`, `in2csv` (csvkit) |
| XML with XPath | `xmlstarlet` |
| Anything the above can't express | Python (`csv`, `json`, pandas) |

## 3. jq essentials

```sh
jq -r '.items[] | [.id, .name, (.price // 0)] | @tsv' api.json                     # rows out; // gives a default for null/missing
jq -r '(["id","name"] | @csv), (.items[] | [.id, .name] | @csv)' api.json > items.csv   # CSV with header
jq --arg who "Säätiö" --argjson min 10 '.items[] | select(.owner == $who and .price >= $min)' api.json
jq '.items |= map(if .price then .price = (.price * 1.24 * 100 | round / 100) else . end)' api.json > api-vat.json   # nulls left alone
jq -c 'select(.level == "error")' app.ndjson | wc -l                                # NDJSON: one object per line
jq -s 'group_by(.level) | map({level: .[0].level, n: length})' app.ndjson          # -s: read all lines into one array
jq -r '.items[] | .tags[]?' api.json | sort | uniq -c                               # ? skips missing/non-array
```

- `--arg` passes a string, `--argjson` a number/JSON; never paste values into the filter text.
- Arithmetic on `null` fails ("null (null) and number cannot be multiplied"): guard with
  `if .x then … else . end`, or `(.x // 0)` when 0 is a correct default.
- `@tsv` escapes tab, newline and backslash as `\t` `\n` `\\`; `@csv` quotes fields and doubles `"`.
- **Large integers** (IDs over 2^53) print unchanged when passed through, but any arithmetic rounds
  them (`12345678901234567890` → `12345678901234567000`). Keep IDs as strings (`tostring`) before
  computing anything near them.
- `-s` loads everything into memory; for huge NDJSON stream with `jq -c 'select(…)'` or use
  DuckDB `read_json('f.ndjson')`.
- Unknown structure: `jq 'paths | map(tostring) | join(".")' f.json | sort -u | head -50`.

## 4. YAML

Two unrelated programs are called `yq`: **mikefarah yq** (Go, v4: `yq --version` shows
`github.com/mikefarah/yq`) edits YAML and keeps comments; **kislyuk yq** (Python, Ubuntu/Debian's
apt `yq` 3.x) passes YAML through jq and writes it back without comments. Syntax differs.

```sh
yq '.jobs.build.runs-on' ci.yaml                                   # read (mikefarah)
yq -i '.jobs.build.timeout-minutes = 30' ci.yaml                   # edit in place, comments kept
yq -i '.env.LEVEL = strenv(LEVEL)' ci.yaml                         # value from an environment variable
yq -o json ci.yaml | jq '.jobs | keys'                             # convert, then use jq
/usr/bin/yq -y '.jobs.build["timeout-minutes"] = 30' ci.yaml > ci-py.yaml   # kislyuk yq: jq syntax, -y for YAML out, comments lost
```

- YAML 1.1 vs 1.2: **PyYAML** (`yaml.safe_load`, used by many scripts) reads `no`/`yes`/`on`/`off`
  as booleans, so `country: no` becomes `False` and a GitHub Actions `on:` key becomes the boolean
  key `True`; `0644` becomes 420. Both `yq` programs keep `no` and `on` as strings (tested);
  kislyuk yq still turns `0644` into 420 and `1.10` into `1.1`. Quote such values in YAML you
  write, and use `ruamel.yaml` in Python when round-tripping.
- Check edits with `git diff` or `diff -u` before committing; `yq -i` may reflow long lines.

## 5. CSV and TSV

```sh
duckdb -csv -c "select count(*) from read_csv('j.csv')"                               # sniffed: quotes, newlines in fields
duckdb -csv -c "describe select * from read_csv('j.csv')"                              # what types were guessed
mlr --icsv --ojson head -n 2 j.csv                                                      # first records as JSON
mlr --icsv --otsv cat j.csv > j-out.tsv                                                 # CSV → TSV (backslash-escaped)
iconv -f WINDOWS-1252 -t UTF-8 pankki.csv > pankki-utf8.csv                             # Excel/bank export → UTF-8
duckdb -csv -c "select \"Kirjauspäivä\" as pvm, cast(replace(replace(replace(\"Määrä\", chr(160), ''), ' ', ''), ',', '.') as decimal(12,2)) as summa, \"Viesti\" from read_csv('pankki-utf8.csv', delim=';', dateformat='%d.%m.%Y', types={'Määrä': 'VARCHAR'})"
duckdb -c "copy (select * from read_csv('j.csv')) to 'j.parquet' (format parquet)"     # Parquet for big data
```

- **TSV has no single standard.** jq `@tsv` and Miller write and read backslash escapes (`\t`,
  `\n`, `\\`; round trip exact). DuckDB reads TSV literally (`\t` stays two characters). Python
  `csv` and pandas treat `"` as a quote even in TSV: a field starting with `"` **swallows the
  following rows into one field** (measured: 3 rows became 1). Read TSV in Python with
  `quoting=csv.QUOTE_NONE` (pandas: `quoting=3`).
- **European/Finnish Excel and bank exports**: `;` separator, decimal comma, often Windows-1252
  (not UTF-8; DuckDB's `encoding='latin-1'` rejects the € byte: convert with `iconv`), dates
  `6.12.2026` (`dateformat='%d.%m.%Y'`), thousands separated by a (non-breaking) space. With a
  thousands separator `decimal_separator=','` is not enough: the column silently stays text.
  Read it as VARCHAR, remove `chr(160)` and spaces, replace `,` with `.`, cast to `decimal`.
- Check guessed types (`describe`) and counts; `read_csv(…, all_varchar=true)` to look at raw text.
- Joins: keys often differ by whitespace or case: `on trim(lower(a.email)) = trim(lower(b.email))`,
  and report unmatched rows (`anti join`).

## 6. Checking results

- Row counts in and out (`select count(*)`, `mlr count`, `jq length`), duplicates on the key
  (`group by key having count(*) > 1`), nulls per column (`summarize tbl` in DuckDB).
- Numbers: sums before and after a conversion; a few rows side by side with the source.
- Look at a sample of the output (`csvlook` / `head`) before reporting.

## 7. More

- `references/recipes.md` — API JSON → CSV report, merging two exports, files for Excel, format
  conversions, SQLite.
- `references/logs.md` — nginx/Apache access logs, journald JSON, JSON application logs, time zones.
- `references/xml-and-excel.md` — XML with namespaces (xmlstarlet), xlsx in and out.
