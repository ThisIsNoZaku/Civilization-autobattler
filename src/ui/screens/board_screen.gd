extends VBoxContainer
## Board preparation. Edits a local pending arrangement validated with RunController.preview_board;
## only Confirm/Fight/Skip commit it through the controller.

signal menu_requested

const SLOT_SCENE: PackedScene = preload("res://scenes/components/card_slot.tscn")
const CARD_SCENE: PackedScene = preload("res://scenes/components/card_view.tscn")
const DIMENSION_SCENE: PackedScene = preload("res://scenes/components/dimension_panel.tscn")
const ALL_DIMENSIONS := ""

var controller: RunController
var refresh: Callable
var factory: ViewModelFactory
var model: BoardViewModel
var pending_ids: Array[int] = []
var selection: int = -1
var reserve_filter: String = ALL_DIMENSIONS
var reserve_search: String = ""
var layout_kind: int = UiLayout.Mode.WIDE
var rejection: String = ""
var slots: Array[CardSlot] = []
var dimension_panels: Array[DimensionPanel] = []
var _connected: bool = false


func setup(run_controller: RunController, on_refresh: Callable) -> void:
	controller = run_controller
	refresh = on_refresh
	factory = ViewModelFactory.new(controller.catalog)
	_connect_once()
	_reset_pending()
	_render()


## Rebinds after a committed change while staying on this screen. Keeps a still-valid selection.
func refresh_from_controller() -> void:
	_reset_pending()
	rejection = ""
	_render()


func apply_layout_mode(mode: int) -> void:
	layout_kind = mode
	if model != null:
		_render()


func committed_ids() -> Array[int]:
	return controller.state.civilization.active_instance_ids.duplicate() if controller.state != null else []


func has_pending_changes() -> bool:
	return pending_ids != committed_ids()


# --- Intents ---------------------------------------------------------------

func select(instance_id: int) -> void:
	selection = -1 if selection == instance_id else instance_id
	_render()


## Board→occupied swaps; board→empty moves to the end of the ordered list;
## reserve→occupied replaces the occupant (which returns to reserve); reserve→empty appends.
func place(instance_id: int, slot_index: int) -> bool:
	var next: Array[int] = pending_ids.duplicate()
	var from := next.find(instance_id)
	if slot_index < 0 or slot_index >= model.capacity:
		return _reject(UiGlossary.t("That slot does not exist."))
	var occupied := slot_index < next.size()
	if from >= 0:
		if occupied:
			next[from] = next[slot_index]
			next[slot_index] = instance_id
		else:
			next.remove_at(from)
			next.append(instance_id)
	elif occupied:
		next[slot_index] = instance_id
	else:
		if next.size() >= model.capacity:
			return _reject(UiGlossary.t("The board is full. Return a card to reserve first."))
		next.append(instance_id)
	return _apply(next)


func move_to_board(instance_id: int) -> bool:
	if pending_ids.size() >= model.capacity:
		return _reject(UiGlossary.t("The board is full. Return a card to reserve first."))
	return place(instance_id, pending_ids.size())


func return_to_reserve(instance_id: int) -> bool:
	var next: Array[int] = pending_ids.duplicate()
	next.erase(instance_id)
	return _apply(next)


func shift(instance_id: int, offset: int) -> bool:
	var from := pending_ids.find(instance_id)
	var to := from + offset
	if from < 0 or to < 0 or to >= pending_ids.size():
		return false
	return place(instance_id, to)


func reset_changes() -> void:
	_reset_pending()
	rejection = ""
	_render()


func confirm_board() -> bool:
	if not _can_commit():
		return false
	var ok := controller.set_board(pending_ids)
	refresh.call()
	return ok


func confirm_and_fight() -> void:
	if not _can_commit():
		return
	if controller.set_board(pending_ids):
		controller.start_conflict()
	refresh.call()


func skip_optional() -> void:
	if not _can_commit():
		return
	if controller.set_board(pending_ids):
		controller.skip_optional()
	refresh.call()


# --- Internals -------------------------------------------------------------

