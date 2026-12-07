# Desktop troubleshooting

## Logs

```sh
journalctl --user -b -u 'org.gnome.Shell@*' --no-pager -n 50        # GNOME Shell (Ubuntu: @ubuntu, others: @wayland)
journalctl --user -b -p warning --no-pager -n 50                     # all user-session warnings
journalctl -b -1 --user -p err --no-pager | tail -30                 # previous boot (after a crash)
coredumpctl list --since today 2>/dev/null | tail -5                 # crashed programs (package systemd-coredump)
```

KDE: `journalctl --user -b -u plasma-plasmashell -u plasma-kwin_wayland --no-pager -n 50`.

## Frozen or crashing desktop

Ask what the user sees, then from another TTY (Ctrl+Alt+F3) or SSH:

1. **Is it one app?** `ps -eo pid,stat,pcpu,rss,comm --sort=-pcpu | head`; close or kill that app.
2. **GNOME Shell stuck at 100 % CPU or leaking memory**: on Wayland the shell *is* the display
   server; killing it ends the session and closes all apps (unsaved work is lost). Say so first.
   `loginctl terminate-session <id>` is the clean way out; the user logs in again.
3. **Crash loop right after login** (back to the login screen): usually an extension.
   `gsettings set org.gnome.shell disable-user-extensions true` from the TTY (as the user, with
   `XDG_RUNTIME_DIR=/run/user/$(id -u)`), log in, then enable extensions one at a time.
4. **Everything frozen, no TTY**: magic SysRq, if enabled (`cat /proc/sys/kernel/sysrq`: a bit
   mask; Ubuntu's 176 allows only S, U, B = Alt+SysRq+S, then U, then B: sync, remount read-only,
   reboot). Otherwise hold the power button.
5. After it is working: the logs above from `-b -1` show why.

## Apps

- **Blurry X11 app** with fractional scaling: XWayland apps are scaled up. GNOME:
  `xwayland-native-scaling` in `org.gnome.mutter experimental-features` (then the app must
  handle scaling itself). Electron/Chromium apps run natively on Wayland with
  `--ozone-platform-hint=auto` (recent versions do it by default).
- **Is an app native Wayland or XWayland?** Run `xlsclients` (package x11-utils): it lists only X11
  clients. In GNOME, Looking Glass (Alt+F2 `lg`) → Windows shows it too.
- **App won't start from the menu but works from a terminal**: `Exec` path or environment; run
  `gtk-launch name` (the .desktop name without `.desktop`) and read its error, or
  `journalctl --user -b | grep -i name`.
- **Global hotkeys, screen readers, colour pickers, auto-typers made for X11** don't work for
  Wayland windows by design; look for a portal-based or compositor-specific replacement.

## Graphics drivers (pointers only)

- Which driver: `lspci -k | grep -A3 -E 'VGA|3D|Display'`; OpenGL renderer
  `glxinfo -B` (package mesa-utils) or `vulkaninfo --summary`.
- Nvidia proprietary driver and Wayland: needs `nvidia-drm.modeset=1` (default in recent driver
  packages) and driver 555+ for explicit sync; flicker or freezes in XWayland apps usually mean an
  older driver. Changing drivers is a system change: ask, and keep a way back (previous kernel/
  driver in the boot menu).
- `nvidia-smi` shows the driver version and GPU load.

## Screen sharing, remote desktop

- Black window or no picker in a browser/Zoom/Teams: the portal for the desktop must be running
  (`systemctl --user status xdg-desktop-portal xdg-desktop-portal-gnome`) and the app must use
  PipeWire (Chrome: on by default; old Electron apps: `--enable-features=WebRTCPipeWireCapturer`).
- GNOME remote desktop (RDP): `grdctl status` (user sessions) and `sudo grdctl --system status`
  (remote login); enable from Settings → System → Remote Desktop.
