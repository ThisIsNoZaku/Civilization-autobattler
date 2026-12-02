extends VBoxContainer

const CARD_SCENE: PackedScene = preload("res://scenes/components/card_view.tscn")

var controller: RunController
var refresh: Callable
var selected: Array[int] = []
var owned: Array = []
var capacity: int = 8
var prediction: Label
var cards_host: VBoxContainer


func setup(run_controller: RunController, on_refresh: Callable) -> void:
	controller = run_controller
	refresh = on_refresh
	var model: Dictionary = controller.view()
	owned = model.get("owned_cards", [])
	capacity = int(model.get("active_slots", 8))
	for id: Variant in model.get("active_instance_ids", []):
		selected.append(int(id))
	var title := Label.new()
	title.text = "Prepare your civilization"
	title.add_theme_font_size_override("font_size", 24)
	add_child(title)
	var help := Label.new()
	var encounter: Dictionary = model.get("encounter", {})
	help.text = ("%s • Objective: %s\n" % [
		str(encounter.get("name", "Conflict")), str(encounter.get("objective", "dominance")).replace("_", " ")]
		+ str(encounter.get("description", "")) + "\n"
		+ "Toggle cards to move between active board and reserve. Use ↑ / ↓ to set stable slot order.\n"
		+ "At most two copies of a definition may be active. Confirm to save and apply government changes.")
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(help)
	prediction = Label.new()
	prediction.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(prediction)
	var actions := HBoxContainer.new()
	add_child(actions)
	var confirm := Button.new()
	confirm.text = "Confirm board"
	confirm.pressed.connect(func() -> void:
		controller.set_board(selected)
		refresh.call()
	)
	actions.add_child(confirm)
	var fight := Button.new()
	fight.text = "Confirm & resolve conflict"
	fight.pressed.connect(func() -> void:
		if controller.set_board(selected):
			controller.start_conflict()
		refresh.call()
	)
	actions.add_child(fight)
	if bool(model.get("is_optional", false)):
		var skip := Button.new()
		skip.text = "Skip optional conflict"
		skip.pressed.connect(func() -> void:
			if controller.set_board(selected):
				controller.skip_optional()
			refresh.call()
		)
		actions.add_child(skip)
	cards_host = VBoxContainer.new()
	cards_host.add_theme_constant_override("separation", 8)
	add_child(cards_host)
	_draw_cards()


func _draw_cards() -> void:
	for child: Node in cards_host.get_children():
		cards_host.remove_child(child)
		child.queue_free()
	var active: Array = []
	for id: int in selected:
		for instance: Dictionary in owned:
			if int(instance.get("instance_id", -1)) == id:
				active.append(instance)
	var government: Dictionary = GovernmentResolver.new(controller.catalog).resolve(
		active, int(controller.view().get("era_index", 0)),
		str(controller.view().get("government", {}).get("id", "council")))
	var government_id: String = str(government.get("id", "council"))
	prediction.text = ("Active: %d / %d • Predicted government: %s\n"
		+ "Active political traits: %s\nScore: %s • Stability: %s / 100\n"
		+ "Eligible incumbent retained unless a challenger leads by 2. Eligibility: %s") % [
		selected.size(), capacity, government_id.replace("_", " ").capitalize(),
		str(government.get("traits", {})), str(government.get("scores", {}).get(government_id, 0)),
		str(government.get("stability", 100)), str(government.get("reasons", {}).get(government_id, []))]
	for definition: Dictionary in controller.catalog.governments:
		if str(definition.get("id", "")) == government_id:
			prediction.text += "\nGovernment ability: " + str(definition.get("description", definition.get("abilities", [])))
			break
	var ordered: Array = active.duplicate()
	for instance: Dictionary in owned:
		if not selected.has(int(instance.get("instance_id", -1))):
			ordered.append(instance)
	for instance: Dictionary in ordered:
		_add_card(instance)


func _add_card(instance: Dictionary) -> void:
	var id: int = int(instance.get("instance_id", -1))
	var slot: int = selected.find(id)
	var definition: Dictionary = controller.catalog.get_card(str(instance.get("definition_id", "")))
	var panel: PanelContainer = CARD_SCENE.instantiate() as PanelContainer
	cards_host.add_child(panel)
	var row := HBoxContainer.new()
	panel.add_child(row)
	var toggle := Button.new()
	toggle.text = ("Slot %d • " % (slot + 1) if slot >= 0 else "Reserve • ") + str(definition.get("name", id))
	toggle.toggle_mode = true
	toggle.button_pressed = slot >= 0
	toggle.custom_minimum_size.x = 230
	toggle.pressed.connect(func() -> void:
		if selected.has(id):
			selected.erase(id)
		elif selected.size() < capacity and _copy_count(str(instance.get("definition_id", ""))) < 2:
			selected.append(id)
		_draw_cards()
	)
	row.add_child(toggle)
	for direction: int in [-1, 1]:
		var move := Button.new()
		move.text = "↑" if direction == -1 else "↓"
		move.disabled = slot < 0 or slot + direction < 0 or slot + direction >= selected.size()
		move.pressed.connect(func() -> void:
			var other: int = selected[slot + direction]
			selected[slot + direction] = id
			selected[slot] = other
			_draw_cards()
		)
		row.add_child(move)
	var info := Label.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.text = "Lv %d • %s • %s\nTraits: %s\n%s" % [
		int(instance.get("level", 1)), str(definition.get("category", "")),
		", ".join(definition.get("tags", [])), str(definition.get("traits", {})),
		_ability_text(definition)]
	row.add_child(info)


func _copy_count(definition_id: String) -> int:
	var count: int = 0
	for instance: Dictionary in owned:
		if selected.has(int(instance.get("instance_id", -1))) and str(instance.get("definition_id", "")) == definition_id:
			count += 1
	return count


func _ability_text(definition: Dictionary) -> String:
	var descriptions: PackedStringArray = []
	for ability: Dictionary in definition.get("abilities", []):
		descriptions.append("%s: %ss • cost %s • %s" % [
			ability.get("id", ""), float(ability.get("cooldown_ticks", 0)) / 10.0,
			str(ability.get("cost", {})), str(ability.get("effects", []))])
	return "\n".join(descriptions)
