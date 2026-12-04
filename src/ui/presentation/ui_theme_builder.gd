class_name UiThemeBuilder
extends RefCounted
## Builds the shared base theme. Run tools/build_theme.gd to regenerate base_theme.tres.

const BODY_FONT := "res://assets/ui/fonts/SourceSans3-Variable.ttf"
const HEADING_FONT := "res://assets/ui/fonts/Cinzel-Variable.ttf"


static func build() -> Theme:
	var theme := Theme.new()
	var body := _font(BODY_FONT, 400)
	var strong := _font(BODY_FONT, 600)
	var heading := _font(HEADING_FONT, 600)
	theme.default_font = body
	theme.default_font_size = UiPalette.FONT_BODY

	for type: String in ["Label", "Button", "LineEdit", "RichTextLabel", "CheckBox", "OptionButton", "TooltipLabel"]:
		theme.set_color("font_color", type, UiPalette.TEXT)
	theme.set_color("default_color", "RichTextLabel", UiPalette.TEXT)
	theme.set_font("bold_font", "RichTextLabel", strong)
	theme.set_color("font_placeholder_color", "LineEdit", UiPalette.MUTED)
	theme.set_color("caret_color", "LineEdit", UiPalette.GOLD)
	theme.set_color("selection_color", "LineEdit", Color(UiPalette.GOLD, 0.35))

	var panel := _box(UiPalette.PANEL, UiPalette.RAISED, 1, UiPalette.SPACE_M)
	theme.set_stylebox("panel", "PanelContainer", panel)
	theme.set_stylebox("panel", "Panel", panel)
	theme.set_stylebox("panel", "PopupPanel", panel)
	theme.set_stylebox("panel", "TooltipPanel", _box(UiPalette.RAISED, UiPalette.GOLD, 1, UiPalette.SPACE_S))

	_buttons(theme, "Button", UiPalette.RAISED, UiPalette.TEXT, UiPalette.MUTED)
	theme.set_font("font", "Button", strong)
	_variation(theme, "PrimaryButton", "Button")
	_buttons(theme, "PrimaryButton", UiPalette.GOLD, UiPalette.BACKGROUND, UiPalette.RAISED)
	_variation(theme, "SecondaryButton", "Button")
	_buttons(theme, "SecondaryButton", UiPalette.PANEL, UiPalette.TEXT, UiPalette.MUTED)
	_variation(theme, "DangerButton", "Button")
	_buttons(theme, "DangerButton", UiPalette.dimension_color("military").darkened(0.25), UiPalette.TEXT, UiPalette.MUTED)

	var field := _box(UiPalette.BACKGROUND, UiPalette.RAISED, 1, UiPalette.SPACE_S)
	theme.set_stylebox("normal", "LineEdit", field)
	var field_focus := _box(UiPalette.BACKGROUND, UiPalette.GOLD, 2, UiPalette.SPACE_S)
	theme.set_stylebox("focus", "LineEdit", field_focus)

	theme.set_stylebox("background", "ProgressBar", _box(UiPalette.BACKGROUND, UiPalette.RAISED, 1, 0, 4))
	theme.set_stylebox("fill", "ProgressBar", _box(UiPalette.GOLD, UiPalette.GOLD, 0, 0, 4))
	theme.set_color("font_color", "ProgressBar", UiPalette.TEXT)

	theme.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	var grabber := _box(UiPalette.RAISED, UiPalette.RAISED, 0, 0, 4)
	for bar: String in ["HScrollBar", "VScrollBar"]:
		theme.set_stylebox("scroll", bar, _box(UiPalette.BACKGROUND, UiPalette.BACKGROUND, 0, 2, 4))
		theme.set_stylebox("grabber", bar, grabber)
		theme.set_stylebox("grabber_highlight", bar, _box(UiPalette.MUTED, UiPalette.MUTED, 0, 0, 4))
		theme.set_stylebox("grabber_pressed", bar, _box(UiPalette.GOLD, UiPalette.GOLD, 0, 0, 4))

	for container: String in ["VBoxContainer", "HBoxContainer", "BoxContainer"]:
		theme.set_constant("separation", container, UiPalette.SPACE_S)
	theme.set_constant("h_separation", "GridContainer", UiPalette.SPACE_S)
	theme.set_constant("v_separation", "GridContainer", UiPalette.SPACE_S)
	theme.set_constant("h_separation", "HFlowContainer", UiPalette.SPACE_S)
	theme.set_constant("v_separation", "HFlowContainer", UiPalette.SPACE_S)

	_variation(theme, "CardPanel", "PanelContainer")
	theme.set_stylebox("panel", "CardPanel", _box(UiPalette.PANEL, UiPalette.GOLD.darkened(0.35), 1, UiPalette.SPACE_S))
	_variation(theme, "InsetPanel", "PanelContainer")
	theme.set_stylebox("panel", "InsetPanel", _box(UiPalette.BACKGROUND, UiPalette.RAISED, 1, UiPalette.SPACE_S))
	_variation(theme, "SelectedCard", "PanelContainer")
	var selected := _box(UiPalette.RAISED, UiPalette.GOLD, 3, UiPalette.SPACE_S)
	selected.shadow_color = Color(UiPalette.GOLD, 0.25)
	selected.shadow_size = 6
	theme.set_stylebox("panel", "SelectedCard", selected)
	_variation(theme, "DisabledCard", "PanelContainer")
	theme.set_stylebox("panel", "DisabledCard", _box(UiPalette.BACKGROUND, UiPalette.RAISED, 1, UiPalette.SPACE_S))
	_variation(theme, "DropTarget", "PanelContainer")
	theme.set_stylebox("panel", "DropTarget", _box(UiPalette.PANEL, UiPalette.SUCCESS, 2, UiPalette.SPACE_S))
	_variation(theme, "EmptySlot", "PanelContainer")
	var empty := _box(Color(UiPalette.BACKGROUND, 0.6), UiPalette.RAISED, 1, UiPalette.SPACE_S)
	theme.set_stylebox("panel", "EmptySlot", empty)
	_variation(theme, "OverlayPanel", "PanelContainer")
	var overlay := _box(UiPalette.PANEL, UiPalette.GOLD, 1, UiPalette.SPACE_XL)
	overlay.shadow_color = Color(0, 0, 0, 0.45)
	overlay.shadow_size = 12
	theme.set_stylebox("panel", "OverlayPanel", overlay)

	_label(theme, "Title", heading, UiPalette.FONT_TITLE, UiPalette.PARCHMENT)
	_label(theme, "EraHeading", heading, UiPalette.FONT_ERA, UiPalette.PARCHMENT)
	_label(theme, "Heading", heading, UiPalette.FONT_SECTION, UiPalette.PARCHMENT)
	_label(theme, "SectionHeading", strong, UiPalette.FONT_SECTION, UiPalette.TEXT)
	_label(theme, "CardTitle", strong, UiPalette.FONT_CARD_TITLE, UiPalette.TEXT)
	_label(theme, "Metadata", body, UiPalette.FONT_METADATA, UiPalette.MUTED)
	_label(theme, "Badge", strong, UiPalette.FONT_METADATA, UiPalette.GOLD)
	_label(theme, "WarningLabel", strong, UiPalette.FONT_METADATA, UiPalette.WARNING)
	return theme


