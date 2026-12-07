# Recipes

## API JSON → CSV report

```sh
jq -r '(["id","name","owner","price"] | @csv), (.items[] | [.id, .name, .owner, (.price // "")] | @csv)' api.json > report.csv
duckdb -csv -c "select owner, count(*) as n, sum(price) as total from read_csv('report.csv') group by owner order by total desc"
```

## Merge two exports (customers in one, orders in another)

```sh
duckdb -csv -c "
  select c.name, count(o.order_id) as orders, coalesce(sum(o.amount), 0) as total
  from read_csv('customers.csv') c
  left join read_csv('orders.csv') o on trim(lower(c.email)) = trim(lower(o.email))
  group by all order by total desc"
duckdb -csv -c "
  select o.* from read_csv('orders.csv') o
  anti join read_csv('customers.csv') c on trim(lower(c.email)) = trim(lower(o.email))"   # orders without a customer
```

Report the unmatched rows (second query) instead of dropping them silently.

## Files for Excel

```sh
duckdb -c "copy (select * from read_csv('report.csv')) to 'report-excel.csv' (header, delimiter ';')"
printf '\357\273\277' | cat - report-excel.csv > report-excel-bom.csv      # UTF-8 BOM so Excel detects the encoding
```

- Excel with a Finnish (or other European) locale opens `;`-separated files directly; `,` files
  land in one column. Without the BOM, Excel reads UTF-8 as the legacy code page (ä → Ã¤). (Excel
  behaviour from Microsoft documentation, not tested here.)
- Decimal numbers stay with `.` in the file; for a Finnish Excel, write them as text with `,`
  (`replace(cast(x as varchar), '.', ',')`) only when the user asks.
- Real `.xlsx` output: references/xml-and-excel.md.

## Conversions

```sh
mlr --icsv --ojson cat report.csv > report.json                 # CSV → JSON array
mlr --icsv --ojsonl cat report.csv > report.ndjson              # CSV → NDJSON
mlr --ijson --ocsv cat report.json > back.csv                   # JSON array of flat objects → CSV
yq -o yaml report.json > report.yaml                            # JSON → YAML
duckdb -c "copy (select * from read_json('report.ndjson')) to 'report.parquet' (format parquet)"
duckdb -csv -c "select * from 'report.parquet' limit 3"
```

Nested JSON to CSV: flatten first (`mlr --ijson --ocsv flatten`, keys become `a.b`), or pick fields
with jq.

## SQLite (when DuckDB isn't available)

```sh
sqlite3 :memory: -cmd ".mode csv" -cmd ".import report.csv r" "select owner, count(*) from r group by owner"
```

`.import` takes the first row as header when the table doesn't exist yet; all columns are text
(cast in the query: `cast(price as real)`).
