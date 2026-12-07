## Windows: tui-test

tui-test works the same on Windows (ConPTY): same CLI, sessions, assertions, screenshots and
recordings, also over SSH and without a desktop session. Install (ask first) from the GitHub
release zip, checked against the digest the release API publishes; the binary is not signed:

```powershell
$v = '0.1.1'; $zip = Join-Path $env:TEMP 'tui-test.zip'
Invoke-WebRequest "https://github.com/microsoft/tui-test/releases/download/$v/tui-test-x86_64-pc-windows-msvc.zip" -OutFile $zip
$want = ((Invoke-RestMethod "https://api.github.com/repos/microsoft/tui-test/releases/tags/$v").assets | Where-Object name -eq 'tui-test-x86_64-pc-windows-msvc.zip').digest -replace '^sha256:'
if ((Get-FileHash $zip).Hash -ne $want) { throw 'tui-test download does not match the release digest' }
Expand-Archive -Force $zip "$env:LOCALAPPDATA\Programs\tui-test"
& "$env:LOCALAPPDATA\Programs\tui-test\tui-test.exe" --version
```

A new PATH entry only reaches newly started programs: call it by its path, as below. Programs
under test run directly with `run -- prog args`; a shell with `open --shell pwsh` (or `powershell`,
`cmd`, `bash`), which is what `wait ready` needs (with `run` it reports no prompt).

```powershell
$tt = "$env:LOCALAPPDATA\Programs\tui-test\tui-test.exe"; $S = 'pwsh-test'
& $tt --session $S open --shell pwsh --cols 100 --rows 30
& $tt --session $S wait ready --timeout 20000
& $tt --session $S submit 'cmd /c exit 3; "EXIT=$LASTEXITCODE"'    # single quotes: expanded in the session, not here
& $tt --session $S expect text 'EXIT=3' --timeout 10000
& $tt --session $S screenshot -o "$env:TEMP\pwsh-test.png"
& $tt --session $S close
```

- Exit codes inside a PowerShell session: echo `$LASTEXITCODE` (native programs) or `$?`, as above.
- A PowerShell function that passes its arguments on with `@args` **drops `--`**; call tui-test
  directly, or pass the arguments as an array.
- **`submit` can look like a paste.** Windows consoles have no bracketed paste, so apps that
  detect pastes by timing (qwenlake does) take text plus Enter arriving at once as pasted text with a
  newline: nothing is sent. Use `type` then `key press Enter` for such apps.

## Windows: without tui-test

There is no tmux: use **WSL** with the Linux recipes for Linux programs. In Python,
`pywinpty` + `pyte` (`python -m pip install --user pywinpty pyte`) give a real ConPTY terminal with
a screen grid and colours: `winpty.PtyProcess.spawn([...], dimensions=(rows, cols))`, feed
`p.read()` into `pyte.Stream(pyte.Screen(cols, rows))`, then read `screen.display` and
`screen.buffer[row][col].fg`. `pexpect.popen_spawn.PopenSpawn` has no terminal: line-based
prompts only, full-screen apps don't draw.
