---
name: windows-registry
description: Read, search and edit the Windows registry safely from PowerShell and reg.exe - backups (reg export/import, .reg files and their encoding), restoring a key exactly, value types (DWORD, QWORD, REG_SZ, REG_EXPAND_SZ, REG_MULTI_SZ, binary), editing PATH and other environment variables without breaking %VARIABLES%, 32-bit and 64-bit views (WOW6432Node), HKCR/HKU and keys named *, other users' and the default profile's hives (reg load/unload), installed programs (Uninstall keys), autostart (Run keys), Explorer settings, policies, file associations, the Windows version, long paths, restore points. Not for Group Policy design, Windows Update or drivers (windows-update-and-drivers), or Linux configuration.
compatibility: Windows 10 and 11 (tested on Windows 11 23H2 and read checks on 25H2), PowerShell 7.4+ (Windows PowerShell 5.1 differences noted); reg.exe.
metadata:
  platforms: windows
  requires-bins-windows: reg
  verified-windows: "2026-12-07"
  tags: registry, regedit, reg.exe, reg query, reg add, reg delete, reg export, reg import, .reg file, hkey_local_machine, hklm, hkcu, hkcr, hku, hkey_users, registry key, registry value, dword, qword, reg_sz, reg_expand_sz, reg_multi_sz, get-itemproperty, set-itemproperty, new-itemproperty, registry backup, restore registry, wow6432node, 32-bit registry, ntuser.dat, default user profile, reg load, environment variable, user path, system path, setx, uninstall key, installed programs, run key, startup programs, programs that start automatically at login, autostart, explorer settings, group policy registry, file association, userchoice, longpathsenabled, windows version, productname windows 10, restore point
  sources: "Microsoft Learn (reg commands, registry value types, Environment Variables and WM_SETTINGCHANGE, Maximum Path Length Limitation, SRSetRestorePoint, PowerShell 5.1 vs 7 differences), Microsoft support KB5067470 (WMIC removal), UCPD reports (Feb 2024 KB5034765), November 2026 context-menu reports (pureinfotech, Microsoft Tech Community); every block and claim tested 2026-12-07 on Windows 11 Pro 23H2 (22631) with PowerShell 7.7, version and PATH reads also on 25H2 (26200)"
---

# Windows registry

## 1. Rules before any change

- **Never `New-Item -Force` on a key that may exist: it empties it.** All its values and subkeys
  are deleted and the key is created again (tested in PowerShell 7.7 and 5.1). Create a key only
  when it is missing: `if (-not (Test-Path -LiteralPath $k)) { New-Item -Path $k -Force | Out-Null }`
  (`-Force` then creates missing parents and leaves existing parents alone). `reg add <key> /f`
  keeps existing values (it sets an empty default value).
- **Export the key first** (`reg export`, section 5) and keep the file until the change is checked.
  A change made with PowerShell or reg.exe has no undo.
- **Use `-LiteralPath`** for registry paths in PowerShell. The registry provider treats `*`, `?` and
  `[` as wildcards, and real key names contain them: `HKEY_CLASSES_ROOT\*` (shell entries for all
  files) as `-Path` matched **4399 keys** in a test, as `-LiteralPath` exactly one. A
  `Remove-Item -Recurse` on such a path deletes every match. Try a removal with `-WhatIf` first.
- **reg.exe: always `/f` on `add`, `delete` and `import` in scripts.** Without it, `reg add` over an
  existing value and `reg delete` ask "(Yes/No)?" and never finish without a console: with input
  from `nul` they print the question in an endless loop (measured: still running after 5 minutes,
  155 MB of output).
- **Create values with an explicit type** (`New-ItemProperty -PropertyType … -Force` or
  `Set-ItemProperty -Type …`, section 3). `Set-ItemProperty` without `-Type` **changes the type of
  an existing value** when the new value doesn't convert: `'abc'` written to a DWORD turned it into
  REG_SZ without an error (`'7'` kept the DWORD).