static func _font(path: String, weight: int) -> Font:
	var base: FontFile = load(path) as FontFile
	if base == null:
		return null
	var variation := FontVariation.new()
	variation.base_font = base
	var server := TextServerManager.get_primary_interface()
	variation.variation_opentype = {server.name_to_tag("wght"): weight}
	# Tabular figures keep changing life and resource values from jittering.
	variation.opentype_features = {server.name_to_tag("tnum"): 1}
	return variation


static func _box(fill: Color, border: Color, border_width: int, padding: int, radius: int = UiPalette.RADIUS) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(padding)
	box.anti_aliasing = true
	return box


static func _buttons(theme: Theme, type: String, fill: Color, text: Color, disabled_text: Color) -> void:
	var normal := _box(fill, fill.lightened(0.15), 1, UiPalette.SPACE_M)
	normal.content_margin_top = 10
	normal.content_margin_bottom = 10
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = fill.lightened(0.12)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = fill.darkened(0.15)
	pressed.border_color = UiPalette.GOLD
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = fill.darkened(0.45)
	disabled.border_color = UiPalette.RAISED
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = UiPalette.PARCHMENT
	focus.set_border_width_all(2)
	focus.set_corner_radius_all(UiPalette.RADIUS)
	focus.set_expand_margin_all(2)
	theme.set_stylebox("normal", type, normal)
	theme.set_stylebox("hover", type, hover)
	theme.set_stylebox("pressed", type, pressed)
	theme.set_stylebox("hover_pressed", type, pressed)
	theme.set_stylebox("disabled", type, disabled)
	theme.set_stylebox("focus", type, focus)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		theme.set_color(state, type, text)
	theme.set_color("font_disabled_color", type, disabled_text)


static func _variation(theme: Theme, name: String, base: String) -> void:
	theme.set_type_variation(name, base)


static func _label(theme: Theme, name: String, font: Font, size: int, color: Color) -> void:
	_variation(theme, name, "Label")
	theme.set_font("font", name, font)
	theme.set_font_size("font_size", name, size)
	theme.set_color("font_color", name, color)
