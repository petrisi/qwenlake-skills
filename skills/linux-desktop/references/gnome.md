# GNOME details

## Extensions

```sh
gnome-extensions list --enabled
gnome-extensions info ubuntu-dock@ubuntu.com | head -6
gsettings get org.gnome.shell enabled-extensions
```

- `gnome-extensions install --force ext.zip` unpacks into `~/.local/share/gnome-shell/extensions/`,
  but **on Wayland the running shell does not load a new extension**: the user must log out and in
  (Alt+F2 `r` restarted the shell only on X11). Then `gnome-extensions enable UUID`. Until then
  `info`, `enable` and also `uninstall` say the extension doesn't exist; to take back a fresh install
  before logging out, delete its folder `~/.local/share/gnome-shell/extensions/UUID` (ask first).
- Enable and disable apply immediately for extensions the shell already knows.
- An extension made for an older GNOME is refused ("OUT OF DATE" in `info`). Forcing it
  (`disable-extension-version-validation`) is the usual cause of a crashing shell: say so before suggesting it.
- Some extensions are part of the distro's session (Ubuntu: dock, app indicators, desktop icons
  are listed as enabled although not all are in `enabled-extensions`); they come back after login.
- All user extensions off, e.g. when the shell misbehaves: `gsettings set org.gnome.shell
  disable-user-extensions true` (undo: `false`).
- Install from extensions.gnome.org only with the user's choice of extension. The zip for the
  running shell version: `curl -s 'https://extensions.gnome.org/extension-info/?uuid=UUID&shell_version=50'`
  returns JSON whose `download_url` (relative: prefix `https://extensions.gnome.org`) is the zip.

## Appearance

| What | Key |
|---|---|
| Dark mode | `org.gnome.desktop.interface color-scheme` `'prefer-dark'` / `'default'` |
| Accent colour (47+) | `org.gnome.desktop.interface accent-color` (`gsettings range` lists them) |
| Legacy GTK3 theme | `org.gnome.desktop.interface gtk-theme` (`'Adwaita-dark'`; libadwaita apps ignore it) |
| Fonts | `font-name`, `monospace-font-name`, `document-font-name` in `org.gnome.desktop.interface` |
| Larger text | `org.gnome.desktop.interface text-scaling-factor` (1.25) |
| Window buttons | `org.gnome.desktop.wm.preferences button-layout` (`':minimize,maximize,close'`) |
| Seconds, battery % | `clock-show-seconds`, `show-battery-percentage` in `org.gnome.desktop.interface` |
| Dock / favourites | `org.gnome.shell favorite-apps` (list of .desktop names) |

## Power, screen blanking, lock

| What | Key (seconds; 0 = never) |
|---|---|
| Blank screen after idle | `org.gnome.desktop.session idle-delay` |
| Lock when blanked, delay | `org.gnome.desktop.screensaver lock-enabled`, `lock-delay` |
| Suspend on AC / battery | `org.gnome.settings-daemon.plugins.power sleep-inactive-ac-timeout` and `-type` (`'nothing'`, `'suspend'`), same with `battery` |
| Power button | `org.gnome.settings-daemon.plugins.power power-button-action` |
| Night light | `org.gnome.settings-daemon.plugins.color night-light-enabled`, `night-light-temperature` |

- Power profile: `powerprofilesctl get` / `set power-saver|balanced|performance`.
- Something keeps the screen awake: `gnome-session-inhibit --list` (GNOME 46+) or
  `busctl --user call org.gnome.SessionManager /org/gnome/SessionManager org.gnome.SessionManager IsInhibited u 8`.
- Lid and suspend for the whole machine are `logind` settings (`/etc/systemd/logind.conf.d/`, root).

## Backup and move settings

```sh
dconf dump / > all-dconf.ini                         # everything the user changed
dconf dump /org/gnome/settings-daemon/plugins/media-keys/ > shortcuts.ini
```

Restore one subtree on another machine with `dconf load /org/gnome/settings-daemon/plugins/media-keys/ < shortcuts.ini`.
Loading a full dump also restores machine-specific state (window sizes, monitor-tied keys): prefer subtrees.
