extends RefCounted


static func run(catalog: ContentCatalog) -> Array[String]:
	var failures: Array[String] = []
	var controller := RunController.new(catalog, "user://tests/ui_run.json", "user://tests/ui_ghosts")
	controller.new_run(7331)
	var refresh: Callable = func() -> void: pass
	var main: Control = load("res://scenes/main.tscn").instantiate()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	tree.root.add_child(main)
	main.set("controller", controller)
	var has_menu: bool = false
	for button: Button in _buttons(main):
		has_menu = has_menu or button.text == "Begin civilization"
	if not has_menu:
		failures.append("Main scene must initialize content and expose the start menu.")
	main.call("refresh")
	if _buttons(main).is_empty():
		failures.append("Main scene must route the event phase to an interactive screen.")
	tree.root.remove_child(main)
	main.free()
	var draft: VBoxContainer = load("res://scenes/screens/draft.tscn").instantiate()
	draft.setup(controller, refresh)
	var choices: Array[Button] = _buttons(draft)
	if choices.size() < 2:
		failures.append("Draft screen must offer at least two concrete choices.")
	elif choices[0].text.is_empty():
		failures.append("Draft choice must describe its reward.")
	else:
		choices[0].pressed.emit()
		if controller.state.event_index != 1:
			failures.append("Draft button must execute the controller command.")
	draft.free()
	for index: int in range(3):
		controller.choose_event(0)
	var board: VBoxContainer = load("res://scenes/screens/board.tscn").instantiate()
	board.setup(controller, refresh)
	var buttons: Array[Button] = _buttons(board)
	var has_skip: bool = false
	var has_confirm: bool = false
	for button: Button in buttons:
		has_skip = has_skip or button.text == "Skip optional conflict"
		has_confirm = has_confirm or button.text == "Confirm board"
	if not has_skip or not has_confirm:
		failures.append("Board must expose confirmation and optional-conflict skipping.")
	var original: Array[int] = controller.state.civilization.active_instance_ids.duplicate()
	var moved: bool = false
	for button: Button in buttons:
		if button.text == "↓" and not button.disabled:
			button.pressed.emit()
			moved = true
			break
	if moved:
		for button: Button in _buttons(board):
			if button.text == "Confirm board":
				button.pressed.emit()
				break
		if controller.state.civilization.active_instance_ids == original:
			failures.append("Board arrow and confirmation must persist requested slot order.")
	board.free()
	board = load("res://scenes/screens/board.tscn").instantiate()
	board.setup(controller, refresh)
	for button: Button in _buttons(board):
		if button.text == "Skip optional conflict":
			button.pressed.emit()
			break
	if controller.state.encounter_index != 1 or controller.state.phase != "board":
		failures.append("Skipping the optional encounter must prepare the mandatory clash.")
	board.free()
	board = load("res://scenes/screens/board.tscn").instantiate()
	board.setup(controller, refresh)
	for button: Button in _buttons(board):
		if button.text == "Skip optional conflict":
			failures.append("Mandatory clash must not expose an optional-skip button.")
		if button.text == "Confirm & resolve conflict":
			button.pressed.emit()
			break
	if controller.state.phase != "combat" or controller.last_combat.is_empty():
		failures.append("Fight button must resolve a real conflict and enter playback.")
	board.free()
	var combat: VBoxContainer = load("res://scenes/screens/combat.tscn").instantiate()
	combat.setup(controller, refresh)
	var result_button: Button
	for button: Button in _buttons(combat):
		if button.text == "Skip playback":
			button.pressed.emit()
		if button.text == "View result":
			result_button = button
	if result_button == null or result_button.disabled:
		failures.append("Skipping playback must enable the result command.")
	else:
		result_button.pressed.emit()
		if controller.state.phase != "results":
			failures.append("View result must finish playback without advancing past the result screen.")
	combat.free()
	var saved_combat: Dictionary = controller.last_combat
	controller.last_combat = saved_combat.duplicate(true)
	controller.last_combat.initial_sides.player.life.military = 150
	controller.last_combat.checkpoints = []
	combat = load("res://scenes/screens/combat.tscn").instantiate()
	combat.setup(controller, refresh)
	var modified_bar: ProgressBar = combat.get("bars")["player.military"]
	if modified_bar.max_value != 150 or modified_bar.value != 150:
		failures.append("Replay bars must respect explicit initial life modifiers.")
	combat.free()
	controller.last_combat = saved_combat
	var results: VBoxContainer = load("res://scenes/screens/results.tscn").instantiate()
	results.setup(controller, refresh)
	for button: Button in _buttons(results):
		if button.text == "Continue civilization":
			button.pressed.emit()
			break
	if controller.state.era_index != 1 or controller.state.phase != "event":
		failures.append("Continuing the era result must begin the next era's events.")
	results.free()
	controller.state.phase = "finished"
	results = load("res://scenes/screens/results.tscn").instantiate()
	results.setup(controller, refresh)
	if results.get_child_count() < 3:
		failures.append("Final screen must display a record and civilization history.")
	results.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://tests/ui_run.json"))
	return failures


static func _buttons(node: Node) -> Array[Button]:
	var result: Array[Button] = []
	for child: Node in node.get_children():
		if child is Button:
			result.append(child)
		result.append_array(_buttons(child))
	return result
