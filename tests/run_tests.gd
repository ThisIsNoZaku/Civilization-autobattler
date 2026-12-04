extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var catalog := ContentCatalog.new()
	if not catalog.load_all():
		for message: String in catalog.errors:
			printerr(message)
		quit(1)
		return
	var failures: Array[String] = []
	var requested: PackedStringArray = OS.get_cmdline_user_args()
	var suites_run: int = 0
	for path: String in [
		"res://tests/content_tests.gd",
		"res://tests/combat_tests.gd",
		"res://tests/run_flow_tests.gd",
		"res://tests/ui_tests.gd",
		"res://tests/ui/presentation_tests.gd",
		"res://tests/ui/component_tests.gd",
	]:
		if not requested.is_empty() and not requested.has(path.get_file().get_basename()):
			continue
		suites_run += 1
		var suite: GDScript = load(path) as GDScript
		if suite == null or not suite.can_instantiate():
			failures.append("Cannot load test suite: " + path)
			continue
		var suite_failures: Array[String] = suite.run(catalog)
		failures.append_array(suite_failures)
		print("%s: %s" % [path, "PASS" if suite_failures.is_empty() else "FAIL"])
	if suites_run == 0:
		failures.append("No matching test suites. Use content_tests, combat_tests, run_flow_tests, ui_tests, presentation_tests, or component_tests.")
	for message: String in failures:
		printerr(message)
	print("Age of Rivals: %d failures" % failures.size())
	quit(0 if failures.is_empty() else 1)
