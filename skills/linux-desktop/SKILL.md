---
name: linux-desktop
description: Configure and troubleshoot the Linux desktop from the command line - GNOME (gsettings, dconf, gdctl, gnome-extensions) and KDE Plasma 6 (kreadconfig6, kwriteconfig6, kscreen-doctor, qdbus6), Wayland vs X11, keyboard shortcuts, programs that start automatically at login (autostart, systemd --user, graphical-session.target), displays and scaling, keyboard layouts and touchpad, which app opens a file type or link when double-clicked (default applications, xdg-mime, mimeapps.list, .desktop files), clipboard, notifications, frozen or crashing desktop recovery. Not for screenshots (screen-capture), clicking and typing into apps (desktop-ui-automation), installing packages, or GPU driver installation.
compatibility: GNOME 46+ (50.1 tested, Wayland only since 50), KDE Plasma 6, systemd 250+; wlroots compositors and X11 briefly.
metadata:
  platforms: linux
  requires-bins: gsettings|kwriteconfig6|loginctl
  verified-linux: "2026-12-07"
  tags: start at login, run at startup, startup applications, wrong app opens, file association, gnome, kde, plasma, wayland, x11, xorg, xwayland, gsettings, dconf, gdctl, kscreen-doctor, kwriteconfig6, kreadconfig6, qdbus6, gnome-extensions, extensions, keyboard shortcut, custom shortcut, hotkey, keybinding, autostart, startup applications, login, systemd user, graphical-session, display, monitor, resolution, refresh rate, scaling, fractional scaling, hidpi, rotate screen, multi-monitor, keyboard layout, xkb, caps lock, compose key, touchpad, tap to click, natural scrolling, mouse speed, dark mode, default browser, default app, file association, xdg-mime, xdg-open, mimeapps.list, desktop file, desktop entry, clipboard, wl-copy, notify-send, notification, frozen desktop, gnome-shell crash, screen sharing, portal, flatpak permissions, xrandr, xdotool, sway, hyprland
  sources: "GNOME 50 release notes (X11 session removed), gdctl(1) from mutter 50, systemd-xdg-autostart-generator(8) and systemd.io DESKTOP_ENVIRONMENTS, XDG MIME Applications spec 1.0.1, KDE kscreen-doctor/libkscreen and discuss.kde.org reload threads; all GNOME recipes tested 2026-12-07 on Ubuntu 26.04 GNOME 50.1 Wayland, KDE recipes on Plasma 6 (Fedora container, headless KWin)"
---

# Linux desktop

## 1. Find out what you are on, first

```sh
echo "session=$XDG_SESSION_TYPE desktop=$XDG_CURRENT_DESKTOP"
loginctl show-session "$(loginctl show-user "$USER" -p Display --value)" -p Type -p Remote -p State
(gnome-shell --version || plasmashell --version) 2>/dev/null
```

- **Wayland is the default everywhere, and GNOME 50 has no X11 session at all** (Ubuntu 26.04,
  Fedora 43+, where Fedora dropped it already with GNOME 49). X11 apps still run through XWayland, but X11 tools that act on *the desktop*
  (`xrandr`, `xdotool`, `xmodmap`, `xset`, `wmctrl`, `xinput`) do nothing useful or fail on
  Wayland: use the desktop's own tool from the table below.
- `$XDG_SESSION_TYPE` is empty over SSH and in cron/systemd: ask `loginctl` (above) instead.
  `XDG_SESSION_ID` is often unset in terminals; `show-user … -p Display` finds the graphical session.
- From SSH, cron or a systemd unit, settings *changes* need the session bus:
  `export XDG_RUNTIME_DIR=/run/user/$(id -u)` is enough (the bus is found at `$XDG_RUNTIME_DIR/bus`).
  Without it **`gsettings set` prints a dconf warning, exits 0 and changes nothing** (measured);
  reads (`gsettings get`, `dconf read`) work without it, so a read-back can look fine while the write failed.

| Task | GNOME | KDE Plasma 6 | wlroots (Sway, Hyprland…) | X11 |
|---|---|---|---|---|
| Settings | `gsettings`, `dconf` | `kreadconfig6` / `kwriteconfig6` + reload | config file + `swaymsg reload` / `hyprctl reload` | per app |
| Displays | `gdctl` (mutter 48+) | `kscreen-doctor` | `wlr-randr`, `kanshi` | `xrandr` |
| Extensions / widgets | `gnome-extensions` | `kpackagetool6` | — | — |
| Reload a component | log out (extensions), most keys are live | `qdbus6 …` per component (section 2) | reload command | restart app |

