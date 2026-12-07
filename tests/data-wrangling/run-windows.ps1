# Windows check of the data-wrangling skill: the ```powershell blocks of platform/windows.md run
# verbatim (each in a new pwsh) against generated files, then their results and the claims are checked.
#   pwsh tests/data-wrangling/run-windows.ps1 [-Out <folder>]
# Needs jq, yq, duckdb, mlr (winget) and Python with csvkit, pandas, openpyxl. Exit 0 = all passed.
param([string]$Out = (Join-Path ([IO.Path]::GetTempPath()) "dataskill-$PID"))
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$skill = (Join-Path $PSScriptRoot '..\..\skills\data-wrangling' | Resolve-Path).Path
if ((Test-Path $Out) -and (Get-ChildItem -Force $Out | Select-Object -First 1)) { throw "-Out $Out is not empty: give a new folder" }
New-Item -ItemType Directory -Force $Out | Out-Null; Set-Location $Out
$script:results = @()
function Record([string]$name, [bool]$ok, [string]$detail = '') {
    $script:results += $ok
    if ($detail.Length -gt 500) { $detail = $detail.Substring($detail.Length - 500) }
    Write-Output ("  {0}  {1}{2}" -f ($(if ($ok) { 'ok  ' } else { 'FAIL' })), $name, $(if ($ok) { '' } else { "  — $detail" }))
}

Write-Output '== fixtures'
Set-Content api.json '{"items":[{"id":1,"name":"Säätiö","price":10,"owner":"Säätiö"},{"id":2,"name":"b","price":null,"owner":"x"}]}'
[IO.File]::WriteAllBytes("$Out\pankki.csv", [Text.Encoding]::GetEncoding(1252).GetBytes("Kirjauspäivä;Määrä;Viesti`r`n6.12.2026;-1" + [char]0xA0 + "234,50;Kahvi € ja pulla`r`n7.12.2026;12,00;Palautus`r`n"))
Set-Content access.log @(
    '10.0.0.1 - - [07/Dec/2026:10:00:01 +0200] "GET /missing HTTP/1.1" 404 12 "-" "curl/8"'
    '10.0.0.2 - - [07/Dec/2026:10:00:02 +0200] "GET /ok?x=1 HTTP/1.1" 200 99 "-" "Mozilla/5.0 (X11; Linux)"'
    '10.0.0.3 - - [07/Dec/2026:10:00:03 +0200] "GET /missing HTTP/1.1" 404 12 "-" "curl/8"'
    '10.0.0.4 - - [07/Dec/2026:10:00:04 +0200] "POST /other HTTP/1.1" 404 12 "-" "curl/8"')
Set-Content feed.xml '<?xml version="1.0" encoding="utf-8"?><feed xmlns="http://www.w3.org/2005/Atom"><title>t</title><entry><title>Ensimmäinen</title><updated>2026-12-01T10:00:00Z</updated></entry><entry><title>Toinen</title><updated>2026-12-02T10:00:00Z</updated></entry></feed>'
Set-Content report.csv @('id,name,owner,price', '1,Säätiö,Säätiö,10', '2,b,x,', '3,c,x,5')

