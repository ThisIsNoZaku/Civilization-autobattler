extends RefCounted
## Component contract tests: bind before/after ready, rebinding, life-bar edge cases.


static func run(catalog: ContentCatalog) -> Array[String]:
	var failures: Array[String] = []
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var factory := ViewModelFactory.new(catalog)
	var ids: Array = catalog.cards.keys()
	ids.sort()

	var bar: LifeBar = load("res://scenes/components/life_bar.tscn").instantiate()
	bar.set_values("military", 50, 100)
	tree.root.add_child(bar)
	_check(failures, bar.get_node("%Bar").value == 50 and bar.get_node("%Value").text == "50 / 100", "life bar bound before ready must render on ready")
	bar.set_values("military", 150, 100)
	_check(failures, bar.get_node("%Bar").value == 100 and bar.displayed_value() == 100, "life bar must clamp above maximum")
	bar.set_values("military", -5, 100)
	_check(failures, bar.is_depleted() and bar.get_node("%Bar").value == 0, "life bar must clamp below zero and report depleted")
	bar.set_values("military", 20, 100)
	_check(failures, bar.is_low(), "life at or below 25% must report low")
	bar.set_values("military", 10, 0)
	_check(failures, not bar.is_valid() and bar.get_node("%Value").text == "—", "zero maximum must render as invalid, not divide by zero")
	bar.set_values("military", 150, 150)
	_check(failures, bar.get_node("%Bar").max_value == 150 and bar.get_node("%Bar").value == 150, "maximum must be applied before value")
	bar.free()

	var card: CardView = load("res://scenes/components/card_view.tscn").instantiate()
	tree.root.add_child(card)
	card.bind(factory.offer(str(ids[0])))
	var first_name: String = card.get_node("%CardName").text
	card.bind(factory.offer(str(ids[1])))
	_check(failures, card.get_node("%CardName").text != first_name and not first_name.is_empty(), "card rebind must replace displayed content")
	var missing := factory.offer(str(ids[0]))
	missing.artwork_path = "res://does/not/exist.png"
	card.bind(missing)
	_check(failures, card.get_node("%Artwork").texture != null, "missing artwork must fall back to the placeholder")
	var emitted: Array[int] = []
	card.selected.connect(func(id: int) -> void: emitted.append(id))
	var owned := factory.card({"definition_id": str(ids[0]), "instance_id": 7, "level": 1}, -1, true)
	card.bind(owned)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	card._gui_input(click)
	_check(failures, emitted == [7], "card click must emit selection intent with its instance id")
	_check(failures, card.make_drag_data(Vector2.ZERO) is Dictionary, "movable cards must provide drag data")
	card.bind(null)
	_check(failures, not card.visible, "binding null must hide the card")
	card.free()

	var slot: CardSlot = load("res://scenes/components/card_slot.tscn").instantiate()
	tree.root.add_child(slot)
	slot.bind(2, null)
	var drops: Array = []
	slot.drop_requested.connect(func(id: int, index: int) -> void: drops.append([id, index]))
	_check(failures, slot._can_drop_data(Vector2.ZERO, {"kind": "card_instance", "instance_id": 4}), "empty slot must accept card payloads")
	_check(failures, not slot._can_drop_data(Vector2.ZERO, {"kind": "other"}), "slot must reject unrelated payloads")
	slot._drop_data(Vector2.ZERO, {"kind": "card_instance", "instance_id": 4})
	_check(failures, drops == [[4, 2]], "drop must emit placement intent for the slot index")
	slot.free()

	var dialog: UiConfirmDialog = load("res://scenes/components/confirm_dialog.tscn").instantiate()
	tree.root.add_child(dialog)
	var results: Array[bool] = []
	dialog.confirmed.connect(func() -> void: results.append(true))
	dialog.cancelled.connect(func() -> void: results.append(false))
	dialog.open("Title", "Body", "OK")
	dialog.close(false)
	dialog.open("Title", "Body", "OK")
	dialog.close(true)
	dialog.close(true)
	_check(failures, results == [false, true] and not dialog.visible, "dialog must emit exactly once per open and hide")
	dialog.free()
	return failures


static func _check(failures: Array[String], condition: bool, message: String) -> void:
	if not condition:
		failures.append("component: " + message)
