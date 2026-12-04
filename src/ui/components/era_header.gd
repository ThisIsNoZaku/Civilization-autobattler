class_name EraHeader
extends PanelContainer
## Run context: era, encounter and civilization. Emits intent for the run menu.

signal menu_requested


func set_context(era_index: int, title: String, subtitle: String, detail: String = "") -> void:
	%EraNumeral.text = UiGlossary.era_numeral(era_index)
	%Title.text = title
	%Subtitle.text = subtitle
	%Detail.text = detail
	%Detail.visible = not detail.is_empty()


func _ready() -> void:
	%MenuButton.pressed.connect(func() -> void: menu_requested.emit())