Write-Output '== platform/windows.md blocks (verbatim, each in a new pwsh)'
$blocks = [regex]::Matches((Get-Content (Join-Path $skill 'platform\windows.md') -Raw), '```powershell\r?\n(.*?)```', 'Singleline')
Record 'windows.md has its 4 blocks' ($blocks.Count -eq 4)
$outs = @(); $i = 0
foreach ($b in $blocks) {
    $i++
    $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes("[Console]::OutputEncoding = [Text.UTF8Encoding]::new(`$false)`n" + $b.Groups[1].Value))
    $o = pwsh -NoProfile -NonInteractive -EncodedCommand $enc 2>&1 | Out-String; $code = $LASTEXITCODE; $outs += $o
    Record "windows.md block $i runs verbatim" ($code -eq 0 -and $o -notmatch 'Exception|Error:|error:') "exit $code $o"
}
Record 'block 1: jq, yq, duckdb, mlr and in2csv answer' ($outs[0] -match 'jq-1\.' -and $outs[0] -match 'mikefarah' -and $outs[0] -match 'v\d' -and $outs[0] -match 'mlr' -and $outs[0] -match '\d+\.\d+') $outs[0]
Record 'block 2: jq TSV with a non-ASCII name, --arg match' ($outs[1] -match "1`tSäätiö`t10" -and $outs[1] -match '\[1\]') $outs[1]
Record "block 2: in-place edit via (jq) | Set-Content (price $(jq '.items[0].price' api.json), null kept)" ((jq '.items[0].price' api.json) -eq '12.4' -and (jq '.items[1].price' api.json) -eq 'null')
Record 'block 2: Windows-1252 → UTF-8 keeps €' ((Get-Content pankki-utf8.csv -Raw) -match 'Kahvi € ja pulla')
Record 'block 2: DuckDB reads the bank export (-1234.50, dates)' ($outs[1] -match '2026-12-06,-1234\.50,"?Kahvi € ja pulla' -and $outs[1] -match '2026-12-07,12\.00,Palautus') $outs[1]
Record 'block 3: here-string SQL with " in regexes: /missing 404 twice' ($outs[2] -match '/missing,2') $outs[2]
Record 'block 4: Select-Xml with the namespace finds both titles; yq counts 2' ($outs[3] -match 'Ensimmäinen' -and $outs[3] -match 'Toinen' -and $outs[3] -match '(?m)^2\s*$') $outs[3]
$bom = [IO.File]::ReadAllBytes("$Out\report-excel-bom.csv")[0..2] -join ','
Record "block 4: BOM written for Excel ($bom), ; separator" ($bom -eq '239,187,191' -and (Get-Content report-excel-bom.csv -First 1) -match ';')
Record 'block 4: pandas wrote xlsx; in2csv reads the sheet back' ($outs[3] -match '3 rows written' -and $outs[3] -match 'id,name,owner,price' -and $outs[3] -match '3,c,x,5') $outs[3]

Write-Output '== claims'
Copy-Item api.json t.json; jq '.items' t.json > t.json 2>&1
Record "jq f > f empties the file ($((Get-Item t.json).Length) bytes)" ((Get-Item t.json).Length -eq 0)
Set-Content big.csv (@('id,name') + (1..1500 | ForEach-Object { "$_,row$_" }))
$plain = (duckdb -c "select * from read_csv('big.csv')" | Measure-Object -Line).Lines
$csv = (duckdb -csv -c "select * from read_csv('big.csv')" | Measure-Object -Line).Lines
Record "duckdb default output not to a terminal is cut ($plain lines); -csv gives all ($csv)" ($plain -lt 100 -and $csv -eq 1501)
$w = ('@{ a = @{ b = @{ c = @{ d = 1 } } } } | ConvertTo-Json -Compress' | Invoke-Expression) 3>&1 | Out-String
Record 'ConvertTo-Json cuts at depth 2 with a warning' ($w -match 'truncated' -and $w -match 'Hashtable')
$rows = Import-Csv pankki.csv -Delimiter ';' -Encoding 1252
Record "Import-Csv -Encoding 1252: strings, € intact ($($rows[0].Viesti))" ($rows.Count -eq 2 -and $rows[0].'Määrä' -is [string] -and $rows[0].Viesti -eq 'Kahvi € ja pulla')
$o51 = powershell.exe -NoProfile -Command "jq -c '.items[] | select(.name == \""b\"") | .id' api.json" 2>&1 | Out-String
Record "Windows PowerShell 5.1: \`" in a jq filter works when escaped ($($o51.Trim()))" ($o51.Trim() -eq '2')
Set-Content mixed.csv "id,name`n1,a`n2,b"
$m = duckdb -csv -c "select count(*) from read_csv('mixed.csv')" 2>&1 | Out-String
Record 'a one-string Set-Content CSV (mixed line endings) defeats the DuckDB sniffer' ($m -match 'automatically detect') $m
foreach ($t in 'xmlstarlet', 'iconv', 'sqlite3') { Write-Output ("  info  {0} on PATH: {1}" -f $t, [bool](Get-Command $t -ErrorAction Ignore)) }

$okn = ($script:results | Where-Object { $_ }).Count
Write-Output "checks: $okn ok, $($script:results.Count - $okn) failed   (outputs: $Out)"
exit $(if ($script:results -contains $false) { 1 } else { 0 })
