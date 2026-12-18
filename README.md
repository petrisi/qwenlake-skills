# qwenlake-skills

Skills for [qwenlake](https://github.com/petrisi/qwenlake) in the
[Agent Skills](https://agentskills.io) format: procedures and tool knowledge for development,
design and media, and systems management on Linux and Windows.

```sh
qwenlake skill sync      # clone or update this pack
qwenlake skill list      # skills available on this machine
```

Licensed under the Apache License 2.0 (see LICENSE).

The skills are plain `SKILL.md` folders and can be used by other Agent Skills compatible tools;
the OS-specific parts and metadata below are qwenlake conventions.

## Layout

```
skills/<name>/
  SKILL.md              # what, when, procedure, safety, verification (OS-neutral)
  platform/linux.md     # Linux commands and pitfalls (appended on Linux)
  platform/windows.md   # Windows commands and pitfalls (appended on Windows)
  references/           # optional depth, linked from SKILL.md
  scripts/              # optional helpers (.sh and .ps1 pairs)
tests/<name>/           # scenario tests (run in throwaway containers or VMs)
eval/queries.toml       # retrieval eval: realistic requests → expected skill
```

## Metadata (string values)

| Key | Meaning |
|---|---|
| `tags` | comma-separated search keywords |
| `platforms` | `linux, windows`; the skill is hidden on other OSes |
| `requires-bins`, `requires-bins-linux`, `requires-bins-windows` | executables; `a\|b` = either |
| `requires-env` | environment variables needed |
| `verified-linux`, `verified-windows` | date tested on that OS, or `no` |
| `sources` | official docs the skill is based on, with the date checked |

## Quality bar

- Based on current official documentation; sources and date recorded in the skill.
- Retrieval eval: realistic requests find the skill (`qwenlake eval skills --library skills --set eval/queries.toml`).
- Scenario tests on Linux in throwaway environments (rootless Podman, Incus); Windows parts are
  written from documentation and marked `verified-windows: no` until tested on Windows.
- Safety: dry runs and backups before destructive steps; a verification step for every procedure.

## Skills

| Skill | Area | Linux | Windows |
|---|---|---|---|
| [image-processing](skills/image-processing/SKILL.md) | design, media | verified 2026-12-06 (ImageMagick 7.1, libvips 8.18, encoders on Ubuntu 26.04; every recipe run verbatim) | verified 2026-12-06 (ImageMagick 7.1.2, libvips 8.18 from winget on Windows 11 23H2; recipes run in PowerShell 7.7, `tests/image-processing/run-windows.ps1`) |
| [photo-organization](skills/photo-organization/SKILL.md) | media | verified 2026-12-06 (exiftool 13.50, jdupes, rmlint on Ubuntu 26.04; every recipe run verbatim on a generated phone dump and Takeout export) | verified 2026-12-06 (exiftool 13.64 from winget on Windows 11 23H2, recipes in PowerShell 7.7 incl. non-ASCII file names, `tests/photo-organization/run-windows.ps1`) |
| [media-processing](skills/media-processing/SKILL.md) | media | verified 2026-12-06 (ffmpeg 8.0, VA-API on Intel UHD 620, Ubuntu 26.04; every recipe run verbatim on generated media) | verified 2026-12-06 (ffmpeg 9.1 from winget on Windows 11 23H2, recipes in PowerShell 7.7, `tests/media-processing/run-windows.ps1`; GPU encoders not tested on real hardware) |
| [android-development](skills/android-development/SKILL.md) | development | verified 2026-12-06 (Android CLI 1.1, AGP 9.5.3, Gradle 9.6.0, SDK 37, emulator 37.3 on Ubuntu 26.04 with KVM; recipes run verbatim, setup also in a clean container) | verified 2026-12-07 (Windows 11, Android CLI from winget with Android Studio's SDK, Gradle build, Nokia X30 over USB: install, logcat, screencap, layout, tap, Compose tests; emulator not tested; `tests/android-development/run-windows.ps1`) |
| [data-wrangling](skills/data-wrangling/SKILL.md) | data | verified 2026-12-07 (jq 1.8.1, DuckDB 2.0.1, Miller 6.16, csvkit 2.2, yq 4.54 + kislyuk yq 3.4, xmlstarlet on Ubuntu 26.04; every recipe run verbatim on tricky fixtures) | verified 2026-12-07 (jq 1.8.2, yq 4.54.3, DuckDB 2.0.1, Miller 6.23.1 from winget, csvkit, pandas on Windows 11 23H2 in PowerShell 7.7; `tests/data-wrangling/run-windows.ps1`) |
| [linux-desktop](skills/linux-desktop/SKILL.md) | system | verified 2026-12-07 (GNOME 50.1 Wayland on Ubuntu 26.04, every GNOME recipe run verbatim on the real session and restored: `tests/linux-desktop/run.py`; KDE Plasma 6.8.4 with headless KWin in a Fedora container: `tests/linux-desktop/kde-container.py`) | Linux only |
| [lxd](skills/lxd/SKILL.md) | system | verified 2026-12-07 (LXD 6.10.3 LTS, ZFS 2.4.1, Docker 29.1.3 in nested KVM VMs on Ubuntu 26.04: `tests/lxd/run.py`; clustering measured by hand on three VMs) | Linux only |
| [ui-testing](skills/ui-testing/SKILL.md) | UI testing (hub: routing, strategy) | verified 2026-12-06 (routing tested with a live agent) | — |
| [playwright](skills/playwright/SKILL.md) | UI testing | verified 2026-12-06 (Playwright 1.65.2 on Ubuntu 26.04 and in the official container; test runner, cli, Python) | verified 2026-12-07 (Windows 11 23H2, Node 26, Playwright 1.65.2: suite with win32 baselines, cli with --profile, persistent contexts, failed-logon measurements; `tests/playwright/run-windows.ps1`) |
| [tui-testing](skills/tui-testing/SKILL.md) | UI testing | verified 2026-12-06 (tui-test 0.1.1 on host and in containers: htop, vim, dialog, prompts, qwenlake TUI; tmux, pexpect/pyte, VHS 2) | verified 2026-12-07 (tui-test 0.1.1 over SSH/ConPTY on Windows 11 23H2: pwsh sessions, qwenlake TUI; pywinpty + pyte, pexpect; `tests/tui-testing/run-windows.ps1`) |
| [desktop-ui-automation](skills/desktop-ui-automation/SKILL.md) | UI testing | verified 2026-12-06 (GNOME 50 Wayland real desktop; GTK3/GTK4/Qt6/Chromium on Xvfb and headless Sway in containers) | verified 2026-12-07 (Windows 11 23H2 desktop session: PowerShell UI Automation on Calculator, WinForms and Edge page content, pywinauto; `tests/desktop-ui-automation/run-windows.ps1`) |
| [screen-capture](skills/screen-capture/SKILL.md) | design, UI | verified 2026-12-06 (GNOME 50 Wayland real desktop; X11, wlroots, headless in containers) | verified 2026-12-07 (Windows 11 23H2 desktop session via `tests/run-in-session.ps1`: .NET screen and PrintWindow captures, gdigrab/ddagrab, Edge headless; `tests/screen-capture/run-windows.ps1`) |
| [windows-registry](skills/windows-registry/SKILL.md) | Windows systems | — (Windows only) | verified 2026-12-07 (Windows 11 23H2 in PowerShell 7.7 and 5.1, reads also on 25H2: blocks run verbatim, 54 measured claims, live qwenlake agent tasks; `tests/windows-registry/run-windows.ps1`) |
| [windows-update-and-drivers](skills/windows-update-and-drivers/SKILL.md) | Windows systems | — (Windows only) | verified 2026-12-07 (Windows 11 23H2 over SSH and in an elevated desktop session: update history, pending restart, Windows Update API install/hide/unhide, a real display driver update rolled back with pnputil; reads also on 25H2; `tests/windows-update-and-drivers/run-windows.ps1`) |
| [coreutils-windows](skills/coreutils-windows/SKILL.md) | Windows systems | — (Windows only) | verified 2026-12-07 (Windows 11 23H2, every block in PowerShell 7.7 and 5.1 on fixtures with spaces, brackets, non-ASCII, CRLF/LF; uutils coreutils 0.13, ripgrep 16, fd 10.5 from winget; `tests/coreutils-windows/run-windows.ps1`) |
| [lint](skills/lint/SKILL.md) | development | verified 2026-12-09 (ruff 0.17.6, Biome 2.6.10, html-validate 11.27, TypeScript 7.0.2, ShellCheck 0.11, PSScriptAnalyzer 1.25.0 in PowerShell 7.7, clippy, yamllint 1.37, actionlint 1.7.12, Node 22 on Ubuntu 26.04: every command on planted-bug and clean files, `tests/lint/run.py --npx`) | verified 2026-12-09 (Windows sandbox with pwsh 7.7 and 5.1, Node 26.14, Python 3.15, every tool installed: `tests/lint/run.py --npx` 50 ok, every documented command run verbatim in pwsh 7 and 5.1; also Windows 10 with Node 20.16 and html-validate 9) |
| [build123d](skills/build123d/SKILL.md) | design, CAD | verified 2026-12-08 (build123d-mcp 0.3.91 with build123d 0.13.0, uv 0.13, Python 3.12 on headless Ubuntu 26.04 with qwenlake 0.1.2: install from scratch, all 7 verification steps, an L-bracket through every named tool, RLIMIT and viewer-socket flags; by hand, no scripted test yet) | verified 2026-12-08 (build123d-mcp 0.3.91 from `uv tool` on Windows 10 with qwenlake 0.1.2, by the qwenlake session that wrote it: session-held server, health_check, model, PNG render, STEP+STL export; no scripted test yet) |
| [kicad](skills/kicad/SKILL.md) | design, EDA | verified 2026-12-14 (KiCad 10.0.9 from ppa:kicad/kicad-10.0-releases on Ubuntu 26.04, no 3D models: `tests/kicad/run.py` 15 ok; 5 editing and export tasks done by qwen4-max in qwenlake 0.1.5, 5/5 judged by KiCad's own ERC/DRC/parity, `tests/kicad/model-runs.md`) | verified 2026-12-14 (KiCad 10.0.8 per-user winget install on the Windows sandbox, pwsh 7.7: `tests/kicad/run.py` 15 ok; same 5 tasks 5/5) |
| [fdm-design](skills/fdm-design/SKILL.md) | design, 3D printing | design rules, no commands: sources cross-checked 2026-12-15 (Prusa KB, Hubs, UltiMaker, UZH AMF, JLC3DP, CNC Kitchen tests and insert datasheet, Hydraraptor) | same |
| [sculta](skills/sculta/SKILL.md) | design, 3D meshes | verified 2026-12-15 (Sculta 0.4.7 musl binary on Ubuntu 26.04: pinned install with checksum run verbatim; `tests/sculta/run.py` 6 ok in an offline container; deepseek-v4-pro on 5 held-out parts: 5/5 first try with the skill, 1/5 without, `tests/sculta/model-runs.md`) | not yet verified |
| [godot](skills/godot/SKILL.md) | development, games | verified 2026-12-16 (Godot 4.8 standard and .NET builds in the home folder, .NET SDK 10.0.405 from dotnet-install.sh, on the Ubuntu 26.04 dev sandbox with Xvfb: 2D, 2.5D, 3D, UI and C# scenarios with scripted input and screenshots, GUT 9.6.1, gdUnit4Net, Linux and C# exports, godot-editor-mcp 2026.12.11; `tests/godot/run.py`) | verified 2026-12-16 (Godot 4.8 from winget plus the .NET zip, .NET SDK 10.0.405, Windows 11 23H2 over SSH: same scenarios, GUT, gdUnit4Net, Windows and C# exports, godot-editor-mcp) |

Scenario tests: `tests/<skill>/run.sh` (rootless Podman). Live agent tests run from the qwenlake
repo: `QL_SKILL_DIR=<this repo>/skills QL_LIVE_PROMPT="…" cargo test -p ql-core --test live live_pack_skill -- --ignored --nocapture`.
