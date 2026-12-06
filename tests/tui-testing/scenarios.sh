#!/usr/bin/env bash
# Runs inside the test container. tui-test scenarios (primary tool) and tmux / pexpect+pyte
# fallbacks, each with the commands the skill documents. Prints ok/FAIL per scenario.
set -uo pipefail
cd /out
export PATH=/opt/tui-test:$PATH
ok=0; fail=0
check() { local name="$1"; shift; if "$@" >"/out/$name.log" 2>&1; then echo "  ok    $name"; ok=$((ok+1)); else echo "  FAIL  $name"; tail -5 "/out/$name.log" | sed 's/^/        /'; fail=$((fail+1)); fi; }
TT() { tui-test --session "$S" "$@"; }

echo "== tui-test"
S=htop
check tt-htop bash -c '
  TT() { tui-test --session htop "$@"; }
  TT run --cols 100 --rows 30 -- htop >/dev/null &&
  TT expect text "F10Quit" --timeout 10000 >/dev/null &&
  TT key press F2 >/dev/null &&
  TT expect text "Categories" --timeout 5000 >/dev/null &&
  TT key press Escape >/dev/null && TT expect text "Categories" --not --timeout 5000 >/dev/null &&
  TT key press q >/dev/null && TT wait exit --timeout 5000 >/dev/null &&
  TT state | grep -q "^exited: 0"; rc=$?; TT close >/dev/null; exit $rc'

check tt-vim-modes bash -c '
  TT() { tui-test --session vim "$@"; }
  rm -f /tmp/note.txt
  TT run --cols 80 --rows 20 -- vim -u NONE -N /tmp/note.txt >/dev/null &&
  TT wait idle >/dev/null &&
  TT type "ihello from vim" >/dev/null && TT key press Escape >/dev/null &&
  TT type ":wq" >/dev/null && TT key press Enter >/dev/null &&
  TT wait exit --timeout 5000 >/dev/null && grep -qx "hello from vim" /tmp/note.txt; rc=$?; TT close >/dev/null; exit $rc'

check tt-dialog-form bash -c '
  TT() { tui-test --session dlg "$@"; }
  TT run --cols 70 --rows 20 -- sh -c "dialog --inputbox Name: 8 40 2>/tmp/dlg.out" >/dev/null &&
  TT expect text "Name:" --timeout 5000 >/dev/null &&
  TT type "Ada" >/dev/null && TT key press Enter >/dev/null &&
  TT wait exit --timeout 5000 >/dev/null && grep -qx Ada /tmp/dlg.out && TT state | grep -q "^exited: 0"; rc=$?; TT close >/dev/null; exit $rc'

check tt-prompt-app bash -c '
  TT() { tui-test --session prompt "$@"; }
  TT run --cols 80 --rows 10 -- python3 /t/prompt_app.py >/dev/null &&
  TT expect text "Your name:" --timeout 5000 >/dev/null && TT submit "Grace" >/dev/null &&
  TT expect text "[y/N]" --timeout 5000 >/dev/null && TT submit "y" >/dev/null &&
  TT expect text "Created account Grace" --fg 2 --timeout 5000 >/dev/null &&
  TT wait exit --timeout 5000 >/dev/null && TT state | grep -q "^exited: 0"; rc=$?; TT close >/dev/null; exit $rc'

check tt-colour-negative bash -c '
  TT() { tui-test --session col "$@"; }
  TT run --cols 80 --rows 10 -- python3 /t/prompt_app.py >/dev/null &&
  TT submit "Bob" >/dev/null && TT expect text "[y/N]" --timeout 5000 >/dev/null && TT submit "n" >/dev/null &&
  TT expect text "Aborted" --fg 1 --timeout 5000 >/dev/null &&
  ! TT expect text "Aborted" --fg 2 --timeout 500 >/dev/null &&
  TT wait exit --timeout 5000 >/dev/null && TT state | grep -q "^exited: 1"; rc=$?; TT close >/dev/null; exit $rc'

# Shell sessions: in 0.1.1 the exit code of a submitted command is not tracked (upstream #288);
# the skill tells the agent to print it: `cmd; echo "EXIT=$?"`.
check tt-shell-exit-workaround bash -c '
  TT() { tui-test --session sh "$@"; }
  TT open --shell bash --cols 80 --rows 12 >/dev/null && TT wait ready --timeout 10000 >/dev/null &&
  TT submit "ls /nonexistent; echo \"EXIT=\$?\"" >/dev/null &&
  TT expect text "EXIT=2" --timeout 5000 >/dev/null; rc=$?; TT close >/dev/null; exit $rc'

check tt-screenshots bash -c '
  TT() { tui-test --session shot "$@"; }
  TT run --cols 40 --rows 5 -- sh -c "printf \"idea 💡 ok ✓ \033[1;34mbold blue\033[0m\n\"; sleep 30" >/dev/null &&
  TT expect text "idea" --timeout 5000 >/dev/null &&
  TT screenshot -o /out/shot.png >/dev/null && TT screenshot -o /out/shot.svg >/dev/null &&
  TT text > /out/shot.txt && grep -q "bold blue" /out/shot.txt &&
  test -s /out/shot.png && test -s /out/shot.svg; rc=$?; TT kill >/dev/null 2>&1; TT close >/dev/null; exit $rc'

