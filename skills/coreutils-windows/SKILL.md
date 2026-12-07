---
name: coreutils-windows
description: Unix command habits on Windows - searching files and text, following a log file, deleting or copying a folder with everything in it, and what ls, cat, grep, find, head, tail, wc, sort, uniq, cut, awk, sed, xargs, rm -rf, cp -r, mkdir -p, touch, chmod, ln -s, which, export, du, df, ps, kill, date, sha256sum, tar, curl and diff become in PowerShell 7 and Windows PowerShell 5.1, the traps that make the obvious translation wrong (aliases that are different commands, UTF-16 output, brackets in paths, case-insensitive matching, native argument quoting, exit codes), and real Unix tools on Windows (uutils coreutils, ripgrep, fd, Git for Windows tools) with what each name actually runs. Also cmd.exe commands (dir, findstr, robocopy). Not for the registry (windows-registry), CSV/JSON processing (data-wrangling) or Linux itself.
compatibility: Windows 10 and 11 with PowerShell 7.4+ (tested 7.7) and Windows PowerShell 5.1; optional uutils coreutils 0.13, ripgrep 16, fd 10 (winget).
metadata:
  platforms: windows
  verified-windows: "2026-12-07"
  tags: bash on windows, unix commands windows, linux commands in powershell, ls, cat, grep, find, head, tail, tail -f, follow log file, watch a log, delete folder recursively, remove directory, wc, sort, uniq, cut, awk, sed, xargs, rm -rf, cp -r, mv, mkdir -p, touch, chmod, ln -s, symlink, which, export, env, du, df, ps, kill, date, sha256sum, tar, curl, diff, select-string, get-childitem, get-content, sort-object, alias, curl alias, invoke-webrequest, utf-16, encoding, crlf, lf, line endings, literalpath, square brackets, lastexitcode, &&, uutils, coreutils, ripgrep, rg, fd, git bash, findstr, robocopy, dir /s
  sources: "Microsoft Learn (about_Aliases, about_Parsing, about_Character_Encoding, about_Redirection, Select-String, Get-ChildItem, robocopy, PowerShell 5.1 vs 7 differences), uutils coreutils 0.13.0, ripgrep 16.0.0 and fd 10.5.2 docs; every block and trap tested 2026-12-07 on Windows 11 23H2 in PowerShell 7.7 and 5.1 (tests/coreutils-windows/run-windows.ps1)"
---

# Unix habits on Windows

## 1. Know the shell first

```powershell
"PowerShell $($PSVersionTable.PSVersion) ($($PSVersionTable.PSEdition))"
foreach ($n in 'curl', 'sort', 'sc', 'where', 'ls', 'rg', 'fd') { $c = Get-Command $n -ErrorAction Ignore | Select-Object -First 1; '{0,-6} {1}' -f $n, $(if (-not $c) { 'not found' } elseif ($c.CommandType -eq 'Alias') { "alias of $($c.Definition)" } else { $c.Source }) }
```

PowerShell 7 (`pwsh`, edition Core) and Windows PowerShell 5.1 (`powershell`, edition Desktop)
differ in exactly the places Unix habits hit. Measured on the same machine:

| | PowerShell 7.7 | Windows PowerShell 5.1 |
|---|---|---|
| `curl`, `wget` | `curl` = curl.exe; no `wget` | **aliases of `Invoke-WebRequest`** |
| `sc` | sc.exe (services) | **alias of `Set-Content`** |
| `>`, `Out-File` | UTF-8, no BOM | **UTF-16 LE** (bytes FF FE) |
| BOM-less UTF-8 file read by `Get-Content` | UTF-8 | **ANSI** (ä → Ã¤): add `-Encoding UTF8` |
| text piped **to** a native program | UTF-8 | **ASCII: ä becomes `?`** |
| native arguments | passed as written | **embedded `"` dropped, empty `''` argument dropped** |
| `&&`, `\|\|` | yes | no (parse error) |
| `Select-String -Raw`, `ForEach-Object -Parallel` | yes | no |
| `Get-Date -UFormat %s` | correct | **wrong by the UTC offset** (+7200 s in UTC+2) |

Both: `ls`, `cat`, `rm`, `cp`, `mv`, `sort`, `where`, `diff`, `echo`, `kill`, `ps`, `tee`, `type`
are aliases of PowerShell cmdlets with different options (`where` = `Where-Object`: use
`where.exe`; `diff` = `Compare-Object`). Write the cmdlet names in scripts, or `.exe` for a
program (`curl.exe`, `where.exe`, `sort.exe`, `tar.exe`).

## 2. Traps (measured in both versions)

- **`[` `]` in names**: `Get-Content '[x].txt'` says the file doesn't exist; `-Path` takes
  wildcards. Use **`-LiteralPath`** for paths you didn't write yourself (also `Test-Path`,
  `Remove-Item`, `Set-Location`).
