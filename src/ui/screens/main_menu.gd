extends PanelContainer
## Title screen. Emits intent; main owns run creation, overwrite confirmation and scaling.

signal new_run_requested(seed: int, civilization_name: String, profile_id: String)
signal resume_requested
signal ui_scale_requested(scale: float)

const UI_SCALES: Array[float] = [0.85, 1.0, 1.15, 1.3, 1.5]

var controller: RunController
var _seed_rng := RandomNumberGenerator.new()


func setup(controller: RunController, _refresh: Callable) -> void:
	self.controller = controller
	%Resume.disabled = controller == null or not FileAccess.file_exists(controller.save_repository.path)
	%Resume.tooltip_text = UiGlossary.t("No local save found.") if %Resume.disabled else UiGlossary.t("Continue from the last safe boundary.")
	%Civilization.clear()
	%Civilization.add_item(UiGlossary.t("Choose a civilization"))
	%Civilization.set_item_metadata(0, "")
	if controller != null:
		for profile in controller.catalog.civilizations:
			var specialties: Array = profile.get("specialties", [])
			var label := "%s — %s + %s" % [
				str(profile.get("name", profile.get("id", ""))),
				str(specialties[0]).capitalize() if specialties.size() > 0 else "",
				str(specialties[1]).capitalize() if specialties.size() > 1 else "",
			]
			%Civilization.add_item(label)
			%Civilization.set_item_metadata(%Civilization.get_item_count() - 1, str(profile.get("id", "")))
		if %Civilization.get_item_count() > 1:
			%Civilization.select(0)
			_on_civilization_selected(0)


func set_ui_scale(value: float) -> void:
	var best: int = 0
	for index: int in range(UI_SCALES.size()):
		if absf(UI_SCALES[index] - value) < absf(UI_SCALES[best] - value):
			best = index
	%UiScale.select(best)


func _ready() -> void:
	_seed_rng.randomize()
	_regenerate_seed()
	%Intro.text = UiGlossary.t("Draft and upgrade cards, arrange your board, and face a rival in each of four eras. Combat resolves automatically. Three era wins are success; losses never end your run.")
	%Begin.pressed.connect(_on_begin)
	%Seed.text_submitted.connect(func(_text: String) -> void: _on_begin())
	%RegenerateSeed.pressed.connect(_regenerate_seed)
	%Civilization.item_selected.connect(_on_civilization_selected)
	%Resume.pressed.connect(func() -> void: resume_requested.emit())
	%UiScale.clear()
	for value: float in UI_SCALES:
		%UiScale.add_item("%d%%" % roundi(value * 100.0))
	%UiScale.select(1)
	%UiScale.item_selected.connect(func(index: int) -> void: ui_scale_requested.emit(UI_SCALES[index]))
	_focus_begin.call_deferred()


func _regenerate_seed() -> void:
	var previous: String = %Seed.text.strip_edges()
	var generated := _seed_rng.randi()
	while previous.is_valid_int() and generated == previous.to_int():
		generated = _seed_rng.randi()
	%Seed.text = str(generated)
	if %Error.text == UiGlossary.t("Enter a whole-number seed."):
		%Error.visible = false


func _on_begin() -> void:
	var seed_text: String = %Seed.text.strip_edges()
	if not seed_text.is_valid_int():
		%Error.text = UiGlossary.t("Enter a whole-number seed.")
		%Error.visible = true
		%Seed.grab_focus()
		return
	%Error.visible = false
	var civilization_index: int = %Civilization.get_selected()
	if civilization_index <= 0 or civilization_index >= %Civilization.get_item_count():
		%Error.text = UiGlossary.t("Select a civilization before starting.")
		%Error.visible = true
		%Civilization.grab_focus()
		return
	new_run_requested.emit(seed_text.to_int(), %CivName.text.strip_edges(), str(%Civilization.get_item_metadata(civilization_index)))


func _on_civilization_selected(index: int) -> void:
	if index < 0 or index >= %Civilization.get_item_count():
		%CivilizationDescription.text = ""
		return
	var profile_id := str(%Civilization.get_item_metadata(index))
	if profile_id.is_empty():
		%CivilizationDescription.text = UiGlossary.t("Choose a civilization to see its specialties.")
		return
	if is_instance_valid(controller):
		var profile := controller.catalog.get_civilization(profile_id)
		%CivilizationDescription.text = str(profile.get("description", ""))


func _focus_begin() -> void:
	if %Begin.is_inside_tree():
		%Begin.grab_focus()
