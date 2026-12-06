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
podman run --rm --userns=keep-id -v "$out":/out:Z -v "$here":/t:ro,Z -v "$skill":/skill:ro,Z "$image" \
  dbus-run-session -- bash /t/scenarios.sh
echo "logs: $out"

# The documented headless recipe (platform/linux.md), run verbatim with the GTK3 test app.
python3 - "$skill/platform/linux.md" > "$out/recipe.sh" <<'PY'
import sys
s = open(sys.argv[1]).read()
block = s.split("## Linux: headless test display")[1].split("```sh")[1].split("```")[0]
block = block.replace("<skill dir>", "/skill").replace("myapp & python3", "python3 /t/greeter_gtk3.py & python3")
block = block.replace('"$T" wait myapp', '"$T" wait greeter_gtk3').replace("myapp --role", "greeter_gtk3 --role")
print(block)
PY
if podman run --rm --userns=keep-id -v "$out":/out:Z -v "$here":/t:ro,Z -v "$skill":/skill:ro,Z "$image" bash /out/recipe.sh >"$out/recipe.log" 2>&1; then
  echo "  ok    documented-headless-recipe"
else
  echo "  FAIL  documented-headless-recipe (see $out/recipe.log)"; exit 1
fi
