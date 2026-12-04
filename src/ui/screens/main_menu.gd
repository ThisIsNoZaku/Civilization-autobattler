extends PanelContainer
## Title screen. Emits intent; main owns run creation, overwrite confirmation and scaling.

signal new_run_requested(seed: int, civilization_name: String)
signal resume_requested
signal ui_scale_requested(scale: float)

const UI_SCALES: Array[float] = [0.85, 1.0, 1.15, 1.3, 1.5]


func setup(controller: RunController, _refresh: Callable) -> void:
	%Resume.disabled = controller == null or not FileAccess.file_exists(controller.save_repository.path)
	%Resume.tooltip_text = UiGlossary.t("No local save found.") if %Resume.disabled else UiGlossary.t("Continue from the last safe boundary.")


func set_ui_scale(value: float) -> void:
	var best: int = 0
	for index: int in range(UI_SCALES.size()):
		if absf(UI_SCALES[index] - value) < absf(UI_SCALES[best] - value):
			best = index
	%UiScale.select(best)


func _ready() -> void:
	%Intro.text = UiGlossary.t("Draft and upgrade cards, arrange your board, and face a rival in each of four eras. Combat resolves automatically. Three era wins are success; losses never end your run.")
	%Begin.pressed.connect(_on_begin)
	%Seed.text_submitted.connect(func(_text: String) -> void: _on_begin())
	%Resume.pressed.connect(func() -> void: resume_requested.emit())
	%UiScale.clear()
	for value: float in UI_SCALES:
		%UiScale.add_item("%d%%" % roundi(value * 100.0))
	%UiScale.select(1)
	%UiScale.item_selected.connect(func(index: int) -> void: ui_scale_requested.emit(UI_SCALES[index]))
	_focus_begin.call_deferred()


func _on_begin() -> void:
	var seed_text: String = %Seed.text.strip_edges()
	if not seed_text.is_valid_int():
		%Error.text = UiGlossary.t("Enter a whole-number seed.")
		%Error.visible = true
		%Seed.grab_focus()
		return
	%Error.visible = false
	new_run_requested.emit(seed_text.to_int(), %CivName.text.strip_edges())


func _focus_begin() -> void:
	if %Begin.is_inside_tree():
		%Begin.grab_focus()
