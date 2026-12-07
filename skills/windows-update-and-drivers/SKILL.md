---
name: windows-update-and-drivers
description: Windows Update and device drivers from PowerShell - stopping automatic updates and automatic restarts (notify-only mode, no restart while signed in, active hours, what does not work), which updates are installed (update history, not Get-HotFix), what is offered, whether a reboot is pending and why, installing, hiding and unhiding chosen updates with the Windows Update API (also from SSH, where it is refused), removing a bad cumulative update, the Windows Update log, devices with problems (Device Manager codes), driver inventory and versions, backing up drivers, rolling a driver back to the previous version and keeping Windows Update from reinstalling it, driver and feature-update policies. Windows 10 and 11. Not for registry editing in general (windows-registry), app updates (winget), or Linux packages.
compatibility: Windows 10 and 11 (tested on Windows 11 23H2, read checks on 25H2), PowerShell 7.4+ with Windows PowerShell 5.1 for Get-WindowsUpdateLog; administrator rights for changes.
metadata:
  platforms: windows
  requires-bins-windows: pnputil
  verified-windows: "2026-12-07"
  tags: windows update, disable automatic updates, stop automatic restart, no auto reboot, turn off windows update, automatic restart after update, active hours, pause updates, noautoupdate, auoptions, noautorebootwithloggedonusers, waasmedicsvc, wuauserv, update history, installed updates, kb, get-hotfix, cumulative update, lcu, ssu, rollupfix, uninstall update, remove-windowspackage, dism, pending reboot, reboot required, restart required, pendingfilerenameoperations, microsoft.update.session, com api, pswindowsupdate, hide update, wushowhide, windowsupdate.log, get-windowsupdatelog, feature update, 25h2, targetreleaseversion, driver, drivers, device manager, pnputil, get-pnpdevice, device problem code, code 10, code 28, code 43, yellow exclamation, driver version, driver rollback, roll back driver, driver store, oem inf, export drivers, export-windowsdriver, bitlocker suspend, exclude drivers from windows update
  sources: "Microsoft Learn (Windows Update Agent API, PnPUtil command syntax, Device Manager error messages, DISM package servicing, checkpoint cumulative updates, Policy CSP Update), Microsoft Q&A on removing combined SSU+LCU packages, Windows release health (23H2 end of servicing); all blocks and claims tested 2026-12-07 on Windows 11 Pro 23H2 (22631) over SSH and in an elevated desktop session, incl. a real display driver update, rollback and hide; read checks on 25H2 (26200)"
---

# Windows Update and drivers

## 1. What models get wrong

- **`Get-HotFix` is not the update list.** It shows a few packages (4-5 on the test machines)
  while the update history had 25 and 1287 entries. Use the update history (section 3).
- **There are no built-in Windows Update cmdlets** on Windows 11 (no `WindowsUpdateProvider` on
  23H2 or 25H2; the `WindowsUpdate` module only has `Get-WindowsUpdateLog`). Use the Windows Update
  Agent COM API (`Microsoft.Update.Session`, built in) or the third-party PSWindowsUpdate module
  (PowerShell Gallery; ask before installing). `wuauclt /detectnow` is gone; `UsoClient` is undocumented.
- **From SSH (and other network logons) Windows Update refuses changes**: searching works, but
  download, install and hiding fail with `0x80070005 E_ACCESSDENIED` even in an elevated SSH
  session. A non-elevated desktop session fails too (result code 4). It works from an **elevated
  session that isn't a network logon**: an admin PowerShell on the desktop, or from SSH a scheduled
  task in the signed-in user's session with `-RunLevel Highest` (section 5).
- **`winget upgrade` updates apps, not Windows.**
- **A cumulative update can't be removed with `wusa /uninstall`** when it is combined with the
  servicing stack (all current ones): remove the `Package_for_RollupFix…` package (section 6).
  `wusa /?` opens a dialog box: over SSH it waits forever.
- **`Get-WindowsUpdateLog` fails in PowerShell 7** ("PercentComplete … 157 … greater than 100");
  it works in Windows PowerShell 5.1 (section 6).
