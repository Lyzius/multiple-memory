## Minimal headless test framework. No external addon (e.g. GUT) is used
## for this - the rule set is small enough that a ~40-line runner keeps the
## project free of an extra dependency (Entwicklungsauftrag §22).
##
## Convention: a test suite is any script with functions named "test_*"
## taking one argument, the TestFramework instance, and calling expect_*
## on it. A suite does not stop after the first failure - all expectations
## in all tests run, and every failure is collected and reported.
class_name TestFramework
extends RefCounted

var passed := 0
var failed := 0
var failures: Array = []
var _current_test := ""

func run_suite(suite_name: String, test_object: Object) -> void:
	for m in test_object.get_method_list():
		var mname: String = m["name"]
		if mname.begins_with("test_"):
			_current_test = "%s.%s" % [suite_name, mname]
			test_object.call(mname, self)

func expect_true(condition: bool, message: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		failures.append("%s: %s" % [_current_test, message])

func expect_eq(actual, expected, message: String = "") -> void:
	var ok: bool = actual == expected
	var detail := "%s (expected=%s actual=%s)" % [message, str(expected), str(actual)]
	expect_true(ok, detail)

func report() -> bool:
	print("---- Test Results ----")
	print("Passed: %d, Failed: %d" % [passed, failed])
	for f in failures:
		print("FAIL: %s" % f)
	return failed == 0
