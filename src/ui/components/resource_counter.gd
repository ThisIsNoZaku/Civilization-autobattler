class_name ResourceCounter
extends HBoxContainer
## Spendable resource: distinct icon, name, amount and optional signed generation rate. No life-style bar.

var dimension_id: String = ""
var amount: float = 0.0
var cap: float = 100.0
var generation: float = 0.0
var show_rate: bool = true


func set_values(dimension: String, value: float, rate_per_second: float = 0.0, rate_visible: bool = true, maximum: float = 100.0) -> void:
	dimension_id = dimension
	amount = value
	generation = rate_per_second
	show_rate = rate_visible
	cap = maximum
	if is_node_ready():
		_refresh()


func _ready() -> void:
	_refresh()


func _refresh() -> void:
	if dimension_id.is_empty():
		return
	%Icon.texture = UiGlossary.icon("resource")
	%Icon.modulate = UiPalette.dimension_color(dimension_id)
	%ResourceName.text = UiGlossary.resource_name(dimension_id)
	%Amount.text = UiFormat.number(snappedf(amount, 0.1))
	%Rate.text = UiFormat.rate(generation)
	%Rate.visible = show_rate
	%CapLabel.visible = amount >= cap
	%CapLabel.text = UiGlossary.t("Cap")
	tooltip_text = UiGlossary.t("%s: spendable %s resource, separate from life. Cap %s.") % [
		%ResourceName.text, UiGlossary.dimension_name(dimension_id).to_lower(), UiFormat.number(cap)]
