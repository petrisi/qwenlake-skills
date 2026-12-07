# XML and Excel

## XML

Most real XML (Atom/RSS feeds, SVG, Office files, SOAP, Maven POMs) uses a **default namespace**
(`xmlns="…"`). XPath without a prefix then matches nothing: empty output, exit status 1, but 0
when the template also prints a newline (`-n`), so it can look like success.

```sh
xmlstarlet sel -N a=http://www.w3.org/2005/Atom -t -m '//a:entry' -v 'a:title' -o $'\t' -v 'a:updated' -n feed.xml
xmlstarlet ed -N a=http://www.w3.org/2005/Atom -u '//a:entry[1]/a:title' -v 'Uusi otsikko' feed.xml > feed-new.xml
xmlstarlet el -u feed.xml                                             # element paths, to see the structure
yq -p xml -o json feed.xml | jq '.feed.entry | length'                # XML → JSON (attributes as +@name)
```

- Find the namespace in the root element (`head -3 feed.xml`) and bind it with `-N prefix=URI`.
- `xmlstarlet ed` writes to stdout; `-L` edits in place (keep a copy first).

## Excel (.xlsx) in

```sh
in2csv -n myynti.xlsx                                        # sheet names
in2csv --sheet Myynti myynti.xlsx > myynti.csv               # one sheet → CSV
duckdb -csv -c "install excel; load excel; select * from read_xlsx('myynti.xlsx', sheet = 'Myynti')"
python3 -c "import pandas as pd; print(pd.read_excel('myynti.xlsx', sheet_name='Myynti').head())"
```

- **Formula cells come out empty** unless the file was last saved by Excel or LibreOffice: readers
  use the cached result, and files written by scripts (openpyxl, pandas) have none (tested with all
  three readers). Recalculate by opening and saving it, or `soffice --headless --convert-to xlsx
  --outdir recalc file.xlsx` (LibreOffice; not tested here), or compute the values yourself.
- DuckDB's `excel` extension downloads on first `install` (needs network once); it reads numbers
  as DOUBLE (3 → 3.0).
- Dates: in2csv/pandas/DuckDB give ISO dates for real date cells; dates typed as text stay text.

## Excel (.xlsx) out

```sh
python3 -c "
import pandas as pd
df = pd.read_csv('report.csv')
with pd.ExcelWriter('report.xlsx', engine='openpyxl') as w:
    df.to_excel(w, sheet_name='Raportti', index=False)
print(len(df), 'rows written')"
duckdb -c "install excel; load excel; copy (select * from read_csv('report.csv')) to 'report-duck.xlsx' (format xlsx, header true)"
```

Plain data only; formatted reports (styles, charts, formulas) belong to a document tool.
