#!/bin/sh
# Clean-room check of SKILL.md sections 2 (setup) and 3 (new project): a fresh Ubuntu container
# (rootless Podman, removed afterwards) runs both blocks verbatim and must end with a debug APK.
# `sudo ` is stripped (the container runs as root). Usage: tests/android-development/clean-room.sh
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
SKILL="$HERE/../../skills/android-development/SKILL.md"
WORK=$(mktemp -d)
python3 - "$SKILL" "$WORK/steps.sh" <<'EOF'
import re, sys
b = re.findall(r"```sh\n(.*?)```", open(sys.argv[1]).read(), re.S)
steps = "set -eux\nexport DEBIAN_FRONTEND=noninteractive\napt-get update -q\n" + b[0].replace("sudo ", "") + "\ncd /root\n" + b[1]
steps += "\nls -l app/build/outputs/apk/debug/app-debug.apk && echo CLEAN-ROOM-OK\n"
open(sys.argv[2], "w").write(steps)
EOF
podman run --rm -v "$WORK/steps.sh:/steps.sh:ro,Z" docker.io/library/ubuntu:26.04 sh /steps.sh 2>&1 | tail -25
