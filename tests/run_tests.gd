## Headless test kosucusu.
##
## Kullanim:
##   godot --headless --path . --script res://tests/run_tests.gd
##
## `tests/` klasorundeki `test_*.gd` dosyalarini bulur, her birinin
## `test_` ile baslayan metodlarini calistirir ve ozet rapor basar.
## Basarisiz test varsa cikis kodu 1 olur (CI icin uygundur).
extends SceneTree

var _finished: bool = false

## Testler ILK KAREDE calistirilir, `_initialize()` icinde degil:
## otomatik yuklenen tekiller (`GameSettings`, `AudioManager` ...) ancak ana
## dongu kurulduktan sonra kaydedilir. Boylece bunlara basvuran betikler
## (ornegin arayuz bilesenleri) testlerde de yuklenebilir.
func _process(_delta: float) -> bool:
	if _finished:
		return true
	_finished = true
	_run_all_tests()
	return true

func _run_all_tests() -> void:
	var total_passed: int = 0
	var total_failed: int = 0
	var all_failures: Array[String] = []

	var files: Array[String] = _find_test_files("res://tests")
	files.sort()

	print("\n=== OKEY TEST KOSUCUSU ===\n")
	for path in files:
		var script: GDScript = load(path)
		if script == null:
			push_error("Test dosyasi yuklenemedi: %s" % path)
			total_failed += 1
			continue
		var instance: TestCase = script.new()
		var method_names: Array[String] = []
		for method in script.get_script_method_list():
			var method_name: String = method.name
			if method_name.begins_with("test_") and not method_names.has(method_name):
				method_names.append(method_name)
		method_names.sort()
		for method_name in method_names:
			instance.set_current_test("%s::%s" % [path.get_file(), method_name])
			instance.call(method_name)
		var ok: int = instance.passed_count()
		var bad: int = instance.failed_count()
		total_passed += ok
		total_failed += bad
		all_failures.append_array(instance.failures())
		var mark: String = "OK  " if bad == 0 else "HATA"
		print("[%s] %-28s %d gecti, %d kaldi" % [mark, path.get_file(), ok, bad])

	print("\n--- Ozet: %d gecti, %d kaldi ---" % [total_passed, total_failed])
	if not all_failures.is_empty():
		print("\nBasarisiz kontroller:")
		for failure in all_failures:
			print("  * %s" % failure)
	print("")
	quit(0 if total_failed == 0 else 1)

## `tests/` klasorundeki test dosyalarini bulur.
func _find_test_files(dir_path: String) -> Array[String]:
	var results: Array[String] = []
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return results
	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while file_name != "":
		if not dir.current_is_dir() and file_name.begins_with("test_") and file_name.ends_with(".gd"):
			if file_name != "test_framework.gd":
				results.append("%s/%s" % [dir_path, file_name])
		file_name = dir.get_next()
	dir.list_dir_end()
	return results
