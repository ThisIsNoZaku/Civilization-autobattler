extends VBoxContainer
## Conflict result and, when the run is finished, the final civilization record.

signal menu_requested

const DIMENSION_SCENE: PackedScene = preload("res://scenes/components/dimension_panel.tscn")

var controller: RunController
var refresh: Callable
var factory: ViewModelFactory
## "side.dimension" -> LifeBar with final recorded values.
var life_bars: Dictionary = {}


func setup(run_controller: RunController, on_refresh: Callable) -> void:
	controller = run_controller
	refresh = on_refresh
	factory = ViewModelFactory.new(controller.catalog)
	%Header.menu_requested.connect(func() -> void: menu_requested.emit())
	%Continue.pressed.connect(_on_continue)
	_render()


func apply_layout_mode(mode: int) -> void:
	for grid: GridContainer in [%PlayerFinal, %RivalFinal]:
		grid.columns = 4 if mode <= UiLayout.Mode.COMPACT else 2


static func era_wins(era_results: Array) -> int:
	var wins: int = 0
	for entry: Variant in era_results:
		if (entry is Dictionary and str(entry.get("winner", "")) == "player") or str(entry) == "player":
			wins += 1
	return wins


static func final_title(wins: int) -> String:
	if wins >= 4:
		return UiGlossary.t("Perfect civilization!")
	if wins >= 3:
		return UiGlossary.t("A successful civilization")
	return UiGlossary.t("Your civilization endures")


static func history_text(entry: Variant) -> String:
	if not entry is Dictionary:
		return str(entry)
	var era := UiGlossary.era_name(int(entry.get("era_index", 0)))
	match str(entry.get("type", "")):
		"event":
			return UiGlossary.t("%s — chose %s") % [era, str(entry.get("choice", ""))]
		"skip_optional":
			return UiGlossary.t("%s — skipped the optional conflict") % era
		"conflict":
			var kind := UiGlossary.t("optional conflict") if int(entry.get("encounter_index", 1)) == 0 else UiGlossary.t("era clash")
			return UiGlossary.t("%s — %s vs %s: %s (%s)") % [era, kind, str(entry.get("opponent", UiGlossary.t("Rival"))),
				UiFormat.outcome_title(entry), UiFormat.duration(int(entry.get("elapsed_ticks", 0)))]
	return str(entry.get("type", "")).replace("_", " ").capitalize()


func _render() -> void:
	var view: Dictionary = controller.view()
	var finished := str(view.get("phase", "")) == "finished"
	var era_results: Array = view.get("era_results", [])
	var wins := era_wins(era_results)
	var combat: Dictionary = controller.last_combat
	%Header.set_context(int(view.get("era_index", 0)), str(view.get("era_name", "")),
		UiGlossary.t("Run complete") if finished else UiGlossary.t("Conflict resolved"))
	%Title.text = final_title(wins) if finished else (UiFormat.outcome_title(combat) if not combat.is_empty() else UiGlossary.t("Conflict resolved"))
	%Reason.text = UiFormat.outcome_reason(combat) if not combat.is_empty() and not finished else ""
	%Reason.visible = not %Reason.text.is_empty()
	%Record.text = UiGlossary.t("Era record: %d / %d wins. Three wins are success; four are perfect. Combat damage never carries between encounters.") % [wins, era_results.size()]
	%Continue.visible = not finished
	%Continue.text = UiGlossary.t("Continue civilization")
	%FinalSection.visible = not combat.is_empty()
	if not combat.is_empty():
		_render_final(combat)
	var lines: PackedStringArray = []
	for entry: Variant in view.get("history", []):
		lines.append("• " + history_text(entry))
	%History.text = "\n".join(lines) if not lines.is_empty() else UiGlossary.t("No history yet.")


func _render_final(combat: Dictionary) -> void:
	var sides: Dictionary = combat.get("final_sides", combat.get("initial_sides", {}))
	for side: String in ["player", "rival"]:
		var grid: GridContainer = %PlayerFinal if side == "player" else %RivalFinal
		var model: CombatViewModel = factory.combat_side(combat, sides, side, int(combat.get("elapsed_ticks", 0)))
		(%PlayerLabel if side == "player" else %RivalLabel).text = "%s · %s" % [model.name, model.government_name]
		for child: Node in grid.get_children():
			grid.remove_child(child)
			child.queue_free()
		for dimension: DimensionViewModel in model.dimensions:
			var panel: DimensionPanel = DIMENSION_SCENE.instantiate()
			panel.mode = DimensionPanel.Mode.COMBAT
			panel.bind(dimension)
			grid.add_child(panel)
			life_bars["%s.%s" % [side, dimension.dimension_id]] = panel.life_bar()


func _on_continue() -> void:
	%Continue.disabled = true
	controller.continue_run()
	refresh.call()