- **Case-insensitive by default**: `-eq`, `-match`, `-replace`, `Select-String`, `Sort-Object`,
  `Group-Object`, `-contains`. `Sort-Object -Unique` turned `b, a, B` into `a, b`. Case-sensitive:
  `-ceq`, `-cmatch`, `-creplace`, `Select-String -CaseSensitive`, `Sort-Object -CaseSensitive`.
- **`Get-Unique` is not `sort -u`**: it compares case-sensitively and only removes *adjacent*
  duplicates (`a, b, a` stays). Sort first, or use `Sort-Object -Unique`.
- **Line endings**: rewriting a file with `Set-Content` makes every line end in CRLF, also an
  LF file (measured). Keep LF with `[IO.File]::WriteAllText($p, ($lines -join "`n") + "`n")`.
  PowerShell reads both kinds the same.
- **`Get-ChildItem -Include` needs `-Recurse` or a wildcard path**: without, it returned 0 files.
  Use `-Filter` (one pattern, 6× faster on 20000 files) when it is enough.
- **Read-only files**: `Remove-Item` refuses without `-Force`.
- **`cut -d,` must be quoted** when calling a native program: an unquoted comma is PowerShell's
  array operator (`'-d,'`).
- **Exit codes**: native programs set `$LASTEXITCODE`; `$?` is only true/false. robocopy, rg and
  fc don't follow 0 = success (robocopy: below 8 is success; rg: 1 = no match; see
  references/cmd.md).
- **Several commands in one script print objects of different kinds**: PowerShell formats them all
  with the first one's table columns, so later results come out as **blank lines** (measured: a
  process list after a volume table). End each such command with `| Format-Table -AutoSize`
  (or `| Out-String`) when one shell command runs several.
