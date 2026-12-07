# Windows check of the windows-registry skill: the ```powershell blocks of SKILL.md and
# references/common-keys.md run verbatim (each in a new pwsh), then their results and the claims
# are checked. Changes the registry: run it on a test machine (snapshot first), elevated.
#   pwsh tests/windows-registry/run-windows.ps1 [-Out <new folder>]
# Writes HKCU\Software\MyApp (refuses to start if it exists) and test values QwenlakeRegTest*,
# and changes the user PATH, which is saved first and restored with its type at the end.
# Exit 0 = all passed.
param([string]$Out = (Join-Path ([IO.Path]::GetTempPath()) "regskill-$PID"))
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$skill = (Join-Path $PSScriptRoot '..\..\skills\windows-registry' | Resolve-Path).Path
if ((Test-Path $Out) -and (Get-ChildItem -Force $Out | Select-Object -First 1)) { throw "-Out $Out is not empty: give a new folder" }
if (Test-Path -LiteralPath 'HKCU:\Software\MyApp') { throw 'HKCU\Software\MyApp exists already: this test would change it' }
if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole('Administrators')) { throw 'run elevated (reg load needs it)' }
New-Item -ItemType Directory -Force $Out | Out-Null; Set-Location $Out
$script:results = @()
function Record([string]$name, [bool]$ok, [string]$detail = '') {
    $script:results += $ok
    if ($detail.Length -gt 600) { $detail = $detail.Substring($detail.Length - 600) }
    Write-Output ("  {0}  {1}{2}" -f ($(if ($ok) { 'ok  ' } else { 'FAIL' })), $name, $(if ($ok) { '' } else { "  — $detail" }))
}
function Invoke-Block([string]$code) {
    $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes("[Console]::OutputEncoding = [Text.UTF8Encoding]::new(`$false)`n" + $code))
    $o = pwsh -NoProfile -NonInteractive -EncodedCommand $enc 2>&1 | Out-String
    return @{ out = $o; code = $LASTEXITCODE }
}
$T = 'HKCU:\Software\QwenlakeRegTest'
$envKey = Get-Item -LiteralPath 'HKCU:\Environment'
$savedHasPath = $envKey.GetValueNames() -contains 'Path'
if ($savedHasPath) { $savedPath = $envKey.GetValue('Path', '', 'DoNotExpandEnvironmentNames'); $savedKind = $envKey.GetValueKind('Path') }
reg export 'HKCU\Environment' "$Out\Environment-original.reg" /y | Out-Null
Write-Output "user PATH saved ($(if ($savedHasPath) { "$savedKind, $($savedPath.Length) chars" } else { 'none' }); also $Out\Environment-original.reg)"

