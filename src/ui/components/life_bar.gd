class_name LifeBar
extends VBoxContainer
## Labeled life bar. The numeric label is always authoritative; only the bar fill may animate.

const LOW_FRACTION: float = 0.25
const TWEEN_SECONDS: float = 0.25

var dimension_id: String = ""
var current: float = 0.0
var maximum: float = 0.0
var reduced_motion: bool = false
var _tween: Tween
var _animate_next: bool = false


func set_values(dimension: String, value: float, max_value: float, animate: bool = false) -> void:
	dimension_id = dimension
	current = value
	maximum = max_value
	_animate_next = animate
	if is_node_ready():
		_refresh()


func is_valid() -> bool:
	return maximum > 0.0


func is_low() -> bool:
	return is_valid() and displayed_value() > 0.0 and displayed_value() / maximum <= LOW_FRACTION


func is_depleted() -> bool:
	return is_valid() and displayed_value() <= 0.0


func displayed_value() -> float:
	return clampf(current, 0.0, maximum) if is_valid() else 0.0


func _ready() -> void:
	_refresh()


func _exit_tree() -> void:
	if _tween != null:
		_tween.kill()


func _refresh() -> void:
	if dimension_id.is_empty():
		return
	var bar: ProgressBar = %Bar
	var accent := UiPalette.dimension_color(dimension_id)
	%Icon.texture = UiGlossary.icon("life")
	%Icon.modulate = accent
	%LifeName.text = UiGlossary.life_name(dimension_id)
	var fill := StyleBoxFlat.new()
	fill.bg_color = accent
	fill.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("fill", fill)
	if _tween != null:
		_tween.kill()
		_tween = null
	if not is_valid():
		bar.max_value = 1.0
		bar.value = 0.0
		%Value.text = "—"
		_set_state(UiGlossary.t("Invalid life data"))
		tooltip_text = UiGlossary.t("%s has no valid maximum.") % UiGlossary.life_name(dimension_id)
		return
	var shown := displayed_value()
	# Max before value so the bar never clamps against a stale range.
	bar.max_value = maximum
	if _animate_next and not reduced_motion and is_inside_tree():
		_tween = create_tween()
		_tween.tween_property(bar, "value", shown, TWEEN_SECONDS)
	else:
		bar.value = shown
	%Value.text = UiFormat.life_value(shown, maximum)
	if is_depleted():
		_set_state(UiGlossary.t("Depleted"))
	elif is_low():
		_set_state(UiGlossary.t("Low"))
	else:
		_set_state("")
	tooltip_text = UiGlossary.t("%s (%s life): %s. A clash is lost when any life reaches 0.") % [
		UiGlossary.life_name(dimension_id), UiGlossary.dimension_name(dimension_id), %Value.text]


func _set_state(text: String) -> void:
	%StateLabel.text = text
	%StateLabel.visible = not text.is_empty()
	%StateIcon.visible = not text.is_empty()
