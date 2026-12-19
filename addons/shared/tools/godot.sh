#!/usr/bin/env bash
# Finds the Godot binary - sourced by the other scripts in this folder.
#
# Lookup order:
#   1. $GODOT (if set)
#   2. `godot` / `godot4` on PATH
#   3. the known local installs under Program Files / ~/Downloads
# Override by exporting GODOT=/path/to/godot before calling.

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

GODOT_BIN="$(find_godot)" || { echo "ERROR: no Godot binary found - set \$GODOT" >&2; exit 2; }
echo "Using: $GODOT_BIN"
