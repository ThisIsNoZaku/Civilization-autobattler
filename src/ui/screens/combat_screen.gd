extends VBoxContainer
## Replays a recorded combat result. Displays only recorded checkpoint values; never re-simulates.

signal menu_requested

const DIMENSION_SCENE: PackedScene = preload("res://scenes/components/dimension_panel.tscn")
const SIDES: Array[String] = ["rival", "player"]
const LOG_LINES: int = 14

var controller: RunController
var refresh: Callable
var factory: ViewModelFactory
var result: Dictionary
var play_tick: float = 0.0
var speed: float = 1.0
var paused: bool = false
## "side.dimension" -> LifeBar, for the currently displayed tick.
var life_bars: Dictionary = {}
var panels: Dictionary = {}
var source_names: Dictionary = {}
var side_names: Dictionary = {}
var _shown_tick: int = -1
var _connected: bool = false


func setup(run_controller: RunController, on_refresh: Callable) -> void:
	controller = run_controller
	refresh = on_refresh
	factory = ViewModelFactory.new(controller.catalog)
	result = controller.last_combat
	play_tick = 0.0
	_shown_tick = -1
	_connect_once()
	_index_names()
	var encounter: Dictionary = controller.view().get("encounter", {})
	%Objective.text = UiGlossary.t("Objective: %s") % str(encounter.get("objective", "dominance")).replace("_", " ").capitalize()
	for side: String in SIDES:
		var title: Label = %PlayerName if side == "player" else %RivalName
		title.text = str(side_names.get(side, side.capitalize()))
	_render()


func apply_layout_mode(mode: int) -> void:
	for side: String in SIDES:
		var grid: GridContainer = %PlayerDimensions if side == "player" else %RivalDimensions
		grid.columns = 4 if mode <= UiLayout.Mode.COMPACT else 2


func duration() -> int:
	return int(result.get("elapsed_ticks", 0))


func is_finished() -> bool:
	return play_tick >= duration()


func set_speed(value: float) -> void:
	speed = value
	paused = false
	_render_controls()


func toggle_pause() -> void:
	paused = not paused
	_render_controls()


func skip_playback() -> void:
	play_tick = float(duration())
	_render()


func view_result() -> void:
	if not is_finished():
		return
	controller.continue_run()
	refresh.call()


func _connect_once() -> void:
	if _connected:
		return
	_connected = true
	%Header.menu_requested.connect(func() -> void: menu_requested.emit())
	%Pause.pressed.connect(toggle_pause)
	%Speed1.pressed.connect(set_speed.bind(1.0))
	%Speed2.pressed.connect(set_speed.bind(2.0))
	%Speed4.pressed.connect(set_speed.bind(4.0))
	%Skip.pressed.connect(skip_playback)
	%ViewResult.pressed.connect(view_result)
	for side: String in SIDES:
		var grid: GridContainer = %PlayerDimensions if side == "player" else %RivalDimensions
		for dimension: String in UiGlossary.DIMENSIONS:
			var panel: DimensionPanel = DIMENSION_SCENE.instantiate()
			panel.mode = DimensionPanel.Mode.COMBAT
			grid.add_child(panel)
			panels["%s.%s" % [side, dimension]] = panel
			life_bars["%s.%s" % [side, dimension]] = panel.life_bar()


func _index_names() -> void:
	source_names.clear()
	side_names.clear()
	var initial: Dictionary = result.get("initial_sides", {})
	for side: String in SIDES:
		var snapshot: Dictionary = initial.get(side, {})
		side_names[side] = str(snapshot.get("display_name", UiGlossary.t("Your civilization") if side == "player" else UiGlossary.t("Rival")))
		for card: Dictionary in snapshot.get("active_cards", []):
			var name := str(controller.catalog.get_card(str(card.get("definition_id", ""))).get("name", card.get("definition_id", "")))
			source_names["%s:%s" % [side, str(card.get("instance_id", ""))]] = name
		var government_id := str(snapshot.get("government_id", ""))
		if not government_id.is_empty():
			source_names["%s:government:%s" % [side, government_id]] = str(factory.government_definition(government_id).get("name", government_id))


func _process(delta: float) -> void:
	if result.is_empty() or paused or is_finished():
		return
	play_tick = minf(float(duration()), play_tick + delta * speed * UiFormat.TICKS_PER_SECOND)
	_render()


## Latest recorded snapshot at or before `tick`; final sides once playback ends.
func sides_at(tick: int) -> Dictionary:
	if tick >= duration() and result.has("final_sides"):
		return result["final_sides"]
	var sides: Dictionary = result.get("initial_sides", {})
	for checkpoint: Dictionary in result.get("checkpoints", []):
		if int(checkpoint.get("tick", 0)) > tick:
			break
		sides = checkpoint.get("sides", sides)
	return sides


func _render() -> void:
	var tick := int(play_tick)
	var era := controller.state.era_index if controller.state != null else 0
	%Header.set_context(era, UiGlossary.t("Automated conflict"), "%s vs %s" % [side_names.get("player", ""), side_names.get("rival", "")])
	%Clock.text = "%s / %s" % [UiFormat.clock(tick), UiFormat.clock(duration())]
	_render_controls()
	var sides := sides_at(tick)
	for side: String in SIDES:
		var combatant: CombatViewModel = factory.combat_side(result, sides, side, tick)
		for index: int in range(combatant.dimensions.size()):
			var dimension: DimensionViewModel = combatant.dimensions[index]
			panels["%s.%s" % [side, dimension.dimension_id]].bind(dimension, _shown_tick >= 0)
		var government: Label = %PlayerGovernment if side == "player" else %RivalGovernment
		var statuses: PackedStringArray = []
		for status: String in combatant.statuses:
			statuses.append("%s %s" % [UiGlossary.status_name(status), UiFormat.number(float(combatant.statuses[status]))])
		government.text = combatant.government_name + (" · " + ", ".join(statuses) if not statuses.is_empty() else "")
	if tick != _shown_tick:
		_shown_tick = tick
		_render_log(tick)
	%Outcome.visible = is_finished()
	if is_finished():
		%Outcome.text = "%s — %s" % [UiFormat.outcome_title(result), UiFormat.outcome_reason(result)]


func _render_controls() -> void:
	%Pause.text = UiGlossary.t("Resume") if paused else UiGlossary.t("Pause")
	%Pause.disabled = is_finished()
	for pair: Array in [[%Speed1, 1.0], [%Speed2, 2.0], [%Speed4, 4.0]]:
		(pair[0] as Button).button_pressed = is_equal_approx(speed, pair[1])
	%Skip.disabled = is_finished()
	%ViewResult.disabled = not is_finished()


func _render_log(tick: int) -> void:
	var lines: PackedStringArray = []
	for event: Dictionary in result.get("events", []):
		if int(event.get("tick", 0)) > tick:
			break
		var text := UiFormat.escape_bbcode(UiFormat.combat_event_text(event, source_names, side_names))
		lines.append("[color=#B5BEC8]%s[/color]  %s" % [UiFormat.clock(int(event.get("tick", 0))), text])
	%Log.text = "\n".join(lines.slice(maxi(0, lines.size() - LOG_LINES)))
