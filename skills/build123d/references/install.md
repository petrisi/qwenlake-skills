# build123d: versions, installation, verification, repair

Read this when installing, upgrading or repairing. Day-to-day modeling: `SKILL.md`.
Version-dependent numbers below are **as of 2026-12-08** — re-check PyPI, don't trust them.

## Determine the latest versions

PyPI JSON API is authoritative. PowerShell is the Windows default; the bash form
needs `jq` installed.

```powershell
# PowerShell (Windows default)
(Invoke-RestMethod https://pypi.org/pypi/build123d/json).info | Select-Object version, requires_python
(Invoke-RestMethod https://pypi.org/pypi/build123d-mcp/json).info.version
(Invoke-RestMethod https://pypi.org/pypi/build123d-mcp/json).info.requires_dist   # pins!
(Invoke-RestMethod https://pypi.org/pypi/cadquery-ocp-novtk/json).urls.filename   # wheel matrix
```

```sh
# bash (requires jq)
curl -s https://pypi.org/pypi/build123d/json          | jq -r '.info.version, .info.requires_python'
curl -s https://pypi.org/pypi/build123d-mcp/json      | jq -r '.info.version'
curl -s https://pypi.org/pypi/build123d-mcp/json      | jq -r '.info.requires_dist[]'
curl -s https://pypi.org/pypi/cadquery-ocp-novtk/json | jq -r '.urls[].filename'
```

- As of 2026-12-08: build123d **0.14.0**, `requires_python >=3.11,<3.15` (0.11–0.14);
  build123d-mcp stable **0.3.91** (0.4.0rc1 exists as prerelease); OCP 8.0.1.1.0 wheels
  for cp311–cp314 on win_amd64, manylinux x86_64/aarch64, macOS arm64/x86_64.
- **Prereleases**: list `.releases` keys, or `pip index versions --pre build123d-mcp`.
  Default installs resolve the newest *stable*.
- **The pin**: build123d-mcp 0.3.91 requires `build123d>=0.10,<0.14`, so the MCP server
  installs build123d 0.13.0 even though 0.14.0 is out — a deliberate upstream cap, not
  a bug. If MCP resolves an older build123d than PyPI latest, that is why. For the
  newest build123d, script against it directly outside MCP.
- **No OCP wheel for your interpreter** (check the wheel matrix): do not attempt a
  source build — pick a supported Python instead.
- Changelogs / Windows fixes: github.com/gumyr/build123d/releases and
  github.com/pzfreo/build123d-mcp/releases.

## Install options

| Shape | Command | When |
|---|---|---|
| uv tool (user-wide, persistent) | `uv tool install --python 3.12 build123d-mcp` | default for an MCP backend + CLI anywhere |
| uvx / uv tool run (ephemeral) | `uvx build123d-mcp@latest` | trying the server only — see warning below |
| Project venv | `uv venv --python 3.12 .venv` then `uv pip install build123d-mcp` | project-pinned stack, scripts + server together |
| pipx | `pipx install --python 3.12 build123d-mcp` | same model as uv tool, slower resolve |
| Scripting only, no install | `uv run --python 3.12 --with build123d python script.py` | one-off parametric scripts / exports |

- **Never register `uvx build123d-mcp@latest` in mcp.json.** qwenlake trust is tied to
  the command line, which for uvx never changes — a trusted uvx entry would silently
  run every new upstream release. Register a pinned `uv tool install` shim instead
  (its command line is stable; upgrades are explicit `uv tool upgrade` actions).
- **Python choice**: 3.12 is the upstream CI reference; 3.13/3.14 have OCP wheels but
  less CI coverage. `--python 3.12` reuses an installed interpreter or uv downloads a
  managed CPython automatically.
- **Prerelease / exact version**: `uv tool install --prerelease allow build123d-mcp==0.4.0rc1`,
  or pin inside a venv with `uv pip install build123d-mcp==…`.
- **Lifecycle**: `uv tool list`, `uv tool upgrade build123d-mcp`,
  `uv tool uninstall build123d-mcp` (removes env + shim cleanly). In a venv:
  `uv pip install --upgrade build123d-mcp`.
