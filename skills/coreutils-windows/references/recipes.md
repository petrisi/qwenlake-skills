# Recipes: bash → PowerShell

Each block runs as written in PowerShell 7 and Windows PowerShell 5.1 (blocks marked "7 only"
need 7). The bash line is the comment above each command. Tested against a folder with
`notes.txt` (LF), `crlf.txt`, `logs\` (nested `*.log`), `data.csv`, and files named `a b.txt`,
`[x].txt` and `säätiö.txt`.

## Search

```powershell
# grep -rn ERROR logs
Get-ChildItem -LiteralPath logs -Recurse -File | Select-String -Pattern 'ERROR' -CaseSensitive | ForEach-Object { '{0}:{1}:{2}' -f (Resolve-Path -LiteralPath $_.Path -Relative), $_.LineNumber, $_.Line }
# grep -rl ERROR logs
Get-ChildItem -LiteralPath logs -Recurse -File | Select-String -Pattern 'ERROR' -CaseSensitive -List | ForEach-Object Path | Resolve-Path -Relative
# grep -c ERROR logs/app.log
@(Select-String -LiteralPath logs\app.log -Pattern 'ERROR' -CaseSensitive).Count
# grep -v INFO logs/app.log
Get-Content -LiteralPath logs\app.log | Where-Object { $_ -cnotmatch 'INFO' }
# grep -F '[x]' notes.txt   (fixed string, no regex)
Select-String -LiteralPath notes.txt -Pattern '[x]' -SimpleMatch | ForEach-Object Line
# grep -A1 alpha notes.txt
Select-String -LiteralPath notes.txt -Pattern 'alpha 3' -Context 0, 1 | ForEach-Object { $_.Line; $_.Context.PostContext }
```

## Find files

```powershell
# find logs -name '*.log' -type f
Get-ChildItem -LiteralPath logs -Recurse -File -Filter *.log | ForEach-Object { Resolve-Path -LiteralPath $_.FullName -Relative }
# find . -newer notes.txt   (modified after it)
$ref = (Get-Item -LiteralPath notes.txt).LastWriteTime; Get-ChildItem -Recurse -File | Where-Object LastWriteTime -gt $ref | Measure-Object | ForEach-Object Count
# find . -size +1k
Get-ChildItem -Recurse -File | Where-Object Length -gt 1KB | ForEach-Object Name
# ls -S | head -3   (largest first)
Get-ChildItem -Recurse -File | Sort-Object Length -Descending | Select-Object -First 3 Name, Length
```

## Text

```powershell
# head -n 2 notes.txt; tail -n 1 notes.txt
Get-Content -LiteralPath notes.txt -TotalCount 2; Get-Content -LiteralPath notes.txt -Tail 1
# wc -l notes.txt
(Get-Content -LiteralPath notes.txt | Measure-Object -Line).Lines
# cut -d, -f1 data.csv | tail -n +2
Get-Content -LiteralPath data.csv | Select-Object -Skip 1 | ForEach-Object { ($_ -split ',')[0] }
# awk '{print $2}' notes.txt   (fields split on whitespace; leading spaces ignored)
Get-Content -LiteralPath notes.txt | ForEach-Object { ($_.Trim() -split '\s+')[1] }
# awk -F, 'NR>1 {s+=$2} END {print s}' data.csv
(Import-Csv -LiteralPath data.csv | Measure-Object -Property count -Sum).Sum
# sort notes.txt | uniq -c | sort -rn   (case-sensitive like GNU in the C locale)
Get-Content -LiteralPath notes.txt | ForEach-Object { ($_.Trim() -split '\s+')[0] } | Group-Object -CaseSensitive | Sort-Object Count -Descending | ForEach-Object { '{0,4} {1}' -f $_.Count, $_.Name }
# sort -u
'b', 'a', 'B', 'a' | Sort-Object -Unique -CaseSensitive
# tr a-z A-Z
'Hello' | ForEach-Object ToUpperInvariant
```

## Edit files in place (sed -i)

```powershell
# sed -i 's/alpha/ALPHA/g' notes.txt   (case-sensitive, LF endings kept, UTF-8 without BOM)
$p = (Resolve-Path -LiteralPath notes.txt).Path
$text = [IO.File]::ReadAllText($p)
[IO.File]::WriteAllText($p, ($text -creplace 'alpha', 'ALPHA'), [Text.UTF8Encoding]::new($false))
Get-Content -LiteralPath notes.txt -TotalCount 1
# sed -i 's/INFO/info/' in every *.log under logs, with a count of changed files
$changed = 0
foreach ($f in Get-ChildItem -LiteralPath logs -Recurse -File -Filter *.log) {
    $t = [IO.File]::ReadAllText($f.FullName); $n = $t -creplace 'INFO', 'info'
    if ($n -cne $t) { [IO.File]::WriteAllText($f.FullName, $n, [Text.UTF8Encoding]::new($false)); $changed++ }
}
"changed $changed files"
```

`ReadAllText`/`WriteAllText` keep the line endings as they were; `(Get-Content f) -replace … |
Set-Content f` rewrites every line ending as CRLF and, in 5.1, writes ANSI.

## Files and folders

```powershell
# mkdir -p out/a/b && touch out/a/b/new.txt
New-Item -ItemType Directory -Path out\a\b -Force | Out-Null; New-Item -ItemType File -Path out\a\b\new.txt -Force | Out-Null
# cp -r logs out/logs-copy   (destination doesn't exist yet: copies the folder)
Copy-Item -LiteralPath logs -Destination out\logs-copy -Recurse
# cp -r logs/. out/logs-copy   (contents into an existing folder, no nesting)
Copy-Item -Path logs\* -Destination out\logs-copy -Recurse -Force
@(Get-ChildItem -LiteralPath out\logs-copy -Recurse -File).Count
# rm -rf out   (look first)
Remove-Item -LiteralPath out -Recurse -Force -WhatIf
Remove-Item -LiteralPath out -Recurse -Force
Test-Path -LiteralPath out
# files with [ ] and non-ASCII names
Get-Content -LiteralPath '[x].txt'; Get-Content -LiteralPath 'säätiö.txt' -Encoding UTF8; Get-Content -LiteralPath 'a b.txt'
```

## System

```powershell
# du -sh logs
'{0:N1} KB' -f ((Get-ChildItem -LiteralPath logs -Recurse -File -Force | Measure-Object Length -Sum).Sum / 1KB)
# df -h
Get-Volume | Where-Object DriveLetter | Select-Object DriveLetter, @{n = 'SizeGB'; e = { [math]::Round($_.Size / 1GB) } }, @{n = 'FreeGB'; e = { [math]::Round($_.SizeRemaining / 1GB) } } | Format-Table -AutoSize
# ps aux | grep pwsh
Get-CimInstance Win32_Process -Filter "Name like 'p%sh%.exe'" | Select-Object -First 3 ProcessId, Name | Format-Table -AutoSize
# date +%s; date -u +%FT%TZ
[DateTimeOffset]::UtcNow.ToUnixTimeSeconds(); (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
# sha256sum notes.txt
'{0}  {1}' -f (Get-FileHash -LiteralPath notes.txt -Algorithm SHA256).Hash.ToLower(), 'notes.txt'
# which tar
(Get-Command tar.exe).Source
# tar czf logs.tgz logs && tar tzf logs.tgz | wc -l   (bsdtar; also makes and reads .zip)
tar.exe -czf logs.tgz logs; @(tar.exe -tzf logs.tgz).Count; Remove-Item -LiteralPath logs.tgz
```

## 7 only

```powershell
# cmd1 && cmd2 || echo failed
cmd /c exit 0 && 'second ran' || 'failed'
# ls logs/*.log | xargs -P 4 -n 1 wc -l
Get-ChildItem -LiteralPath logs -Recurse -File -Filter *.log | ForEach-Object -Parallel { '{0} {1}' -f (Get-Content -LiteralPath $_.FullName | Measure-Object -Line).Lines, $_.Name } -ThrottleLimit 4 | Sort-Object
# grep -o 'ERROR [a-z]*' -r logs | sort -u   (just the matching text)
Get-ChildItem -LiteralPath logs -Recurse -File | Select-String -Pattern 'ERROR [a-z]+' -CaseSensitive -AllMatches | ForEach-Object { $_.Matches.Value } | Sort-Object -Unique -CaseSensitive
```
