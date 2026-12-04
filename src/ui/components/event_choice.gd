class_name EventChoice
extends PanelContainer
## Selectable event option. Selection is local; the screen submits it once via its Confirm button.

signal choice_selected(index: int)

const CARD_SCENE: PackedScene = preload("res://scenes/components/card_view.tscn")

var model: EventChoiceViewModel


func bind(value: EventChoiceViewModel) -> void:
	model = value
	if is_node_ready():
		_refresh()


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	_refresh()


func _refresh() -> void:
	if model == null:
		return
	theme_type_variation = &"SelectedCard" if model.selected else (&"DisabledCard" if not model.available else &"CardPanel")
	%Title.text = model.title
	%Description.text = model.description
	%Description.visible = not model.description.is_empty()
	%Effects.text = "\n".join(model.effects)
	%Effects.visible = not model.effects.is_empty()
	%Unavailable.visible = not model.available
	%Unavailable.text = model.unavailable_reason if not model.unavailable_reason.is_empty() else UiGlossary.t("Unavailable")
	%SelectedLabel.visible = model.selected
	%SelectedLabel.text = UiGlossary.t("Selected")
	for child: Node in %Cards.get_children():
		%Cards.remove_child(child)
		child.queue_free()
	for card_model: CardViewModel in model.cards:
		var card: CardView = CARD_SCENE.instantiate()
		card.mode = CardView.Mode.STANDARD
		card.bind(card_model)
		card.focus_mode = Control.FOCUS_NONE
		card.mouse_filter = Control.MOUSE_FILTER_PASS
		%Cards.add_child(card)
		CardView._ignore_child_input(card)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if model == null or not model.available:
		return
	var clicked: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	if clicked or (event is InputEventKey and event.pressed and not event.echo and (event.is_action("ui_accept") or event.keycode == KEY_SPACE)):
		grab_focus()
		choice_selected.emit(model.index)
		accept_event()


func _draw() -> void:
	if has_focus():
		draw_rect(Rect2(Vector2(-3, -3), size + Vector2(6, 6)), UiPalette.PARCHMENT, false, 2.0)
