#!/usr/bin/env bash
# Build the three-platform demo package.
#
# Usage:
#   tools/build_demo.sh [--version 0.5.0-dev] [--only linux|windows|macos]
#
# Requires the Godot 4.7.2 export templates. Set GODOT_BIN if Godot is not at
# the default macOS path, or GODOT_TEMPLATES to point at the template folder.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-$HOME/Applications/Godot.app/Contents/MacOS/Godot}"
PROJECT_VERSION="$(sed -n 's/^config\/version="\(.*\)"$/\1/p' "$ROOT/game/project.godot" | head -1)"
VERSION="${PROJECT_VERSION:-0.0.0-dev}"
ONLY=""

while [[ $# -gt 0 ]]; do
	case "$1" in
		--version)
			VERSION="$2"
			shift 2
			;;
		--only)
			ONLY="$2"
			shift 2
			;;
		*)
			echo "Unknown argument: $1" >&2
			exit 2
			;;
	esac
done

if [[ ! "$VERSION" =~ ^[A-Za-z0-9._-]+$ ]]; then
	echo "Version must use letters, digits, dots, underscores, or hyphens: $VERSION" >&2
	exit 2
fi

case "$ONLY" in
	""|linux|windows|macos) ;;
	*)
		echo "Unknown platform for --only: $ONLY" >&2
		exit 2
		;;
esac

if [[ ! -x "$GODOT_BIN" ]]; then
	echo "Godot not found at: $GODOT_BIN" >&2
	echo "Set GODOT_BIN to a Godot 4.7.2 editor binary." >&2
	exit 1
fi

ENGINE_VERSION="$("$GODOT_BIN" --version | sed -E 's/^([0-9]+\.[0-9]+\.[0-9]+\.[a-z]+).*/\1/')"
RELEASE_TAG="${ENGINE_VERSION%.*}-${ENGINE_VERSION##*.}"
if [[ -z "${GODOT_TEMPLATES:-}" ]]; then
	case "$(uname -s)" in
		Darwin)
			GODOT_TEMPLATES="$HOME/Library/Application Support/Godot/export_templates/$ENGINE_VERSION"
			;;
		*)
			GODOT_TEMPLATES="${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/$ENGINE_VERSION"
			;;
	esac
fi

if [[ ! -d "$GODOT_TEMPLATES" ]]; then
	cat >&2 <<EOF
Export templates for $ENGINE_VERSION are missing.

Install them from the Godot editor (Editor → Manage Export Templates), or download:
  https://github.com/godotengine/godot/releases/download/$RELEASE_TAG/Godot_v${RELEASE_TAG}_export_templates.tpz

Then unpack the templates/ folder to:
  $GODOT_TEMPLATES

Or set GODOT_TEMPLATES to the folder that contains linux_release.x86_64,
windows_release_x86_64.exe, and macos.zip.
EOF
	exit 1
fi

if ! command -v zip >/dev/null 2>&1; then
	echo "zip is required to package the demo." >&2
	exit 1
fi

BUILD_ROOT="$ROOT/build/demo"
OUT="$BUILD_ROOT/$VERSION"
PACKAGED=()

package_platform() {
	local platform="$1"
	local stage="$OUT/$platform"
	local archive="$OUT/sodium-$VERSION-$platform.zip"
	cp "$ROOT/LICENSE" "$stage/LICENSE"
	cp "$ROOT/CREDITS.md" "$stage/CREDITS.md"
	sed "s/{{VERSION}}/$VERSION/g" \
		"$ROOT/docs/07-qa-release/demo-readme.md" > "$stage/README.md"
	rm -f "$archive"
	(cd "$stage" && zip -qry "$archive" .)
	PACKAGED+=("$archive")
}

export_platform() {
	local preset="$1"
	local target="$2"
	mkdir -p "$(dirname "$target")"
	echo "Exporting $preset → $target"
	"$GODOT_BIN" --headless --path "$ROOT/game" --export-release "$preset" "$target"
}

rm -rf "$OUT"
mkdir -p "$OUT"

if [[ -z "$ONLY" || "$ONLY" == "linux" ]]; then
	export_platform "Linux" "$OUT/linux/Sodium.x86_64"
	package_platform "linux"
fi

if [[ -z "$ONLY" || "$ONLY" == "windows" ]]; then
	export_platform "Windows" "$OUT/windows/Sodium.exe"
	package_platform "windows"
fi

if [[ -z "$ONLY" || "$ONLY" == "macos" ]]; then
	export_platform "macOS" "$OUT/macos/Sodium.app"
	package_platform "macos"
fi

if command -v shasum >/dev/null 2>&1; then
	(cd "$OUT" && shasum -a 256 ./*.zip > SHA256SUMS)
else
	(cd "$OUT" && sha256sum ./*.zip > SHA256SUMS)
fi

echo
echo "Demo $VERSION built in $OUT"
for archive in "${PACKAGED[@]}"; do
	printf '  %-48s %s\n' "$(basename "$archive")" "$(du -h "$archive" | cut -f1)"
done
echo "  SHA256SUMS"
