# cmd.exe commands

From PowerShell, run them through `cmd /c '…'` (built-ins like `dir`, `del`, `rmdir`, `copy`
exist only inside cmd) or directly (`robocopy`, `findstr`, `where.exe`, `fc.exe` are programs).

```powershell
# dir /s /b: every file, full paths
@(cmd /c 'dir /s /b logs\*.log').Count
# findstr /s /i: case-insensitive search in files (no UTF-8: misses non-ASCII text)
findstr /s /i /n error logs\*.log
# where.exe: every match on PATH, in order (PowerShell's `where` is Where-Object)
where.exe cmd
# fc.exe: line comparison, exit 1 when files differ
fc.exe notes.txt crlf.txt | Out-Null; "fc exit $LASTEXITCODE"
# robocopy: mirror a folder; exit codes below 8 mean success
robocopy logs robo-copy /E /NJH /NJS /NP /NFL /NDL | Out-Null; "robocopy exit $LASTEXITCODE"
robocopy logs robo-copy /E /NJH /NJS /NP /NFL /NDL | Out-Null; "robocopy again exit $LASTEXITCODE"
cmd /c 'rmdir /s /q robo-copy'; Test-Path -LiteralPath robo-copy
```

| Command | Notes |
|---|---|
| `dir /s /b` | full paths, recursive; hidden files need `/a` |
| `findstr` | regex subset, `/s` recursive, `/i`, `/n`, `/c:"two words"`; **no UTF-8**: a non-ASCII search in a UTF-8 file found nothing (measured). Use `Select-String` or rg. |
| `del /s /q`, `rmdir /s /q` | no confirmation, no recycle bin |
| `copy`, `xcopy` | prefer robocopy for folders |
| `robocopy src dst /E` | `/MIR` also **deletes** extra files in dst; `/L` = dry run. Exit codes are bit flags: 0 nothing to copy, 1 copied, 2 extra files in dst, 4 mismatches, **8+ failure** (16 = source missing; all measured except 4 and 8). `if ($LASTEXITCODE -ge 8) { throw }`, not `-ne 0`. |
| `fc` | exit 0 same, 1 different; `fc /b` binary |
| `type f` | cat; in PowerShell `type` is `Get-Content` |
| `set`, `setx` | `setx` cuts values at 1024 characters and writes REG_SZ (windows-registry) |