func _connect_once() -> void:
	if _connected:
		return
	_connected = true
	%Header.menu_requested.connect(func() -> void: menu_requested.emit())
	%ConfirmBoard.pressed.connect(confirm_board)
	%Fight.pressed.connect(confirm_and_fight)
	%SkipOptional.pressed.connect(skip_optional)
	%Reset.pressed.connect(reset_changes)
	%GovernmentToggle.toggled.connect(func(_on: bool) -> void: _apply_layout())
	%Search.text_changed.connect(func(text: String) -> void:
		reserve_search = text.strip_edges().to_lower()
		_render_reserve())
	%ClearFilters.pressed.connect(func() -> void:
		reserve_search = ""
		reserve_filter = ALL_DIMENSIONS
		%Search.text = ""
		%Filter.select(0)
		_render_reserve())
	%Filter.clear()
	%Filter.add_item(UiGlossary.t("All dimensions"))
	for dimension: String in UiGlossary.DIMENSIONS:
		%Filter.add_item(UiGlossary.dimension_name(dimension))
	%Filter.item_selected.connect(func(index: int) -> void:
		reserve_filter = ALL_DIMENSIONS if index == 0 else UiGlossary.DIMENSIONS[index - 1]
		_render_reserve())
	var reserve_drop: Control = %ReserveDrop
	reserve_drop.set_drag_forwarding(Callable(), _reserve_can_drop, _reserve_drop)
	for dimension: String in UiGlossary.DIMENSIONS:
		var panel: DimensionPanel = DIMENSION_SCENE.instantiate()
		panel.mode = DimensionPanel.Mode.BOARD
		%Dimensions.add_child(panel)
		dimension_panels.append(panel)


func _reset_pending() -> void:
	pending_ids = committed_ids()
	if selection >= 0 and controller.state != null and controller.state.civilization.find_card(selection) == null:
		selection = -1


func _apply(next: Array[int]) -> bool:
	var preview: Dictionary = controller.preview_board(next)
	# Empty boards are allowed while editing (confirmation stays disabled); other problems are rejected.
	if not bool(preview.get("valid", false)) and not next.is_empty():
		return _reject(str(preview.get("reason", "")))
	pending_ids = next
	rejection = ""
	_render()
	return true


func _reject(message: String) -> bool:
	rejection = message
	_render_validation()
	return false


func _can_commit() -> bool:
	return model != null and model.valid and controller.state != null and controller.state.phase == "board"


func _render() -> void:
	if controller == null or controller.state == null:
		return
	model = factory.board(controller, pending_ids, selection)
	var subtitle := UiGlossary.t("Optional conflict") if model.is_optional else UiGlossary.t("Era clash")
	if not model.encounter_name.is_empty():
		subtitle = "%s · %s" % [subtitle, model.encounter_name]
	var civ := model.civilization_name if not model.civilization_name.is_empty() else UiGlossary.t("Your civilization")
	%Header.set_context(model.era_index, "%s — %s" % [model.era_name, civ], subtitle, model.encounter_description)
	for index: int in range(mini(dimension_panels.size(), model.dimensions.size())):
		dimension_panels[index].bind(model.dimensions[index])
	%Government.bind(model.government, has_pending_changes())
	_render_slots()
	_render_reserve()
	_render_inspector()
	_render_validation()
	_apply_layout()


func _render_slots() -> void:
	if slots.size() != model.capacity:
		for slot: CardSlot in slots:
			%SlotGrid.remove_child(slot)
			slot.queue_free()
		slots.clear()
		for index: int in range(model.capacity):
			var slot: CardSlot = SLOT_SCENE.instantiate()
			slot.card_selected.connect(select)
			slot.card_inspect_requested.connect(_inspect)
			slot.slot_pressed.connect(func(slot_index: int) -> void:
				if selection >= 0:
					place(selection, slot_index))
			slot.drop_requested.connect(place)
			%SlotGrid.add_child(slot)
			slots.append(slot)
	for index: int in range(model.capacity):
		slots[index].bind(index, model.active_slots[index])
	%BoardHeading.text = UiGlossary.t("Active board %d / %d") % [model.active_count(), model.capacity]


func _inspect(instance_id: int) -> void:
	selection = instance_id
	_render()


