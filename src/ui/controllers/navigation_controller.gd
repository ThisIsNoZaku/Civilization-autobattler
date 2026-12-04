class_name NavigationController
extends Node
## Maps run phases to screen scenes and owns the single active screen in the host.
## Screens follow the contract: setup(controller, refresh) and optionally
## refresh_from_controller() (rebind in place) and apply_layout_mode(mode).

signal screen_changed(screen: Control)

const MENU := "menu"
const SCREEN_PATHS: Dictionary = {
	MENU: "res://scenes/screens/main_menu.tscn",
	"event": "res://scenes/screens/draft.tscn",
	"board": "res://scenes/screens/board.tscn",
	"combat": "res://scenes/screens/combat.tscn",
	"results": "res://scenes/screens/results.tscn",
	"finished": "res://scenes/screens/results.tscn",
}

@export var host: Control
var current: Control
var current_path: String = ""


static func screen_path(phase: String) -> String:
	return str(SCREEN_PATHS.get(phase, SCREEN_PATHS["event"]))


## Shows the screen for `phase`. Reuses the current screen when it maps to the same scene
## and supports in-place rebinding, so local presentation state such as selection survives.
func show_phase(phase: String, controller: RunController, refresh: Callable, layout_mode: int) -> Control:
	var path := screen_path(phase)
	if current != null and path == current_path and current.has_method("refresh_from_controller"):
		current.call("refresh_from_controller")
		return current
	clear()
	current = (load(path) as PackedScene).instantiate() as Control
	current_path = path
	host.add_child(current)
	if current.has_method("setup"):
		current.call("setup", controller, refresh)
	if current.has_method("apply_layout_mode"):
		current.call("apply_layout_mode", layout_mode)
	screen_changed.emit(current)
	return current


func clear() -> void:
	if current != null:
		host.remove_child(current)
		current.queue_free()
	current = null
	current_path = ""


func apply_layout_mode(mode: int) -> void:
	if current != null and current.has_method("apply_layout_mode"):
		current.call("apply_layout_mode", mode)
