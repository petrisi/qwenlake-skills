# Windows check of the playwright skill. Run it in the desktop session (the blocks open full
# browsers):  & tests/run-in-session.ps1 -Script tests/playwright/run-windows.ps1 -Arguments '-Out <folder>'
# Needs Node.js (winget OpenJS.NodeJS.LTS) and Python; installs the test project's npm packages and
# Playwright's Chromium. The platform/windows.md blocks use fixed profile folders, so only their first
# run costs a failed Windows logon (see windows.md); the test runner itself runs headless. Exit 0 = all passed.
param([string]$Out = (Join-Path ([IO.Path]::GetTempPath()) "pwskill-$PID"))
$ErrorActionPreference = 'Stop'
$skill = (Join-Path $PSScriptRoot '..\..\skills\playwright' | Resolve-Path).Path
$proj = (Join-Path $PSScriptRoot 'project' | Resolve-Path).Path
New-Item -ItemType Directory -Force $Out | Out-Null
$script:results = @()
function Record([string]$name, [bool]$ok, [string]$detail = '') {
    $script:results += $ok
    if ($detail.Length -gt 400) { $detail = $detail.Substring($detail.Length - 400) }
    Write-Output ("  {0}  {1}{2}" -f ($(if ($ok) { 'ok  ' } else { 'FAIL' })), $name, $(if ($ok) { '' } else { "  — $detail" }))
}
Set-Location $proj
npm install --no-audit --no-fund 2>&1 | Out-Null
npx playwright install chromium 2>&1 | Out-Null

Write-Output '== @playwright/test (headless) with Windows baselines'
$env:PW_SNAPSHOTS = Join-Path $Out 'snaps'
$env:PW_OUT = Join-Path $Out 'run1'; $o = npx playwright test --update-snapshots=missing 2>&1 | Out-String
Record 'suite passes, missing baseline written (--update-snapshots=missing)' ($LASTEXITCODE -eq 0 -and $o -match '9 passed') $o
$names = (Get-ChildItem -Recurse $env:PW_SNAPSHOTS -File).Name
Record "baseline named per platform ($names)" ($names -contains 'featured-card-chromium-win32.png')
$env:PW_OUT = Join-Path $Out 'run2'; $o = npx playwright test -g 'screenshot baseline' 2>&1 | Out-String
Record 'baseline passes on re-run' ($LASTEXITCODE -eq 0) $o
$env:BREAK_CARD = '1'; $env:PW_OUT = Join-Path $Out 'run3'; $o = npx playwright test -g 'screenshot baseline' 2>&1 | Out-String; $code = $LASTEXITCODE; Remove-Item Env:BREAK_CARD
$diff = Get-ChildItem -Recurse "$Out\run3\test-results" -Filter '*-diff.png' -ErrorAction Ignore; $trace = Get-ChildItem -Recurse "$Out\run3\test-results" -Filter 'trace.zip' -ErrorAction Ignore
Record 'deliberate visual change fails with a diff image and a trace' ($code -ne 0 -and $o -match 'pixels' -and $diff -and $trace) $o

Write-Output '== platform/windows.md blocks (verbatim, each in a new pwsh, app on :4173)'
$srv = Start-Process python -ArgumentList '-m', 'http.server', '4173', '--bind', '127.0.0.1', '--directory', "$proj\..\app" -PassThru -WindowStyle Hidden
Start-Sleep 2
try {
    $blocks = [regex]::Matches((Get-Content (Join-Path $skill 'platform\windows.md') -Raw), '```powershell\r?\n(.*?)```', 'Singleline')
    $outs = @(); $i = 0
    foreach ($b in $blocks) {
        $i++
        $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($b.Groups[1].Value))
        $o = pwsh -NoProfile -NonInteractive -EncodedCommand $enc 2>&1 | Out-String; $code = $LASTEXITCODE; $outs += $o
        Record "windows.md block $i runs verbatim" ($code -eq 0 -and $o -notmatch 'Exception|ERR_') "exit $code $o"     # page text may say "Error"
    }
    Record 'cli block: snapshot shows the form (textbox "Email")' ($outs[0] -match 'textbox "Email"') $outs[0]
    $png = Join-Path $proj 'page.png'
    Record "persistent-context script wrote page.png ($((Get-Item $png -ErrorAction Ignore).Length) bytes)" ((Test-Path $png) -and (Get-Item $png).Length -gt 5000)
    Remove-Item (Join-Path $proj 'one-off.mjs'), $png -ErrorAction Ignore

    Write-Output '== claims'
    $cmd = & (Join-Path $proj 'node_modules\.bin\playwright.cmd') --version 'a<b' 2>&1 | Out-String
    $ps1 = & (Join-Path $proj 'node_modules\.bin\playwright.ps1') --version 'a<b' 2>&1 | Out-String
    Record "'<' in an argument breaks the .cmd shim, not the .ps1 shim" ($cmd -notmatch 'Version' -and $ps1 -match 'Version 1\.') "$cmd | $ps1"
    Record "npx is npx.ps1 in PowerShell ($((Get-Command npx).Source))" ((Get-Command npx).Source -like '*.ps1')
    $w = Join-Path $Out 'cli'; New-Item -ItemType Directory -Force $w | Out-Null; Push-Location $w
    $o = & (Join-Path $proj 'node_modules\.bin\playwright.ps1') cli -s=nochrome open http://127.0.0.1:4173/ 2>&1 | Out-String
    & (Join-Path $proj 'node_modules\.bin\playwright.ps1') cli -s=nochrome close 2>&1 | Out-Null; Pop-Location
    Record "cli without --browser needs Google Chrome even with Edge installed" ($o -match "distribution 'chrome' is not found") $o
    python3 -c 'print(1)' 2>&1 | Out-Null
    Record "python3 is the Store alias (exit $LASTEXITCODE)" ($LASTEXITCODE -eq 9009 -or -not (Get-Command python3 -ErrorAction Ignore))
} finally { Stop-Process -Id $srv.Id -ErrorAction Ignore }

$okn = ($script:results | Where-Object { $_ }).Count
Write-Output "checks: $okn ok, $($script:results.Count - $okn) failed   (outputs: $Out)"
exit $(if ($script:results -contains $false) { 1 } else { 0 })