## 2. Settings: read, change one thing, verify, know the undo

**GNOME** keeps settings in dconf; `gsettings` adds schemas (types, allowed values, defaults).

```sh
gsettings get org.gnome.desktop.interface color-scheme
gsettings range org.gnome.desktop.interface color-scheme
gsettings list-recursively org.gnome.desktop.peripherals.touchpad | head -5
dconf read /org/gnome/desktop/interface/text-scaling-factor     # empty = never changed (default)
dconf dump /org/gnome/desktop/interface/ > interface-backup.ini  # backup of one subtree
```

- **Find an unknown key**: run `dconf watch /`, change the setting in the Settings app, read the
  printed path and value. Faster and more reliable than guessing key names.
- Values are GVariant text: strings need inner quotes (`"'prefer-dark'"`), lists `"['a', 'b']"`,
  an empty string list `"@as []"`. A wrong type is an error; a wrong *schema or key name* is an error.
- **Undo**: note the old value first (`gsettings get`), or `gsettings reset SCHEMA KEY` for the
  default. Restore a subtree with `dconf load /org/gnome/desktop/interface/ < interface-backup.ini`
  (it sets the saved keys; keys changed since then but not in the file stay changed).
- **Relocatable schemas** (custom shortcuts, terminal profiles, some extensions) need a path:
  `gsettings get SCHEMA:/path/ key`; without it: "Schema … is relocatable (path must be specified)".
- Most GNOME keys apply immediately. Snap and Flatpak apps read the same desktop settings
  (dark mode, fonts) through the settings portal.

**KDE Plasma 6** keeps settings in INI-style files in `~/.config` (`kdeglobals`, `kwinrc`,
`kxkbrc`, `kcminputrc`, `kglobalshortcutsrc`, `powerdevilrc`). Tools have a `6` suffix in
Plasma 6 (`kwriteconfig5` writes the same files but belongs to Plasma 5).

```sh
kreadconfig6 --file kdeglobals --group KDE --key AnimationDurationFactor
kwriteconfig6 --file kwinrc --group Windows --key FocusPolicy FocusFollowsMouse
kwriteconfig6 --file kwinrc --group Windows --key FocusPolicy --delete    # back to the default
```

- Writing the file does not apply it. Reload the component that owns it: KWin
  `qdbus6 org.kde.KWin /KWin reconfigure` (applies a second or two later); keyboard layouts (`kxkbrc`)
  `dbus-send --session --type=signal --reply-timeout=100 --dest=org.kde.keyboard /Layouts org.kde.keyboard.reloadConfig`;
  power `qdbus6 org.kde.org_kde_powerdevil /org/kde/Solid/PowerManagement reparseConfiguration`.
  Shortcuts (`kglobalshortcutsrc`) and Plasma panels are not reliably reloaded: tell the user to
  log out and in. The D-Bus tool is `qdbus6` (Debian/Ubuntu, Arch), `qdbus-qt6` (Fedora) or `qdbus`:
  `command -v qdbus6 qdbus-qt6 qdbus`.
- Nested groups: `--group Containments --group 1 --key …`. Back up a file with `cp` before editing.

## 3. Keyboard shortcuts

**GNOME custom shortcut** (adds to the existing list; overwriting the list deletes the user's
other shortcuts):

```sh
name='Terminal'; cmd='ptyxis --new-window'; key='<Super><Alt>t'
gsettings list-recursively | grep -F "'$key'" || echo "$key is free"
base=/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings
schema=org.gnome.settings-daemon.plugins.media-keys.custom-keybinding
cur=$(gsettings get org.gnome.settings-daemon.plugins.media-keys custom-keybindings)
n=0; while printf '%s' "$cur" | grep -q "$base/custom$n/"; do n=$((n+1)); done
p="$base/custom$n/"
gsettings set "$schema:$p" name "$name"
gsettings set "$schema:$p" command "$cmd"
gsettings set "$schema:$p" binding "$key"
new=$(python3 -c 'import ast, sys; l = ast.literal_eval(sys.argv[1].replace("@as ", "")); l.append(sys.argv[2]); print(l)' "$cur" "$p")
gsettings set org.gnome.settings-daemon.plugins.media-keys custom-keybindings "$new"
gsettings get org.gnome.settings-daemon.plugins.media-keys custom-keybindings
```

