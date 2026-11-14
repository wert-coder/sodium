#!/usr/bin/env bash
# Launch Nightfall City from a clean terminal.
# Usage: tools/run_game.sh [godot-binary]
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${1:-${GODOT_BIN:-$HOME/Applications/Godot.app/Contents/MacOS/Godot}}"

if [[ ! -x "$GODOT_BIN" ]]; then
  echo "Godot not found at: $GODOT_BIN" >&2
  echo "Install Godot 4.7.2 or set GODOT_BIN." >&2
  exit 1
fi

exec "$GODOT_BIN" --path "$ROOT/game"
