# Runs a PowerShell script in the signed-in user's desktop session (from SSH or a service, where
# there is no desktop) and prints its output. The user must be signed in on the console; the script
# gets the same arguments. Uses a one-off scheduled task (interactive logon), removed afterwards.
#
#   pwsh tests/run-in-session.ps1 -Script tests\screen-capture\run-windows.ps1 [-Timeout 600] [-Arguments '-Out C:\x']
param(
    [Parameter(Mandatory)][string]$Script,
    [int]$Timeout = 600,
    [string]$Arguments = ''
)
$ErrorActionPreference = 'Stop'
$user = $env:USERNAME
$session = (query user 2>$null | Select-String "^\s*>?$user\s+console\s+(\d+)\s+Active")
if (-not $session) { throw "$user has no active console session: sign in on the machine's screen first" }
$script = (Resolve-Path $Script).Path
$log = Join-Path ([IO.Path]::GetTempPath()) "in-session-$PID.log"
$done = "$log.done"
Remove-Item $log, $done -ErrorAction Ignore
# A wrapper so the output (and the exit code) end up in files the caller can read.
$quoted = $Arguments
$wrapper = Join-Path ([IO.Path]::GetTempPath()) "in-session-$PID.ps1"
Set-Content $wrapper @"
`$code = 1
try { & '$($script -replace "'", "''")' $quoted *>&1 | Out-File -Encoding utf8 -Width 300 '$log'; `$code = `$LASTEXITCODE }
catch { `$_ | Out-File -Append -Encoding utf8 '$log' }
Set-Content '$done' "`$code"
"@
$name = "qwenlake-in-session-$PID"
$action = New-ScheduledTaskAction -Execute (Get-Process -Id $PID).Path -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$wrapper`""
$principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
$settings = New-ScheduledTaskSettingsSet -ExecutionTimeLimit (New-TimeSpan -Seconds ($Timeout + 60)) -AllowStartIfOnBatteries
Register-ScheduledTask -TaskName $name -Action $action -Principal $principal -Settings $settings -Force | Out-Null
try {
    Start-ScheduledTask -TaskName $name
    $t = [Diagnostics.Stopwatch]::StartNew()
    while (-not (Test-Path $done) -and $t.Elapsed.TotalSeconds -lt $Timeout) { Start-Sleep -Milliseconds 500 }
    if (Test-Path $log) { Get-Content $log -Encoding utf8 }
    if (-not (Test-Path $done)) { Write-Error "timed out after $Timeout s"; exit 124 }
    exit [int](Get-Content $done)
} finally {
    Stop-ScheduledTask -TaskName $name -ErrorAction Ignore
    Unregister-ScheduledTask -TaskName $name -Confirm:$false
    Remove-Item $wrapper, $done -ErrorAction Ignore
}
