class_name TraitRow
extends HBoxContainer
## Political trait score with an optional government threshold.

var trait_id: String = ""
var score: int = 0
var threshold: int = -1


func set_values(id: String, value: int, required: int = -1) -> void:
	trait_id = id
	score = value
	threshold = required
	if is_node_ready():
		_refresh()


func meets_threshold() -> bool:
	return threshold < 0 or score >= threshold


func _ready() -> void:
	_refresh()


func _refresh() -> void:
	%TraitName.text = UiGlossary.trait_name(trait_id)
	%Score.text = UiFormat.signed(score) if threshold < 0 else "%s / %d" % [UiFormat.signed(score), threshold]
	%Met.visible = threshold >= 0
	%Met.text = UiGlossary.t("Met") if meets_threshold() else UiGlossary.t("Not met")
	%Met.theme_type_variation = &"Badge" if meets_threshold() else &"WarningLabel"
