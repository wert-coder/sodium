#!/usr/bin/env bash
# Create or update the repository labels from .github/labels.yml.
#
# Usage:
#   tools/setup_github.sh [owner/repo]
#
# Requires the GitHub CLI (gh) with an authenticated account that can administer the repository.
# Existing labels with the same name are updated; missing labels are created. Labels that are not
# listed in the file are left untouched.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LABELS_FILE="$ROOT/.github/labels.txt"
REPO="${1:-$(gh repo view --json nameWithOwner --jq .nameWithOwner)}"

if ! command -v gh >/dev/null 2>&1; then
	echo "GitHub CLI not found. Install gh and run 'gh auth login'." >&2
	exit 1
fi

if [[ ! -f "$LABELS_FILE" ]]; then
	echo "Label definitions not found: $LABELS_FILE" >&2
	exit 1
fi

echo "Syncing labels to $REPO"
while IFS='|' read -r name color description; do
	[[ -z "${name:-}" || "$name" == \#* ]] && continue
	if gh label create "$name" --repo "$REPO" --color "$color" --description "$description" --force >/dev/null; then
		echo "  $name"
	else
		echo "Failed to sync label: $name" >&2
		exit 1
	fi
done <"$LABELS_FILE"

echo "Label sync complete."
