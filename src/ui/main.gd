extends Control

const SCREEN_PATHS: Dictionary = {
	"event": "res://scenes/screens/draft.tscn",
	"board": "res://scenes/screens/board.tscn",
	"combat": "res://scenes/screens/combat.tscn",
	"results": "res://scenes/screens/results.tscn",
	"finished": "res://scenes/screens/results.tscn",
}

var catalog: ContentCatalog
var controller: RunController
var page: VBoxContainer
var heading: Label
var status: Label
var screen_host: VBoxContainer


func _ready() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 24)
	add_child(margin)
	page = VBoxContainer.new()
	page.add_theme_constant_override("separation", 14)
	margin.add_child(page)
	heading = Label.new()
	heading.text = "AGE OF RIVALS"
	heading.add_theme_font_size_override("font_size", 30)
	page.add_child(heading)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(status)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(scroll)
	screen_host = VBoxContainer.new()
	screen_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	screen_host.add_theme_constant_override("separation", 12)
	scroll.add_child(screen_host)
	catalog = ContentCatalog.new()
	if not catalog.load_all():
		status.text = "Content validation failed:\n" + "\n".join(catalog.errors)
		return
	controller = RunController.new(catalog)
	_show_menu()


func _clear() -> void:
	for child: Node in screen_host.get_children():
		screen_host.remove_child(child)
		child.queue_free()


func _show_menu() -> void:
	_clear()
	status.text = "A local, seeded civilization draft • four eras • four independent paths to victory"
	var intro := Label.new()
	intro.text = ("Draft and upgrade cards, rearrange your board, and face a saved rival in each era.\n"
		+ "Three era wins mean success; losses never end your run. Resources are not life.\n"
		+ "Specialized conflicts are optional. All combat resolves automatically at 10 ticks/second.")
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	screen_host.add_child(intro)
	var seed_label := Label.new()
	seed_label.text = "Draft seed"
	screen_host.add_child(seed_label)
	var seed_input := LineEdit.new()
	seed_input.text = "12345"
	seed_input.placeholder_text = "Integer seed"
	screen_host.add_child(seed_input)
	var start := Button.new()
	start.text = "Begin civilization"
	start.pressed.connect(func() -> void:
		if not seed_input.text.is_valid_int():
			status.text = "Enter an integer seed."
			return
		controller.new_run(seed_input.text.to_int())
		refresh()
	)
	screen_host.add_child(start)
	var resume := Button.new()
	resume.text = "Resume local save"
	resume.pressed.connect(func() -> void:
		if controller.resume_run():
			refresh()
		else:
			status.text = "No compatible save available. " + controller.notice
	)
	screen_host.add_child(resume)


func refresh() -> void:
	_clear()
	var model: Dictionary = controller.view()
	var phase: String = str(model.get("phase", "event"))
	heading.text = "AGE OF RIVALS  /  " + str(model.get("era_name", "Classical"))
	var encounter_label: String = "Optional conflict" if bool(model.get("is_optional", false)) else "Era clash"
	if phase == "event":
		encounter_label = "Event %d / 4" % (int(model.get("event_index", 0)) + 1)
	elif phase == "finished":
		encounter_label = "Run complete"
	status.text = "%s • %s\n%s" % [
		encounter_label, phase.capitalize(), str(model.get("notice", controller.notice))]
	var path: String = str(SCREEN_PATHS.get(phase, SCREEN_PATHS["event"]))
	var scene: PackedScene = load(path) as PackedScene
	var screen: VBoxContainer = scene.instantiate() as VBoxContainer
	screen_host.add_child(screen)
	screen.setup(controller, refresh)
	var menu := Button.new()
	menu.text = "Main menu (safe-boundary progress is saved)"
	menu.pressed.connect(_show_menu)
	screen_host.add_child(menu)
