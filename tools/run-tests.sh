#!/usr/bin/env bash
# Runs the headless rule test suite.
#
# Godot lookup order:
#   1. $GODOT (if set)
#   2. `godot` / `godot4` on PATH
#   3. the known local install under ~/Downloads or Program Files
# Override by exporting GODOT=/path/to/godot before calling.
set -u

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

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

cd "$REPO_DIR" || exit 2

# A fresh class_name (new .gd file) isn't in .godot/global_script_class_cache.cfg
# until the project is (re)imported - headless --script alone doesn't rescan.
"$GODOT_BIN" --headless --import >/dev/null 2>&1

fail=0

echo "=== rules (test_runner) ==="
if ! "$GODOT_BIN" --headless --path . --script res://tests/test_runner.gd 2>&1 | grep -E "Passed:|FAIL:|SCRIPT ERROR|Parse Error"; then
	fail=1
fi

for t in main_local_smoke_test set_editor_smoke_test main_online_smoke_test; do
	echo "=== $t ==="
	out="$("$GODOT_BIN" --headless --path . --script "res://tests/integration/$t.gd" 2>&1)"
	echo "$out" | grep -E "PASS|FAIL|SCRIPT ERROR|Parse Error"
	echo "$out" | grep -q "^PASS$" || fail=1
done

exit $fail
