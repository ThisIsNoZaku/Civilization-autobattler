extends Control
## Application root: owns content, the run controller, scaling, navigation and overlays.

const TOAST_SECONDS: float = 4.0

var catalog: ContentCatalog
var controller: RunController
var ui_scale: float = 1.0
var layout_kind: int = UiLayout.Mode.WIDE
var _last_notice: String = ""

@onready var navigation: NavigationController = $Navigation
@onready var dialog: UiConfirmDialog = %ConfirmDialog
@onready var toast_host: VBoxContainer = %ToastHost


func _ready() -> void:
	get_tree().root.size_changed.connect(_apply_scaling)
	_apply_scaling()
	catalog = ContentCatalog.new()
	if not catalog.load_all():
		var error := Label.new()
		error.text = UiGlossary.t("Content validation failed:") + "\n" + "\n".join(catalog.errors)
		error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		error.theme_type_variation = &"WarningLabel"
		%ScreenHost.add_child(error)
		return
	controller = RunController.new(catalog)
	show_menu()


func show_menu() -> void:
	var menu := navigation.show_phase(NavigationController.MENU, controller, refresh, layout_kind)
	menu.call("set_ui_scale", ui_scale)
	menu.connect("new_run_requested", _on_new_run_requested)
	menu.connect("resume_requested", _on_resume_requested)
	menu.connect("ui_scale_requested", set_ui_scale)


func refresh() -> void:
	var phase := str(controller.view().get("phase", "event"))
	var screen := navigation.show_phase(phase, controller, refresh, layout_kind)
	if screen.has_signal("menu_requested") and not screen.is_connected("menu_requested", _on_menu_requested):
		screen.connect("menu_requested", _on_menu_requested)
	if controller.notice != _last_notice and not controller.notice.is_empty():
		show_toast(controller.notice)
	_last_notice = controller.notice


func set_ui_scale(value: float) -> void:
	ui_scale = clampf(value, UiLayout.MIN_UI_SCALE, UiLayout.MAX_UI_SCALE)
	_apply_scaling()


func show_toast(text: String) -> void:
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"OverlayPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 360
	panel.add_child(label)
	toast_host.add_child(panel)
	while toast_host.get_child_count() > 3:
		toast_host.get_child(0).free()
	get_tree().create_timer(TOAST_SECONDS).timeout.connect(func() -> void:
		if is_instance_valid(panel):
			panel.queue_free())


func _apply_scaling() -> void:
	var window := get_window()
	var size := Vector2(window.size)
	if size.x <= 0.0 or size.y <= 0.0:
		return
	window.content_scale_factor = UiLayout.content_scale_factor(size, ui_scale)
	var mode := UiLayout.mode_for_width(UiLayout.logical_width(size, ui_scale))
	if mode != layout_kind:
		layout_kind = mode
		navigation.apply_layout_mode(mode)


func _on_new_run_requested(seed: int, civilization_name: String, profile_id: String) -> void:
	var start := func() -> void:
		controller.new_run(seed, civilization_name, profile_id)
		refresh()
	if FileAccess.file_exists(controller.save_repository.path):
		_confirm(UiGlossary.t("Overwrite saved run?"),
			UiGlossary.t("Starting a new civilization replaces the local save. This cannot be undone."),
			UiGlossary.t("Start new run"), start, true)
	else:
		start.call()


func _on_resume_requested() -> void:
	if controller.resume_run():
		refresh()
	else:
		show_toast(UiGlossary.t("No compatible save available.") + " " + controller.notice)


func _on_menu_requested() -> void:
	_confirm(UiGlossary.t("Return to main menu?"),
		UiGlossary.t("Progress is saved at safe boundaries: after each event choice, board confirmation and conflict. Unconfirmed board changes are discarded."),
		UiGlossary.t("Main menu"), show_menu)


func _confirm(title: String, body: String, confirm_text: String, action: Callable, danger: bool = false) -> void:
	for connection: Dictionary in dialog.confirmed.get_connections():
		dialog.confirmed.disconnect(connection.callable)
	dialog.confirmed.connect(action, CONNECT_ONE_SHOT)
	dialog.open(title, body, confirm_text, danger)
