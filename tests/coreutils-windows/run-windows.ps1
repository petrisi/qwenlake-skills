# Windows check of the coreutils-windows skill: every ```powershell block of SKILL.md and
# references/*.md runs verbatim in PowerShell 7 and in Windows PowerShell 5.1 (blocks under
# "## 7 only" in 7 alone), each in a fresh copy of the fixtures, and the output is checked. Then
# the traps of section 2 are measured in both versions. Run from pwsh 7:
#   pwsh tests/coreutils-windows/run-windows.ps1 [-Out <new folder>]
# Optional tools checked when present: uutils coreutils, rg, fd (winget), Git for Windows.
# Changes nothing outside -Out. Exit 0 = all passed.
param([string]$Out = (Join-Path ([IO.Path]::GetTempPath()) "coreutils-skill-$PID"))
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
if ($PSVersionTable.PSVersion.Major -lt 7) { throw 'run this from PowerShell 7 (it runs 5.1 itself)' }
$skill = (Join-Path $PSScriptRoot '..\..\skills\coreutils-windows' | Resolve-Path).Path
if ((Test-Path $Out) -and (Get-ChildItem -Force $Out | Select-Object -First 1)) { throw "-Out $Out is not empty: give a new folder" }
New-Item -ItemType Directory -Force $Out | Out-Null
$env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
$script:results = @()
function Record([string]$name, [bool]$ok, [string]$detail = '') {
    $script:results += $ok
    if ($detail.Length -gt 900) { $detail = $detail.Substring(0, 900) + ' …' }
    Write-Output ("  {0}  {1}{2}" -f ($(if ($ok) { 'ok  ' } else { 'FAIL' })), $name, $(if ($ok) { '' } else { "  — $detail" }))
}
$fixtureNo = 0
function New-Fixture {
    $script:fixtureNo++
    $f = Join-Path $Out "fx$script:fixtureNo"; New-Item -ItemType Directory -Path "$f\logs\old" -Force | Out-Null
    $utf8 = [Text.UTF8Encoding]::new($false)
    [IO.File]::WriteAllText("$f\notes.txt", "alpha 1`nBeta 2`nalpha 3`n  gamma 4`n[x] marks`n", $utf8)
    [IO.File]::WriteAllText("$f\crlf.txt", "one`r`ntwo`r`n", $utf8)
    [IO.File]::WriteAllText("$f\logs\app.log", "INFO start`nERROR disk full`nINFO done`n", $utf8)
    [IO.File]::WriteAllText("$f\logs\old\older.log", "INFO retry`nERROR net down`n", $utf8)
    [IO.File]::WriteAllText("$f\data.csv", "name,count`nfoo,3`nbar,5`n", $utf8)
    [IO.File]::WriteAllText("$f\a b.txt", "space file`n", $utf8)
    [IO.File]::WriteAllText("$f\[x].txt", "bracket file`n", $utf8)
    [IO.File]::WriteAllText("$f\s$([char]0xE4)$([char]0xE4)ti$([char]0xF6).txt", "S$([char]0xE4)$([char]0xE4)ti$([char]0xF6) file`n", $utf8)
    [IO.File]::WriteAllBytes("$f\big.bin", [byte[]]::new(2048))
    (Get-Item -LiteralPath "$f\notes.txt").LastWriteTime = [datetime]'2020-01-01'
    return $f
}
function Invoke-In([string]$exe, [string]$dir, [string]$code) {
    $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes("[Console]::OutputEncoding = [Text.UTF8Encoding]::new(`$false)`nSet-Location -LiteralPath '$dir'`n" + $code))
    $o = & $exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand $enc 2>&1 | Out-String
    return @{ out = $o; code = $LASTEXITCODE }
}
$shells = @(@{ name = '7'; exe = (Get-Process -Id $PID).Path }, @{ name = '5.1'; exe = 'powershell.exe' })
function Get-Blocks([string]$file) {
    $t = Get-Content -LiteralPath $file -Raw
    $sevenOnly = $t.IndexOf('## 7 only')
    foreach ($m in [regex]::Matches($t, '```powershell\r?\n(.*?)```', 'Singleline')) { @{ code = $m.Groups[1].Value; sevenOnly = ($sevenOnly -ge 0 -and $m.Index -gt $sevenOnly) } }
}
# expected output per block, in file order: regexes that must match; '!regex' must not match
$a = [char]0xE4; $o = [char]0xF6
$expect = [ordered]@{
    'SKILL.md#1'        = @('PowerShell \d', 'curl\s+(alias of Invoke-WebRequest|\S*curl\.exe)', 'where\s+alias of Where-Object')
    'SKILL.md#2'        = @('rg\s+', 'git\s+.*git\.exe')
    'recipes.md#1'      = @('app\.log:2:ERROR disk full', 'older\.log:2:ERROR net down', '(?m)^\.\\logs\\app\.log\s*$', '(?m)^1\s*$', '(?m)^ERROR disk full\s*$', '\[x\] marks', '(?m)^alpha 3\s*$', 'gamma 4', '!INFO start')
    'recipes.md#2'      = @('logs\\old\\older\.log', '(?m)^8\s*$', '(?m)^big\.bin\s*$', 'big\.bin\s+2048')
    'recipes.md#3'      = @('(?m)^alpha 1\s*$', '(?m)^Beta 2\s*$', '(?m)^\[x\] marks\s*$', '(?m)^5\s*$', '(?m)^foo\s*$', '(?m)^bar\s*$', '(?m)^marks\s*$', '(?m)^8\s*$', '(?m)^\s+2 alpha\s*$', '(?m)^B\s*$', '(?m)^b\s*$', 'HELLO')
    'recipes.md#4'      = @('(?m)^ALPHA 1\s*$', 'changed 2 files')
    'recipes.md#5'      = @('(?m)^2\s*$', '(?m)^False\s*$', 'bracket file', "S${a}${a}ti${o} file", 'space file')
    'recipes.md#6'      = @('KB', 'C\s+[\d.]+\s+[\d.]+', '(?i)p\w*sh\w*\.exe', '(?m)^\d{10}\s*$', '\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ', '(?m)^[0-9a-f]{64}  notes\.txt', '(?i)system32\\tar\.exe', '(?m)^4\s*$')
    'recipes.md#7'      = @('second ran', '3 app\.log', '2 older\.log', '(?m)^ERROR disk\s*$', '(?m)^ERROR net\s*$')
    'cmd.md#1'          = @('(?m)^2\s*$', '(?i)logs\\app\.log:2:ERROR disk full', '(?i)C:\\Windows\\System32\\cmd\.exe', 'fc exit 1', 'robocopy exit 1', 'robocopy again exit 0', '(?m)^False\s*$')
}
$after = @{
    'recipes.md#4' = { param($dir) $b = [IO.File]::ReadAllBytes("$dir\notes.txt"); @{ ok = ($b[0] -ne 0xEF -and -not ([IO.File]::ReadAllText("$dir\notes.txt") -match "`r")); what = 'notes.txt still LF, no BOM' } }
}

