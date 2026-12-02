extends VBoxContainer

const DIMENSION_SCENE: PackedScene = preload("res://scenes/components/dimension_panel.tscn")
const DIMENSION_NAMES: Array[String] = ["military", "economic", "diplomatic", "cultural"]
const LIFE_NAMES: Array[String] = ["Sovereignty", "Prosperity", "Legitimacy", "Identity"]
const RESOURCE_NAMES: Array[String] = ["Command", "Wealth", "Influence", "Inspiration"]
const COLORS: Array[Color] = [
	Color("#d56a64"), Color("#dfbd63"), Color("#67b7d1"), Color("#b58ad9")]

var controller: RunController
var refresh: Callable
var result: Dictionary
var play_tick: float = 0.0
var speed: float = 1.0
var bars: Dictionary = {}
var resources: Dictionary = {}
var timeline: Label
var event_log: RichTextLabel
var finish: Button
var shown_checkpoint: int = -1


func setup(run_controller: RunController, on_refresh: Callable) -> void:
	controller = run_controller
	refresh = on_refresh
	result = controller.last_combat
	timeline = Label.new()
	timeline.add_theme_font_size_override("font_size", 22)
	add_child(timeline)
	var sides := HBoxContainer.new()
	sides.add_theme_constant_override("separation", 30)
	add_child(sides)
	for side: String in ["player", "rival"]:
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sides.add_child(column)
		var title := Label.new()
		title.text = "Your civilization" if side == "player" else "Rival civilization"
		var initial: Dictionary = result.get("initial_sides", {}).get(side, {})
		if not str(initial.get("display_name", "")).is_empty():
			title.text = str(initial["display_name"])
		title.add_theme_font_size_override("font_size", 20)
		column.add_child(title)
		for index: int in range(4):
			var panel: VBoxContainer = DIMENSION_SCENE.instantiate() as VBoxContainer
			column.add_child(panel)
			var key: String = side + "." + DIMENSION_NAMES[index]
			var label: Label = panel.get_node("Title") as Label
			label.text = LIFE_NAMES[index]
			label.modulate = COLORS[index]
			var bar: ProgressBar = panel.get_node("Life") as ProgressBar
			bar.modulate = COLORS[index]
			bars[key] = bar
			resources[key] = panel.get_node("Resource")
	var controls := HBoxContainer.new()
	add_child(controls)
	for multiplier: int in [1, 2, 4]:
		var button := Button.new()
		button.text = "%dx" % multiplier
		button.pressed.connect(func() -> void: speed = float(multiplier))
		controls.add_child(button)
	var skip := Button.new()
	skip.text = "Skip playback"
	skip.pressed.connect(func() -> void:
		play_tick = float(result.get("elapsed_ticks", 0))
		_render()
	)
	controls.add_child(skip)
	finish = Button.new()
	finish.text = "View result"
	finish.disabled = true
	finish.pressed.connect(func() -> void:
		controller.continue_run()
		refresh.call()
	)
	controls.add_child(finish)
	event_log = RichTextLabel.new()
	event_log.custom_minimum_size.y = 220
	event_log.fit_content = true
	add_child(event_log)
	_render()


func _process(delta: float) -> void:
	if result.is_empty() or not is_instance_valid(finish):
		return
	var duration: float = float(result.get("elapsed_ticks", 0))
	if play_tick < duration:
		play_tick = minf(duration, play_tick + delta * speed * 10.0)
		_render()


func _render() -> void:
	var duration: int = int(result.get("elapsed_ticks", 0))
	var ended: bool = play_tick >= duration
	timeline.text = "Automated conflict • %.1fs / %.1fs%s" % [
		play_tick / 10.0, duration / 10.0,
		" • " + str(result.get("winner", "draw")).capitalize() + " / " + str(result.get("reason", "")) if ended else ""]
	if ended and not result.get("objective_result", {}).is_empty():
		timeline.text += "\nObjective: " + JSON.stringify(result["objective_result"])
	finish.disabled = not ended
	var snapshots: Dictionary = result.get("initial_sides", {})
	var checkpoints: Array = result.get("checkpoints", [])
	var checkpoint_index: int = -1
	for index: int in range(checkpoints.size()):
		var checkpoint: Dictionary = checkpoints[index]
		if int(checkpoint.get("tick", 0)) <= int(play_tick):
			snapshots = checkpoint.get("sides", checkpoint)
			checkpoint_index = index
		else:
			break
	if ended:
		snapshots = result.get("final_sides", snapshots)
	for side: String in ["player", "rival"]:
		var snapshot: Dictionary = snapshots.get(side, {})
		var life: Dictionary = snapshot.get("life", {})
		var pools: Dictionary = snapshot.get("resources", {})
		var maxima: Dictionary = result.get("initial_sides", {}).get(side, {}).get("life", {})
		for index: int in range(4):
			var dimension: String = DIMENSION_NAMES[index]
			var key: String = side + "." + dimension
			var bar: ProgressBar = bars[key]
			bar.max_value = maxf(1.0, float(maxima.get(dimension, 100)))
			bar.value = float(life.get(dimension, 100))
			var label: Label = resources[key]
			label.text = "%s: %.1f / %.1f • %s: %.1f" % [
				LIFE_NAMES[index], bar.value, bar.max_value, RESOURCE_NAMES[index],
				float(pools.get(dimension, 10))]
	if checkpoint_index == shown_checkpoint and not ended:
		return
	shown_checkpoint = checkpoint_index
	var entries: PackedStringArray = []
	for event: Dictionary in result.get("events", []):
		if int(event.get("tick", 0)) > int(play_tick):
			break
		entries.append("%.1fs  %s" % [
			float(event.get("tick", 0)) / 10.0, JSON.stringify(event)])
	var start: int = maxi(0, entries.size() - 12)
	event_log.text = "\n".join(entries.slice(start))
