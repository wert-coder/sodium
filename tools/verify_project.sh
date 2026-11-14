#!/usr/bin/env bash
# Validate the Godot project by importing it headlessly.
# Usage: tools/verify_project.sh [godot-binary]
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${1:-${GODOT_BIN:-$HOME/Applications/Godot.app/Contents/MacOS/Godot}}"

if [[ ! -x "$GODOT_BIN" ]]; then
  echo "Godot not found at: $GODOT_BIN" >&2
  echo "Install Godot 4.7.2 or set GODOT_BIN." >&2
  exit 1
fi

echo "Validating with: $("$GODOT_BIN" --version)"
"$GODOT_BIN" --headless --path "$ROOT/game" --editor --quit
echo "Project import and parse check passed."
