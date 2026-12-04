class_name CardSlot
extends PanelContainer
## One ordered active-board position. Owns its CardView; reports intent, never mutates the board.

signal card_selected(instance_id: int)
signal card_inspect_requested(instance_id: int)
signal slot_pressed(slot_index: int)
signal drop_requested(instance_id: int, slot_index: int)

var slot_index: int = -1
var model: CardViewModel
var drop_target: bool = false


func bind(index: int, card: CardViewModel) -> void:
	slot_index = index
	model = card
	if is_node_ready():
		_refresh()


func card_view() -> CardView:
	return %Card


func _ready() -> void:
	var card: CardView = %Card
	card.selected.connect(func(id: int) -> void: card_selected.emit(id))
	card.inspect_requested.connect(func(id: int) -> void: card_inspect_requested.emit(id))
	card.set_drag_forwarding(card.make_drag_data, _can_drop_data, _drop_data)
	mouse_exited.connect(_clear_drop_state)
	_refresh()


func _refresh() -> void:
	%SlotNumber.text = str(slot_index + 1)
	%Card.bind(model)
	%Empty.visible = model == null
	%EmptyLabel.text = UiGlossary.t("Empty slot")
	focus_mode = Control.FOCUS_ALL if model == null else Control.FOCUS_NONE
	theme_type_variation = &"DropTarget" if drop_target else &"EmptySlot"
	tooltip_text = UiGlossary.t("Slot %d. Activation order follows slot order.") % (slot_index + 1)


func _gui_input(event: InputEvent) -> void:
	if model != null:
		return
	var pressed: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	if pressed or (event is InputEventKey and event.pressed and event.is_action("ui_accept")):
		slot_pressed.emit(slot_index)
		accept_event()


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	var allowed := CardView.is_card_payload(data) and (model == null or int(data.instance_id) != model.instance_id)
	_set_drop_target(allowed)
	return allowed


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	_clear_drop_state()
	if CardView.is_card_payload(data):
		drop_requested.emit(int(data.instance_id), slot_index)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		_clear_drop_state()


func _clear_drop_state() -> void:
	_set_drop_target(false)


func _set_drop_target(value: bool) -> void:
	if drop_target == value:
		return
	drop_target = value
	theme_type_variation = &"DropTarget" if drop_target else &"EmptySlot"
