# Windows check of the tui-testing skill (no desktop session needed: ConPTY works over SSH).
#   pwsh tests/tui-testing/run-windows.ps1 [-Out <folder>]
# Runs the ```powershell blocks of platform/windows.md verbatim (each in a new pwsh: they install
# tui-test 0.1.1 under %LOCALAPPDATA%\Programs and drive a pwsh session), then checks the other
# claims: `--` and @args, pywinpty + pyte, pexpect PopenSpawn, and a ratatui app (qwenlake --mock)
# when qwenlake is on PATH. Needs Python (pip installs pywinpty, pyte, pexpect). Exit 0 = all passed.
param([string]$Out = (Join-Path ([IO.Path]::GetTempPath()) "tuiskill-$PID"))
$ErrorActionPreference = 'Stop'
$skill = (Join-Path $PSScriptRoot '..\..\skills\tui-testing' | Resolve-Path).Path
New-Item -ItemType Directory -Force $Out | Out-Null; Set-Location $Out
$script:results = @()
function Record([string]$name, [bool]$ok, [string]$detail = '') {
    $script:results += $ok
    if ($detail.Length -gt 400) { $detail = $detail.Substring($detail.Length - 400) }
    Write-Output ("  {0}  {1}{2}" -f ($(if ($ok) { 'ok  ' } else { 'FAIL' })), $name, $(if ($ok) { '' } else { "  — $detail" }))
}

Write-Output '== platform/windows.md blocks (verbatim, each in a new pwsh)'
Remove-Item "$env:TEMP\pwsh-test.png" -ErrorAction Ignore
$blocks = [regex]::Matches((Get-Content (Join-Path $skill 'platform\windows.md') -Raw), '```powershell\r?\n(.*?)```', 'Singleline')
$outs = @(); $i = 0
foreach ($b in $blocks) {
    $i++
    $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($b.Groups[1].Value))
    $o = pwsh -NoProfile -NonInteractive -EncodedCommand $enc 2>&1 | Out-String; $code = $LASTEXITCODE; $outs += $o
    Record "windows.md block $i runs verbatim" ($code -eq 0 -and $o -notmatch 'Exception|not found|timed out|timeout|does not match') "exit $code $o"
}
Record "install block: digest checked, tui-test 0.1.1 runs ($(($outs[0].Trim() -split "`n")[-1]))" ($outs[0] -match 'tui-test 0\.1\.1')
Record 'session block: EXIT=3 seen and a screenshot written' ((Test-Path "$env:TEMP\pwsh-test.png") -and (Get-Item "$env:TEMP\pwsh-test.png").Length -gt 1000)
$tt = "$env:LOCALAPPDATA\Programs\tui-test\tui-test.exe"
Record 'no sessions left behind' ((& $tt sessions 2>&1 | Out-String) -match 'no active sessions')

Write-Output '== claims'
$direct = python -c 'import sys; print(sys.argv[1:])' run -- prog --flag
function Fwd { python -c 'import sys; print(sys.argv[1:])' @args }
$fwd = Fwd run -- prog --flag
Record "a direct call keeps -- ($direct); a function forwarding @args drops it ($fwd)" ($direct -match "'--'" -and $fwd -notmatch "'--'")
python -m pip install --user --quiet pywinpty pyte pexpect 2>&1 | Out-Null
@'
import time, pyte, winpty
screen = pyte.Screen(80, 20); stream = pyte.Stream(screen)
p = winpty.PtyProcess.spawn(["pwsh", "-NoProfile", "-NoLogo", "-Command", "Write-Host 'HELLO FROM PTY' -ForegroundColor Red; Start-Sleep 1"], dimensions=(20, 80))
end = time.time() + 15
while time.time() < end and p.isalive():
    try:
        stream.feed(p.read(4096))
    except EOFError:
        break
row = next(i for i, l in enumerate(screen.display) if "HELLO" in l)
print("text:", screen.display[row].strip(), "| fg:", screen.buffer[row][screen.display[row].index("H")].fg)
'@ | Set-Content pty.py
$o = python pty.py 2>&1 | Out-String
Record "pywinpty + pyte: screen text and colour ($($o.Trim()))" ($o -match 'text: HELLO FROM PTY' -and $o -match 'fg: (bright)?red') $o
@'
from pexpect.popen_spawn import PopenSpawn
p = PopenSpawn('pwsh -NoProfile -NoLogo -Command "$n = Read-Host Name; Write-Output (\'Hello \' + $n)"', encoding="utf-8", timeout=20)
p.expect("Name"); p.sendline("Ada"); p.expect("Hello Ada"); print("prompt answered")
'@ | Set-Content pex.py
$o = python pex.py 2>&1 | Out-String
Record 'pexpect PopenSpawn answers a line-based prompt' ($o -match 'prompt answered') $o

if (Get-Command qwenlake -ErrorAction Ignore) {
    Write-Output '== a ratatui full-screen app: qwenlake --mock'
    $S = 'ql-mock'
    & $tt --session $S run --cols 100 --rows 30 -- qwenlake --mock --no-save 2>&1 | Out-Null
    & $tt --session $S expect text 'Welcome to qwenlake' --timeout 30000 2>&1 | Out-Null; $a = $LASTEXITCODE
    & $tt --session $S submit 'please run the shell' 2>&1 | Out-Null
    & $tt --session $S expect text 'Mock reply' --timeout 8000 2>&1 | Out-Null; $viaSubmit = $LASTEXITCODE
    & $tt --session $S key press ctrl+u 2>&1 | Out-Null; & $tt --session $S type 'please run the shell' 2>&1 | Out-Null; & $tt --session $S wait idle 2>&1 | Out-Null; & $tt --session $S key press Enter 2>&1 | Out-Null
    & $tt --session $S expect text 'Mock reply' --timeout 30000 2>&1 | Out-Null; $b = $LASTEXITCODE
    & $tt --session $S screenshot -o "$Out\qwenlake.png" 2>&1 | Out-Null
    & $tt --session $S close 2>&1 | Out-Null
    Record "qwenlake TUI: 'submit' is taken as a paste (not sent), 'type' + 'key press Enter' gets the reply, screenshot" ($a -eq 0 -and $viaSubmit -ne 0 -and $b -eq 0 -and (Test-Path "$Out\qwenlake.png"))
}

$okn = ($script:results | Where-Object { $_ }).Count
Write-Output "checks: $okn ok, $($script:results.Count - $okn) failed   (outputs: $Out)"
exit $(if ($script:results -contains $false) { 1 } else { 0 })
