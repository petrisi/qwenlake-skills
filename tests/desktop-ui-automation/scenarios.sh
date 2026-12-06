#!/usr/bin/env bash
# Runs inside the test container under `dbus-run-session`. Drives GTK3, GTK4, Qt6, Chromium and
# GNOME Calculator through AT-SPI (skills/desktop-ui-automation/scripts/atspi-tool.py), plus
# xdotool (X11) and wtype (wlroots) keyboard input. Prints ok/FAIL per scenario.
set -uo pipefail
T=/t; A="python3 -B /skill/scripts/atspi-tool.py"
ok=0; fail=0
check() { local name="$1"; shift; if "$@" >"/out/$name.log" 2>&1; then echo "  ok    $name"; ok=$((ok+1)); else echo "  FAIL  $name"; sed 's/^/        /' "/out/$name.log" | tail -5; fail=$((fail+1)); fi; }
expect_fail() { local name="$1"; shift; if "$@" >"/out/$name.log" 2>&1; then echo "  FAIL  $name (expected failure)"; fail=$((fail+1)); else echo "  ok    $name (fails as documented)"; ok=$((ok+1)); fi; }
greet() { # app-name entry-role name [extra selector for the field]
  $A wait "$1" --role "$2" ${4:+--name "$4"} --timeout 20 >/dev/null &&
  $A set-text "$1" --role "$2" ${4:+--name "$4"} --value "$3" >/dev/null &&
  $A do "$1" --role button --name Greet >/dev/null &&
  $A wait "$1" --role label --until-text "Hello $3" --timeout 5
}
stop() { pkill -f "$1" 2>/dev/null; sleep 0.5; }

# The AT-SPI bus is started on demand by D-Bus activation; make sure it is up.
/usr/libexec/at-spi-bus-launcher --launch-immediately &>/out/atspi.log &
sleep 1

echo "== X11 (Xvfb)"
Xvfb :99 -screen 0 1280x800x24 -nolisten tcp &>/out/xvfb.log & export DISPLAY=:99; sleep 1

python3 $T/greeter_gtk3.py & sleep 2
check gtk3-default-exposed   $A wait greeter_gtk3 --role frame --timeout 10
check gtk3-drive             greet greeter_gtk3 text Ada
# keyboard input on X11: focus the field via AT-SPI, then type with xdotool
check gtk3-xdotool-type      bash -c "$A set-text greeter_gtk3 --role text --value '' >/dev/null && $A focus greeter_gtk3 --role text >/dev/null && xdotool type --delay 20 'Grace' && xdotool key Return && $A wait greeter_gtk3 --role label --until-text 'Hello Grace' --timeout 5"
# A repeated name: GTK windows without a window manager expose titlebar buttons (Close);
# --inside dialog picks the dialog's own Close button.
check gtk3-dialog-inside     bash -c "$A do greeter_gtk3 --role button --name 'Open dialog' >/dev/null && $A wait greeter_gtk3 --role dialog --name Error --timeout 5 >/dev/null && test \$($A find greeter_gtk3 --role button --name Close | wc -l) -ge 2 && $A do greeter_gtk3 --inside dialog --role button --name Close >/dev/null && $A wait greeter_gtk3 --role dialog --gone --timeout 5"
stop greeter_gtk3

python3 $T/greeter_gtk4.py & sleep 2
check gtk4-drive             greet python3 text Linus
stop greeter_gtk4

python3 $T/greeter_qt6.py & sleep 2
expect_fail qt6-hidden-by-default  $A find greeter-qt6 --role button --name Greet
stop greeter_qt6
QT_LINUX_ACCESSIBILITY_ALWAYS_ON=1 python3 $T/greeter_qt6.py & sleep 2
check qt6-with-env           greet greeter-qt6 text Margaret
stop greeter_qt6
check a11y-enable            $A status --enable
python3 $T/greeter_qt6.py & sleep 2
check qt6-with-session-switch greet greeter-qt6 text Grace
stop greeter_qt6
check a11y-disable           $A status --disable

chromium --no-sandbox --disable-gpu --user-data-dir=/tmp/c1 --no-first-run file://$T/greeter.html &>/out/chromium1.log & sleep 6
expect_fail chromium-web-content-hidden  $A find "title:Greeter Web" --role entry
stop chromium
ACCESSIBILITY_ENABLED=1 chromium --no-sandbox --disable-gpu --user-data-dir=/tmp/c2 --no-first-run --force-renderer-accessibility file://$T/greeter.html &>/out/chromium2.log & sleep 6
# Web fields have no EditableText: focus over AT-SPI, then type with the keyboard tool.
expect_fail chromium-set-text-refused  $A set-text "title:Greeter Web" --role entry --name Name --value Tim
check chromium-forced        bash -c "$A focus 'title:Greeter Web' --role entry --name Name >/dev/null && xdotool type --delay 20 Tim && $A do 'title:Greeter Web' --role button --name Greet >/dev/null && $A wait 'title:Greeter Web' --until-text 'Hello Tim' --timeout 5"
stop chromium

gnome-calculator &>/out/calc.log & sleep 3
check calculator-7x6         bash -c "for k in C 7 × 6 =; do $A do gnome-calculator --role button --name \$k >/dev/null || exit 1; done; $A wait gnome-calculator --role text --until-text 42 --timeout 5"
stop gnome-calculator
kill %1 2>/dev/null; pkill Xvfb; unset DISPLAY

echo "== wlroots (headless Sway)"
export XDG_RUNTIME_DIR=/tmp/xdg; mkdir -p -m 700 $XDG_RUNTIME_DIR
WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=pixman sway -c /dev/null &>/out/sway.log &
for _ in $(seq 50); do ls $XDG_RUNTIME_DIR/wayland-* >/dev/null 2>&1 && break; sleep 0.1; done
export WAYLAND_DISPLAY=$(basename "$(ls $XDG_RUNTIME_DIR/wayland-* | grep -v lock | head -1)")
GDK_BACKEND=wayland python3 $T/greeter_gtk4.py & sleep 2
check wayland-gtk4-drive     greet python3 text Ada
stop greeter_gtk4
# GTK4 refuses grab_focus over AT-SPI and pressing a button via AT-SPI moves focus to it; start
# fresh so the entry has its default focus, then type.
GDK_BACKEND=wayland python3 $T/greeter_gtk4.py & sleep 2
# Text and keys in ONE wtype call (separate calls lose the key).
# The skill's pattern: wait for the window, type with an initial pause (first key is otherwise
# lost), verify the result. No focused state is reported without input devices.
check wayland-wtype          bash -c "$A wait python3 --role frame --timeout 10 >/dev/null && wtype -s 150 'Barbara' -k Return && $A wait python3 --role label --until-text 'Hello Barbara' --timeout 5"
stop greeter_gtk4

echo "scenarios: $ok ok, $fail failed"
[ "$fail" -eq 0 ]