- **`Win32_PnPSignedDriver` lags behind**: after a driver rollback it still showed the removed
  version for minutes (also after a device restart). Read the device's own properties instead
  (section 7).
- **Unsupported versions**: Windows 11 23H2 Home/Pro ended servicing in November 2025,
  Enterprise/Education on 10 November 2026; Windows 10 in October 2025 (paid ESU after that).
  Check `DisplayVersion` before troubleshooting a missing update.

## 2. Stop automatic updates and automatic restarts

The most common request. Recommended: **updates only when the user says so**. Windows tells
about updates but downloads and installs nothing on its own, so no update restarts by surprise;
the user installs at a chosen time (section 5). Elevated; export the policy key first:

```powershell
$key = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
if (Test-Path -LiteralPath $key) { reg export 'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate' ".\WindowsUpdate-policy-$(Get-Date -Format yyyyMMdd-HHmmss).reg" /y }
foreach ($k in $key, "$key\AU") { if (-not (Test-Path -LiteralPath $k)) { New-Item -Path $k -Force | Out-Null } }
New-ItemProperty -LiteralPath "$key\AU" -Name NoAutoUpdate -PropertyType DWord -Value 0 -Force | Out-Null
New-ItemProperty -LiteralPath "$key\AU" -Name AUOptions -PropertyType DWord -Value 2 -Force | Out-Null
New-ItemProperty -LiteralPath "$key\AU" -Name NoAutoRebootWithLoggedOnUsers -PropertyType DWord -Value 1 -Force | Out-Null
New-ItemProperty -LiteralPath $key -Name SetActiveHours -PropertyType DWord -Value 1 -Force | Out-Null
New-ItemProperty -LiteralPath $key -Name ActiveHoursStart -PropertyType DWord -Value 6 -Force | Out-Null
New-ItemProperty -LiteralPath $key -Name ActiveHoursEnd -PropertyType DWord -Value 23 -Force | Out-Null
Get-ItemProperty -LiteralPath "$key\AU" | Select-Object NoAutoUpdate, AUOptions, NoAutoRebootWithLoggedOnUsers
```

Check what Windows Update itself now uses (in a desktop session: over SSH this object returns
nothing):

```powershell
$level = (New-Object -ComObject Microsoft.Update.AutoUpdate).Settings.NotificationLevel
if ($null -eq $level) { 'not readable from this session (SSH): run it in a desktop PowerShell' }
else { 'Automatic Updates: {0}' -f @{ 0 = 'not configured'; 1 = 'off'; 2 = 'notify before download'; 3 = 'download automatically, notify before install'; 4 = 'download and install automatically' }[[int]$level] }
```

- **Measured** (Windows 11 23H2): Windows Update picks the policy up at once, no restart or
  `gpupdate`. `AUOptions` 2/3/4 gave levels 2/3/4; `NoAutoUpdate` = 1 gave 1 (off) whatever
  `AUOptions` said; without any policy the level was 4 (download and install automatically).
- `AUOptions`: 2 = notify before download (recommended above), 3 = download, notify before
  install, 4 = automatic. **Fully off**: `NoAutoUpdate` = 1 instead (same key). Off and 2 are the
  only settings where nothing installs, so nothing restarts, by itself.
- `NoAutoRebootWithLoggedOnUsers` = 1: no automatic restart while someone is signed in, for
  updates installed automatically (Microsoft: with `AUOptions` 4; a restart the user schedules
  overrides it; Microsoft also says the policy "doesn't work exactly as described"). Active hours
  (`SetActiveHours`, start/end hour 0-23, at most 18 hours) are when Windows doesn't restart by
  itself. Restart behaviour wasn't tested here (it needs days of waiting); the levels above were.
- **Managed machines** (work PCs with Intune, WSUS or domain Group Policy): their policy wins, and
  update *deadlines* force a restart when they pass, whatever the active hours (Microsoft Learn).
  Check `gpresult /h report.html` and `HKLM:\SOFTWARE\Microsoft\PolicyManager\current\device\Update`
  before changing anything, and tell the user to ask their IT. Users report forced restarts on
  25H2 despite correct policies (Microsoft Q&A, not verified).
