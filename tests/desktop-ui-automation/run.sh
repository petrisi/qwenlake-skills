#!/usr/bin/env bash
# Scenario tests for the desktop-ui-automation skill in a throwaway rootless Podman container.
#   tests/desktop-ui-automation/run.sh [outdir]
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
skill="$(cd "$here/../../skills/desktop-ui-automation" && pwd)"
out="${1:-$(mktemp -d)}"
mkdir -p "$out"
image=qwenlake-test-desktop-ui
podman image exists "$image" || podman build -q -t "$image" "$here" >/dev/null
status=0
podman run --rm --userns=keep-id -v "$out":/out:Z -v "$here":/t:ro,Z -v "$skill":/skill:ro,Z "$image" \
  dbus-run-session -- bash /t/scenarios.sh || status=1
echo "logs: $out"

# The documented headless recipe (platform/linux.md), run verbatim with the GTK3 test app:
# in the container, and on the host through a pipe (as a shell tool runs it) to prove it returns
# promptly and leaves no background processes behind.
recipe() { # skill-dir test-dir
  python3 - "$skill/platform/linux.md" "$1" "$2" <<'PY'
import sys
s = open(sys.argv[1]).read()
block = s.split("## Linux: headless test display")[1].split("```sh")[1].split("```")[0]
block = block.replace("<skill dir>", sys.argv[2]).replace("myapp >", f"python3 {sys.argv[3]}/greeter_gtk3.py >")
block = block.replace('"$T" wait myapp', '"$T" wait greeter_gtk3').replace("myapp --role", "greeter_gtk3 --role")
print(block)
PY
}
recipe /skill /t > "$out/recipe.sh"
if podman run --rm --userns=keep-id -v "$out":/out:Z -v "$here":/t:ro,Z -v "$skill":/skill:ro,Z "$image" bash /out/recipe.sh >"$out/recipe.log" 2>&1; then
  echo "  ok    documented-headless-recipe (container)"
else
  echo "  FAIL  documented-headless-recipe (container, see $out/recipe.log)"; status=1
fi
if command -v xvfb-run >/dev/null && command -v dbus-run-session >/dev/null; then
  recipe "$skill" "$here" > "$out/recipe-host.sh"
  before=$(( $(pgrep -c -x Xvfb || true) + $(pgrep -c -f '^python3 .*greeter_gtk3.py' || true) ))
  start=$(date +%s)
  if timeout 60 bash "$out/recipe-host.sh" 2>&1 | cat >"$out/recipe-host.log"; [ "${PIPESTATUS[0]}" -eq 0 ]; then
    sleep 1; after=$(( $(pgrep -c -x Xvfb || true) + $(pgrep -c -f '^python3 .*greeter_gtk3.py' || true) )); took=$(( $(date +%s) - start ))
    if [ "$after" -le "$before" ] && [ "$took" -lt 30 ]; then
      echo "  ok    documented-headless-recipe (host, ${took}s, nothing left running)"
    else
      echo "  FAIL  documented-headless-recipe (host): ${took}s, processes before=$before after=$after"; status=1
    fi
  else
    echo "  FAIL  documented-headless-recipe (host, see $out/recipe-host.log)"; status=1
  fi
else
  echo "  skip  documented-headless-recipe on host (needs xvfb-run, dbus-run-session)"
fi
exit $status
