#!/usr/bin/env bash
# Launch a windowed Godot run without stealing focus from the current app.
#
# macOS only. `open -g` starts the app in the background, `-n` forces a fresh
# instance, and `-W` waits for it to exit so scripts can run sequentially.
#
# Usage:
#   ./tools/run_background.sh --path "$PWD/game" --resolution 1280x720 -- --screenshot=spawn
#   ./tools/run_background.sh --path "$PWD/game" --disable-vsync --resolution 1920x1080 -- --perf
#
# Override the Godot app with GODOT_APP=/path/to/Godot.app.
set -euo pipefail

GODOT_APP="${GODOT_APP:-$HOME/Applications/Godot.app}"
if [[ ! -d "$GODOT_APP" ]]; then
	echo "Godot app not found: $GODOT_APP" >&2
	exit 1
fi

open -g -W -n -a "$GODOT_APP" --args "$@"
