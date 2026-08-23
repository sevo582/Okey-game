## Cok kucuk bir test cercevesi.
##
## Her test dosyasi bu siniftan turer ve `test_` ile baslayan metodlar
## otomatik olarak calistirilir. Bagimlilik gerektirmez, headless calisir:
##   godot --headless --path . --script res://tests/run_tests.gd
class_name TestCase
extends RefCounted

var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []
var _current: String = ""

func set_current_test(name: String) -> void:
	_current = name

func passed_count() -> int:
	return _passed

func failed_count() -> int:
	return _failed

func failures() -> Array[String]:
	return _failures

func _record(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		_failures.append("%s: %s" % [_current, message])

func assert_true(condition: bool, message: String = "dogru olmali") -> void:
	_record(condition, message)

func assert_false(condition: bool, message: String = "yanlis olmali") -> void:
	_record(not condition, message)

func assert_eq(actual: Variant, expected: Variant, message: String = "") -> void:
	var ok: bool = str(actual) == str(expected)
	_record(ok, "%s (beklenen: %s, gelen: %s)" % [message, str(expected), str(actual)])

func assert_ne(actual: Variant, unexpected: Variant, message: String = "") -> void:
	_record(str(actual) != str(unexpected), "%s (olmamasi gereken: %s)" % [message, str(unexpected)])

func assert_gt(actual: float, threshold: float, message: String = "") -> void:
	_record(actual > threshold, "%s (%s > %s degil)" % [message, str(actual), str(threshold)])

func assert_ge(actual: float, threshold: float, message: String = "") -> void:
	_record(actual >= threshold, "%s (%s >= %s degil)" % [message, str(actual), str(threshold)])
