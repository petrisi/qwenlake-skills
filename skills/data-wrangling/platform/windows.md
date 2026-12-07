## Windows: install

Ask before installing: `winget install --id <id> -e` for `jqlang.jq`, `MikeFarah.yq`, `DuckDB.cli`,
`Miller.Miller` (`mlr`); `python -m pip install --user csvkit pandas openpyxl`. pip puts csvkit's
commands (`in2csv`, `csvlook`, …) in a user Scripts folder that is not on PATH; xmlstarlet, iconv
and sqlite3 are not there at all (PowerShell covers them below). Each shell command is a new
PowerShell, so the PATH line goes in front of commands that need csvkit:

```powershell
$env:Path = (python -c "import sysconfig; print(sysconfig.get_path('scripts', 'nt_user'))") + ";$env:Path"
jq --version; yq --version; duckdb --version; mlr --version; in2csv --version
```

## Windows: PowerShell

- Filters and SQL in **single quotes**; a `'` inside is doubled (`''`). Non-ASCII text in
  arguments arrives intact (`--arg who 'Säätiö'`, DuckDB column names like `"Määrä"`). Long SQL with
  both quote kinds: a here-string `@'…'@` (closing `'@` at the start of a line).
- **Never `… f.json > f.json`**: the file is emptied before the command runs (measured: 0 bytes).
  `(jq '…' f.json) | Set-Content f.json` reads everything first.
- No `iconv`: `Get-Content f.csv -Encoding 1252 | Set-Content f-utf8.csv -Encoding utf8NoBOM`;
  a BOM for Excel: `-Encoding utf8BOM`.
- Write files as an array of lines (`Set-Content f.csv @('id,name', '1,a')`), not one string with
  `` `n ``: `Set-Content` ends it with CRLF, and DuckDB can't sniff a CSV with mixed line endings
  ("It was not possible to automatically detect the CSV parsing dialect").
- DuckDB's default table output shows only 40 rows when it doesn't write to a terminal (and a cut
  Markdown table in agent mode): always `-csv`/`-json` or `COPY … TO` for results.
- PowerShell's own tools: `Import-Csv -Delimiter ';' -Encoding 1252` (every value is a string),
  `ConvertTo-Json -Depth 10` (the default depth 2 cuts nesting with a warning), `Select-Xml` for
  XPath. Windows PowerShell 5.1: double quotes inside a jq filter need `\"`; prefer PowerShell 7.

```powershell
jq -r '.items[] | [.id, .name, (.price // 0)] | @tsv' api.json
jq -c --arg who 'Säätiö' '[.items[] | select(.owner == $who) | .id]' api.json
(jq '.items |= map(if .price then .price = (.price * 1.24 * 100 | round / 100) else . end)' api.json) | Set-Content api.json
Get-Content pankki.csv -Encoding 1252 | Set-Content pankki-utf8.csv -Encoding utf8NoBOM
duckdb -csv -c 'select "Kirjauspäivä" as pvm, cast(replace(replace(replace("Määrä", chr(160), ''''), '' '', ''''), '','', ''.'') as decimal(12,2)) as summa, "Viesti" from read_csv(''pankki-utf8.csv'', delim='';'', dateformat=''%d.%m.%Y'', types={''Määrä'': ''VARCHAR''})'
mlr --icsv --ifs ';' --ojson head -n 2 pankki-utf8.csv
```

Logs with regular expressions that contain `"`, from a here-string:

```powershell
$sql = @'
with l as (select regexp_extract(line, '" (\d{3}) ', 1) as status, regexp_extract(line, '"[A-Z]+ ([^ ?]+)', 1) as path
  from read_csv('access.log', columns={'line': 'VARCHAR'}, delim=E'\x01', quote='', header=false))
select path, count(*) as n from l where status = '404' group by path order by n desc limit 10
'@
duckdb -csv -c $sql
```

XML with a default namespace, and files for Excel:

```powershell
Select-Xml -Path feed.xml -XPath '//a:entry/a:title' -Namespace @{ a = 'http://www.w3.org/2005/Atom' } | ForEach-Object { $_.Node.InnerText }
yq -p xml -o json feed.xml | jq '.feed.entry | length'
duckdb -c "copy (select * from read_csv('report.csv')) to 'report-excel.csv' (header, delimiter ';')"
Get-Content report-excel.csv | Set-Content report-excel-bom.csv -Encoding utf8BOM
python -c "import pandas as pd; df = pd.read_csv('report.csv'); df.to_excel('report.xlsx', sheet_name='Raportti', index=False); print(len(df), 'rows written')"
$env:Path = (python -c "import sysconfig; print(sysconfig.get_path('scripts', 'nt_user'))") + ";$env:Path"
in2csv --sheet Raportti report.xlsx
```
