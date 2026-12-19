#!/usr/bin/env bash
# Runs a game's whole test suite headless. Run from the app's project root:
#
#   bash addons/shared/tools/run-tests.sh
#
# What it runs, by convention - the app's own tests and those of every
# package under addons/ (the frame's, the game's):
#   tests/unit/, addons/*/tests/unit/
#                 unit tests (rules, rooms, server logic), all in one
#                 process (tests/run_unit_tests.gd), reporting
#                 "Passed: n, Failed: m"
#   tests/integration/*.gd, addons/*/tests/integration/*.gd
#                 every integration test, each in a process of its own
#                 (each is its own SceneTree entry point and needs a fresh
#                 one), passing by printing a line that is exactly "PASS"
# A new test only has to be put into one of those folders.
set -u

source "$(dirname "${BASH_SOURCE[0]}")/godot.sh"

[ -f project.godot ] || { echo "Run this from the app's project root." >&2; exit 2; }

# A fresh class_name (new .gd file) isn't in .godot/global_script_class_cache.cfg
# until the project is (re)imported - headless --script alone doesn't rescan.
"$GODOT_BIN" --headless --import >/dev/null 2>&1

fail=0

echo "=== unit tests ==="
out="$("$GODOT_BIN" --headless --path . --script res://addons/shared/tests/run_unit_tests.gd 2>&1)"
echo "$out" | grep -E "Passed:|FAIL:|SCRIPT ERROR|Parse Error"
echo "$out" | grep -qE "Passed: [0-9]+, Failed: 0$" || fail=1

for test_file in tests/integration/*.gd addons/*/tests/integration/*.gd; do
	[ -f "$test_file" ] || continue
	echo "=== $(basename "$test_file" .gd) ==="
	out="$("$GODOT_BIN" --headless --path . --script "res://$test_file" 2>&1)"
	echo "$out" | grep -E "^PASS$|FAIL|SCRIPT ERROR|Parse Error"
	echo "$out" | grep -q "^PASS$" || fail=1
	# A script error is a failure even if the test still reached its PASS.
	if echo "$out" | grep -qE "SCRIPT ERROR|Parse Error"; then fail=1; fi
done

echo
if [[ $fail -eq 0 ]]; then echo "ALL GREEN"; else echo "SOME TESTS FAILED"; fi
exit $fail