Remove it again (same `p`, `base`, `schema`):

```sh
cur=$(gsettings get org.gnome.settings-daemon.plugins.media-keys custom-keybindings)
new=$(python3 -c 'import ast, sys; l = ast.literal_eval(sys.argv[1].replace("@as ", "")); print([x for x in l if x != sys.argv[2]] or "")' "$cur" "$p")
if [ -n "$new" ]; then gsettings set org.gnome.settings-daemon.plugins.media-keys custom-keybindings "$new"
else gsettings reset org.gnome.settings-daemon.plugins.media-keys custom-keybindings; fi
dconf reset -f "$p"
```

When the list becomes empty, `reset` puts the key back to *unset*, exactly as before the first
custom shortcut; writing `"@as []"` works too but leaves an explicit value behind.

- Key names: `<Super>`, `<Primary>` or `<Control>`, `<Alt>`, `<Shift>`, then the key (`t`,
  `Return`, `F12`, `Print`). The command runs without a shell: wrap pipes and `~` in `sh -c '…'`.
- Built-in shortcuts live in `org.gnome.desktop.wm.keybindings`, `org.gnome.shell.keybindings`,
  `org.gnome.mutter.keybindings` and `org.gnome.settings-daemon.plugins.media-keys` (lists of
  strings: `"['<Super>t']"`; `"@as []"` disables one).
- KDE: custom commands are `.desktop` files plus `kglobalshortcutsrc` entries, and they apply after
  a re-login; System Settings → Shortcuts is the reliable path. Tell the user rather than editing.

## 4. Autostart and session services

**XDG autostart**: a `.desktop` file in `~/.config/autostart/` starts at login (system-wide ones in
`/etc/xdg/autostart/`). On GNOME 50 and Plasma 6 they run as systemd user units named
`app-<file name>@autostart.service` (by `systemd-xdg-autostart-generator`), which gives logs and status:

```sh
systemctl --user list-dependencies xdg-desktop-autostart.target | head
systemctl --user status 'app-org.gnome.Evolution\x2dalarm\x2dnotify@autostart.service' --no-pager | head -3
```

```sh
mkdir -p ~/.config/autostart
cat > ~/.config/autostart/notes-sync.desktop <<EOF
[Desktop Entry]
Type=Application
Name=Notes sync
Exec=$HOME/bin/notes-sync
TryExec=$HOME/bin/notes-sync
EOF
desktop-file-validate ~/.config/autostart/notes-sync.desktop
systemctl --user daemon-reload
systemctl --user list-dependencies xdg-desktop-autostart.target | grep notes
```

- **`Exec` is not a shell line**: no `$VAR`, `~`, `'…'`, pipes, `;` or `sleep 10; …`
  (`desktop-file-validate` rejects them unquoted; `sh -c "…"` in double quotes passes, but keep the
  logic in a script). Point it at a program or script by absolute path (the
  unquoted `<<EOF` above writes `$HOME` out); a path with spaces goes in double quotes. Put
  delays and pipelines in the script: `X-GNOME-Autostart-Delay` is ignored when systemd starts
  autostart entries.
- `daemon-reload` makes the unit now (otherwise at next login); `systemctl --user start
  app-notes\\x2dsync@autostart.service` runs it immediately for a test. `-` in the file name is
  `\x2d` in the unit name: `systemd-escape notes-sync` prints it. With `TryExec` no unit is made
  while the program is missing.
