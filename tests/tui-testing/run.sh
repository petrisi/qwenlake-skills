#!/usr/bin/env bash
# Scenario tests for the tui-testing skill.
#   tests/tui-testing/run.sh [outdir]
# Container (rootless Podman): tui-test against htop, vim, dialog and a prompt app; tmux and
# pexpect/pyte fallbacks. Host: qwenlake's own TUI in mock mode (if installed) and the Python API.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
out="${1:-$(mktemp -d)}"
mkdir -p "$out"
status=0
tt="$(command -v tui-test || true)"
if [ -z "$tt" ]; then echo "tui-test is not installed (see the skill)"; exit 2; fi
# VHS 2 (renders itself; no ttyd or Chrome), checksum-verified, cached in $out.
vhsdir="$out/vhs"; mkdir -p "$vhsdir"
if [ ! -x "$vhsdir/vhs" ]; then
  (cd "$vhsdir" && gh release download v2.0.0 -R charmbracelet/vhs -p 'vhs_2.0.0_Linux_x86_64.tar.gz' -p checksums.txt --clobber &&
   grep ' vhs_2.0.0_Linux_x86_64.tar.gz$' checksums.txt | sha256sum -c - >/dev/null &&
   tar -xzf vhs_2.0.0_Linux_x86_64.tar.gz --strip-components=1 --wildcards '*/vhs') || { echo "VHS download failed"; status=1; }
fi
image=qwenlake-test-tui
podman image exists "$image" || podman build -q -t "$image" "$here" >/dev/null
podman run --rm --userns=keep-id -v "$out":/out:Z -v "$here":/t:ro,Z -v "$(dirname "$tt")/tui-test":/opt/tui-test/tui-test:ro,Z -v "$vhsdir/vhs":/opt/tui-test/vhs:ro,Z \
  "$image" bash /t/scenarios.sh || status=1

# The documented tmux recipe (platform/linux.md), run verbatim in the container.
python3 - "$here/../../skills/tui-testing/platform/linux.md" > "$out/tmux-recipe.sh" <<'PY'
import sys
s = open(sys.argv[1]).read()
block = s.split("## Linux: tmux fallback")[1].split("```sh")[1].split("```")[0]
print("set -e\n" + block.replace('"myapp --flag"', '"python3 /t/ready_app.py"'))
PY
if podman run --rm --userns=keep-id -v "$out":/out:Z -v "$here":/t:ro,Z "$image" bash /out/tmux-recipe.sh >"$out/tmux-recipe.log" 2>&1 &&
   grep -q "Saved hello" "$out/tmux-recipe.log"; then
  echo "  ok    documented-tmux-recipe"
else
  echo "  FAIL  documented-tmux-recipe (see $out/tmux-recipe.log)"; status=1
fi

# The documented pexpect + pyte snippet (platform/linux.md), run verbatim in the container.
python3 - "$here/../../skills/tui-testing/platform/linux.md" > "$out/pyte-snippet.py" <<'PY'
import sys
s = open(sys.argv[1]).read()
block = s.split("feed the output into a pyte screen")[1].split("```python")[1].split("```")[0]
print(block.replace('pexpect.spawn("myapp"', 'pexpect.spawn("python3 /t/ready_app.py"'))
PY
if podman run --rm --userns=keep-id -v "$out":/out:Z -v "$here":/t:ro,Z "$image" python3 /out/pyte-snippet.py >"$out/pyte-snippet.log" 2>&1; then
  echo "  ok    documented-pyte-snippet"
else
  echo "  FAIL  documented-pyte-snippet (see $out/pyte-snippet.log)"; status=1
fi

echo "== host"
if command -v qwenlake >/dev/null; then
  S=qwenlake-dogfood-$$
  TT() { tui-test --session "$S" "$@"; }
  {
    TT run --cols 120 --rows 35 -- qwenlake --mock >/dev/null &&
    TT expect text "ready" --timeout 15000 >/dev/null &&
    TT type "hello from tui-testing" >/dev/null && TT key press Enter >/dev/null &&
    TT expect text "Mock reply" --timeout 20000 >/dev/null &&
    TT wait idle >/dev/null && TT expect text " ready " --timeout 20000 >/dev/null &&
    # a request that makes the mock run a 2 s shell command; while busy, Ctrl+C twice quits
    TT type "run a shell command" >/dev/null && TT key press Enter >/dev/null &&
    TT expect text "running shell" --timeout 15000 >/dev/null &&
    TT key press ctrl+c >/dev/null && TT expect text "press Ctrl+C again" --timeout 3000 >/dev/null &&
    TT key press ctrl+c >/dev/null &&
    TT wait exit --timeout 15000 >/dev/null
  } >"$out/qwenlake.log" 2>&1 && echo "  ok    qwenlake-mock-tui (prompt, reply, Ctrl+C twice while busy quits)" ||
    { echo "  FAIL  qwenlake-mock-tui (see $out/qwenlake.log)"; TT text >>"$out/qwenlake.log" 2>&1; status=1; }
  TT kill >/dev/null 2>&1; TT close >/dev/null 2>&1
else
  echo "  skip  qwenlake-mock-tui (qwenlake not installed)"
fi

venv="$out/venv"
if python3 -m venv "$venv" >/dev/null 2>&1 && "$venv/bin/pip" install -q tui-test >"$out/pip.log" 2>&1; then
  if "$venv/bin/python" - >"$out/python-api.log" 2>&1 <<'PY'
import asyncio
from tui_test import TuiTest

async def main():
    async with TuiTest.ephemeral() as terminal:
        await terminal.run("htop")
        await terminal.get_by_text("F10Quit").expect()
        await terminal.keyboard.press("F2")
        await terminal.get_by_text("Setup").expect()
asyncio.run(main())
PY
  then echo "  ok    python-api (pip install tui-test; ephemeral session, locators)"; else echo "  FAIL  python-api (see $out/python-api.log)"; status=1; fi
else
  echo "  skip  python-api (venv or pip install failed, see $out/pip.log)"
fi
echo "logs: $out"
exit $status
