## Windows (unverified)

- Install: `winget install jqlang.jq`, `winget install MikeFarah.yq`, `winget install DuckDB.cli`;
  Miller from its GitHub release zip; csvkit and pandas with `python -m pip install --user csvkit
  pandas openpyxl`.
- PowerShell has its own: `Import-Csv`/`Export-Csv` (`-Delimiter ';'`, `-Encoding utf8`),
  `ConvertFrom-Json`/`ConvertTo-Json`. `ConvertTo-Json` cuts nesting at depth 2 unless given
  `-Depth 10`; `Import-Csv` makes every value a string; `Export-Csv` in Windows PowerShell 5 adds a
  `#TYPE` line (use `-NoTypeInformation`).
- Quoting jq filters: single quotes in PowerShell 7 (`jq '.items[] | .name' f.json`); in Windows
  PowerShell 5 double quotes inside the filter must be escaped (`\"`), so prefer a filter file
  (`jq -f filter.jq f.json`).
- `Get-Content f.csv -Encoding` names: Windows-1252 is `-Encoding 1252` (PowerShell 7). Excel CSV
  exports in a Finnish locale use `;` and Windows-1252 as on Linux.
- Never `jq … f.json > f.json`: PowerShell also truncates first. `Set-Content` writes after reading
  when the pipeline is wrapped in parentheses: `(jq '…' f.json) | Set-Content f.json`.