- **Pause** instead, for a while: Settings > Windows Update > Pause updates, up to 5 weeks, and
  extend by choosing a new date (Microsoft support). Registry "pause for 20 years" values are
  unsupported and reported not to work on recent builds.
- **Don't** disable the Windows Update service (`wuauserv`) or its helpers: the Windows Update
  Medic service turns it back on (widely reported), and an administrator can't disable the Medic
  service or the Update Orchestrator tasks (measured: access denied for `Set-Service`, `sc.exe`
  and `Disable-ScheduledTask`). Tools that delete or rename system files break servicing.
- With updates off, **Microsoft Defender definitions still update** (measured: 11 installs after
  `NoAutoUpdate` = 1), but Windows security fixes stop. Say so, and suggest a monthly manual
  install (section 5) rather than never.
- Windows Home: Microsoft supports these policies on Pro, Enterprise and Education; on Home the
  values are reported to work but it is not supported (not tested here).

Undo (back to Windows' defaults; or delete the key and `reg import` the exported file):

```powershell
Remove-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' -Name NoAutoUpdate, AUOptions, NoAutoRebootWithLoggedOnUsers -ErrorAction Ignore
Remove-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate' -Name SetActiveHours, ActiveHoursStart, ActiveHoursEnd -ErrorAction Ignore
```

## 3. State: version, history, pending reboot

```powershell
$cv = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
'Windows {0}, build {1}.{2}' -f $cv.DisplayVersion, $cv.CurrentBuild, $cv.UBR
$searcher = (New-Object -ComObject Microsoft.Update.Session).CreateUpdateSearcher()
$searcher.QueryHistory(0, $searcher.GetTotalHistoryCount()) | Where-Object Operation -eq 1 | Sort-Object Date -Descending | Select-Object -First 10 Date, @{n = 'Result'; e = { @{1 = 'in progress'; 2 = 'succeeded'; 3 = 'with errors'; 4 = 'failed'; 5 = 'aborted' }[[int]$_.ResultCode] } }, Title | Format-Table -AutoSize -Wrap
Get-WindowsPackage -Online | Where-Object PackageName -match 'RollupFix' | Select-Object PackageName, InstallTime
```

- `UBR` is the monthly update level: build 22631.4037 is the August 2024 cumulative update.
  Compare with the release health page for the version (`DisplayVersion`).
- History `Operation` 1 = install, 2 = uninstall; `ResultCode` as mapped above. Defender
  definition updates fill most of the history.
- `Get-WindowsPackage -Online` needs an elevated shell.

Is a restart pending, and why:

```powershell
$why = @()
if (Test-Path -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') { $why += 'component servicing (updates, Windows features)' }
if (Test-Path -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') { $why += 'Windows Update' }
$active = (Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\ComputerName\ActiveComputerName').ComputerName
$pending = (Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\ComputerName\ComputerName').ComputerName
if ($active -ne $pending) { $why += "computer rename to $pending" }
try { if ((New-Object -ComObject Microsoft.Update.SystemInfo).RebootRequired) { $why += 'Windows Update agent' } } catch { $why += 'Windows Update agent: not readable from this session' }
$renames = @((Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager').PendingFileRenameOperations | Where-Object { $_ }).Count
'Restart pending: {0}' -f $(if ($why) { $why -join '; ' } else { 'no' })
'Files to replace or delete at restart: {0} (installers and temp files too, not proof of an update)' -f $renames
'Last boot: {0}' -f (Get-CimInstance Win32_OperatingSystem).LastBootUpTime
```

- `Microsoft.Update.SystemInfo` is refused over SSH (access denied) but works in a desktop
  session, elevated or not.
- `PendingFileRenameOperations` alone means little: on the test machine its entries were a Visual
  Studio bootstrapper file and temp files. Tools that report "reboot pending" from it alone cry wolf.
- **Don't restart without asking**: a restart ends the user's session and every remote session.

## 4. What is offered

```powershell
$session = New-Object -ComObject Microsoft.Update.Session
$result = $session.CreateUpdateSearcher().Search("IsInstalled=0 and IsHidden=0")
$result.Updates | ForEach-Object { [pscustomobject]@{ Type = @{1 = 'software'; 2 = 'driver' }[[int]$_.Type]; Title = $_.Title; KB = ($_.KBArticleIDs -join ','); Category = (($_.Categories | ForEach-Object Name) -join ', '); MaxMB = [int]($_.MaxDownloadSize / 1MB); Restart = @{0 = 'no'; 1 = 'always'; 2 = 'maybe' }[[int]$_.InstallationBehavior.RebootBehavior] } } | Format-List
```

- `Format-List`, not `Format-Table`: in captured output (an agent's shell tool) a wide table loses
  columns without a warning (seen here: only Type and Title came through).
- The search contacts Windows Update (45 s on the test machine) and works over SSH. Criteria:
  `IsHidden=1` (hidden ones), `Type='Driver'`, `IsInstalled=1`.
- `MaxDownloadSize` is the largest possible download, not the real one (Defender definitions listed
  1478 MB, the 25H2 feature update 96486 MB).
- A feature update shows as category `Upgrades` (here "Windows 11, version 25H2"). Installing it
  is a major change: ask, and back up first.

## 5. Install, hide or unhide chosen updates

Run this in an **elevated PowerShell on the desktop** (from SSH: save it and use the next block).
Set `$pattern` (title wildcard) and `$do` (`Install`, `Hide` or `Unhide`) on the first line:

```powershell
$pattern = '*Security Intelligence Update*'; $do = 'Install'
$out = "$env:ProgramData\wu-job"; New-Item -ItemType Directory -Force -Path $out | Out-Null
$log = Join-Path $out 'result.txt'; "$(Get-Date -Format s) $do '$pattern' as $(whoami)" | Set-Content -LiteralPath $log
try {
    $session = New-Object -ComObject Microsoft.Update.Session
    $criteria = if ($do -eq 'Unhide') { 'IsInstalled=0 and IsHidden=1' } else { 'IsInstalled=0 and IsHidden=0' }
    $picked = New-Object -ComObject Microsoft.Update.UpdateColl
    foreach ($u in $session.CreateUpdateSearcher().Search($criteria).Updates) {
        if ($u.Title -notlike $pattern) { continue }
        if ($do -eq 'Install') { if (-not $u.EulaAccepted) { $u.AcceptEula() }; [void]$picked.Add($u) }
        else { $u.IsHidden = ($do -eq 'Hide'); "hidden=$($do -eq 'Hide'): $($u.Title)" | Add-Content -LiteralPath $log }
    }
    if ($do -eq 'Install') {
        "matched $($picked.Count): $(($picked | ForEach-Object Title) -join '; ')" | Add-Content -LiteralPath $log
        if ($picked.Count -gt 0) {
            $dl = $session.CreateUpdateDownloader(); $dl.Updates = $picked; "download result $($dl.Download().ResultCode)" | Add-Content -LiteralPath $log
            $in = $session.CreateUpdateInstaller(); $in.Updates = $picked; $r = $in.Install()
            "install result $($r.ResultCode) (2 = succeeded, 4 = failed), restart required: $($r.RebootRequired)" | Add-Content -LiteralPath $log
        }
    }
} catch { 'error {0} (0x{1:X8})' -f $_.Exception.Message, $_.Exception.HResult | Add-Content -LiteralPath $log }
Get-Content -LiteralPath $log
```

From SSH: save the block above as `C:\ProgramData\wu-job\job.ps1` and run it as a scheduled task
in the signed-in user's desktop session, elevated (that user must be an administrator and signed in):

```powershell
$job = "$env:ProgramData\wu-job\job.ps1"
$user = (Get-CimInstance Win32_ComputerSystem).UserName
if (-not $user) { throw 'nobody is signed in on the console: the task needs a desktop session' }
$principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Highest
$action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$job`""
Register-ScheduledTask -TaskName 'wu-job' -Action $action -Principal $principal -Force | Out-Null
Start-ScheduledTask -TaskName 'wu-job'; Start-Sleep -Seconds 3
while ((Get-ScheduledTask -TaskName 'wu-job').State -eq 'Running') { Start-Sleep -Seconds 5 }
Unregister-ScheduledTask -TaskName 'wu-job' -Confirm:$false
Get-Content -LiteralPath "$env:ProgramData\wu-job\result.txt"
```

- Tested: a Defender definition update and a display driver update installed this way (result 2,
  no restart), and a driver update hidden and unhidden. The same job from SSH directly: access denied.
- Running the task as SYSTEM is the other common way (PSWindowsUpdate's `Invoke-WUJob` does it);
  not tested here.
- **Hidden** updates are not offered or installed automatically until unhidden: the way to keep a
  rolled-back driver from coming back (section 8). Microsoft's old "Show or hide updates"
  troubleshooter (wushowhide) does the same with a GUI.
- Never install feature updates or several cumulative updates unasked; check free disk space and
  BitLocker recovery key availability first for firmware/BIOS updates (`Suspend-BitLocker
  -MountPoint C: -RebootCount 1` before a firmware update, Microsoft docs).

## 6. Remove a bad update, read the update log

The latest cumulative update is a `Package_for_RollupFix~…` package. Removing it (elevated; needs a
restart; not run here):

```text
Get-WindowsPackage -Online | Where-Object PackageName -match 'RollupFix' | Select-Object PackageName, InstallTime
Remove-WindowsPackage -Online -PackageName 'Package_for_RollupFix~31bf3856ad364e35~amd64~~22621.4037.1.18' -NoRestart
```

The servicing stack part stays (it can't be removed). Then hide the update (section 5) or Windows
Update installs it again. From Windows 11 24H2, monthly updates can build on a *checkpoint*
cumulative update; removal works the same way (Microsoft Learn).

The Windows Update log is binary ETW; `Get-WindowsUpdateLog` decodes it. In PowerShell 7 it fails;
call it through Windows PowerShell (32 s, 7 MB on the test machine):

```powershell
powershell.exe -NoProfile -Command "Get-WindowsUpdateLog -LogPath `"$env:TEMP\WindowsUpdate.log`" *> `$null"
Select-String -LiteralPath "$env:TEMP\WindowsUpdate.log" -Pattern 'FATAL|0x8024|0x8007' | Select-Object -Last 15 | ForEach-Object Line
Get-WinEvent -LogName System -FilterXPath "*[System[Provider[@Name='Microsoft-Windows-WindowsUpdateClient']]]" -MaxEvents 10 | Select-Object TimeCreated, Id, @{n = 'Message'; e = { ($_.Message -split "`n")[0] } } | Format-Table -AutoSize -Wrap
```

Event IDs: 19 installed, 20 failed, 43 started, 44 download started.

## 7. Devices and drivers

```powershell
Get-PnpDevice -PresentOnly | Where-Object Status -ne 'OK' | Select-Object Status, Class, FriendlyName, InstanceId
Get-CimInstance Win32_PnPEntity | Where-Object ConfigManagerErrorCode -ne 0 | Select-Object Name, ConfigManagerErrorCode, DeviceID
Get-PnpDevice -Class Display -PresentOnly | ForEach-Object { $p = Get-PnpDeviceProperty -InstanceId $_.InstanceId -KeyName DEVPKEY_Device_DriverVersion, DEVPKEY_Device_DriverInfPath, DEVPKEY_Device_DriverProvider; [pscustomobject]@{ Device = $_.FriendlyName; Version = $p[0].Data; Inf = $p[1].Data; Provider = $p[2].Data } }
Get-WindowsDriver -Online | Select-Object Driver, ProviderName, ClassName, Version, Date, @{n = 'Original'; e = { Split-Path -Leaf $_.OriginalFileName } } | Sort-Object ClassName | Format-Table -AutoSize
```

- `ConfigManagerErrorCode` is the Device Manager "Code N" (Microsoft Learn, Device Manager error
  messages): 1 not configured, 10 failed to start, 12 resource conflict, 14 restart needed,
  18 reinstall drivers, 22 disabled, 24 not present or missing driver, 28 drivers not installed,
  31 driver failed to load (add), 39 driver corrupt or missing, 43 device reported a problem,
  45 not connected now, 48 driver blocked, 52 unsigned driver.
- `Get-WindowsDriver -Online` (elevated) lists third-party packages in the driver store as
  `oemN.inf` with their original INF name; `pnputil /enum-drivers` shows the same as text.
  `pnputil /enum-devices /instanceid <id> /drivers` shows every matching package with its rank and
  "Best Ranked / Installed" or "Outranked". pnputil's text is localized; `/format csv|xml` exists
  on 25H2, not on 23H2.
- `Win32_PnPSignedDriver` (driver version in many scripts) was minutes behind after a change: use
  `Get-PnpDeviceProperty` as above.
- Device actions (elevated): `pnputil /restart-device <id>`, `/disable-device`, `/enable-device`,
  `/scan-devices`; or `Disable-PnpDevice`/`Enable-PnpDevice -Confirm:$false`. Don't disable the
  network adapter or storage controller of a remote machine.

Back up the third-party drivers before changing any:

```powershell
$backup = ".\drivers-$(Get-Date -Format yyyyMMdd-HHmmss)"
New-Item -ItemType Directory -Path $backup | Out-Null
pnputil /export-driver * $backup
Get-ChildItem -LiteralPath $backup -Directory | Select-Object Name
```

(`Export-WindowsDriver -Online -Destination $backup` does the same.) Reinstall one later with
`pnputil /add-driver "$backup\vm3d.inf_amd64_*\vm3d.inf" /install`.

## 8. Roll a driver back

Windows keeps the previous package in the driver store when a newer one is installed (the display
driver test: new `oem7.inf` 9.17.11.5 "Best Ranked / Installed", old `oem8.inf` 9.17.11.4
"Outranked"). Deleting the new package makes the device fall back to the next best one, no restart
needed in the test. Set `$class` (Device Manager class) on the first line:

```powershell
$class = 'Display'
$dev = Get-PnpDevice -Class $class -PresentOnly | Select-Object -First 1
$inf = (Get-PnpDeviceProperty -InstanceId $dev.InstanceId -KeyName DEVPKEY_Device_DriverInfPath).Data
$all = Get-WindowsDriver -Online
$current = $all | Where-Object Driver -eq $inf
$older = $all | Where-Object { $_.Driver -ne $inf -and (Split-Path -Leaf $_.OriginalFileName) -eq (Split-Path -Leaf $current.OriginalFileName) } | Sort-Object { [version]$_.Version } -Descending | Select-Object -First 1
"device: $($dev.FriendlyName), driver $inf $($current.Version); previous in store: $(if ($older) { "$($older.Driver) $($older.Version)" } else { 'none' })"
if ($inf -like 'oem*.inf' -and $older) {
    pnputil /delete-driver $inf /uninstall
    Start-Sleep -Seconds 5
    (Get-PnpDeviceProperty -InstanceId $dev.InstanceId -KeyName DEVPKEY_Device_DriverVersion, DEVPKEY_Device_DriverInfPath).Data -join ' '
} else { 'not rolled back: no previous package of this driver in the store (add one from a backup with pnputil /add-driver … /install first)' }
```

- Then **hide the driver update** (section 5, `$do = 'Hide'`), or Windows Update installs the new
  version again: after the rollback the test machine was offered it at once.
- Without a previous package, removing the current one leaves the device on Microsoft's generic
  driver (for a display: Basic Display Adapter, low resolution) or with no driver. Don't do that to
  network or storage drivers on a remote machine.
- Device Manager's "Roll Back Driver" button does the same from a GUI.
- Keep all drivers away from Windows Update with the policy `ExcludeWUDriversInQualityUpdate`
  (DWORD 1 in `HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate`, or Group Policy "Do not
  include drivers with Windows Updates"; Microsoft Policy CSP; not tested here).

## 9. Policies that change what is offered

`HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate` (read with windows-registry):
`TargetReleaseVersion` = 1 with `ProductVersion` = `Windows 11` and `TargetReleaseVersionInfo` =
`25H2` keeps the machine on that feature version; `AU\NoAutoUpdate` = 1 turns automatic updates off
(both set on the test machine, which still found and installed updates on request). A managed
machine (Intune, WSUS, Group Policy) may override local changes: check `gpresult /h` before
changing policy values.