Write-Output '== blocks (verbatim, each in a fresh fixture, in 7 and 5.1)'
foreach ($file in 'SKILL.md', 'references\recipes.md', 'references\cmd.md') {
    $i = 0
    foreach ($b in Get-Blocks (Join-Path $skill $file)) {
        $i++; $key = "$(Split-Path -Leaf $file)#$i"
        foreach ($sh in $shells) {
            if ($b.sevenOnly -and $sh.name -ne '7') { continue }
            $dir = New-Fixture; $r = Invoke-In $sh.exe $dir $b.code
            $bad = @($expect[$key] | Where-Object { if ($_.StartsWith('!')) { $r.out -match $_.Substring(1) } else { $r.out -notmatch $_ } })
            $err = $r.out -match '(?m)^\s*(\+ CategoryInfo|[A-Za-z-]+: .*(Exception|not recognized|cannot be found))'
            Record "$key in $($sh.name)" ($null -ne $expect[$key] -and $bad.Count -eq 0 -and -not $err) ("missing: $($bad -join ' ; ')`n$($r.out)")
            if ($after[$key]) { $chk = & $after[$key] $dir; Record "$key in $($sh.name): $($chk.what)" $chk.ok }
        }
    }
}
Record 'every block had expectations' ($expect.Count -eq 10)

