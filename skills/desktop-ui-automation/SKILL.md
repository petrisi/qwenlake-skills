---
name: desktop-ui-automation
description: Inspect, drive and test native desktop applications (GTK, Qt, Electron/Chromium, Windows apps) through the accessibility API - find buttons and fields by role and name, press them, fill in text, read results and wait for UI states, on Linux (AT-SPI, Wayland and X11) and Windows (UI Automation). Use for end-to-end and GUI tests of desktop applications, checking an app's behaviour, or automating a desktop app. Includes a helper script (atspi-tool.py). Not for web pages in a browser (playwright), terminal UIs (tui-testing), or screenshots and recordings (screen-capture).
compatibility: Linux with an AT-SPI accessibility bus (any GNOME/KDE desktop; headless displays need dbus and at-spi2-core) and python3-gi; Windows with PowerShell or Python.
metadata:
  platforms: linux, windows
  verified-linux: "2026-12-06"
  verified-windows: "2026-12-07"
  tags: gui testing, desktop app, desktop application test, e2e test desktop app, qt app, gtk app, native app, window, accessibility, at-spi, atspi, ui automation, click button, fill form, gtk, qt, electron, wayland, x11, xdotool, wtype, dogtail, pywinauto, uia, gui automation, end-to-end test, widget tree
  sources: "libatspi 2.60 API, GTK 3/4, Qt 6 and Chromium accessibility behaviour tested 2026-12-06 (GNOME 50 Wayland real desktop; Xvfb and headless Sway in containers); Microsoft UI Automation docs; Windows 11 23H2 desktop session, PowerShell 7.7 UIA, Calculator, WinForms, Edge 158, pywinauto 0.6.9: tested 2026-12-07"
---

# Desktop UI automation

Drive applications the way screen readers do: through the **accessibility tree**. Each widget is
an element with a **role** (button, text, label, check box, menu item), a **name** (its label),
**actions** (click, press, activate), **states** (showing, focused, checked, enabled) and, for text
and value widgets, **content**. This works without moving the mouse, without screen coordinates and,
on Linux, even on Wayland where synthetic input is blocked.

## 1. Procedure

1. **Decide where the app runs.** The user's real desktop only when asked (it shares their focus,
   windows and data); otherwise a **headless test display** (platform notes). Close apps you started.
2. **Start the app and wait** until it appears in the accessibility tree (never a fixed sleep).
3. **Explore once**: dump the tree, note the roles and names of the elements you need.
4. **Act semantically**: invoke actions on elements found by role + name; set text through the
   accessibility API. Use keyboard/pointer input only when an element offers no action or text API.
5. **Verify by reading state**: wait until a label shows the expected text, a check box is checked,
   a dialog appears or disappears. Add a screenshot (screen-capture skill) when the look matters.
6. **Report**: steps, expected vs actual, the relevant part of the tree, screenshots.

## 2. Selectors that survive

- Prefer **role + exact name** (`button "Save"`), then name substring, then text content.
- Tree paths (`0/2/1`) are for one-off exploration only: they change with layout and versions.
- Names are often translated: run tests in a fixed locale (`LANG=C.UTF-8` or `en_US.UTF-8`).
- Several matches: **scope the search** to the dialog or window the element belongs to (the helper's
  `--inside dialog`), narrow with role or `--showing`, or pick by index after listing the matches.
  Repeated names are common: GTK windows without a window manager expose titlebar buttons
  (Minimize, Maximize, Close), so "Close" may first match the main window's titlebar, not the
  dialog's button — a silent no-op.
- Unnamed elements (icon buttons, custom widgets) are an accessibility bug in the app; fall back to
  their position relative to a named neighbour, and tell the user.

## 3. Waiting and timing

UI updates are asynchronous. After every action, **wait for the expected state** with a timeout
(2–10 s for normal updates, longer for app start). On timeout, dump the relevant part of the tree:
it usually shows the real state (error dialog, disabled button, different text).

## 4. When the accessibility API is not enough

- **No action or text interface** (web content fields, custom widgets): give the element focus
  through the API, then type with the platform's keyboard tool (platform notes).
- **Nothing in the tree** for an app that runs: its accessibility is switched off (platform notes:
  per-toolkit switches). Canvas-drawn apps (games, some editors, remote desktops) expose nothing:
  only screenshots plus coordinates remain, which is fragile; say so.
- **Look and layout**: accessibility says what is there, not how it looks. Take a screenshot and
  check it visually, or compare against a baseline (ui-testing).

## 5. Safety

- Only operate the application the user asked about. Do not type into or click in other windows,
  password prompts, or system dialogs.
- Keyboard input goes to **whatever has focus**: before typing, make sure the target has focus
  (read its `focused` state). On the real desktop the user's terminal may have focus.
- Destructive buttons (Delete, Discard, Overwrite, Send, Pay): only when that is the explicit task.
- Leave the session as found: close apps you launched, undo accessibility switches you enabled.
- Start apps and displays in the background **with output redirected** (`app >/tmp/app.log 2>&1 &`)
  and stop them when done (`kill`, or a `trap` in scripts): a background process that inherits the
  command's output keeps the shell command from finishing.
