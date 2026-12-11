#!/usr/bin/env bash
# Launch a windowed Godot run without stealing focus from the current app.
#
# macOS only. `open -g` starts the app in the background, `-n` forces a fresh
# instance, and `-W` waits for it to exit so scripts can run sequentially.
# `--debug-isolated` also makes the window non-focusable, passes mouse events
# through, and disables the game's input so a capture can never take the
# user's keystrokes or cursor.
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

# Godot activates itself when it creates its window even under `open -g`.
# Remember who had focus, then put them back in front once the window exists.
FRONT_ASN="$(lsappinfo front 2>/dev/null || true)"
FRONT_BUNDLE=""
if [[ -n "$FRONT_ASN" ]]; then
	FRONT_BUNDLE="$(
		lsappinfo info -only bundleid "$FRONT_ASN" 2>/dev/null \
			| sed -n 's/.*="\(.*\)"/\1/p' | head -n 1 || true
	)"
fi

open -g -W -n -a "$GODOT_APP" --args "$@" --debug-isolated &
OPEN_PID=$!
sleep 1
if [[ -n "$FRONT_BUNDLE" && "$FRONT_BUNDLE" != *godot* ]]; then
	open -b "$FRONT_BUNDLE" >/dev/null 2>&1 || true
fi
wait "$OPEN_PID"
