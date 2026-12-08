## Linux notes

- Verified 2026-12-08 on Ubuntu 26.04 headless (no DISPLAY): PNG via VTK offscreen works
  without a display server.
- `--viewer-socket <path>` creates a unix socket for the live viewer.
- `--memory-limit-mb` / `--cpu-limit-s` apply to the worker process (RLIMIT).
- The first call is fast (~3 s cold start).
- Paths: tool env `~/.local/share/uv/tools/build123d-mcp`, shim `~/.local/bin/build123d-mcp`.
- Disk: the full MCP stack is ~1.5 GB on x86_64 (VTK ~560 MB).
