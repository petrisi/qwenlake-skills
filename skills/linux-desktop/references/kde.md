# KDE Plasma 6 details

## Config files

| File in `~/.config` | What |
|---|---|
| `kdeglobals` | colours, fonts, icons, single/double click (`[KDE] SingleClick`), `AnimationDurationFactor` |
| `kwinrc` | window manager: focus, virtual desktops, effects, tiling, Night Light (`[NightColor]`) |
| `kxkbrc` | keyboard layouts and XKB options (`[Layout]`) |
| `kcminputrc` | mouse, touchpad (per device), key repeat, cursor theme |
| `kglobalshortcutsrc` | global shortcuts (edited by the shortcut service; see below) |
| `powerdevilrc` | power and screen-off settings |
| `plasma-org.kde.plasma.desktop-appletsrc` | panels and widgets (Plasma rewrites it while running) |
| `kscreenlockerrc` | lock screen (`[Daemon] Autolock`, `Timeout` in minutes) |

```sh
kreadconfig6 --file kwinrc --group Windows --key FocusPolicy --default ClickToFocus
kwriteconfig6 --file kwinrc --group Windows --key FocusPolicy FocusFollowsMouse
qdbus6 org.kde.KWin /KWin reconfigure
sleep 2; qdbus6 org.kde.KWin /KWin supportInformation | grep -m1 focusPolicy
```

- `reconfigure` returns at once and applies **asynchronously**: check after a second or two
  (`supportInformation` lists KWin's live options). Without it a written value is sometimes picked
  up by itself and sometimes not (both measured): always reconfigure, then check.
- `kreadconfig6` prints nothing for a missing key unless `--default` is given. With
  `--type bool` it prints nothing at all and answers with the **exit status** (0 true, 1 false).
- `kwriteconfig6 --notify` sends KConfig's change notification, which some apps apply live; it
  did not apply a KWin option (measured): still `reconfigure`.
- Some state has its own D-Bus API instead of a key: virtual desktops are added with
  `qdbus6 org.kde.KWin /VirtualDesktopManager org.kde.KWin.VirtualDesktopManager.createDesktop 1 "Two"`
  (KWin writes `kwinrc` itself); writing `[Desktops] Number` and reconfiguring does not add one.
- Look-and-feel, colour schemes and wallpapers have their own tools: `plasma-apply-colorscheme
  BreezeDark`, `plasma-apply-lookandfeel -a org.kde.breezedark.desktop`, `plasma-apply-wallpaperimage ~/Pictures/x.jpg`,
  `plasma-apply-desktoptheme`.
- Find which file a setting lands in: note `ls -lt ~/.config | head` before and after changing it
  in System Settings, then `diff` the backup.

## Shortcuts

KWin and Plasma shortcuts are owned by the `kglobalaccel` service, which writes
`kglobalshortcutsrc` itself. Editing the file while it runs is overwritten or ignored. Reliable:
System Settings → Keyboard → Shortcuts (Add New → Command or Script), or edit the file while
logged out (from a TTY) and log in again. `X-KDE-Shortcuts=` in a `.desktop` file is an app's
*default* shortcut (System Settings uses it), not a user setting. Not tested here.

## D-Bus

```sh
qdbus6 | grep -i kde                 # services
qdbus6 org.kde.KWin /KWin            # methods of one object
qdbus6 org.kde.KWin /KWin supportInformation | head -30
```

Useful calls: `qdbus6 org.kde.KWin /KWin reconfigure`, `qdbus6 org.kde.krunner /App display`,
`qdbus6 org.kde.ksmserver /KSMServer logout 0 0 0` (asks nothing: log out now; only on request),
`qdbus6 org.kde.plasmashell /PlasmaShell evaluateScript '…'` (Plasma scripting for panels).

## Displays

```sh
kscreen-doctor -o                    # outputs, modes, scale, position (-j: JSON)
kscreen-doctor output.DP-1.scale.1.5
kscreen-doctor output.HDMI-A-1.disable
```

Scale goes in 1/120 steps: 1.25, 1.4, 1.5 stay; 1.33 becomes 1.325 (measured). Output names are
in `-o` (`DP-1`, `eDP-1`; a virtual one is `Virtual-0`). Plasma 6 saves the layout in
`~/.config/kwinoutputconfig.json` (Plasma 5 used `~/.local/share/kscreen/`).

## Restart pieces

- Panel/desktop shell: `systemctl --user restart plasma-plasmashell.service`.
- Plasmoids and themes: `kpackagetool6 -l -t Plasma/Applet`, `kpackagetool6 -t Plasma/Applet -i dir-or-file`.
- KWin on Wayland is the session: restarting it ends the session. On X11 `kwin_x11 --replace &`.
- Plasma 6 runs its parts as systemd user units: `systemctl --user list-units 'plasma-*'`.
