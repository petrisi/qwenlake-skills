---
name: ui-testing
description: Plan and run UI tests for any kind of interface - choose the right tool skill (web pages, native desktop apps, terminal apps, screenshots), pick what to assert (structure, text, pixels, looks), keep tests stable (isolation, waiting, baselines), fix flaky UI tests, and report failures with evidence. Start here when asked to "test the UI" or when unsure which UI tool fits; the tool skills hold the commands.
compatibility: Strategy only; commands are in playwright, desktop-ui-automation, tui-testing, android-development and screen-capture.
metadata:
  platforms: linux, windows
  verified-linux: "2026-12-06"
  verified-windows: "no"
  tags: ui testing, test the ui, interface testing, test plan, test strategy, flaky test, unstable tests, which tool, choose tool, acceptance test, smoke test, report test failures
---

# UI testing

## 1. Route to the tool skill

| The interface is… | Skill | Drives it through |
|---|---|---|
| a web page or web app; an Electron app you can launch yourself | **playwright** | the browser (DOM, accessibility tree); Electron via its experimental `_electron` API |
| a native desktop window (GTK, Qt, an installed Electron app, Windows apps) | **desktop-ui-automation** | the accessibility API (AT-SPI, UI Automation) |
| a terminal program (full-screen TUI or prompts) | **tui-testing** | a terminal emulator (tui-test, tmux, pexpect) |
| an Android app (phone, emulator) | **android-development** | Compose/Espresso tests via Gradle; `android layout`/`input` and adb from scripts |
| any screen, for a picture or clip of what it looks like | **screen-capture** | screenshots and recordings |

Load the tool skill before writing commands. Mixed products get one tool per surface (e.g. a CLI
that opens a web dashboard: tui-testing for the CLI part, playwright for the dashboard).

## 2. Decide what to assert, in this order

1. **Behaviour and text** — the right element exists, has the right text/state, the action had its
   effect (status message, list content, exit code). Robust; the default.
2. **Structure** — accessibility-tree snapshots (playwright `toMatchAriaSnapshot`, an AT-SPI `tree`
   excerpt, a terminal text snapshot). Catches missing or reordered elements; machine-independent.
   (They also check text, which is why the tool skills prefer them over pixel baselines.)
3. **Pixels** — screenshot baselines only for what must look exactly right (a chart, a brand card),
   in one pinned environment, with dynamic parts masked. Fonts and rendering differ per machine.
4. **Looks** — layout, overlap, truncation, contrast: take a screenshot and check it with the vision
   model against a concrete checklist ("button fully visible", "no text cut off", "error text red").
   A judgement, not a test: report it as such, never as a pass of an automated check.

## 3. Stable tests

- **Isolation**: a fresh browser context, test display, terminal session or profile per test; test
  data you created; never the user's live session or real account unless they ask.
- **Find elements by meaning**: role + name, label, visible text. Not coordinates, CSS chains, tree
  paths or pixel positions — they break on any layout change.
- **Wait for conditions, never for time**: wait until the expected text/state/element appears, with a
  timeout. A fixed sleep is either too short (flaky) or too long (slow).
- **Assert on what is unique to the state** (a footer that always shows "Setup" can't prove the
  Setup screen closed).
- **Fixed environment**: window/terminal size, locale, time zone, theme, fonts; mock time and network
  where the app allows.
- **Independent tests**: each sets up its own state; order must not matter.

## 4. Flaky tests: diagnose, don't paper over

Run the test several times (Playwright: `--repeat-each=20`; other tools: a shell loop) and compare
failures. Usual causes: acting
before the UI is ready (add a wait for the real condition), assertions on transient text,
animations, shared state between tests, timing of the backend, machine-dependent rendering. Fix the
cause. Do not add sleeps, retries that hide real bugs, or looser assertions just to get green.

## 5. Report failures with evidence

For each failure: the steps, expected vs actual (quote the actual text/state), and the evidence —
screenshot of the moment of failure, the relevant tree/screen excerpt, trace or log path. Say
whether it looks like an **app bug** or a **test problem** and why. Leave artifacts in the session
artifacts folder; mention anything sensitive they may contain.

## 6. Writing a UI test plan

When asked to "test the UI": list the user flows that matter (sign in, the main task, error paths,
empty states), one scenario per flow with steps and expected results; mark which need structure vs
pixels vs looks checks; agree on the plan before writing many tests. Start each run from a known
state, and clean up what you start (apps, servers, sessions).
