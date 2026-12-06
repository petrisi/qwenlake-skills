#!/usr/bin/env bash
# Scenario tests for the screen-capture skill in a throwaway rootless Podman container.
#   tests/screen-capture/run.sh [outdir]
# Builds the image if needed, runs X11 (Xvfb), wlroots (headless Sway) and headless Chromium
# captures with the commands the skill documents, and checks the files. Exit 0 = all passed.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
out="${1:-$(mktemp -d)}"
mkdir -p "$out"
image=qwenlake-test-screen-capture
podman image exists "$image" || podman build -q -t "$image" "$here" >/dev/null

podman run --rm --userns=keep-id -v "$out":/out:Z -v "$here":/t:ro,Z "$image" bash /t/scenarios.sh
python3 "$here/check.py" "$out"
echo "outputs: $out"
