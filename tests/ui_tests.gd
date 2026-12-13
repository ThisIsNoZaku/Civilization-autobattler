extends RefCounted
## End-to-end flow through the real screens: menu → draft → board → combat → results.


static func run(catalog: ContentCatalog) -> Array[String]:
	var failures: Array[String] = []
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var controller := RunController.new(catalog, "user://tests/ui_run.json", "user://tests/ui_ghosts")
	controller.new_run(7331)
	var refresh: Callable = func() -> void: pass

	var main: Control = load("res://scenes/main.tscn").instantiate()
	tree.root.add_child(main)
	if _find_button(main, "Begin civilization") == null:
		failures.append("Main scene must initialize content and expose the start menu.")
	var civilization_picker := main.find_child("Civilization", true, false) as OptionButton
	if civilization_picker == null or civilization_picker.get_item_count() != 7:
		failures.append("New-run menu must offer a prompt and all six civilizations.")
	elif not str(civilization_picker.get_selected_metadata()).is_empty():
		failures.append("New-run menu must require a civilization choice.")
	else:
		for index in range(1, civilization_picker.get_item_count()):
			if str(civilization_picker.get_item_metadata(index)).is_empty():
				failures.append("Each civilization option must carry its profile ID.")
		if civilization_picker.get_item_text(1) != "Sparta — Military + Cultural":
			failures.append("New-run menu must present the historical civilization and its specialties.")
	main.set("controller", controller)
	main.call("refresh")
	if _find_button(main, "Confirm choice") == null:
		failures.append("Main scene must route the event phase to the draft screen.")
	main.free()

	var menu: Control = _open("main_menu", controller, refresh, tree)
	var seed: LineEdit = menu.get_node("%Seed")
	var regenerate := _find_button(menu, "Regenerate seed")
	if not seed.text.is_valid_int():
		failures.append("New-game menu must generate a valid integer seed.")
	if regenerate == null:
		failures.append("New-game menu must offer seed regeneration.")
	else:
		var previous_seed := seed.text
		regenerate.pressed.emit()
		if not seed.text.is_valid_int() or seed.text == previous_seed:
			failures.append("Regenerating must produce a different valid integer seed.")
		seed.text = "invalid"
		menu.call("_on_begin")
		if not menu.get_node("%Error").visible:
			failures.append("Invalid manually entered seeds must still be rejected.")
		regenerate.pressed.emit()
		if not seed.text.is_valid_int() or menu.get_node("%Error").visible:
			failures.append("Regenerating must replace an invalid seed and clear its error.")
	var submitted := {"seed": null}
	menu.connect("new_run_requested", func(value: int, _name: String, _profile: String) -> void: submitted.seed = value)
	var menu_civilization: OptionButton = menu.get_node("%Civilization")
	menu_civilization.select(1)
	var generated_seed := seed.text.to_int()
	menu.call("_on_begin")
	if submitted.seed != generated_seed:
		failures.append("Starting a game must use the generated seed.")
	seed.text = "-123456789"
	menu.call("_on_begin")
	if submitted.seed != -123456789:
		failures.append("Starting a game must preserve a manually entered seed.")
	menu.free()

	var draft: Control = _open("draft", controller, refresh, tree)
	var confirm := _find_button(draft, "Confirm choice")
	var choice_nodes: Array = draft.get_node("%Choices").get_children()
	if choice_nodes.size() < 2:
		failures.append("Draft screen must offer at least two concrete choices.")
	if confirm == null or not confirm.disabled:
		failures.append("Draft confirmation must be disabled until a choice is selected.")
	else:
		draft.call("select", 0)
		confirm.pressed.emit()
		confirm.pressed.emit()
		if controller.state.event_index != 1:
			failures.append("Draft confirmation must submit exactly one choice.")
	draft.free()
	for index: int in range(3):
		controller.choose_event(0)

	var board: Control = _open("board", controller, refresh, tree)
	if _find_button(board, "Skip optional conflict") == null or _find_button(board, "Confirm board") == null:
		failures.append("Board must expose confirmation and optional-conflict skipping.")
	var original: Array[int] = controller.state.civilization.active_instance_ids.duplicate()
	board.call("select", original[0])
	var later := _find_button(board, "Move later")
	if later == null or later.disabled:
		failures.append("Inspector must offer reordering for the selected active card.")
	else:
		later.pressed.emit()
		if controller.state.civilization.active_instance_ids != original:
			failures.append("Pending board edits must not commit before confirmation.")
		if not bool(board.call("has_pending_changes")):
			failures.append("Board must track unconfirmed changes.")
		_find_button(board, "Confirm board").pressed.emit()
		if controller.state.civilization.active_instance_ids == original:
			failures.append("Confirmation must persist the requested slot order.")
	if not bool(board.call("return_to_reserve", original[1])) or (board.get("pending_ids") as Array).has(original[1]):
		failures.append("Returning a card to reserve must update the pending arrangement.")
	board.call("reset_changes")
	_find_button(board, "Skip optional conflict").pressed.emit()
	if controller.state.encounter_index != 1 or controller.state.phase != "board":
		failures.append("Skipping the optional encounter must prepare the mandatory clash.")
	board.free()

	board = _open("board", controller, refresh, tree)
	var skip_button := _find_button(board, "Skip optional conflict")
	if skip_button != null and skip_button.visible:
		failures.append("Mandatory clash must not expose an optional-skip button.")
	_find_button(board, "Confirm & resolve conflict").pressed.emit()
	if controller.state.phase != "combat" or controller.last_combat.is_empty():
		failures.append("Fight button must resolve a real conflict and enter playback.")
	board.free()

	var combat: Control = _open("combat", controller, refresh, tree)
	var result_button := _find_button(combat, "View result")
	if result_button == null or not result_button.disabled:
		failures.append("View result must stay disabled until playback ends.")
	_find_button(combat, "Skip playback").pressed.emit()
	if result_button == null or result_button.disabled:
		failures.append("Skipping playback must enable the result command.")
	else:
		var log_text: String = combat.get_node("%Log").text
		if log_text.contains("{") or log_text.contains("\"tag\""):
			failures.append("Combat log must be formatted text, not raw event data.")
		result_button.pressed.emit()
		if controller.state.phase != "results":
			failures.append("View result must finish playback without advancing past the result screen.")
	combat.free()

	var saved_combat: Dictionary = controller.last_combat
	controller.last_combat = saved_combat.duplicate(true)
	controller.last_combat.initial_sides.player.life.military = 150
	controller.last_combat.checkpoints = []
	controller.last_combat.elapsed_ticks = 100
	combat = _open("combat", controller, refresh, tree)
	var modified_bar: LifeBar = combat.get("life_bars")["player.military"]
	if modified_bar.maximum != 150 or modified_bar.current != 150:
		failures.append("Replay bars must respect explicit initial life modifiers.")
	combat.free()
	controller.last_combat = saved_combat

	var results: Control = _open("results", controller, refresh, tree)
	if (results.get("life_bars") as Dictionary).size() != 8:
		failures.append("Results must show final life for both sides.")
	_find_button(results, "Continue civilization").pressed.emit()
	if controller.state.era_index != 1 or controller.state.phase != "event":
		failures.append("Continuing the era result must begin the next era's events.")
	results.free()
	controller.state.phase = "finished"
	results = _open("results", controller, refresh, tree)
	var continue_button := _find_button(results, "Continue civilization")
	if (continue_button != null and continue_button.visible) or results.get_node("%History").text.is_empty():
		failures.append("Final screen must display a record and civilization history without continuing.")
	results.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://tests/ui_run.json"))
	return failures


static func _open(name: String, controller: RunController, refresh: Callable, tree: SceneTree) -> Control:
	var screen: Control = load("res://scenes/screens/%s.tscn" % name).instantiate()
	tree.root.add_child(screen)
	screen.call("setup", controller, refresh)
	return screen


static func _find_button(node: Node, text: String) -> Button:
	for child: Node in node.get_children():
		if child is Button and (child as Button).text == text:
			return child
		var found := _find_button(child, text)
		if found != null:
			return found
	return null