- **Disable an autostart entry** for one user: copy it to `~/.config/autostart/` and add
  `Hidden=true` (the user's file wins by name). `X-GNOME-Autostart-enabled=false`, which older
  tools write, still makes a unit that starts (measured). Deleting from `/etc/xdg/autostart` breaks
  on updates.
- Entries with `X-GNOME-Autostart-Phase=` are GNOME's own: with `OnlyShowIn=GNOME;` they get no
  unit; otherwise the unit has an `ExecCondition` that skips it on GNOME (systemd 259, measured; the
  man page's table says no unit at all). `OnlyShowIn=GNOME;` / `NotShowIn=KDE;` limit an entry to desktops.

**A long-running user service** (restart on failure, logs in the journal) is better as a unit that
follows the graphical session:

```ini
# ~/.config/systemd/user/notes-sync.service
[Unit]
Description=Notes sync
PartOf=graphical-session.target
After=graphical-session.target

[Service]
ExecStart=%h/bin/notes-sync
Restart=on-failure

[Install]
WantedBy=graphical-session.target
```

`systemctl --user daemon-reload && systemctl --user enable --now notes-sync.service`; logs with
`journalctl --user -u notes-sync -b`. A unit that needs the display reads `WAYLAND_DISPLAY`/
`DISPLAY` from the user manager: `systemctl --user show-environment | grep -E 'WAYLAND|DISPLAY'`.
GNOME and Plasma import them; on wlroots compositors run
`systemctl --user import-environment WAYLAND_DISPLAY DISPLAY` from the compositor's startup
(or use uwsm). A unit started from `default.target` instead starts before the desktop exists.

## 5. Displays

Read freely; **change only with the user's consent**, since a wrong mode or scale can leave
them without a usable screen. On a remote session never disable the only output.

```sh
gdctl show                    # GNOME: monitors, current mode, scale, position
gdctl show --modes | head -20 # available modes
```

GNOME (`gdctl`, mutter 48+; earlier there is no CLI on Wayland, only `monitors.xml`):

- `gdctl set` describes the **whole** layout: every logical monitor that should stay on, e.g.
  `gdctl set --logical-monitor --primary --monitor eDP-1 --scale 1.25`. A monitor not listed is
  turned off.
- **Verify first with `-V`**: `gdctl set -V --logical-monitor --primary --monitor eDP-1 --scale 1.5`.
  A rejected layout prints "Failed to create configuration: …" and exits 1.
- Without `-P` a change is temporary; `-P` stores it in `~/.config/monitors.xml`, which GNOME
  applies whenever the same monitors are connected again.
- Allowed scales depend on the mode: `gdctl show -v | grep -m3 -E 'Supported scales|Preferred scale'`.
  Another value is **rounded silently** to the nearest supported one (1.4 → 1.333…, 1.75 →
  1.666…, measured): `gdctl set -V -v …` prints the layout it would apply. Fractional scaling needs the
  `scale-monitor-framebuffer` feature (on by default in Ubuntu 26.04; other distros may need it added):
  `gsettings get org.gnome.mutter experimental-features`; `xwayland-native-scaling` makes X11 apps sharp.

KDE (`kscreen-doctor`): `kscreen-doctor -o` lists outputs; settings are `output.NAME.KEY.VALUE`,
several in one call: `kscreen-doctor output.DP-1.mode.2560x1440@144 output.DP-1.scale.1.25
output.HDMI-A-1.position.2560,0`; also `.enable`, `.disable`, `.rotation.right`, `.primary`.
Changes are saved (Plasma 6: `~/.config/kwinoutputconfig.json`); scale goes in 1/120 steps. wlroots: `wlr-randr --output DP-1 --mode 1920x1080@60 --scale 1.5`
(temporary; persistent in the compositor config or kanshi profiles). X11: `xrandr`.

## 6. Keyboard, mouse and touchpad

```sh
gsettings get org.gnome.desktop.input-sources sources        # [('xkb', 'us'), ('xkb', 'fi')]
gsettings get org.gnome.desktop.input-sources xkb-options    # ['caps:escape', 'compose:ralt']
gsettings get org.gnome.desktop.peripherals.touchpad tap-to-click
gsettings get org.gnome.desktop.peripherals.mouse speed      # -1.0 … 1.0
```

- Layout variants are `('xkb', 'fi+mac')`, `('xkb', 'us+altgr-intl')`; option names from
  `grep -E 'caps:|compose:|ctrl:' /usr/share/X11/xkb/rules/evdev.lst`. Changing `xkb-options` replaces the whole list:
  read it, add or remove one entry, write it back. Change it once and check; don't toggle it
  quickly (a GNOME Shell freeze followed a fast add-and-remove in testing; cause not confirmed).
- `localectl set-keymap` / `set-x11-keymap` (root) set the console, login screen and new-user
  defaults, not the running GNOME session.
- KDE: `kxkbrc` group `Layout` (`LayoutList=us,fi`, `Options=caps:escape`, `Use=true`) + the
  reload signal from section 2; mouse and touchpad in `kcminputrc` per device (re-login).
- **Remapping on Wayland**: no `xmodmap` or `xdotool`. Use XKB options first; for anything else
  a key-remapping daemon at the input-device level (`keyd`, `input-remapper`; both need root
  setup, ask). `libinput list-devices` (package libinput-tools, needs root) shows devices.
- Hardware quirks: `libinput` messages in `journalctl --user -b -u 'org.gnome.Shell@*'`.

## 7. Default applications and .desktop files

```sh
xdg-mime query filetype report.pdf            # its MIME type
xdg-mime query default application/pdf        # the app (.desktop file name)
gio mime application/pdf                      # default + all apps that can open it
xdg-settings get default-web-browser
```

- Set: `xdg-mime default org.gnome.Papers.desktop application/pdf` (writes
  `~/.config/mimeapps.list`), browser: `xdg-settings set default-web-browser firefox_firefox.desktop`.
  The name must be an installed `.desktop` file: snaps are `<snap>_<app>.desktop`
  (`firefox_firefox.desktop`), Flatpaks use the app ID (`org.mozilla.firefox.desktop`).
  Find names: `ls /usr/share/applications /var/lib/snapd/desktop/applications
  ~/.local/share/flatpak/exports/share/applications /var/lib/flatpak/exports/share/applications 2>/dev/null | grep -i firefox`.
- Precedence: `~/.config/<desktop>-mimeapps.list` (e.g. `gnome-`, `kde-`) beats
  `~/.config/mimeapps.list`, which beats the system lists. A stale
  `~/.local/share/applications/mimeapps.list` (deprecated) is a common reason a change "doesn't stick".

Own launcher for a script or AppImage (shows in the app grid unless `NoDisplay=true`; also makes
it usable as a default app or URL handler):

```sh
mkdir -p ~/.local/bin ~/.local/share/applications
cat > ~/.local/bin/notes-viewer <<'EOF'
#!/bin/sh
printf '%s\n' "$1" >> "$HOME/.cache/notes-viewer.log"
EOF
chmod +x ~/.local/bin/notes-viewer
cat > ~/.local/share/applications/notes-viewer.desktop <<EOF
[Desktop Entry]
Type=Application
Name=Notes viewer
Exec=$HOME/.local/bin/notes-viewer %u
MimeType=x-scheme-handler/notes;
NoDisplay=true
EOF
desktop-file-validate ~/.local/share/applications/notes-viewer.desktop
update-desktop-database ~/.local/share/applications
xdg-mime default notes-viewer.desktop x-scheme-handler/notes
xdg-open 'notes://today'
```

- `Exec` field codes: `%f` one file, `%F` files, `%u`/`%U` URLs; the launcher passes the value as
  one argument. Same rule as autostart: absolute paths, no shell syntax; `Icon=` an absolute path
  or a theme icon name.
- `update-desktop-database` refreshes `MimeType=` associations; the app grid picks up new files by itself.

## 8. Clipboard, notifications, portals

- Clipboard on Wayland: `wl-copy` / `wl-paste` (package wl-clipboard); `xclip`/`xsel` only reach
  XWayland apps. `wl-paste --list-types` shows what is offered (text, image/png…). In scripts read
  text with `wl-paste --type text/plain`: the inferred type can fail ("not available as inferred
  output type"), e.g. when saving the user's clipboard before changing it. No trailing newline:
  `wl-paste --no-newline`, but `wl-copy --trim-newline` (`-n` in both).
- `notify-send 'Backup done' 'Copied 1204 files'` (package libnotify-bin); `-u critical`, `-t 5000`.
- Screen sharing, file pickers and screenshots of sandboxed and Wayland apps go through
  xdg-desktop-portal: if sharing shows a black screen or no picker,
  `systemctl --user status xdg-desktop-portal xdg-desktop-portal-gnome` (or `-kde`, `-wlr`, `-hyprland`).
- Flatpak permissions: `flatpak info --show-permissions APP`, `flatpak override --user
  --filesystem=~/Documents APP`, undo with `flatpak override --user --reset APP`.

More: [references/gnome.md](references/gnome.md) (extensions, power, appearance, recovery),
[references/kde.md](references/kde.md) (Plasma 6 files and D-Bus),
[references/troubleshooting.md](references/troubleshooting.md) (frozen or crashing desktop,
logs, Nvidia, XWayland apps).