- **Native output encoding**: UTF-8 output of a program (Python, Git, uutils) arrives garbled
  (ä → `├ñ`) while `[Console]::OutputEncoding` is the OEM code page (437 here, both versions).
  Set `[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)` first. (qwenlake's shell
  tool already does this for its PowerShell commands; a plain terminal or script doesn't.)

## 3. Common commands in PowerShell 7

| Unix | PowerShell 7 |
|---|---|
| `ls -la` | `Get-ChildItem -Force` |
| `cat f` | `Get-Content -LiteralPath f` (`-Raw`: one string) |
| `head -n 5 f` / `tail -n 5 f` / `tail -f f` | `Get-Content f -TotalCount 5` / `-Tail 5` / `-Tail 0 -Wait` |
| `grep -rn pat .` | `Get-ChildItem -Recurse -File \| Select-String pat` (`-SimpleMatch` fixed string, `-Context 2,2`, `-NotMatch`, `-List` = `-l`) |
| `find . -name '*.log'` | `Get-ChildItem -Recurse -File -Filter *.log` |
| `wc -l f` | `(Get-Content f \| Measure-Object -Line).Lines` |
| `sort \| uniq -c` | `Group-Object \| Sort-Object Count -Descending \| Select-Object Count, Name` |
| `cut -d, -f2`, `awk '{print $2}'` | `($_ -split ',')[1]`, `($_.Trim() -split '\s+')[1]`; real CSV: `Import-Csv` |
| `sed -i 's/a/b/g' f` | references/recipes.md (in place, line endings kept) |
| `xargs -P4 cmd` | `ForEach-Object -Parallel { … } -ThrottleLimit 4` (7 only) |
| `rm -rf d` | `Remove-Item -LiteralPath d -Recurse -Force` (try `-WhatIf` first) |
| `cp -r a b` / `mv` / `mkdir -p` | `Copy-Item a b -Recurse` (like `cp -r`: into `b\a` when `b` exists; the contents: `a\*`) / `Move-Item` / `New-Item -ItemType Directory -Force` (keeps contents) |
| `touch f` | `if (Test-Path -LiteralPath f) { (Get-Item -LiteralPath f).LastWriteTime = Get-Date } else { New-Item f \| Out-Null }` |
| `chmod`, `chown` | `icacls`, `attrib +R`: a different permission model; read-only is an attribute |
| `ln -s target link` | `New-Item -ItemType SymbolicLink -Path link -Target target` (admin or Developer Mode) |
| `which x` | `Get-Command x -All` (`.Source` for the path) |
| `export X=1`, `env` | `$env:X = '1'` (this session), `Get-ChildItem Env:`; permanent: windows-registry |
| `du -sh d`, `df -h` | `(Get-ChildItem d -Recurse -File -Force \| Measure-Object Length -Sum).Sum / 1MB`, `Get-Volume` |
| `ps aux \| grep x`, `kill -9 N` | `Get-Process x`, `Stop-Process -Id N -Force` (command lines: `Get-CimInstance Win32_Process`) |
| `date +%s`, `date -I` | `[DateTimeOffset]::UtcNow.ToUnixTimeSeconds()`, `Get-Date -Format yyyy-MM-dd` |
| `sha256sum f` | `(Get-FileHash f).Hash.ToLower()` (uppercase by default) |
| `tar`, `curl` | `tar.exe` (bsdtar 3.7, zip too), `curl.exe` |
| `diff a b` | `git diff --no-index a b`, `fc.exe a b`; `Compare-Object` compares sets of lines, not order |
| `seq 1 10`, `basename`, `dirname`, `realpath` | `1..10`, `Split-Path -Leaf`, `Split-Path -Parent`, `Convert-Path` |
| `time cmd`, `sleep 2`, `nproc` | `Measure-Command { cmd }`, `Start-Sleep 2`, `[Environment]::ProcessorCount` |

Side-by-side recipes, all run verbatim in both versions: references/recipes.md. cmd.exe
(`dir /s /b`, `findstr`, `del`, `rmdir /s /q`, `robocopy`): references/cmd.md.

## 4. Real Unix tools

Check before installing, and ask the user before installing anything:

```powershell
foreach ($t in 'rg', 'fd', 'ls.exe', 'head', 'git') { '{0,-7} {1}' -f $t, $(if ($c = Get-Command $t -ErrorAction Ignore | Select-Object -First 1) { $c.Source } else { 'not installed' }) }
```

Install: `winget install --id uutils.coreutils -e`, `BurntSushi.ripgrep.MSVC`, `sharkdp.fd`. A
new terminal sees them (winget adds `%LOCALAPPDATA%\Microsoft\WinGet\Links` to the user PATH).

- **uutils coreutils** (Rust, MIT): the winget package puts 82 tools in the Links folder as
  `head.exe`, `wc.exe`, … There is **no `coreutils` command**. What each name runs then:
  - `head`, `tail`, `wc`, `uniq`, `cut`, `tr`, `du`, `df`, `date`, `touch`, `sha256sum`, `seq`,
    `comm`, `env`: uutils.
  - `ls`, `cat`, `rm`, `cp`, `mv`, `echo`, `tee`, `sort`, `mkdir`: **PowerShell** (alias or
    function) first; `ls.exe`, `cat.exe`, `rm.exe`… reach uutils.
  - **`sort.exe`, `find.exe`, `more`, `whoami`, `hostname`, `timeout`, `expand`: Windows'**
    own (System32 comes first on PATH). uutils sort: by full path
    (`& "$env:LOCALAPPDATA\Microsoft\WinGet\Links\sort.exe"`).
  - No `grep`, `sed`, `awk`, `xargs`, `find` in uutils: use rg, fd, PowerShell.
  - Results matched GNU on the fixtures (`sort -u`, `wc -l`, `uniq -c`, `sha256sum` = `Get-FileHash`,
    `date +%s`, `cut`); CRLF lines are handled.
- **ripgrep (`rg`)**: **always give a path** (`rg pattern .`). Without one, rg reads standard
  input when it isn't a terminal, which is the case in scripts and agent shells: measured, no
  output and exit 1 though the file matched. Exit 1 = no match, 2 = error. It skips hidden files
  and `.gitignore`d ones (`--hidden`, `-uu`).
- **fd**: skips dot-files and ignored files (`-H`, `-I`); prints `sub dir\file` with backslashes.
  On 20000 files: fd 43 ms, `Get-ChildItem -Filter` 192 ms, `-Include` 1218 ms, .NET
  `[IO.Directory]::EnumerateFiles` 10 ms.
- **Git for Windows** has bash and GNU tools in `C:\Program Files\Git\usr\bin`. Don't put that
  folder on the PATH: its `find.exe`, `sort.exe`, `tar.exe`, `timeout.exe`, `whoami.exe`,
  `hostname.exe`, `expand.exe` and `reset.exe` shadow Windows' own (measured list). Call a tool by
  full path, or run a whole bash command: `& 'C:\Program Files\Git\bin\bash.exe' -lc 'grep -c x f'`.
- WSL runs real Linux; busybox-w32 is a single-file alternative (not tested here).

## 5. Habits that keep results right

- Count before and after (`@(…).Count`; `@()` also makes one result a list).
- `-WhatIf` before `Remove-Item -Recurse`, `Move-Item` and wildcards; `-LiteralPath` for
  generated paths.
- Check `$LASTEXITCODE` after native programs, with the program's own meaning (section 2).
- Text for other programs: write UTF-8 explicitly (`-Encoding utf8NoBOM` in 7, `-Encoding UTF8`
  in 5.1 adds a BOM) and say which line endings you wrote.