Write-Output '== traps (section 2), measured in both versions'
$claims = @'
$ErrorActionPreference = 'Continue'
function C($k, $v) { "CLAIM $k=$v" }
[Console]::OutputEncoding = [Text.Encoding]::GetEncoding([int](Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Nls\CodePage').OEMCP)   # a plain shell's default
'x' > r.txt; C redirect ((([IO.File]::ReadAllBytes("$PWD\r.txt"))[0..1]) -join ',')
C bracket ([bool](Get-Content '[x].txt' -ErrorAction SilentlyContinue))
C bracketLiteral ((Get-Content -LiteralPath '[x].txt'))
C sortUnique ((('b', 'a', 'B') | Sort-Object -Unique) -join ',')
C getUnique ((('a', 'b', 'a') | Get-Unique) -join ',')
(Get-Content notes.txt) | Set-Content rewritten.txt; C crlfAfterSetContent ([IO.File]::ReadAllText("$PWD\rewritten.txt") -match "`r`n")
Copy-Item logs dst -Recurse; C copyFirstRun (Test-Path dst\app.log); Copy-Item logs dst -Recurse; C copySecondRunNests (Test-Path dst\logs\app.log)
C includeNoRecurse (@(Get-ChildItem -Include *.txt).Count)
Set-Content ro.txt x; (Get-Item ro.txt).IsReadOnly = $true; Remove-Item ro.txt -ErrorAction SilentlyContinue; C rmReadOnly (-not (Test-Path ro.txt)); Remove-Item ro.txt -Force
C nativeArg ((python -c "import sys; print(repr(sys.argv[1:]))" 'a "q" b' '' 2>&1) -join '')
C pipeToNative (('S' + [char]0xE4) | python -c "import sys; print(list(sys.stdin.buffer.read()[:3]))")
C nativeOut (((python -c "import sys; sys.stdout.buffer.write(b'\xc3\xa4')").ToCharArray() | ForEach-Object { [int]$_ }) -join ',')
$enc = [Console]::OutputEncoding; [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
C nativeOutUtf8 (((python -c "import sys; sys.stdout.buffer.write(b'\xc3\xa4')").ToCharArray() | ForEach-Object { [int]$_ }) -join ','); [Console]::OutputEncoding = $enc
C readBomless ((([string](Get-Content 'säätiö.txt'))[1]) -as [int])
C unixTimeDiff ([math]::Round([double](Get-Date -UFormat %s) - [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()))
C rgNoPath ("$(rg ERROR 2>&1)|$LASTEXITCODE")
C rgDot ("$(@(rg ERROR . 2>&1).Count)|$LASTEXITCODE")
C sortExe ((Get-Command sort.exe).Source)
C headExe ((Get-Command head -ErrorAction SilentlyContinue).Source)
C findstrNonAscii (@(findstr ('S' + [char]0xE4) 'säätiö.txt').Count)
Set-Content b.txt x -Encoding UTF8; C utf8Bom (([IO.File]::ReadAllBytes("$PWD\b.txt"))[0])
C gitShadow ((Get-ChildItem 'C:\Program Files\Git\usr\bin' -Filter *.exe -ErrorAction SilentlyContinue | Where-Object { Test-Path "C:\Windows\System32\$($_.Name)" } | ForEach-Object Name) -join ',')
'@
$want = @{
    '7'   = @{ redirect = '120,13'; bracket = 'False'; bracketLiteral = 'bracket file'; sortUnique = '(?i)^a,b$'; getUnique = 'a,b,a'; crlfAfterSetContent = 'True'; copyFirstRun = 'True'; copySecondRunNests = 'True'; includeNoRecurse = '0'; rmReadOnly = 'False'
              nativeArg = "\['a `"q`" b', ''\]"; pipeToNative = '\[83, 195, 164\]'; nativeOut = '9500,241'; nativeOutUtf8 = '228'; readBomless = '228'; unixTimeDiff = '^0$'; rgNoPath = '^\|1$'; rgDot = '^[2-9]\|0$'
              sortExe = '(?i)system32\\sort\.exe'; headExe = '(?i)winget\\links\\head\.exe'; findstrNonAscii = '^0$'; utf8Bom = '^120$'; gitShadow = 'find\.exe.*sort\.exe.*tar\.exe' }
    '5.1' = @{ redirect = '255,254'; bracket = 'False'; bracketLiteral = 'bracket file'; sortUnique = '(?i)^a,b$'; getUnique = 'a,b,a'; crlfAfterSetContent = 'True'; copyFirstRun = 'True'; copySecondRunNests = 'True'; includeNoRecurse = '0'; rmReadOnly = 'False'
              nativeArg = "\['a q b'\]"; pipeToNative = '\[83, 63'; nativeOut = '9500,241'; nativeOutUtf8 = '228'; readBomless = '^195$'; unixTimeDiff = '^-?\d+$'; rgNoPath = '^\|1$'; rgDot = '^[2-9]\|0$'
              sortExe = '(?i)system32\\sort\.exe'; headExe = '(?i)winget\\links\\head\.exe'; findstrNonAscii = '^0$'; utf8Bom = '^239$'; gitShadow = 'find\.exe.*sort\.exe.*tar\.exe' }
}
$offset = [math]::Round(([DateTimeOffset]::Now.Offset).TotalSeconds)
foreach ($sh in $shells) {
    $dir = New-Fixture; $r = Invoke-In $sh.exe $dir $claims
    $got = @{}; foreach ($l in ($r.out -split "`r?`n")) { if ($l -match '^CLAIM (\w+)=(.*)$') { $got[$Matches[1]] = $Matches[2].Trim() } }
    if ($got.Count -eq 0) { Record "claims script ran in $($sh.name)" $false $r.out; continue }
    foreach ($k in $want[$sh.name].Keys | Sort-Object) {
        $w = $want[$sh.name][$k]
        $ok = if ($w -match '[\\\^\$\[\(\|]') { $got[$k] -match $w } else { $got[$k] -eq $w }
        if ($k -eq 'unixTimeDiff' -and $sh.name -eq '5.1' -and $offset -ne 0) { $ok = [math]::Abs([double]$got[$k] + $offset) -le 2 -or [math]::Abs([double]$got[$k] - $offset) -le 2 }
        if ($k -in 'rgNoPath', 'rgDot', 'headExe' -and -not (Get-Command rg -ErrorAction Ignore)) { Write-Output "  info  $k skipped: rg/uutils not installed"; continue }
        if ($k -eq 'gitShadow' -and -not (Test-Path 'C:\Program Files\Git\usr\bin')) { Write-Output "  info  $k skipped: no Git for Windows"; continue }
        Record ("{0} {1}: {2}" -f $sh.name, $k, $got[$k]) $ok "want $w"
    }
}
$okn = ($script:results | Where-Object { $_ }).Count
Write-Output "checks: $okn ok, $($script:results.Count - $okn) failed   (outputs: $Out)"
exit $(if ($script:results -contains $false) { 1 } else { 0 })
