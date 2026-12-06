## Linux: the AT-SPI helper

`scripts/atspi-tool.py` in this skill's folder (needs `python3-gi` and the Atspi typelib:
Debian/Ubuntu `gir1.2-atspi-2.0`, Fedora `at-spi2-core`, Arch `at-spi2-core python-gobject`).
`--help` lists everything.

```sh
T=<skill dir>/scripts/atspi-tool.py
python3 "$T" apps                                    # apps on the accessibility bus, with windows
python3 "$T" tree gnome-calculator | head -60        # roles, names, actions, text, paths
python3 "$T" find gnome-calculator --role button --name-contains "="
python3 "$T" do gnome-calculator --role button --name 7              # default action (click/press/activate)
python3 "$T" set-text myapp --role text --index 0 --value "Ada"      # editable fields
python3 "$T" read myapp --role label --name-contains Hello           # name, text, value, states
python3 "$T" wait myapp --role label --until-text "Hello Ada" --timeout 5
python3 "$T" wait myapp --role dialog --name-contains Error --timeout 2   # exit 1 = did not appear
python3 "$T" do myapp --inside dialog --role button --name Close    # the dialog's Close, not the titlebar's
python3 "$T" wait myapp --role dialog --gone --timeout 10
python3 "$T" focus myapp --role text --name Name     # before keyboard input
```

Exit codes: 0 ok, 1 not found or condition not met (with a hint), 2 error. `--json` for scripts.

