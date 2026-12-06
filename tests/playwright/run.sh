#!/usr/bin/env bash
# Scenario tests for the playwright skill. Every run writes into a fresh output folder.
#   tests/playwright/run.sh [outdir]
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
skill="$(cd "$here/../../skills/playwright" && pwd)"
out="${1:-$(mktemp -d)}"; mkdir -p "$out"
IMG=mcr.microsoft.com/playwright:v1.65.2-noble
status=0
ok() { echo "  ok    $1"; }
fail() { echo "  FAIL  $1"; status=1; }
cd "$here/project"
[ -d node_modules ] || npm install -s >/dev/null 2>&1

echo "== @playwright/test on the host"
if PW_OUT="$out/run1" PW_SNAPSHOTS="$out/snaps-host" npx -s playwright test --update-snapshots=missing >"$out/run1.log" 2>&1; then ok "suite (locators, late data, route mock, inert, dialog, aria snapshot, storageState, within) + baseline created"; else fail "suite (see $out/run1.log)"; fi
if PW_OUT="$out/run2" PW_SNAPSHOTS="$out/snaps-host" npx -s playwright test -g "screenshot baseline" >"$out/run2.log" 2>&1; then ok "baseline passes on re-run"; else fail "baseline re-run"; fi
if BREAK_CARD=1 PW_OUT="$out/run3" PW_SNAPSHOTS="$out/snaps-host" npx -s playwright test -g "screenshot baseline" >"$out/run3.log" 2>&1; then fail "deliberate visual change not detected"
elif grep -q "pixels" "$out/run3.log" && ls "$out"/run3/test-results/*/*-diff.png >/dev/null 2>&1 && ls "$out"/run3/test-results/*/trace.zip >/dev/null 2>&1; then ok "visual change fails with diff image and trace"; else fail "visual change output (see $out/run3.log)"; fi

echo "== pinned container ($IMG)"
if podman image exists "$IMG"; then
  crun() { podman run --rm --userns=keep-id --network host --ipc host -v "$here":/work:Z -v "$out":/out:Z -w /work/project \
    -e PW_OUT=/out/$1 -e PW_SNAPSHOTS=/out/$2 -e APP_PORT=4174 "$IMG" npx -s playwright test -g "screenshot baseline" ${3:-} >"$out/$1.log" 2>&1; }
  if crun c1 snaps-host; then fail "host baseline unexpectedly matches in the container"; else ok "host baseline fails in the container (machine-dependent rendering)"; fi
  if crun c2 snaps-container --update-snapshots=missing && crun c3 snaps-container; then ok "container baseline created and passes"; else fail "container baseline"; fi
else
  echo "  skip  container (image not pulled)"
fi

echo "== playwright cli, one-off scripts, Python"
port=4180
scratch=$(mktemp -d -p "$out" cli-XXXX)
(
  trap 'kill $(jobs -p) 2>/dev/null' EXIT
  python3 -m http.server $port --bind 127.0.0.1 --directory "$here/app" >/dev/null 2>&1 &
  sleep 1
  URL="http://127.0.0.1:$port/"
  cd "$scratch"
  C="$here/project/node_modules/.bin/playwright cli -s=skilltest"
  if ! $C open "$URL" >"$out/cli-chrome.log" 2>&1 && grep -q "Chromium distribution 'chrome' is not found" "$out/cli-chrome.log"; then ok "cli without --browser needs Google Chrome (documented)"; else echo "  info  cli opened without --browser (Google Chrome present?)"; fi
  $C close >/dev/null 2>&1
  {
    $C open "$URL" --browser chromium && $C snapshot > snap.txt &&
    e=$(grep -oE 'textbox "Email" \[ref=e[0-9]+\]' snap.txt | grep -oE 'e[0-9]+') &&
    p=$(grep -oE 'textbox "Password" \[ref=e[0-9]+\]' snap.txt | grep -oE 'e[0-9]+') &&
    b=$(grep -oE 'button "Sign in" \[ref=e[0-9]+\]' snap.txt | grep -oE 'e[0-9]+') &&
    $C fill "$e" "ada@example.com" && $C fill "$p" "secret" && $C click "$b" &&
    $C find "Welcome, ada@example.com" | grep -q "Found 1 match" &&
    $C recording-start && $C click "$b" && $C recording-stop | tee rec.txt | grep -q "getByRole" &&
    $C screenshot && ls .playwright-cli/*.png
  } >"$out/cli.log" 2>&1 && ok "cli session: snapshot refs, fill, click, find, recording → code, screenshot" || fail "cli session (see $out/cli.log)"
  $C close >/dev/null 2>&1; $C close-all >/dev/null 2>&1
  if URL="$URL" OUT="$out" node "$here/project/oneoff.mjs" >"$out/oneoff.log" 2>&1 && test -s "$out/page.png" && head -c 4 "$out/page.pdf" | grep -q "%PDF"; then ok "one-off Node script: full-page screenshot and PDF"; else fail "one-off script (see $out/oneoff.log)"; fi
  venv="$out/venv"
  if python3 -m venv "$venv" >/dev/null 2>&1 && "$venv/bin/pip" install -q pytest-playwright >"$out/pip.log" 2>&1 && "$venv/bin/python" -m playwright install chromium >/dev/null 2>&1; then
    snippet=$(python3 - "$skill/platform/linux.md" "$URL" "$out" <<'PY'
import sys
s = open(sys.argv[1]).read()
block = s.split("## Linux: Python equivalents")[1].split("```python")[1].split("```")[0]
print(block.replace("http://127.0.0.1:3000/", sys.argv[2]).replace('path="card.png"', f'path="{sys.argv[3]}/card.png"'))
PY
)
    if "$venv/bin/python" -c "$snippet" >"$out/python.log" 2>&1 && test -s "$out/card.png"; then ok "documented Python snippet"; else fail "Python snippet (see $out/python.log)"; fi
    if URL="$URL" "$venv/bin/pytest" -q "$here/test_shop_pytest.py" --browser chromium --tracing retain-on-failure -p no:cacheprovider >"$out/pytest.log" 2>&1; then ok "pytest-playwright with --browser/--tracing"; else fail "pytest (see $out/pytest.log)"; fi
  else
    echo "  skip  Python (venv/pip failed)"
  fi
)
[ $? -eq 0 ] || status=1
echo "== Electron (opt-in: RUN_ELECTRON=1; downloads Electron ~100 MB into the output folder)"
if [ "${RUN_ELECTRON:-}" = 1 ]; then
  edir="$out/electron"; mkdir -p "$edir"; cp "$here/electron/main.js" "$here/electron/e.spec.mjs" "$edir/"
  if (cd "$edir" && npm init -y >/dev/null && npm i -D -s electron @playwright/test@1.65.2 >/dev/null 2>&1 &&
      timeout 180 xvfb-run -a npx -s playwright test e.spec.mjs --reporter=list >"$out/electron.log" 2>&1); then ok "Electron app driven via _electron (fill, click, status, app.evaluate)"; else fail "Electron (see $out/electron.log)"; fi
else
  echo "  skip  Electron (set RUN_ELECTRON=1)"
fi
if "$here/project/node_modules/.bin/playwright" cli list 2>/dev/null | grep -q "skilltest"; then fail "cli session left open"; fi
echo "outputs: $out (scratch: $scratch)"
exit $status
