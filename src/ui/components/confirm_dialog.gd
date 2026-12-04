class_name UiConfirmDialog
extends Control
## Modal confirmation hosted in the overlay layer. Restores focus to the opener when closed.

signal confirmed
signal cancelled

var _return_focus: Control


func open(title: String, body: String, confirm_text: String, danger: bool = false, cancel_text: String = "") -> void:
	%Title.text = title
	%Body.text = body
	%Confirm.text = confirm_text
	%Confirm.theme_type_variation = &"DangerButton" if danger else &"PrimaryButton"
	%Cancel.text = cancel_text if not cancel_text.is_empty() else UiGlossary.t("Cancel")
	_return_focus = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	visible = true
	_focus_cancel.call_deferred()


func close(accepted: bool) -> void:
	if not visible:
		return
	visible = false
	if is_instance_valid(_return_focus) and _return_focus.is_inside_tree() and _return_focus.is_visible_in_tree():
		_return_focus.grab_focus()
	_return_focus = null
	if accepted:
		confirmed.emit()
	else:
		cancelled.emit()


func _ready() -> void:
	visible = false
	%Confirm.pressed.connect(close.bind(true))
	%Cancel.pressed.connect(close.bind(false))


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close(false)
		get_viewport().set_input_as_handled()


func _focus_cancel() -> void:
	if visible and %Cancel.is_inside_tree():
		%Cancel.grab_focus()
