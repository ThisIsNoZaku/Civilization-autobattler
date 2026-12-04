class_name DimensionPanel
extends PanelContainer
## Combines one dimension's life and resource. Board mode shows next-clash capacity and
## starting values; combat mode shows live recorded values.

enum Mode { BOARD, COMBAT }

@export var mode: Mode = Mode.BOARD
var model: DimensionViewModel
var _animate_next: bool = false


func bind(value: DimensionViewModel, animate: bool = false) -> void:
	model = value
	_animate_next = animate
	if is_node_ready():
		_refresh()


func life_bar() -> LifeBar:
	return %LifeBar


func _ready() -> void:
	_refresh()


func _refresh() -> void:
	if model == null:
		return
	var accent := UiPalette.dimension_color(model.dimension_id)
	var box := StyleBoxFlat.new()
	box.bg_color = UiPalette.PANEL
	box.border_color = accent
	box.set_border_width_all(1)
	box.border_width_left = 4
	box.set_corner_radius_all(UiPalette.RADIUS)
	box.set_content_margin_all(UiPalette.SPACE_S)
	box.content_margin_left = UiPalette.SPACE_M
	add_theme_stylebox_override("panel", box)
	%DimensionIcon.texture = UiGlossary.icon(model.dimension_id)
	%DimensionIcon.modulate = accent
	%DimensionName.text = UiGlossary.dimension_name(model.dimension_id)
	%ModeLabel.text = UiGlossary.t("Clash start") if mode == Mode.BOARD else ""
	%Shield.visible = model.shield > 0.0
	%Shield.text = UiGlossary.t("Shield %s") % UiFormat.number(model.shield)
	%LifeBar.set_values(model.dimension_id, model.life_current, model.life_max, _animate_next)
	# Live generation is not recorded per tick, so combat mode omits the rate rather than inventing one.
	%ResourceCounter.set_values(model.dimension_id, model.resource_current, model.generation(), mode == Mode.BOARD, model.resource_cap)
	tooltip_text = model.explanation
	_animate_next = false
