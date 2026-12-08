## Windows notes

- PNG via VTK offscreen verified working (Windows 10, 2026-12-08).
- The first call after a cold start can take up to ~40 s: pass `--timeout`.
- Live viewer (`--viewer-socket`) is POSIX-only: unavailable on Windows.
- `--memory-limit-mb` / `--cpu-limit-s` are RLIMIT-based: no-ops on Windows.
- Paths: tool env `%APPDATA%\uv\tools\build123d-mcp`, shim
  `%USERPROFILE%\.local\bin\build123d-mcp.exe`. In mcp.json, escape the backslashes
  (`"C:\\Users\\<you>\\.local\\bin\\build123d-mcp.exe"`) or use forward slashes.
- PyPI checks: use the PowerShell form in `references/install.md` (no jq needed).