- **App names** are what the app registers: often the program name (`gnome-calculator`, a Python
  script's file name, `greeter-qt6` from `setApplicationName`). Use `apps` to see them. Chromium
  varies (snap Chromium 158 registers `Chromium`; Debian's package registered no name until
  accessibility was enabled) and Electron apps may register none: select by window title,
  `title:Greeter`, which always works.
- **Roles** (libatspi 2.5x+): `button` (older docs: "push button"; both accepted), `toggle button`,
  `text` (GTK/Qt entries), `entry` (web fields in Chromium), `label`, `check box`, `radio button`,
  `combo box`, `menu item`, `page tab`, `frame` (GTK windows; Qt top-levels can be `filler`), `dialog`.
- **Action names** differ per toolkit (`click` in GTK, `Press` in Qt, `press` in Chromium);
  `do` picks the usual one; `--action` chooses another (see `tree` output).
- Start and wait for an app: `myapp & python3 "$T" wait myapp --role frame --timeout 20`.

## Linux: making apps visible

Tested 2026-12-06:

| Toolkit | Visible by default | Switch |
|---|---|---|
| GTK 4, GTK 3 (GNOME apps) | yes | — |
| Qt 6 (KDE apps, PyQt) | **no** | start with `QT_LINUX_ACCESSIBILITY_ALWAYS_ON=1`, or the session switch |
| Chromium, Chrome, Electron | **no** (web content) | start with `--force-renderer-accessibility` **and** `ACCESSIBILITY_ENABLED=1` (or the session switch) |
| Firefox, Java (Swing), LibreOffice | not tested | Firefox follows the session switch; Java needs `java-atk-wrapper` |

Session switch (what a screen reader sets): `python3 "$T" status --enable` affects apps started
afterwards in this session, until `status --disable` or logout. On the user's desktop ask first and
switch it back off when done.

## Linux: text and keyboard input

1. **`set-text`** whenever the element is editable (GTK and Qt fields): no focus needed, works on
   Wayland. Then trigger the action (button) or press Enter as below.
2. **Web content in Chromium/Electron** refuses `set-text`: `focus` the field, then type.
3. Typing by environment:
   - **X11 / Xvfb**: `xdotool type --delay 20 'text'`, `xdotool key Return` (`ctrl+s`, `Tab`).
   - **wlroots (Sway, Hyprland) / headless Sway**: `wtype -s 150 'text' -k Return` — text and
     keys in **one** call, starting with a short pause (`-s 150` ms). Each `wtype` run creates a new
     virtual keyboard; without the pause the first character was lost in about half of the tests
     (`ob` instead of `Bob`), and a separate `wtype -k Return` call was lost entirely.
   - **GNOME / KDE on Wayland**: no general synthetic input for scripts. Use `do`/`set-text`; for
     fields that need typing, run the app on a headless display (below). The RemoteDesktop portal
     (used by dogtail through gnome-ponytail-daemon) can inject input after the user allows it:
     not covered here. `ydotool` needs root access to `/dev/uinput`: avoid.
4. **Focus pitfalls**: GTK 4 refuses `focus` over AT-SPI, and pressing a button through AT-SPI can
   move keyboard focus to that button. Type into a field right after the app starts (it has default
   focus), use `Tab` to move, or prefer `set-text`. Check the `focused` state before typing where
   it is reported; on a headless compositor without input devices it is not (keys still arrive).
5. **Always verify typed input**: wait until the window exists, type, then `read`/`wait` for the
   expected text; if it did not arrive (the window was not ready or focus was elsewhere), clear the
   field and type again once.

## Linux: headless test display

Run the app where nothing else can interfere: its own D-Bus session (the accessibility bus starts
on demand inside it) and its own X display on a free number (`xvfb-run -a`). Everything stops when
the command ends: `xvfb-run` stops the X server, the `trap` stops the app.

```sh
export T=<skill dir>/scripts/atspi-tool.py      # exported: the inner shell needs it
dbus-run-session -- xvfb-run -a -s "-screen 0 1280x800x24" bash -c '
  trap "kill \$(jobs -p) 2>/dev/null" EXIT       # stop the app (and anything else started here)
  myapp >/tmp/myapp.log 2>&1 &
  python3 "$T" wait myapp --role frame --timeout 20
  python3 "$T" set-text myapp --role text --value Ada
  python3 "$T" do myapp --role button --name Greet
  python3 "$T" wait myapp --role label --until-text "Hello Ada" --timeout 5
'
```

**Snap and Flatpak apps** (Ubuntu's Chromium is a snap) do not start inside `dbus-run-session`
("cannot run snap applications … cannot track application process"): snapd needs the real session.
For them use only the display part, `xvfb-run -a … bash -c '…'`, on the user's session bus: operate
only your own window, and do not flip the session accessibility switch there (use the app's own
flags). Keep the app's profile and files in a visible home folder (`d=$(mktemp -d -p "$HOME" t-XXXX)`):
confinement blocks hidden folders such as `~/.local/share` (screen-capture skill: sandboxed tools).
For web pages, a browser automation tool with its own bundled browser (playwright) avoids all of this.

**Background processes in a shell command** (`app &`, `Xvfb &`, servers) must have their output
redirected (`>file 2>&1 &`) and be stopped when done (`trap`, `kill`). Otherwise they keep the
command's output open: shell tools wait for them, and they keep running after the test.

Wayland variant: headless Sway instead of `xvfb-run`, started in the background with its output
redirected and stopped by the same `trap`: `WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1
WLR_RENDERER=pixman sway -c /dev/null >/tmp/sway.log 2>&1 &`, then `WAYLAND_DISPLAY=wayland-1`
(check `ls $XDG_RUNTIME_DIR`), `GDK_BACKEND=wayland` for GTK apps. Packages: `xvfb xauth dbus
at-spi2-core xdotool` (`xvfb-run` needs `xauth`; minimal installs lack it), Sway variant `sway wtype`.
Screenshots of the test display: screen-capture skill (headless displays).

## Linux: other tools

- **Accerciser** (`accerciser` package): GUI tree explorer for humans; good for finding names.
- **dogtail** (`pip install dogtail`): Python test library over AT-SPI (`tree.root.application(…)`,
  `.child(name=…, roleName=…)`, `.click()`); on GNOME Wayland it needs gnome-ponytail-daemon for
  input. Not tested here; the helper covers the same ground for agents.
