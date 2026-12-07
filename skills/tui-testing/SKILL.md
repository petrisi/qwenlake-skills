---
name: tui-testing
description: Drive and test terminal programs - full-screen TUIs (htop, vim, lazygit, ratatui/Textual/Bubble Tea apps) and interactive prompts - by sending keystrokes, waiting for what the terminal shows, asserting on text, colours and exit codes, and capturing terminal apps as screenshots, demo GIFs and recordings (for READMEs, docs and bug reports). Uses tui-test (Linux, Windows, macOS), with tmux and pexpect as fallbacks and VHS for scripted demo GIFs. Not for GUI windows (desktop-ui-automation), web pages (playwright), or desktop screenshots (screen-capture).
compatibility: tui-test CLI (single binary) recommended; fallbacks need tmux or Python pexpect.
metadata:
  platforms: linux, windows
  verified-linux: "2026-12-06"
  verified-windows: "2026-12-07"
  tags: tui, terminal ui, terminal app, console app, cli testing, keystrokes, key presses, terminal screenshot, readme demo, demo gif, interactive prompt, tui-test, tmux, send-keys, capture-pane, pexpect, pyte, expect, vhs, tape, terminal screenshot, terminal gif, asciinema, end-to-end test, ncurses, ratatui, textual, bubbletea
  sources: "tui-test 0.1.1 (github.com/microsoft/tui-test, docs and CLI tested 2026-12-06); VHS v2.0.0 release notes; tmux 3.6, pexpect 4.9, pyte 0.8 tested in containers; Windows 11 23H2 (over SSH, ConPTY): tui-test 0.1.1, pywinpty + pyte, pexpect PopenSpawn tested 2026-12-07"
---

# Terminal UI testing

## 1. The rule: assert on the rendered screen

A terminal program draws with escape sequences: its raw output is not what the user sees. Run it in
a terminal emulator that keeps the **screen grid** (tui-test, tmux, pyte) and assert on that grid,
never on the raw byte stream. Wait for conditions, never for fixed times.

## 2. Pick the tool

| Need | Tool |
|---|---|
| Drive any terminal program step by step, check text/colours/exit code, screenshot | **tui-test CLI** (sessions persist across commands) |
| Test suite in the project's language | **tui-test library** (Python `pip install tui-test`, JS `@microsoft/tui-test`, Go; the crates.io crate named `tui-test` is an unrelated project) |
| tui-test cannot be installed (locked-down server) | **tmux** (`send-keys` / `capture-pane`), or **pexpect** for line-based prompts (+ **pyte** for a screen grid) |
| A demo GIF/PNG from a script | **VHS** tape (tui-test's own `tape` command arrives after 0.1.1) or `tui-test record` |
| You develop the app | also its framework's harness: ratatui `TestBackend` + snapshot tests, Textual `App.run_test()` / Pilot, Bubble Tea `teatest` — fastest and exact |

Installation and the fallback recipes are in the platform notes.

## 3. tui-test workflow (CLI)

```sh
S=myapp-test                                   # unique session name per test
tui-test --session $S run --cols 100 --rows 30 -- myapp --flag   # a program directly
tui-test --session $S expect text "Ready" --timeout 10000         # wait + assert (exit 1 = not seen)
tui-test --session $S type "hello"            # literal text
tui-test --session $S key press Enter         # keys: Enter Escape Tab F1..F12 Up ctrl+c alt+x …
tui-test --session $S submit "y"              # type + Enter
tui-test --session $S wait idle               # screen stopped changing
tui-test --session $S text                    # visible screen as text (read it before asserting)
tui-test --session $S expect text "Saved" --not --timeout 3000   # gone
tui-test --session $S expect text "Error" --fg 1 --timeout 3000  # with colour (ANSI index, hex or r,g,b)
tui-test --session $S screenshot -o shot.png  # .png/.svg image; no -o = text
tui-test --session $S key press q && tui-test --session $S wait exit --timeout 5000
tui-test --session $S state                   # exited: <code> for `run` programs
tui-test --session $S close                   # always; `tui-test sessions` lists leftovers
```

- `run` starts a program directly (no shell quoting, no profile scripts). `open --shell bash` starts
  a shell for `submit`-ed commands; wait with `wait ready` before the first `submit`.
- Exact flags and every command: `tui-test usage` (cheatsheet) and `tui-test agent-context` (JSON).
- **Exit codes**: for `run`, read `exited:` from `state` after `wait exit`. For shell commands in
  0.1.1, `expect exit-code` does not track them (upstream issue #288, fixed after 0.1.1): append the
  status yourself — `submit 'mycmd; echo "EXIT=$?"'` then `expect text "EXIT=0"`.
- **Colours**: `--fg`/`--bg` take ANSI indexes (`1` red, `2` green, `3` yellow, `4` blue …, 0–255),
  `#rrggbb` or `r,g,b`, not names. `cells X Y W H` shows the exact attributes of screen cells.
- Recording: `record start out.gif --fps 10` … `record stop` (also `.apng`, `.cast`; GIF, APNG,
  cast, PNG and SVG need nothing else, **`.mp4` needs ffmpeg** on PATH).
- Several matches or repeated words: narrow with `--after-text "Header"` / `--before-text`,
  `--nth N` (zero-based: `--nth 0` is the first match), or `--match unique`.

## 4. Make runs repeatable

- Fixed size (`--cols/--rows`), `TERM=xterm-256color`, `LANG=C.UTF-8`, `TZ=UTC`; pass with
  `--env K=V` (or the tmux/pexpect environment).
- A throwaway `HOME`/config directory and test data, so user settings and history don't leak in.
- `NO_COLOR=1` when colours don't matter; assert colours explicitly when they do.
- Mask volatile parts (clocks, spinners, PIDs, durations) before comparing whole screens.

## 5. Waiting, keys and assertions

- After each key, **wait for the app's reaction** (`expect text`, `wait idle`) before the next key.
- `wait idle` only detects a short quiet gap: a screen that redraws every few hundred ms (clocks,
  slow spinners) can pass it mid-update. For such screens assert on the stable text you need.
  Fast repeated keys can arrive while the app is still busy (e.g. a "press Ctrl+C again" prompt).
- Assert on text that is **unique to the state**: htop's footer always shows "F2Setup", so "Setup"
  never disappears — use a word only the Setup screen shows ("Categories"). Read `text` first.
- `Esc` may be delayed by apps that wait for escape sequences; `Alt+x` arrives as Esc then x.
- Prefer several focused assertions over one whole-screen comparison; use whole-screen snapshots
  (`expect snapshot NAME -u` writes `./__snapshots__/NAME.snap`, `expect snapshot NAME` compares)
  only with volatile parts masked or absent.

## 6. Safety and cleanup

- Run the program under test in its own session (tui-test session, private tmux server
  `tmux -L name`, pexpect child). Never send keys to the user's own terminal or tmux sessions.
- Close every session you open (`tui-test --session $S close`, `tmux -L name kill-server`) and kill
  programs that ignore quit keys (`tui-test --session $S kill`).
- Use test data: a TUI driven by keys can delete, send or overwrite like a user can.
- Screenshots, recordings and failure artifacts contain whatever was on screen: no secrets.
