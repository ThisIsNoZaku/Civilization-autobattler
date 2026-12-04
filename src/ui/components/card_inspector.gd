class_name CardInspector
extends PanelContainer
## Expanded view of the selected card plus context actions supplied by the owning screen.

var model: CardViewModel


func show_card(value: CardViewModel) -> void:
	model = value
	if is_node_ready():
		_refresh()


func clear_actions() -> void:
	for child: Node in %Actions.get_children():
		%Actions.remove_child(child)
		child.queue_free()


func add_action(text: String, action: Callable, enabled: bool = true, variation: StringName = &"SecondaryButton") -> Button:
	var button := Button.new()
	button.text = text
	button.disabled = not enabled
	button.theme_type_variation = variation
	button.custom_minimum_size.y = UiPalette.MIN_TARGET
	button.pressed.connect(action)
	%Actions.add_child(button)
	return button


func _ready() -> void:
	_refresh()


func _refresh() -> void:
	%Card.bind(model)
	%Empty.visible = model == null
	%Empty.text = UiGlossary.t("Select a card to inspect its rules and move it.")