- **MCP-only vs library-only**: `build123d-mcp` pulls build123d + VTK + analysis deps;
  for headless scripting without a server, install just `build123d`.
- Sizes as of 2026-12-08: first install downloads ~130 MB of wheels (OCP ~46 MB,
  VTK ~77 MB); OCP ≈175 MB installed; full MCP stack ≈400–600 MB on Windows, ≈1.5 GB on Linux
  x86_64 (VTK alone ≈560 MB). uv hardlinks wheels
  from its cache, so repeat installs of the same versions are cheap on disk.

## What `uv tool install` creates

An isolated venv per tool under `uv tool dir` (Windows:
`%APPDATA%\uv\tools\build123d-mcp`; Linux: `~/.local/share/uv/tools/…`) plus a shim in
`uv tool dir --bin` (e.g. `~/.local/bin/build123d-mcp`, on PATH). Nothing touches
system/site Python or other projects; each tool resolves its own pins. The interpreter
is borrowed via `pyvenv.cfg`: uninstalling that Python breaks the tool until re-pointed
(`uv tool install --python <ver> --reinstall build123d-mcp`).

## Registering with MCP clients

- **qwenlake**: the stdio + `"lifetime": "session"` entry shown in `SKILL.md`, with the
  absolute shim path from `uv tool dir --bin`. After verification, optionally
  `qwenlake mcp trust build123d` (a changed command/URL untrusts it again).
- **Other stdio clients**: `command: "build123d-mcp"` or the absolute shim path, no args.
- **HTTP variant** (`--transport http --host 127.0.0.1 --port <port>`, URL `…/mcp`):
  only when a client cannot do stdio or several clients must share one session. The
  port has no authentication and something must keep the process alive; the
  "HTTP server as a background job" pattern dies with the session and leaves a dead
  port entry in mcp.json — prefer stdio + session lifetime.

## Complete and verify the installation

Run in order; each step proves one layer. Steps 2–6 must run inside a qwenlake
session (the agent's own commands, or `!qwenlake mcp …` typed at the prompt): a
session-held server refuses `qwenlake mcp` from a plain terminal. The first contact in a
session asks for approval once; set timeouts as in `SKILL.md`.

1. **CLI**: `build123d-mcp --version` → expected version.
2. **Registration**: `qwenlake mcp servers` shows the entry; `qwenlake mcp tools build123d`
   lists tools (48 as of 2026-12-08) and starts the session-held server.
3. **Pipelines**: `qwenlake mcp call build123d version '{}'` and `health_check '{}'`
   → all four pipelines ok.
4. **Model + persistence**: `execute` with `from build123d import *` /
   `part = Box(20,20,10) - Cylinder(4,10)` / `show(part, "test_cube")` → volume
   ≈3497 mm³, 7 faces. Then a **separate** call `session_state '{}'` must still show
   `test_cube` (proves session lifetime; plain stdio-per-call would be empty).
5. **See + export**: `render_view {"objects":"test_cube","save_to":"<abs>/test.png"}`
   (look at the PNG); `export {"format":"step,stl","filename":"<abs>/test_cube"}`
   → .step + .stl on disk.
6. **Reset**: `qwenlake mcp stop build123d` → next call starts fresh (state gone).
7. **Headless library** (no MCP):
   `uv run --python 3.12 --with build123d python -c "from build123d import *; print(Box(1,1,1).volume)"`
   → ≈1.0.

## Troubleshooting

| Symptom | Cause / fix |
|---|---|
| First `execute`/`health_check` hangs or times out | kernel/worker startup: long timeout, read `session_state` before repeating a change. Pre-0.3.87 on Windows the stdio worker inherited protocol pipes → upgrade, or `BUILD123D_IN_PROCESS=1` / `--in-process` |
| "Worker process failed to start" | sandboxed host blocks subprocess creation → `--in-process` (degraded mode) |
| Install tries to compile OCP / no wheel | interpreter outside the wheel matrix → reinstall with a supported `--python` |

## OS notes

- uv/pip commands are identical across Windows/Linux/macOS; only paths differ —
  `uv tool dir` and `uv tool dir --bin` print the real ones.
- Upstream CI reference: Linux + Windows on Python 3.12; other combinations are less
  exercised. Linux/macOS additionally support the live viewer socket.