func reserve_matches(card: CardViewModel) -> bool:
	if not reserve_filter.is_empty() and not card.dimensions.has(reserve_filter):
		return false
	return reserve_search.is_empty() or card.display_name.to_lower().contains(reserve_search) \
		or card.rules_text.to_lower().contains(reserve_search)


func _render_reserve() -> void:
	if model == null:
		return
	for child: Node in %ReserveFlow.get_children():
		%ReserveFlow.remove_child(child)
		child.queue_free()
	var shown: int = 0
	for card_model: CardViewModel in model.reserve_cards:
		if not reserve_matches(card_model):
			continue
		var card: CardView = CARD_SCENE.instantiate()
		card.mode = CardView.Mode.COMPACT
		card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		card.bind(card_model)
		card.selected.connect(select)
		card.inspect_requested.connect(_inspect)
		card.set_drag_forwarding(card.make_drag_data, _reserve_can_drop, _reserve_drop)
		%ReserveFlow.add_child(card)
		shown += 1
	%ReserveHeading.text = UiGlossary.t("Reserve (%d)") % model.reserve_cards.size()
	%ReserveEmpty.visible = shown == 0
	%ReserveEmpty.text = UiGlossary.t("Reserve is empty.") if model.reserve_cards.is_empty() else UiGlossary.t("No reserve cards match the filters.")


func _render_inspector() -> void:
	var card: CardViewModel = model.find_card(selection)
	%Inspector.show_card(card)
	%Inspector.clear_actions()
	if card == null:
		return
	var editable: bool = controller.state.phase == "board"
	var board_index := pending_ids.find(card.instance_id)
	if board_index >= 0:
		%Inspector.add_action(UiGlossary.t("Return to reserve"), return_to_reserve.bind(card.instance_id), editable)
		%Inspector.add_action(UiGlossary.t("Move earlier"), shift.bind(card.instance_id, -1), editable and board_index > 0)
		%Inspector.add_action(UiGlossary.t("Move later"), shift.bind(card.instance_id, 1), editable and board_index < pending_ids.size() - 1)
	else:
		%Inspector.add_action(UiGlossary.t("Move to board"), move_to_board.bind(card.instance_id), editable and pending_ids.size() < model.capacity)


func _render_validation() -> void:
	if model == null:
		return
	var message := rejection
	if message.is_empty() and not model.valid:
		message = model.invalid_reason
	%Validation.text = message
	%Validation.visible = not message.is_empty()
	var pending := has_pending_changes()
	%PendingLabel.visible = pending
	%PendingLabel.text = UiGlossary.t("Unconfirmed changes")
	%Reset.disabled = not pending
	var can_commit := _can_commit()
	%ConfirmBoard.disabled = not can_commit
	%Fight.disabled = not can_commit
	%SkipOptional.visible = model.is_optional
	%SkipOptional.disabled = not can_commit
	%Notice.text = model.notice
	%Notice.visible = not model.notice.is_empty()


func _apply_layout() -> void:
	var wide := layout_kind == UiLayout.Mode.WIDE
	%GovernmentToggle.visible = not wide
	%Government.visible = wide or %GovernmentToggle.button_pressed
	match layout_kind:
		UiLayout.Mode.WIDE:
			%SlotGrid.columns = ceili(model.capacity / 2.0) if model != null else 4
		UiLayout.Mode.COMPACT:
			%SlotGrid.columns = 4
		UiLayout.Mode.TABLET:
			%SlotGrid.columns = 3
		_:
			%SlotGrid.columns = 2
	%Dimensions.columns = 4 if layout_kind <= UiLayout.Mode.COMPACT else 2
	%Inspector.custom_minimum_size.x = 300 if layout_kind <= UiLayout.Mode.COMPACT else 240


func _reserve_can_drop(_at_position: Vector2, data: Variant) -> bool:
	return CardView.is_card_payload(data) and pending_ids.has(int(data.instance_id))


func _reserve_drop(_at_position: Vector2, data: Variant) -> void:
	if CardView.is_card_payload(data):
		return_to_reserve(int(data.instance_id))
