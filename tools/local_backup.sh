#!/usr/bin/env bash
# Keep a local, GitHub-independent record of every commit plus optional logs.
#
# The mirror is a bare clone with every branch, tag, and remote-tracking ref.
# Bundles are self-contained snapshots that can be cloned without the mirror.
# Logs are copied outside the repository so they are never committed.
#
# Usage:
#   tools/local_backup.sh [log files...]
#
# Override the destination with NIGHTFALL_BACKUP_ROOT. Default:
#   ~/Projects/nightfall-city-backups
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BACKUP_ROOT="${NIGHTFALL_BACKUP_ROOT:-$HOME/Projects/nightfall-city-backups}"
MIRROR="$BACKUP_ROOT/nightfall-city.git"
STAMP="$(date -u +%Y%m%d-%H%M%S)"
BUNDLE_DIR="$BACKUP_ROOT/bundles"
LOG_DIR="$BACKUP_ROOT/logs/$STAMP"

mkdir -p "$BACKUP_ROOT" "$BUNDLE_DIR" "$LOG_DIR"

if [[ ! -d "$MIRROR" ]]; then
	git init --bare --quiet "$MIRROR"
	echo "Created local mirror: $MIRROR"
fi

cd "$ROOT"

if [[ -n "$(git status --porcelain)" ]]; then
	echo "Warning: working tree has uncommitted changes; the mirror records commits only." >&2
fi

git push --quiet --mirror "$MIRROR"
echo "Mirrored all refs to: $MIRROR"

BUNDLE="$BUNDLE_DIR/nightfall-city-$STAMP.bundle"
git bundle create --quiet "$BUNDLE" --all
git bundle verify "$BUNDLE" >/dev/null
echo "Wrote bundle: $BUNDLE"

copied=0
for log in "$@"; do
	if [[ -f "$log" ]]; then
		cp "$log" "$LOG_DIR/"
		copied=$((copied + 1))
	else
		echo "Skipping missing log: $log" >&2
	fi
done

{
	echo "commit=$(git rev-parse HEAD)"
	echo "branch=$(git rev-parse --abbrev-ref HEAD)"
	echo "date=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
	echo "dirty_files=$(git status --porcelain | wc -l | tr -d ' ')"
	echo "bundle=$(basename "$BUNDLE")"
	echo "logs_copied=$copied"
} >"$LOG_DIR/manifest.txt"

echo "Archived $copied log(s) to: $LOG_DIR"
echo "Local backup complete."
