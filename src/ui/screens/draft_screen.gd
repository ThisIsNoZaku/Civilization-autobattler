extends VBoxContainer
## Event phase: pick one option, then submit it once with Confirm.

signal menu_requested

const CHOICE_SCENE: PackedScene = preload("res://scenes/components/event_choice.tscn")

var controller: RunController
var refresh: Callable
var factory: ViewModelFactory
var choices: Array[EventChoiceViewModel] = []
var selection: int = -1


func setup(run_controller: RunController, on_refresh: Callable) -> void:
	controller = run_controller
	refresh = on_refresh
	factory = ViewModelFactory.new(controller.catalog)
	if not %Confirm.pressed.is_connected(_on_confirm):
		%Confirm.pressed.connect(_on_confirm)
		%Header.menu_requested.connect(func() -> void: menu_requested.emit())
	selection = -1
	_render()


func apply_layout_mode(mode: int) -> void:
	%Choices.columns = 1 if mode == UiLayout.Mode.NARROW else (2 if mode == UiLayout.Mode.TABLET else 3)


func select(index: int) -> void:
	if index < 0 or index >= choices.size() or not choices[index].available:
		return
	selection = index
	_render()


func _render() -> void:
	var view: Dictionary = controller.view()
	var state := controller.state
	var civ_name: String = state.civilization.name if state != null and not state.civilization.name.is_empty() else UiGlossary.t("Your civilization")
	%Header.set_context(int(view.get("era_index", 0)),
		"%s — %s" % [str(view.get("era_name", "")), UiGlossary.t("Event %d of 4") % (int(view.get("event_index", 0)) + 1)],
		civ_name)
	%EventTitle.text = str(view.get("event_title", UiGlossary.t("A civilization takes shape")))
	%EventDescription.text = str(view.get("event_description", ""))
	choices = factory.event_choices(controller)
	for child: Node in %Choices.get_children():
		%Choices.remove_child(child)
		child.queue_free()
	for model: EventChoiceViewModel in choices:
		model.selected = model.index == selection
		var choice: EventChoice = CHOICE_SCENE.instantiate()
		choice.bind(model)
		choice.choice_selected.connect(select)
		%Choices.add_child(choice)
	%Confirm.disabled = selection < 0
	%Confirm.text = UiGlossary.t("Confirm choice")
	%Summary.text = UiGlossary.t("Owned cards: %d · Active slots this era: %d · Reserve is unlimited · Upgrades cap at level 3") % [
		(view.get("owned_cards", []) as Array).size(), int(view.get("active_slots", 8))]


func _on_confirm() -> void:
	if selection < 0:
		return
	var index := selection
	selection = -1
	%Confirm.disabled = true
	controller.choose_event(index)
	refresh.call()
