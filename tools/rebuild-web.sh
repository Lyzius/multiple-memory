#!/usr/bin/env bash
# Re-exports the "Web" preset to build/web/. Upload the result with
# addons/shared/tools/deploy/deploy.sh web.
#
#
# Godot lookup: $GODOT, then `godot`/`godot4` on PATH, then the known local
# install (same as tools/run-tests.sh).
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_DIR"

find_godot() {
	if [[ -n "${GODOT:-}" && -x "${GODOT}" ]]; then echo "${GODOT}"; return; fi
	for c in godot godot4; do
		if command -v "$c" >/dev/null 2>&1; then command -v "$c"; return; fi
	done
	for p in \
		"/c/Program Files/Godot/Godot_v4.7.1-stable_win64_console.exe" \
		"/c/Program Files/Godot/Godot_v4.7.1-stable_win64.exe" \
		"$HOME/Downloads/Godot_v4.7.1-stable_win64/Godot_v4.7.1-stable_win64_console.exe"; do
		if [[ -x "$p" ]]; then echo "$p"; return; fi
	done
	return 1
}

GODOT_BIN="$(find_godot)" || { echo "ERROR: no Godot binary found - set \$GODOT"; exit 2; }
echo "Using: $GODOT_BIN"

"$GODOT_BIN" --headless --path . --export-release "Web" build/web/index.html

echo
echo "build/web/ updated - upload with: deploy.sh web"