check tt-record-gif bash -c '
  TT() { tui-test --session rec "$@"; }
  TT open --shell bash --cols 60 --rows 8 >/dev/null && TT wait ready --timeout 10000 >/dev/null &&
  TT record start /out/rec.gif --fps 10 >/dev/null &&
  TT submit "echo recording-ok" >/dev/null && TT expect text "recording-ok" --timeout 5000 >/dev/null &&
  TT record stop >/dev/null; rc=$?; TT close >/dev/null; test -s /out/rec.gif && exit $rc'

# Tapes: `tui-test tape` arrives after 0.1.1; VHS 2 (no ttyd/Chrome) runs them today.
check vhs-tape bash -c 'cd /tmp && vhs /t/demo.tape >/out/vhs.log 2>&1 && test -s /out/tape.gif && test -s /out/tape.png'

# Dependency facts the skill states: tui-test GIFs need no ffmpeg, its MP4 does; VHS needs ffmpeg.
nof=$(mktemp -d); for b in bash sh sleep cat printf; do ln -s "$(command -v $b)" "$nof/$b"; done
check tt-gif-without-ffmpeg bash -c "
  TT() { env PATH=$nof /opt/tui-test/tui-test --session noff \"\$@\"; }
  TT run --cols 40 --rows 5 -- sh -c 'echo hi; sleep 20' >/dev/null &&
  ! TT record start /out/x.mp4 >/dev/null 2>&1 &&
  TT record start /out/noff.gif >/dev/null && sleep 1 && TT record stop >/dev/null; rc=\$?
  TT kill >/dev/null 2>&1; TT close >/dev/null; test -s /out/noff.gif && exit \$rc"
check vhs-needs-ffmpeg bash -c "cd /tmp && env PATH=$nof /opt/tui-test/vhs /t/demo.tape 2>&1 | grep -q 'ffmpeg is not installed'"

echo "== fallback: tmux"
check tmux-drive bash -c '
  sock=t-$$; tmux -L $sock -f /dev/null new-session -d -s app -x 100 -y 30 "htop" &&
  for i in $(seq 50); do tmux -L $sock capture-pane -p -t app | grep -q F10Quit && break; sleep 0.1; done &&
  tmux -L $sock capture-pane -p -t app | grep -q F10Quit &&
  tmux -L $sock send-keys -t app F2 &&
  for i in $(seq 50); do tmux -L $sock capture-pane -p -t app | grep -q Setup && break; sleep 0.1; done &&
  tmux -L $sock capture-pane -p -t app | grep -q Setup &&
  tmux -L $sock capture-pane -p -e -t app | grep -q $(printf "\033") ; rc=$?
  tmux -L $sock kill-server; exit $rc'

check tmux-exit-status bash -c '
  sock=t-$$; tmux -L $sock -f /dev/null new-session -d -s app -x 80 -y 10 &&
  tmux -L $sock set-option -t app remain-on-exit on >/dev/null &&
  tmux -L $sock respawn-pane -k -t app "python3 /t/prompt_app.py" &&
  for i in $(seq 50); do tmux -L $sock capture-pane -p -t app | grep -q "Your name" && break; sleep 0.1; done &&
  tmux -L $sock send-keys -t app -l "Bob" && tmux -L $sock send-keys -t app Enter &&
  sleep 0.3 && tmux -L $sock send-keys -t app -l "n" && tmux -L $sock send-keys -t app Enter &&
  for i in $(seq 50); do [ "$(tmux -L $sock display -p -t app "#{pane_dead}")" = 1 ] && break; sleep 0.1; done &&
  [ "$(tmux -L $sock display -p -t app "#{pane_dead_status}")" = 1 ]; rc=$?
  tmux -L $sock kill-server; exit $rc'

echo "== fallback: pexpect (+ pyte)"
check pexpect-prompt python3 -c '
import pexpect, sys
c = pexpect.spawn("python3 /t/prompt_app.py", encoding="utf-8", timeout=5, dimensions=(24, 80))
c.expect("Your name: "); c.sendline("Ada")
c.expect(r"\[y/N\] "); c.sendline("y")
c.expect("Created account Ada"); c.expect(pexpect.EOF); c.close()
sys.exit(0 if c.exitstatus == 0 else 1)'

check pexpect-pyte-screen python3 -c '
import pexpect, pyte, sys, time
screen = pyte.Screen(80, 24); stream = pyte.ByteStream(screen)
c = pexpect.spawn("htop", dimensions=(24, 80), env={"TERM": "xterm-256color", "LANG": "C.UTF-8", "PATH": "/usr/bin:/bin"})
deadline = time.time() + 10
while time.time() < deadline:
    try: stream.feed(c.read_nonblocking(65536, timeout=0.2))
    except pexpect.TIMEOUT: pass
    if any("F10Quit" in l for l in screen.display): break
ok = any("F10Quit" in l for l in screen.display)
bottom = screen.display[-1]
c.send("q"); c.expect(pexpect.EOF, timeout=5)
print(bottom); sys.exit(0 if ok else 1)'

echo "scenarios: $ok ok, $fail failed"
[ "$fail" -eq 0 ]
