# Windows check of the windows-update-and-drivers skill. Runs the ```powershell blocks of SKILL.md
# verbatim (each in a new pwsh) and checks results and claims. CHANGES THE MACHINE: run it on a test
# machine with a snapshot, elevated, over SSH, with an administrator signed in on the console.
#   pwsh tests/windows-update-and-drivers/run-windows.ps1 [-Out <new folder>] [-SkipDriver]
# Installs pending Defender definition updates (if any). Unless -SkipDriver: installs the display
# driver update Windows Update offers, rolls it back with the skill's block, hides and unhides that
# update, and checks that the display ends on its original driver with nothing hidden.
# The job block (section 5) is run with its first line changed for the driver steps; that is the
# only edit. Exit 0 = all passed.
param([string]$Out = (Join-Path ([IO.Path]::GetTempPath()) "wuskill-$PID"), [switch]$SkipDriver)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$skill = (Join-Path $PSScriptRoot '..\..\skills\windows-update-and-drivers' | Resolve-Path).Path
if ((Test-Path $Out) -and (Get-ChildItem -Force $Out | Select-Object -First 1)) { throw "-Out $Out is not empty: give a new folder" }
if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole('Administrators')) { throw 'run elevated' }
if (-not (Get-CimInstance Win32_ComputerSystem).UserName) { throw 'nobody is signed in on the console (section 5 needs a desktop session)' }
if (Test-Path -LiteralPath "$env:ProgramData\wu-job") { throw "$env:ProgramData\wu-job exists: another job may be running" }
New-Item -ItemType Directory -Force $Out | Out-Null; Set-Location $Out
$script:results = @()
function Record([string]$name, [bool]$ok, [string]$detail = '') {
    $script:results += $ok
    if ($detail.Length -gt 700) { $detail = $detail.Substring($detail.Length - 700) }
    Write-Output ("  {0}  {1}{2}" -f ($(if ($ok) { 'ok  ' } else { 'FAIL' })), $name, $(if ($ok) { '' } else { "  — $detail" }))
}
function Invoke-Block([string]$code) {
    $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes("[Console]::OutputEncoding = [Text.UTF8Encoding]::new(`$false)`n" + $code))
    $o = pwsh -NoProfile -NonInteractive -EncodedCommand $enc 2>&1 | Out-String
    return @{ out = $o; code = $LASTEXITCODE }
}
function Get-Display {
    $d = Get-PnpDevice -Class Display -PresentOnly | Select-Object -First 1
    $p = Get-PnpDeviceProperty -InstanceId $d.InstanceId -KeyName DEVPKEY_Device_DriverVersion, DEVPKEY_Device_DriverInfPath
    @{ id = $d.InstanceId; version = $p[0].Data; inf = $p[1].Data; status = $d.Status }
}
function Get-Offer {
    $s = (New-Object -ComObject Microsoft.Update.Session).CreateUpdateSearcher()
    @{ offered = @($s.Search('IsInstalled=0 and IsHidden=0').Updates | ForEach-Object Title); hidden = @($s.Search('IsHidden=1').Updates | ForEach-Object Title) }
}
$text = Get-Content (Join-Path $skill 'SKILL.md') -Raw
$blocks = [regex]::Matches($text, '```powershell\r?\n(.*?)```', 'Singleline') | ForEach-Object { $_.Groups[1].Value }
$jobDir = "$env:ProgramData\wu-job"
function Invoke-Job([string]$firstLine, [string]$wholeScript) {
    # section 5: the job block saved as job.ps1 (first line replaced when given, or another script
    # for the policy check), then the SSH block verbatim
    $job = $blocks[6]
    if ($firstLine) { $job = $firstLine + $job.Substring($job.IndexOf("`n")) }
    if ($wholeScript) { $job = $wholeScript }
    New-Item -ItemType Directory -Force $jobDir | Out-Null; Set-Content -LiteralPath "$jobDir\job.ps1" $job
    return Invoke-Block $blocks[7]
}
reg export 'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate' "$Out\policy-original.reg" /y 2>&1 | Out-Null
$hadPolicy = ($LASTEXITCODE -eq 0)
function Restore-WuPolicy {
    if (Test-Path -LiteralPath 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate') { Remove-Item -LiteralPath 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate' -Recurse }
    if ($hadPolicy) { reg import "$Out\policy-original.reg" 2>&1 | Out-Null }
}
function Test-WuPolicySame {
    if (-not $hadPolicy) { return -not (Test-Path -LiteralPath 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate') }
    reg export 'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate' "$Out\policy-now.reg" /y 2>&1 | Out-Null
    (Get-FileHash "$Out\policy-original.reg").Hash -eq (Get-FileHash "$Out\policy-now.reg").Hash
}
$display0 = Get-Display; $offer0 = Get-Offer
Write-Output "start: display $($display0.inf) $($display0.version); offered $($offer0.offered.Count), hidden $($offer0.hidden.Count)"

try {
    Write-Output '== read-only blocks'
    Record 'SKILL.md has its 12 blocks' ($blocks.Count -eq 12)
    $cv = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    $b1 = Invoke-Block $blocks[3]
    Record 'block 4 (state): version line, history with results, RollupFix package' ($b1.code -eq 0 -and $b1.out -match "build $($cv.CurrentBuild)\.$($cv.UBR)" -and $b1.out -match 'succeeded' -and $b1.out -match 'Package_for_RollupFix') $b1.out
    $b2 = Invoke-Block $blocks[4]
    Record 'block 5 (restart pending): answers, SystemInfo not readable over SSH' ($b2.code -eq 0 -and $b2.out -match 'Restart pending: ' -and $b2.out -match 'not readable from this session' -and $b2.out -match 'Last boot') $b2.out
    $b3 = Invoke-Block $blocks[5]
    Record 'block 6 (offered): table with type, category and restart' ($b3.code -eq 0 -and $b3.out -match 'Category' -and ($offer0.offered.Count -eq 0 -or $b3.out -match [regex]::Escape(($offer0.offered[0] -split ' ')[0]))) $b3.out
    $b6 = Invoke-Block $blocks[8]
    $wulog = Get-Item "$env:TEMP\WindowsUpdate.log" -ErrorAction Ignore
    Record "block 9 (update log via 5.1): $([int]($wulog.Length / 1KB)) KB log, WindowsUpdateClient events" ($b6.code -eq 0 -and $wulog.Length -gt 100KB -and $b6.out -match 'TimeCreated') $b6.out
    $b7 = Invoke-Block $blocks[9]
    Record 'block 10 (devices): display version/inf via PnP properties, driver store list' ($b7.code -eq 0 -and $b7.out -match [regex]::Escape($display0.version) -and $b7.out -match 'oem\d+\.inf') $b7.out


    Write-Output '== section 2: automatic updates and restarts (policy restored exactly afterwards)'
    $wuPolicy = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
    $b1 = Invoke-Block $blocks[0]
    $au = Get-ItemProperty -LiteralPath "$wuPolicy\AU"; $top = Get-ItemProperty -LiteralPath $wuPolicy
    Record "block 1 (notify only): NoAutoUpdate $($au.NoAutoUpdate), AUOptions $($au.AUOptions), NoAutoReboot $($au.NoAutoRebootWithLoggedOnUsers), active hours $($top.ActiveHoursStart)-$($top.ActiveHoursEnd)" ($b1.code -eq 0 -and $au.NoAutoUpdate -eq 0 -and $au.AUOptions -eq 2 -and $au.NoAutoRebootWithLoggedOnUsers -eq 1 -and $top.SetActiveHours -eq 1 -and $top.ActiveHoursStart -eq 6 -and $top.ActiveHoursEnd -eq 23) $b1.out
    Record 'block 1 exported the previous policy first' ((Get-ChildItem -Filter 'WindowsUpdate-policy-*.reg').Count -ge 1)
    $b2 = Invoke-Block $blocks[1]
    Record 'block 2 over SSH says the setting is not readable here' ($b2.code -eq 0 -and $b2.out -match 'not readable from this session') $b2.out
    $j = Invoke-Job -wholeScript ('& {' + "`n" + $blocks[1] + "`n" + '} *>&1 | Set-Content -LiteralPath "$env:ProgramData\wu-job\result.txt"')
    Record "block 2 in the desktop session (through block 8): $(($j.out -split "`n" | Select-String 'Automatic Updates') -join '')" ($j.out -match 'Automatic Updates: notify before download') $j.out
    $b3 = Invoke-Block $blocks[2]
    $au = Get-ItemProperty -LiteralPath "$wuPolicy\AU" -ErrorAction Ignore; $top = Get-ItemProperty -LiteralPath $wuPolicy -ErrorAction Ignore
    Record 'block 3 (undo) removes the six values' ($b3.code -eq 0 -and $null -eq $au.AUOptions -and $null -eq $au.NoAutoUpdate -and $null -eq $au.NoAutoRebootWithLoggedOnUsers -and $null -eq $top.SetActiveHours -and $null -eq $top.ActiveHoursStart) $b3.out
    $j = Invoke-Job -wholeScript ('& {' + "`n" + $blocks[1] + "`n" + '} *>&1 | Set-Content -LiteralPath "$env:ProgramData\wu-job\result.txt"')
    Record "after undo, Windows Update is back to automatic: $(($j.out -split "`n" | Select-String 'Automatic Updates') -join '')" ($j.out -match 'download and install automatically') $j.out
    Restore-WuPolicy
    Record 'policy key restored byte for byte' (Test-WuPolicySame)
    $m = Get-Service WaaSMedicSvc; $e = try { Set-Service WaaSMedicSvc -StartupType Disabled -ErrorAction Stop; Set-Service WaaSMedicSvc -StartupType $m.StartType; 'changed (restored)' } catch { $_.Exception.Message }
    Record "an administrator can't disable the Medic service ($e)" ($e -match 'denied')
    $st = Get-ScheduledTask -TaskPath '\Microsoft\Windows\UpdateOrchestrator\' -TaskName 'Schedule Scan' -ErrorAction Ignore
    $e = try { Disable-ScheduledTask -InputObject $st -ErrorAction Stop | Out-Null; Enable-ScheduledTask -InputObject $st | Out-Null; 'disabled (re-enabled)' } catch { $_.Exception.Message }
    Record "nor the Update Orchestrator 'Schedule Scan' task ($($e.Trim()))" ($e -match 'denied')

    Write-Output '== section 5 from SSH: Defender definitions'
    $j = Invoke-Job $null
    Record 'job via the SSH scheduled-task block: Defender definitions installed or none pending' ($j.code -eq 0 -and ($j.out -match 'install result 2' -or $j.out -match 'matched 0')) $j.out
    Record 'the task is removed afterwards' (-not (Get-ScheduledTask -TaskName 'wu-job' -ErrorAction Ignore))

    if (-not $SkipDriver) {
        Write-Output '== driver cycle'
        $drvUpdate = $offer0.offered | Where-Object { $_ -like '*Display Driver Update*' } | Select-Object -First 1
        if (-not $drvUpdate) { Record 'a display driver update is offered (needed for the driver cycle)' $false ($offer0.offered -join '; ') }
        else {
            $direct = $blocks[6]; $direct = "`$pattern = '*Display Driver Update*'; `$do = 'Hide'" + $direct.Substring($direct.IndexOf("`n"))
            $d = Invoke-Block $direct
            Record "the job run directly over SSH is refused (hide → access denied)" ($d.out -match '0x80070005') $d.out
            Record '… and nothing was hidden' ((Get-Offer).hidden.Count -eq $offer0.hidden.Count)
            $b8 = Invoke-Block $blocks[10]
            $bk = Get-ChildItem -Directory -Filter 'drivers-*' | Select-Object -First 1
            $vm3d = Get-ChildItem -LiteralPath $bk.FullName -Directory | Where-Object Name -like ((Split-Path -Leaf ((Get-WindowsDriver -Online | Where-Object Driver -eq $display0.inf).OriginalFileName)) + '_*')
            Record "block 11 (backup): $(@(Get-ChildItem -LiteralPath $bk.FullName -Directory).Count) packages exported, the display driver among them" ($b8.code -eq 0 -and $vm3d) $b8.out
            $j = Invoke-Job "`$pattern = '*Display Driver Update*'; `$do = 'Install'"
            Start-Sleep 5; $display1 = Get-Display
            Record "install the display driver update via the job: $($display0.version) → $($display1.version) ($($display1.inf)), status $($display1.status)" ($j.out -match 'install result 2' -and $display1.inf -ne $display0.inf -and [version]$display1.version -gt [version]$display0.version -and $display1.status -eq 'OK') $j.out
            $wmi1 = (Get-CimInstance Win32_PnPSignedDriver | Where-Object DeviceID -eq $display1.id).DriverVersion
            $b9 = Invoke-Block $blocks[11]
            Start-Sleep 5; $display2 = Get-Display
            $wmi2 = (Get-CimInstance Win32_PnPSignedDriver | Where-Object DeviceID -eq $display2.id).DriverVersion
            Record "block 12 (roll back): back to $($display2.version) ($($display2.inf)), status $($display2.status), no restart" ($b9.code -eq 0 -and $display2.inf -eq $display0.inf -and $display2.version -eq $display0.version -and $display2.status -eq 'OK') $b9.out
            Record "the new package is gone from the driver store" (-not (Get-WindowsDriver -Online | Where-Object Driver -eq $display1.inf))
            Write-Output "  info  Win32_PnPSignedDriver right after: before rollback $wmi1, after $wmi2 (PnP: $($display2.version))"
            Record 'after the rollback Windows Update offers the driver again' ((Get-Offer).offered -contains $drvUpdate)
            $j = Invoke-Job "`$pattern = '*Display Driver Update*'; `$do = 'Hide'"; $o = Get-Offer
            Record 'hide via the job: no longer offered, listed as hidden' ($j.out -match 'hidden=True' -and $o.offered -notcontains $drvUpdate -and $o.hidden -contains $drvUpdate) $j.out
            $j = Invoke-Job "`$pattern = '*Display Driver Update*'; `$do = 'Unhide'"; $o = Get-Offer
            Record 'unhide via the job: offered again, nothing hidden' ($j.out -match 'hidden=False' -and $o.offered -contains $drvUpdate -and $o.hidden.Count -eq $offer0.hidden.Count) $j.out
            $add = pnputil /add-driver (Join-Path $vm3d.FullName '*.inf') 2>&1 | Out-String
            Record "reinstall source: pnputil /add-driver from the backup accepts the package (exit $LASTEXITCODE)" ($LASTEXITCODE -eq 0 -or $add -match 'already') $add
        }
    }

    Write-Output '== claims'
    $s = (New-Object -ComObject Microsoft.Update.Session).CreateUpdateSearcher(); $hist = $s.GetTotalHistoryCount(); $hf = @(Get-HotFix).Count
    Record "Get-HotFix ($hf) lists far fewer than the update history ($hist)" ($hf -lt $hist)
    Record 'no WindowsUpdateProvider module; WindowsUpdate has only Get-WindowsUpdateLog' (-not (Get-Module -ListAvailable WindowsUpdateProvider) -and ((Get-Command -Module WindowsUpdate).Name -join ',') -eq 'Get-WindowsUpdateLog')
    $e = try { Get-WindowsUpdateLog -LogPath "$Out\wu7.log" -ErrorAction Stop *> $null; 'no error' } catch { $_.Exception.Message }
    Record "Get-WindowsUpdateLog in PowerShell 7 fails ($e)" ($e -match 'PercentComplete')
    $e = try { $null = (New-Object -ComObject Microsoft.Update.SystemInfo).RebootRequired; 'readable' } catch { $_.Exception.Message }
    Record "Microsoft.Update.SystemInfo over SSH: $e" ($e -match 'denied')
    $p = Start-Process wusa.exe -ArgumentList '/?' -PassThru; $done = $p.WaitForExit(5000); if (-not $done) { $p.Kill() }
    Record 'wusa /? over SSH does not return (dialog box)' (-not $done)
    $pkg = Get-WindowsPackage -Online | Where-Object PackageName -match 'RollupFix' | Select-Object -First 1
    Record "the cumulative update is a RollupFix package ($($pkg.PackageName))" ($pkg.PackageName -match "\.$($cv.UBR)\.")
    $pol = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate' -ErrorAction Ignore
    Write-Output "  info  policy TargetReleaseVersionInfo: $($pol.TargetReleaseVersionInfo); NoAutoUpdate: $((Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' -ErrorAction Ignore).NoAutoUpdate)"
    Write-Output "  info  pnputil /format: $([bool](pnputil /? 2>&1 | Select-String '/format')) (build $($cv.CurrentBuild))"
}
finally {
    Write-Output '== cleanup'
    if (Get-ScheduledTask -TaskName 'wu-job' -ErrorAction Ignore) { Unregister-ScheduledTask -TaskName 'wu-job' -Confirm:$false }
    if (Test-Path -LiteralPath $jobDir) { Remove-Item -LiteralPath $jobDir -Recurse }
    Remove-Item -LiteralPath "$env:TEMP\WindowsUpdate.log" -ErrorAction Ignore
    if (-not (Test-WuPolicySame)) { Restore-WuPolicy }
    $dn = Get-Display; $on = Get-Offer
    Record "end state: display $($dn.inf) $($dn.version) as at start, hidden updates $($on.hidden.Count) as at start, update policy as at start, no job left" ((Test-WuPolicySame) -and $dn.inf -eq $display0.inf -and $dn.version -eq $display0.version -and $on.hidden.Count -eq $offer0.hidden.Count -and -not (Test-Path -LiteralPath $jobDir))
}
$okn = ($script:results | Where-Object { $_ }).Count
Write-Output "checks: $okn ok, $($script:results.Count - $okn) failed   (outputs: $Out)"
exit $(if ($script:results -contains $false) { 1 } else { 0 })
