## Minimal headless test framework - no external addon (Entwicklungsauftrag
## §22: externe Abhängigkeiten vermeiden, wenn Godot/eine ~40-Zeilen-Lösung
## ausreicht).
##
## Convention: a test suite is any object with "test_*" methods taking one
## argument (this TestFramework instance) and calling expect_* on it. All
## tests in all suites run regardless of earlier failures; every failure is
## collected and reported at the end.
class_name TestFramework
extends RefCounted

var passed := 0
var failed := 0
var failures: Array[String] = []
var _current_test := ""

func run_suite(suite_name: String, test_object: Object) -> void:
	for m in test_object.get_method_list():
		var method_name: String = m["name"]
		if method_name.begins_with("test_"):
			_current_test = "%s.%s" % [suite_name, method_name]
			test_object.call(method_name, self)

func expect_true(condition: bool, message: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		failures.append("%s: %s" % [_current_test, message])

func expect_eq(actual, expected, message: String = "") -> void:
	expect_true(actual == expected, "%s (expected=%s actual=%s)" % [message, str(expected), str(actual)])

func report() -> bool:
	print("---- Test Results ----")
	print("Passed: %d, Failed: %d" % [passed, failed])
	for f in failures:
		print("FAIL: %s" % f)
	return failed == 0