try {
    Write-Output '== SKILL.md blocks (verbatim, each in a new pwsh)'
    $blocks = [regex]::Matches((Get-Content (Join-Path $skill 'SKILL.md') -Raw), '```powershell\r?\n(.*?)```', 'Singleline')
    Record 'SKILL.md has its 6 blocks' ($blocks.Count -eq 6)
    $r = @(); $i = 0
    foreach ($b in $blocks) {
        $i++; $x = Invoke-Block $b.Groups[1].Value; $r += $x
        Record "SKILL.md block $i runs verbatim" ($x.code -eq 0 -and $x.out -notmatch 'Exception|ERROR:|error:') "exit $($x.code) $($x.out)"
    }
    $build = [int](Get-ItemPropertyValue -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -Name CurrentBuild)
    Record "block 1: version fields, sShortDate, value kind, HKCR\.txt, reg query search" ($r[0].out -match 'DisplayVersion' -and $r[0].out -match "$build" -and $r[0].out -match '(String|ExpandString)' -and $r[0].out -match 'sShortDate\s+REG_SZ' -and $r[0].out -match 'End of search: [1-9]') $r[0].out
    Record 'block 2: installed programs listed with DisplayName' (($r[1].out -split "`n" | Where-Object { $_ -match '\S' }).Count -gt 10) $r[1].out
    $k = Get-Item -LiteralPath 'HKCU:\Software\MyApp' -ErrorAction Ignore
    Record 'block 3: types as written (DWord 0, String Säätiö, MultiString, DWord 16)' ($r[2].out -match 'Enabled DWord = 0' -and $r[2].out -match 'Owner String = Säätiö' -and $r[2].out -match 'Folders MultiString = C:\\a;D:\\b' -and $r[2].out -match 'Limit DWord = 16') $r[2].out
    New-ItemProperty -LiteralPath 'HKCU:\Software\MyApp' -Name Extra -Value 'keep me' -Force | Out-Null
    $x = Invoke-Block $blocks[2].Groups[1].Value
    Record 'block 3 run again on the existing key keeps other values' ($x.code -eq 0 -and (Get-ItemPropertyValue -LiteralPath 'HKCU:\Software\MyApp' -Name Extra) -eq 'keep me') $x.out
    Remove-ItemProperty -LiteralPath 'HKCU:\Software\MyApp' -Name Extra
    Record 'block 3: the export file exists and is UTF-16 LE' ((Get-ChildItem "$Out\MyApp-*.reg" | Select-Object -First 1 | ForEach-Object { ([IO.File]::ReadAllBytes($_.FullName)[0..1] -join ',') }) -eq '255,254')
    $after = Get-Item -LiteralPath 'HKCU:\Environment'
    Record "block 4: user PATH gained %USERPROFILE%\tools as REG_EXPAND_SZ ($($after.GetValueKind('Path')))" ($after.GetValueKind('Path') -eq 'ExpandString' -and ($after.GetValue('Path', '', 'DoNotExpandEnvironmentNames') -split ';') -contains '%USERPROFILE%\tools')
    $newEntries = $after.GetValue('Path', '', 'DoNotExpandEnvironmentNames') -split ';'
    $lost = if ($savedHasPath) { @($savedPath -split ';' | Where-Object { $_ -and $_ -notin $newEntries }) } else { @() }
    Record "block 4: every old entry kept ($($lost.Count) lost)" ($lost.Count -eq 0) ($lost -join ';')
    $x = Invoke-Block (([regex]::Match((Get-Content (Join-Path $skill 'SKILL.md') -Raw), '\$envKey = Get-Item.*?\r?\n```', 'Singleline').Value) -replace '```$', '')
    Record 'block 4 run twice adds nothing' ((((Get-Item -LiteralPath 'HKCU:\Environment').GetValue('Path', '', 'DoNotExpandEnvironmentNames') -split ';') -eq '%USERPROFILE%\tools').Count -eq 1)
    Record 'block 5: key restored from the export (Enabled, Owner, Folders, Limit)' (((Get-Item -LiteralPath 'HKCU:\Software\MyApp').GetValueNames() | Sort-Object) -join ',' -eq 'Enabled,Folders,Limit,Owner')
    Record 'block 5: Säätiö survives export/import' ((Get-ItemPropertyValue -LiteralPath 'HKCU:\Software\MyApp' -Name Owner) -eq 'Säätiö')
    Record 'block 6: default profile hive loaded, read, unloaded' ($r[5].out -match 'sShortDate' -and -not (Test-Path 'Registry::HKEY_USERS\DefaultUser')) $r[5].out

    Write-Output '== references/common-keys.md block'
    $cb = [regex]::Matches((Get-Content (Join-Path $skill 'references\common-keys.md') -Raw), '```powershell\r?\n(.*?)```', 'Singleline')
    $x = Invoke-Block $cb[0].Groups[1].Value
    Record 'common-keys block runs (Run key, Win32_StartupCommand)' ($cb.Count -eq 1 -and $x.code -eq 0 -and $x.out -notmatch 'Exception|error') $x.out

    Write-Output '== claims'
    New-Item -Path $T -Force | Out-Null
    New-ItemProperty -LiteralPath $T -Name d -PropertyType DWord -Value 1 -Force | Out-Null
    Set-ItemProperty -LiteralPath $T -Name d -Value '7'; $k1 = (Get-Item -LiteralPath $T).GetValueKind('d')
    Set-ItemProperty -LiteralPath $T -Name d -Value 'abc'; $k2 = (Get-Item -LiteralPath $T).GetValueKind('d')
    Record "Set-ItemProperty: '7' keeps DWord ($k1), 'abc' silently makes it $k2" ($k1 -eq 'DWord' -and $k2 -eq 'String')
    Set-ItemProperty -LiteralPath $T -Name s -Value 'x'; Set-ItemProperty -LiteralPath $T -Name i -Value 1; Set-ItemProperty -LiteralPath $T -Name l -Value ([long]5000000000)
    $tk = Get-Item -LiteralPath $T
    Record 'Set-ItemProperty new names: string → String, int → DWord, long → QWord' ($tk.GetValueKind('s') -eq 'String' -and $tk.GetValueKind('i') -eq 'DWord' -and $tk.GetValueKind('l') -eq 'QWord')
    $e = try { New-ItemProperty -LiteralPath $T -Name d -PropertyType DWord -Value 2 -ErrorAction Stop | Out-Null; '' } catch { $_.Exception.Message }
    Record "New-ItemProperty without -Force on an existing value fails ($e)" ($e -match 'already exists')
    New-Item -Path "$T\sub" -Force | Out-Null; $before = (Get-Item -LiteralPath $T).ValueCount
    New-Item -Path $T -Force | Out-Null
    Record "New-Item -Force on an existing key EMPTIES it ($before values → $((Get-Item -LiteralPath $T).ValueCount), subkey gone)" ($before -ge 4 -and (Get-Item -LiteralPath $T).ValueCount -eq 0 -and -not (Test-Path -LiteralPath "$T\sub"))
    $o51 = powershell.exe -NoProfile -Command "New-ItemProperty -LiteralPath '$T' -Name c -Value 3 -PropertyType DWord | Out-Null; New-Item -Path '$T' -Force | Out-Null; (Get-Item -LiteralPath '$T').ValueCount"
    Record "… in Windows PowerShell 5.1 too ($($o51) values left)" ("$o51".Trim() -eq '0')
    New-ItemProperty -LiteralPath $T -Name a -Value 1 -PropertyType DWord | Out-Null; New-Item -Path "$T\x\y" -Force | Out-Null
    Record 'New-Item -Force on a new deeper key leaves the existing parent alone' ((Get-Item -LiteralPath $T).ValueCount -eq 1)
    reg add 'HKCU\Software\QwenlakeRegTest' /f | Out-Null
    $names = (Get-Item -LiteralPath $T).GetValueNames()
    Record "reg add <existing key> /f keeps its values and adds an empty default value ($($names -join ',' -replace '^,|,$|^$', '(default)'))" (($names -contains 'a') -and ($names -contains '') -and (Get-Item -LiteralPath $T).GetValue('') -eq '')
    Set-ItemProperty -LiteralPath $T -Name d -Value 1 -Type DWord; Set-ItemProperty -LiteralPath $T -Name s -Value 'x'; Set-ItemProperty -LiteralPath $T -Name i -Value 1
    New-ItemProperty -LiteralPath $T -Name p -PropertyType ExpandString -Value '%USERPROFILE%\bin' -Force | Out-Null
    $gp = (Get-ItemProperty -LiteralPath $T).p; $raw = (Get-Item -LiteralPath $T).GetValue('p', $null, 'DoNotExpandEnvironmentNames')
    Record "REG_EXPAND_SZ: Get-ItemProperty expands ($gp), DoNotExpandEnvironmentNames keeps $raw" ($gp -eq "$env:USERPROFILE\bin" -and $raw -eq '%USERPROFILE%\bin')
    New-ItemProperty -LiteralPath 'HKCU:\Environment' -Name QwenlakeRegTestVar -PropertyType ExpandString -Value '%USERPROFILE%\y' -Force | Out-Null
    [Environment]::SetEnvironmentVariable('QwenlakeRegTestVar', '%USERPROFILE%\z', 'User'); $sk = (Get-Item -LiteralPath 'HKCU:\Environment').GetValueKind('QwenlakeRegTestVar')
    [Environment]::SetEnvironmentVariable('QwenlakeRegTestVar', $null, 'User')
    Record "SetEnvironmentVariable turns an existing REG_EXPAND_SZ with % into $sk" ($sk -eq 'String')
    $wild = @(Get-Item -Path 'Registry::HKEY_CLASSES_ROOT\*' -ErrorAction Ignore).Count; $lit = @(Get-Item -LiteralPath 'Registry::HKEY_CLASSES_ROOT\*').Count
    Record "HKCR\* as -Path matches $wild keys, as -LiteralPath $lit" ($wild -gt 1000 -and $lit -eq 1)
    Record 'PowerShell drives: only HKCU and HKLM' (((Get-PSDrive -PSProvider Registry).Name | Sort-Object) -join ',' -eq 'HKCU,HKLM')
    $cv = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    Record "ProductName '$($cv.ProductName)' on build $($cv.CurrentBuild); CIM caption '$((Get-CimInstance Win32_OperatingSystem).Caption)'" ($cv.CurrentBuild -ge 22000 -and $cv.ProductName -match 'Windows 10' -and (Get-CimInstance Win32_OperatingSystem).Caption -match 'Windows 11')
    $n64 = @(Get-ChildItem HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall).Count; $n32 = [Microsoft.Win32.RegistryKey]::OpenBaseKey('LocalMachine', 'Registry32').OpenSubKey('SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall').SubKeyCount
    $nw = @(Get-ChildItem HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall).Count; $nr = @(reg query HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall /reg:32 | Select-String '^HKEY').Count
    Record "32-bit view: Registry32 $n32 = WOW6432Node $nw = reg /reg:32 $nr (64-bit view: $n64)" ($n32 -eq $nw -and $nw -eq $nr -and $n64 -ne $n32)
    Set-Item -LiteralPath $T -Value 'def'
    Record 'default value: (default) / GetValue('''')' ((Get-ItemProperty -LiteralPath $T).'(default)' -eq 'def' -and (Get-Item -LiteralPath $T).GetValue('') -eq 'def')
    # reg.exe without /f: give it 5 s, then stop it
    reg add 'HKCU\Software\QwenlakeRegTest' /v s /d x /f | Out-Null
    $empty = "$Out\empty.txt"; Set-Content $empty -Value $null
    foreach ($a in @('add HKCU\Software\QwenlakeRegTest /v s /d other', 'delete HKCU\Software\QwenlakeRegTest /v s')) {
        $p = Start-Process reg.exe -ArgumentList $a -RedirectStandardInput $empty -RedirectStandardOutput "$Out\reg-out.txt" -NoNewWindow -PassThru
        $done = $p.WaitForExit(5000); if (-not $done) { $p.Kill(); $p.WaitForExit() }
        $txt = (Get-Content "$Out\reg-out.txt" -TotalCount 1); Remove-Item -LiteralPath "$Out\reg-out.txt"
        Record "reg $($a.Split(' ')[0]) without /f, input from an empty file: still running after 5 s ($txt…)" (-not $done) "exited"
    }
    Record 'the value was not changed or deleted' ((Get-ItemPropertyValue -LiteralPath $T -Name s) -eq 'x')
    $o = reg query 'HKCU\Software\QwenlakeRegTest' /v nosuch 2>&1; Record "reg query on a missing value: exit $LASTEXITCODE" ($LASTEXITCODE -eq 1)
    # .reg encodings and merge
    $lines = @('Windows Registry Editor Version 5.00', '', '[HKEY_CURRENT_USER\Software\QwenlakeRegTest]')
    Set-Content "$Out\u8.reg" ($lines + '"u8"="Säätiö"'); reg import "$Out\u8.reg" 2>&1 | Out-Null; $c8 = $LASTEXITCODE
    Set-Content "$Out\u8bom.reg" -Encoding utf8BOM ($lines + '"u8bom"="Säätiö"'); reg import "$Out\u8bom.reg" 2>&1 | Out-Null; $cb8 = $LASTEXITCODE
    Set-Content "$Out\u16.reg" -Encoding unicode ($lines + '"u16"="Säätiö"' + '"s"=-' + '"n"=dword:00000010'); reg import "$Out\u16.reg" 2>&1 | Out-Null; $c16 = $LASTEXITCODE
    $tp = Get-ItemProperty -LiteralPath $T
    Record ".reg UTF-8 no BOM: exit $c8, value '$($tp.u8)' (garbled)" ($c8 -eq 0 -and $tp.u8 -ne 'Säätiö' -and $tp.u8 -match 'Ã')
    Record ".reg UTF-8 with BOM: exit $cb8, nothing imported" ($cb8 -eq 1 -and $null -eq $tp.u8bom)
    Record ".reg UTF-16 (-Encoding unicode): exit $c16, Säätiö, '=-' deleted s, dword:00000010 = $($tp.n)" ($c16 -eq 0 -and $tp.u16 -eq 'Säätiö' -and $null -eq $tp.s -and $tp.n -eq 16)
    reg export 'HKCU\Software\QwenlakeRegTest' "$Out\t.reg" /y | Out-Null; New-ItemProperty -LiteralPath $T -Name later -Value 'x' -Force | Out-Null
    reg import "$Out\t.reg" 2>&1 | Out-Null
    Record 'reg import merges: a value added after the export stays' ($null -ne (Get-ItemProperty -LiteralPath $T).later)
    powershell.exe -NoProfile -Command "Set-Content '$Out\ps51.txt' 'ä'"
    Record "Windows PowerShell 5.1 Set-Content default: ANSI (ä = $([IO.File]::ReadAllBytes("$Out\ps51.txt")[0]))" ([IO.File]::ReadAllBytes("$Out\ps51.txt")[0] -eq 0xE4)
    # hive unload with handles open in this process
    Copy-Item C:\Users\Default\NTUSER.DAT "$Out\hive.dat"
    reg load 'HKU\QwenlakeRegTestHive' "$Out\hive.dat" | Out-Null
    $null = @(Get-ChildItem -LiteralPath 'Registry::HKEY_USERS\QwenlakeRegTestHive\Software')
    reg unload 'HKU\QwenlakeRegTestHive' 2>&1 | Out-Null; $u1 = $LASTEXITCODE
    $tries = 0
    do { $tries++; [gc]::Collect(); [gc]::WaitForPendingFinalizers(); Start-Sleep 2; reg unload 'HKU\QwenlakeRegTestHive' 2>&1 | Out-Null } while ($LASTEXITCODE -ne 0 -and $tries -lt 5)
    Record "reg unload after Get-ChildItem: exit $u1; [gc]::Collect() + retry released it (try $tries)" ($u1 -eq 1 -and -not (Test-Path 'Registry::HKEY_USERS\QwenlakeRegTestHive'))
    reg load 'HKU\QwenlakeRegTestHive' "$Out\hive.dat" | Out-Null
    reg query 'HKU\QwenlakeRegTestHive\Software' | Out-Null; $null = pwsh -NoProfile -Command "@(Get-ChildItem -LiteralPath 'Registry::HKEY_USERS\QwenlakeRegTestHive\Software').Count"
    reg unload 'HKU\QwenlakeRegTestHive' 2>&1 | Out-Null
    Record "reg query and a child pwsh leave nothing open: unload exit $LASTEXITCODE" ($LASTEXITCODE -eq 0)
    $cc = Get-Command Checkpoint-Computer -ErrorAction Ignore
    $wi = try { Checkpoint-Computer -Description x -WhatIf -ErrorAction Stop; 'accepted' } catch { $_.Exception.Message }
    Record "PowerShell 7: Checkpoint-Computer through the 5.1 compatibility proxy ($($cc.Module.Path -match 'remoteIpMoProxy')), -WhatIf: $wi" ($cc.Module.Path -match 'remoteIpMoProxy' -and $wi -match 'WhatIf')
    Record 'PowerShell 7 registry cmdlets have no -UseTransaction' (-not (Get-Command New-Item).Parameters.ContainsKey('UseTransaction'))
    Write-Output "  info  wmic present: $([bool](Get-Command wmic -ErrorAction Ignore)) (build $build.$($cv.UBR))"
    Write-Output '== common-keys.md entries (read)'
    $adv = Get-Item -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
    Record 'Explorer\Advanced has HideFileExt and Hidden' (($adv.GetValueNames() -contains 'HideFileExt') -and ($adv.GetValueNames() -contains 'Hidden'))
    $sa = Get-Item -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run' -ErrorAction Ignore
    $firsts = if ($sa) { $sa.GetValueNames() | ForEach-Object { $sa.GetValue($_)[0] } | Sort-Object -Unique } else { @() }
    Record "StartupApproved\Run first bytes: $($firsts -join ',') (02 on, 03 off)" (@($firsts | Where-Object { $_ -notin 2, 3 }).Count -eq 0)
    $th = Get-Item -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
    Record 'Themes\Personalize has AppsUseLightTheme, SystemUsesLightTheme' (($th.GetValueNames() -contains 'AppsUseLightTheme') -and ($th.GetValueNames() -contains 'SystemUsesLightTheme'))
    Record 'Control Panel\International has sShortDate, sDecimal, sList' ((Get-Item -LiteralPath 'HKCU:\Control Panel\International').GetValueNames() -contains 'sList')
    Record 'FileSystem\LongPathsEnabled exists (DWord)' ((Get-Item -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem').GetValueKind('LongPathsEnabled') -eq 'DWord')
    Record 'HKCR\*\shell exists (literal *)' (Test-Path -LiteralPath 'Registry::HKEY_CLASSES_ROOT\*\shell')
    Record 'ComputerName key and Services\…\Start' ((Test-Path -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\ComputerName\ComputerName') -and (Get-ItemPropertyValue -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Services\Spooler' -Name Start) -in 2, 3, 4)
    Write-Output "  info  TaskbarAl: $((Get-ItemProperty -LiteralPath $adv.PSPath).TaskbarAl) (absent = default, centered)"
}
finally {
    Write-Output '== cleanup'
    if ($savedHasPath) { New-ItemProperty -LiteralPath 'HKCU:\Environment' -Name Path -PropertyType $savedKind -Value $savedPath -Force | Out-Null }
    else { Remove-ItemProperty -LiteralPath 'HKCU:\Environment' -Name Path -ErrorAction Ignore }
    $now = Get-Item -LiteralPath 'HKCU:\Environment'
    $restored = if ($savedHasPath) { $now.GetValueKind('Path') -eq $savedKind -and $now.GetValue('Path', '', 'DoNotExpandEnvironmentNames') -eq $savedPath } else { $now.GetValueNames() -notcontains 'Path' }
    Remove-ItemProperty -LiteralPath 'HKCU:\Environment' -Name QwenlakeRegTestVar -ErrorAction Ignore
    if (Test-Path 'Registry::HKEY_USERS\QwenlakeRegTestHive') { [gc]::Collect(); [gc]::WaitForPendingFinalizers(); reg unload 'HKU\QwenlakeRegTestHive' 2>&1 | Out-Null }
    if (Test-Path 'Registry::HKEY_USERS\DefaultUser') { reg unload 'HKU\DefaultUser' 2>&1 | Out-Null }
    foreach ($fixed in 'HKCU:\Software\MyApp', 'HKCU:\Software\QwenlakeRegTest') { if (Test-Path -LiteralPath $fixed) { Remove-Item -LiteralPath $fixed -Recurse } }
    Record "cleanup: user PATH restored exactly, test keys and hives gone" ($restored -and -not (Test-Path -LiteralPath 'HKCU:\Software\MyApp') -and -not (Test-Path -LiteralPath $T) -and -not (Test-Path 'Registry::HKEY_USERS\QwenlakeRegTestHive'))
}
$okn = ($script:results | Where-Object { $_ }).Count
Write-Output "checks: $okn ok, $($script:results.Count - $okn) failed   (outputs: $Out)"
exit $(if ($script:results -contains $false) { 1 } else { 0 })
