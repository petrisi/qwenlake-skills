## Windows (not yet verified on a Windows machine)

**tui-test** works the same on Windows (it uses ConPTY): same CLI, sessions, assertions,
screenshots and recordings. Install from the GitHub release archive
(`tui-test-x86_64-pc-windows-msvc`), checking it against the release's SHA-256 digest, or with the
project's installer after reading it (`irm https://tui-test.dev/install.ps1`, then run it). Shells
for `open`: `pwsh`, `powershell`, `cmd`, `bash` (Git Bash/WSL).

```powershell
$S = "myapp-test"
tui-test --session $S run --cols 100 --rows 30 -- myapp.exe
tui-test --session $S expect text "Ready" --timeout 10000
tui-test --session $S key press Enter
tui-test --session $S close
```

Without tui-test there is no tmux: use **WSL** with the Linux recipes for Linux programs;
`pexpect.popen_spawn.PopenSpawn` works for line-based programs only (no terminal, so full-screen
apps don't draw); `pywinpty` + `pyte` gives a real ConPTY terminal with a screen grid. Windows
Terminal itself cannot be scripted for screen capture.