- HKLM and other users' keys need an elevated shell. Elevating with another account's credentials
  (a standard user plus an admin password) also changes **HKCU to the admin's**: settings meant for
  the signed-in user land in the wrong profile. Check with `whoami` before writing HKCU.
- Leave alone: keys owned by TrustedInstaller (don't take ownership to edit them), `UserChoice`
  under file associations (hash-protected; for http, https and .pdf a driver, UCPD, blocks the
  write since February 2024: change defaults in Settings), and SAM/SECURITY.
- Values under `…\Policies\…` are Group Policy: a domain or local policy writes them back at the
  next refresh. Change the policy (gpedit.msc on Pro/Enterprise, or the domain GPO) instead.

## 2. Reading

```powershell
Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' | Select-Object ProductName, DisplayVersion, CurrentBuild, UBR, EditionID
Get-ItemPropertyValue -LiteralPath 'HKCU:\Control Panel\International' -Name sShortDate
(Get-Item -LiteralPath 'HKCU:\Environment').GetValueKind('Path')
Get-ChildItem -LiteralPath 'Registry::HKEY_CLASSES_ROOT\.txt'
reg query 'HKCU\Control Panel\International' /v sShortDate
reg query 'HKCU\Control Panel' /s /f 'Short' /v
```

- **The Windows version**: `ProductName` says **"Windows 10 Pro" on Windows 11** (seen on 23H2 and
  25H2). Windows 11 is `CurrentBuild` 22000 or higher; `DisplayVersion` is 23H2, 25H2, …;
  `(Get-CimInstance Win32_OperatingSystem).Caption` gives the right name.
- PowerShell has drives only for **HKLM and HKCU**. Others through the provider path:
  `Registry::HKEY_CLASSES_ROOT\…`, `Registry::HKEY_USERS\…`.
- `Test-Path` tests keys, not values. A value: `(Get-Item -LiteralPath $k).GetValueNames() -contains 'Name'`.
  A missing value makes `Get-ItemPropertyValue` fail; reg query exits 1, also when `/f` finds
  nothing. `/f` searches key names, `/v` value names, `/d` data (default: all three).
- The unnamed default value is `(default)` in `Get-ItemProperty` and `''` for `GetValue('')`; set
  it with `Set-Item -LiteralPath $k -Value …`.
- **32-bit view**: 32-bit programs see `HKLM\SOFTWARE\WOW6432Node\…` as `HKLM\SOFTWARE\…`. 64-bit
  PowerShell reads WOW6432Node directly, `reg … /reg:32` and `/reg:64` choose the view, and .NET
  `[Microsoft.Win32.RegistryKey]::OpenBaseKey('LocalMachine', 'Registry32')` opens it.

Installed programs are in three places (on the test machine 41 + 103 + 13 entries):

```powershell
$uninstall = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*'
Get-ItemProperty -Path $uninstall -ErrorAction Ignore | Where-Object DisplayName | Sort-Object DisplayName | Select-Object DisplayName, DisplayVersion, Publisher, UninstallString
```

(Here `-Path` and `*` are on purpose: every subkey.) Store apps (MSIX) are not there:
`Get-AppxPackage`. `winget list` combines both.

## 3. Writing values

| Type | PowerShell `-PropertyType` / `-Type` | reg.exe `/t` | Value |
|---|---|---|---|
| REG_SZ | `String` | `REG_SZ` | text |
| REG_EXPAND_SZ | `ExpandString` | `REG_EXPAND_SZ` | text with `%VAR%`, expanded when read |
| REG_MULTI_SZ | `MultiString` | `REG_MULTI_SZ` (`/d 'a\0b'`) | string array |
| REG_DWORD | `DWord` | `REG_DWORD` (`/d 16` or `0x10`) | 32-bit number |
| REG_QWORD | `QWord` | `REG_QWORD` | 64-bit number |
| REG_BINARY | `Binary` | `REG_BINARY` (`/d 0a0b`) | `[byte[]]` |

```powershell
$key = 'HKCU:\Software\MyApp'
if (-not (Test-Path -LiteralPath $key)) { New-Item -Path $key -Force | Out-Null }
reg export 'HKCU\Software\MyApp' ".\MyApp-$(Get-Date -Format yyyyMMdd-HHmmss).reg" /y
New-ItemProperty -LiteralPath $key -Name Enabled -PropertyType DWord -Value 1 -Force | Out-Null
New-ItemProperty -LiteralPath $key -Name Owner -PropertyType String -Value 'Säätiö' -Force | Out-Null
New-ItemProperty -LiteralPath $key -Name Folders -PropertyType MultiString -Value 'C:\a', 'D:\b' -Force | Out-Null
Set-ItemProperty -LiteralPath $key -Name Enabled -Value 0 -Type DWord
reg add 'HKCU\Software\MyApp' /v Limit /t REG_DWORD /d 0x10 /f
$k = Get-Item -LiteralPath $key; $k.GetValueNames() | ForEach-Object { '{0} {1} = {2}' -f $_, $k.GetValueKind($_), ($k.GetValue($_, $null, 'DoNotExpandEnvironmentNames') -join ';') }
```

- The `if (-not (Test-Path …))` line matters: `New-Item -Force` alone would empty an existing key
  (section 1).
- `New-ItemProperty` without `-Force` fails on an existing value ("The property already exists").
- `Set-ItemProperty` with a new name: a string becomes REG_SZ, an `[int]` REG_DWORD, a `[long]`
  REG_QWORD. Give `-Type` rather than relying on that.
- Delete: `Remove-ItemProperty -LiteralPath $k -Name X`; a key with its subkeys:
  `Remove-Item -LiteralPath $k -Recurse` (export first, `-WhatIf` first).
- Read it back after writing (the last line above prints names, types and raw values).

## 4. PATH and other environment variables

User variables are in `HKCU\Environment`, system ones in
`HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Environment`. Windows creates PATH as
**REG_EXPAND_SZ** with entries like `%SystemRoot%\system32`. Two common ways destroy that:

- `Get-ItemProperty` and `$env:Path` return the **expanded** text: writing it back freezes every
  `%…%` entry. Read the raw text with `.GetValue('Path', $null, 'DoNotExpandEnvironmentNames')`.
- `[Environment]::SetEnvironmentVariable(…, 'User'|'Machine')` writes **REG_SZ** even when the text
  contains `%` and even over an existing REG_EXPAND_SZ value (tested, .NET in PowerShell 7.7):
  `%…%` entries then stop expanding. `setx` also cuts values at 1024 characters (Microsoft docs). On the test machine both PATH values had already been turned into REG_SZ.

Add a folder to the user PATH, keeping the type and the raw entries:

```powershell
$envKey = Get-Item -LiteralPath 'HKCU:\Environment'
$raw = $envKey.GetValue('Path', '', 'DoNotExpandEnvironmentNames')
$kind = if ($envKey.GetValueNames() -contains 'Path') { $envKey.GetValueKind('Path') } else { 'ExpandString' }
$add = '%USERPROFILE%\tools'
if (($raw -split ';') -notcontains $add) {
    reg export 'HKCU\Environment' ".\Environment-$(Get-Date -Format yyyyMMdd-HHmmss).reg" /y
    $new = (@($raw -split ';' | Where-Object { $_ }) + $add) -join ';'
    New-ItemProperty -LiteralPath 'HKCU:\Environment' -Name Path -PropertyType $(if ($new -match '%') { 'ExpandString' } else { $kind }) -Value $new -Force | Out-Null
}
(Get-Item -LiteralPath 'HKCU:\Environment').GetValue('Path', '', 'DoNotExpandEnvironmentNames')
```

- The change reaches **new** processes only. Programs started from Explorer see it after a
  `WM_SETTINGCHANGE` broadcast, or after signing out and in (Microsoft docs, not tested here).
  `[Environment]::SetEnvironmentVariable` sends that broadcast; a registry write doesn't. The
  current shell: set `$env:Path` too.
- The system PATH is the same with `HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment`
  in an elevated shell.

## 5. Backup and restore

```powershell
reg export 'HKCU\Software\MyApp' .\MyApp-backup.reg /y
Remove-Item -LiteralPath 'HKCU:\Software\MyApp' -Recurse
reg import .\MyApp-backup.reg
Get-ChildItem -LiteralPath 'HKCU:\Software\MyApp'
```

- **`reg import` merges**: values added after the export stay. To get the exported state back,
  delete the key first (as above), or list removals in the .reg file.
- reg export writes **UTF-16 LE** (bytes FF FE). A .reg file you write: `Set-Content -Encoding unicode`
  (that's UTF-16 LE). UTF-8 **without** BOM imports with exit 0 but garbles non-ASCII text (Säätiö
  became SÃ¤Ã¤tiÃ¶); UTF-8 **with** BOM fails (exit 1). PowerShell 7's default is UTF-8 without BOM.
- .reg syntax: first line `Windows Registry Editor Version 5.00`, then `[HKEY_CURRENT_USER\…]`,
  `"Name"="text"`, `"N"=dword:00000010` (hex), `"Name"=-` deletes a value, `[-HKEY_…\Key]` deletes
  a key with everything under it. Backslashes and quotes inside strings are doubled/escaped (`\\`, `\"`).
- System-wide safety net: a restore point. `Checkpoint-Computer` is a Windows PowerShell 5.1
  cmdlet; PowerShell 7 runs it through a hidden 5.1 compatibility session (no `-WhatIf`). Windows
  creates at most one per 24 hours by default (`SystemRestorePointCreationFrequency`, minutes) and
  System Restore is often off: check `Get-ComputerRestorePoint` in 5.1. A restore point is not a
  substitute for the export.
- `Start-Transaction` also appears in PowerShell 7 through that compatibility session, but the
  PowerShell 7 registry cmdlets have no `-UseTransaction`: there are no registry transactions in 7.

## 6. Other users and the default profile

Another user's HKCU is their `NTUSER.DAT`, loaded under HKU while they are signed out (elevated):

```powershell
reg load 'HKU\DefaultUser' 'C:\Users\Default\NTUSER.DAT'
reg query 'HKU\DefaultUser\Control Panel\International' /v sShortDate
reg unload 'HKU\DefaultUser'
```

- `C:\Users\Default\NTUSER.DAT` is the template for **new** profiles; existing users don't change.
- **Unload fails with "Access is denied" while handles are open.** `Get-ChildItem` on the loaded
  hive in the same PowerShell keeps it open (tested); `[gc]::Collect(); [gc]::WaitForPendingFinalizers()`
  and a retry after a few seconds released it, not always at the first try. reg query,
  `Test-Path`, a child `pwsh`, or .NET keys closed with `Dispose()` left nothing open: read loaded
  hives that way. Unload before that user signs in again.
- A signed-in user's hive is already at `HKU\<SID>`:
  `Get-CimInstance Win32_UserProfile | Select-Object LocalPath, SID, Loaded`.

## 7. PowerShell 7 vs Windows PowerShell 5.1, and old tools

- Same registry cmdlets in both; 5.1 also has `-UseTransaction` and native `Checkpoint-Computer`.
- 5.1 `Set-Content` writes the ANSI code page by default and `-Encoding UTF8` adds a BOM; for .reg
  files use `-Encoding Unicode` in both.
- **WMIC is gone** from current Windows 11 (KB5067470; not installable as a feature any more since
  the 2026 updates; seen missing on 25H2). Use `Get-CimInstance`.

## 8. More

- `references/common-keys.md` — Run/RunOnce, Explorer settings, file associations and UCPD,
  context menu and taskbar changes that stopped working on Windows 11, long paths, policies,
  restore point frequency, where the Windows version and edition are.
