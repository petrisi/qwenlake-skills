## Linux: install

| Tool | Debian/Ubuntu | Fedora | Arch |
|---|---|---|---|
| jq | `jq` | `jq` | `jq` |
| Miller | `miller` | `miller` | `miller` |
| csvkit | `csvkit` | `python3-csvkit` | `csvkit` (AUR) |
| xmlstarlet | `xmlstarlet` | `xmlstarlet` | `xmlstarlet` |
| pandas, xlsx | `python3-pandas python3-openpyxl` | `python3-pandas python3-openpyxl` | `python-pandas python-openpyxl` |
| yq (mikefarah, Go) | not packaged: release binary | `yq` | `go-yq` |
| DuckDB | not packaged: release binary | not packaged | `duckdb` |

Ask before installing (Fedora/Arch names from their package indexes, not tested here).
Debian/Ubuntu's `yq` package is **kislyuk yq** (Python, 3.x). mikefarah yq and DuckDB come as single binaries from their GitHub releases (`yq_linux_amd64`,
`duckdb-cli-linux-amd64.tar.gz`): verify the SHA-256 (`gh release view --json assets`, or the
published checksums) and put them in `~/.local/bin`, which comes before `/usr/bin` in PATH, so `yq`
then means mikefarah's and `/usr/bin/yq` the Python one.

## Linux: notes

- `file data.csv` names the encoding ("ISO-8859 text" usually means Windows-1252 from Excel);
  `iconv -f WINDOWS-1252 -t UTF-8`. `uchardet` (package `uchardet`) guesses more encodings.
- `sponge` (package `moreutils`) writes a file only after reading all input:
  `jq '…' f.json | sponge f.json`.
- `LC_ALL=C sort` for byte order (fast, stable across machines); `sort -t$'\t' -k2,2n` for TSV columns.
