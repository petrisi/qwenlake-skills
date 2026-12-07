# Common keys

Paths checked by reading on Windows 11 23H2 (2026-12-07) unless marked otherwise. Export before
changing any of them (SKILL.md section 5).

## Autostart

| What | Key |
|---|---|
| Programs at this user's sign-in | `HKCU\Software\Microsoft\Windows\CurrentVersion\Run` |
| All users (64-bit / 32-bit programs) | `HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Run`, `HKLM\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run` |
| Once, then removed | `…\RunOnce` beside each `Run` |
| Turned off in Task Manager/Settings | `HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run` (binary; first byte 02 = on, 03 = off) |

```powershell
Get-ItemProperty -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' | Select-Object * -ExcludeProperty PS*
Get-CimInstance Win32_StartupCommand | Select-Object Name, Command, Location, User
```

Autostart also comes from the Startup folders, scheduled tasks (`Get-ScheduledTask`) and services;
the Run keys are only part of it.

## Explorer and desktop settings (HKCU)

| Setting | Key and value |
|---|---|
| Show file extensions | `HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced` `HideFileExt` DWORD 0 |
| Show hidden files | same key, `Hidden` DWORD 1 (2 = hide) |
| Taskbar alignment (Windows 11) | same key, `TaskbarAl` DWORD 0 = left, 1 = center |
| Dark mode for apps / system | `HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize` `AppsUseLightTheme`, `SystemUsesLightTheme` DWORD 0 = dark |
| Date and number formats | `HKCU\Control Panel\International` (`sShortDate`, `sDecimal`, `sList`, …) |

- Explorer reads most of these at start: restart it (`Stop-Process -Name explorer`; it starts
  again by itself) or sign out. Settings changed through the registry don't notify open apps.
- `sList` is the list separator Excel uses for CSV (`;` in Finnish and most European locales).
  Change formats in Settings rather than here: Settings keeps the related values consistent.

## Windows 11: tweaks that no longer work (or stopped)

- **Taskbar at the top or side** (`StuckRects3`): not supported since Windows 11; on 22H2 and later
  the value is reset when Explorer starts (Microsoft Q&A, user reports; not tested here).
- **Classic context menu** (`HKCU\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32`
  with an empty default value): worked from 21H2 until the November 2026 update brought a new
  context menu engine to 24H2, 25H2 and 26H2, which ignores it (pureinfotech, Microsoft Tech
  Community, November 2026; not tested here). Shift+right-click or "Show more options" still opens
  the classic menu. Don't promise the tweak works; check the build.
- **Default apps** (`HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\.ext\UserChoice`,
  `…\Shell\Associations\UrlAssociations\https\UserChoice`): the `Hash` value is checked, so a
  written `ProgId` is ignored and Windows resets the default. Since February 2024 (KB5034765) the
  UCPD driver blocks writes to the http, https and .pdf UserChoice keys outright. Change defaults
  in Settings > Apps > Default apps; organisations use a default associations XML through policy.

## Policies

- Machine: `HKLM\SOFTWARE\Policies\…`, user: `HKCU\Software\Policies\…`; older ones under
  `…\Microsoft\Windows\CurrentVersion\Policies\…`.
- A value there that a Group Policy (domain or local) manages is written back at the next refresh
  (`gpupdate /force` forces one). Check what policy applies: `gpresult /h report.html` (elevated
  for computer settings). On a machine without managed policy, a value set directly stays.
- Windows Home has no gpedit.msc; there the registry is the only way. Some policies apply only to
  Enterprise/Education (each policy's documentation lists its editions).

## System

| What | Key |
|---|---|
| Windows version and edition | `HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion`: `CurrentBuild` (22000+ = Windows 11), `UBR` (update revision), `DisplayVersion`, `EditionID`. `ProductName` says Windows 10 on 11. |
| Long paths | `HKLM\SYSTEM\CurrentControlSet\Control\FileSystem` `LongPathsEnabled` DWORD 1. Helps only programs whose manifest declares `longPathAware`; Explorer and many others still stop at 260 characters (Microsoft Learn). Takes effect for programs started afterwards. |
| Restore point frequency | `HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore` `SystemRestorePointCreationFrequency` DWORD minutes; missing = 1440 (24 h); 0 = no limit (Microsoft Learn, SRSetRestorePoint). |
| Computer name | `HKLM\SYSTEM\CurrentControlSet\Control\ComputerName\ComputerName` (read only: rename with `Rename-Computer`). |
| Services | `HKLM\SYSTEM\CurrentControlSet\Services\<name>` `Start` 2 auto, 3 manual, 4 disabled. Use `Set-Service`/`sc.exe config` rather than the value. |

## Classes and associations (HKCR)

`HKEY_CLASSES_ROOT` is a merged view of `HKLM\SOFTWARE\Classes` and `HKCU\Software\Classes`
(the user's wins). Write to `HKCU\Software\Classes\…` for this user, `HKLM\SOFTWARE\Classes\…` for
all. Writing through HKCR goes to HKCU when the key exists there, otherwise to HKLM (Microsoft Learn, "Merged View of HKEY_CLASSES_ROOT"). Shell entries for every
file live under a key literally named `*`: use `-LiteralPath 'Registry::HKEY_CLASSES_ROOT\*\shell'`.
