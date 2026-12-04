class_name GovernmentPanel
extends PanelContainer
## Explains the resolved government for the current (possibly pending) arrangement.

const TRAIT_ROW: PackedScene = preload("res://scenes/components/trait_row.tscn")

var model: GovernmentViewModel
var pending: bool = false


func bind(value: GovernmentViewModel, is_pending: bool = false) -> void:
	model = value
	pending = is_pending
	if is_node_ready():
		_refresh()


func _ready() -> void:
	_refresh()


func _refresh() -> void:
	if model == null:
		return
	%Emblem.texture = UiGlossary.icon("government")
	%GovernmentName.text = model.name
	%Pending.visible = pending
	%Pending.text = UiGlossary.t("Preview: confirm to apply")
	%Abilities.text = "\n".join(model.ability_texts) if not model.ability_texts.is_empty() else UiGlossary.t("No government abilities.")
	for child: Node in %Traits.get_children():
		child.queue_free()
	var ids: Array = model.trait_scores.keys()
	for key: Variant in model.trait_thresholds.keys():
		if not ids.has(key):
			ids.append(key)
	ids.sort()
	for trait_id: Variant in ids:
		var row: TraitRow = TRAIT_ROW.instantiate()
		row.set_values(str(trait_id), int(model.trait_scores.get(trait_id, 0)), int(model.trait_thresholds.get(trait_id, -1)))
		%Traits.add_child(row)
	%NoTraits.visible = ids.is_empty()
	%NoTraits.text = UiGlossary.t("No political traits on the active board.")
	%Eligibility.text = model.eligibility_explanation
	%Contributors.visible = not model.contributing_card_names.is_empty()
	%Contributors.text = UiGlossary.t("Shaped by: %s") % ", ".join(model.contributing_card_names)
	var transitions: PackedStringArray = []
	for entry: Dictionary in model.potential_transitions:
		transitions.append(str(entry.get("name", "")))
	%Transitions.visible = not transitions.is_empty()
	%Transitions.text = UiGlossary.t("Also eligible: %s") % ", ".join(transitions)
