class_name CardView
extends PanelContainer
## Presents a CardViewModel. Emits intent only; never changes ownership or placement.

signal selected(instance_id: int)
signal inspect_requested(instance_id: int)

enum Mode { COMPACT, STANDARD, EXPANDED, COMBAT }

const MIN_SIZES: Dictionary = {
	Mode.COMPACT: Vector2(120, 160), Mode.STANDARD: Vector2(200, 280),
	Mode.EXPANDED: Vector2(280, 400), Mode.COMBAT: Vector2(120, 160)}
const ART_RATIOS: Dictionary = {
	Mode.COMPACT: 2.6, Mode.STANDARD: 2.0, Mode.EXPANDED: 1.6, Mode.COMBAT: 2.6}

@export var mode: Mode = Mode.COMPACT:
	set(value):
		mode = value
		if is_node_ready():
			_refresh()
var model: CardViewModel
var hovered: bool = false
## Drop highlight is transient presentation state owned by the parent slot.
var drop_state: String = ""


func bind(value: CardViewModel) -> void:
	model = value
	hovered = false
	drop_state = ""
	if is_node_ready():
		_refresh()


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	_ignore_child_input(self)
	mouse_entered.connect(func() -> void:
		hovered = true
		queue_redraw())
	mouse_exited.connect(func() -> void:
		hovered = false
		queue_redraw())
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	_refresh()


## Combat state label priority: disabled > suppressed > resource-starved > ready > charging.
static func combat_state_text(state: CardViewModel.CardState) -> String:
	match state:
		CardViewModel.CardState.DISABLED:
			return UiGlossary.t("Disabled")
		CardViewModel.CardState.SUPPRESSED:
			return UiGlossary.t("Suppressed")
		CardViewModel.CardState.RESOURCE_STARVED:
			return UiGlossary.t("Needs resources")
		CardViewModel.CardState.READY:
			return UiGlossary.t("Ready")
		CardViewModel.CardState.CHARGING:
			return UiGlossary.t("Charging")
	return ""


func _refresh() -> void:
	custom_minimum_size = MIN_SIZES[mode]
	if model == null:
		visible = false
		return
	visible = true
	var expanded := mode == Mode.EXPANDED
	var detailed := mode == Mode.STANDARD or expanded
	var accent := UiPalette.dimension_color(model.primary_dimension)
	theme_type_variation = &"SelectedCard" if model.selected else (&"DisabledCard" if not model.enabled else &"CardPanel")
	var box := get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	if box != null and not model.selected:
		box.border_color = accent if model.enabled else UiPalette.RAISED
		box.set_border_width_all(2)
		add_theme_stylebox_override("panel", box)
	else:
		remove_theme_stylebox_override("panel")
	modulate = Color(1, 1, 1, 0.72) if not model.enabled else Color.WHITE

	%DimensionIcon.texture = UiGlossary.icon(model.primary_dimension) if not model.primary_dimension.is_empty() else null
	%DimensionIcon.modulate = accent
	%CardName.text = model.display_name
	%CardName.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if detailed else TextServer.AUTOWRAP_OFF
	%CardName.theme_type_variation = &"CardTitle" if detailed else &""
	%LevelBadge.text = UiGlossary.t("Lv %d") % model.level
	%EraBadge.text = UiGlossary.era_numeral(model.era)
	var meta: PackedStringArray = [UiGlossary.category_name(model.category)]
	for dimension: String in model.dimensions:
		meta.append(UiGlossary.dimension_name(dimension))
	%Category.text = " · ".join(meta)
	%Category.visible = mode != Mode.COMBAT
	for child: Node in %SecondaryIcons.get_children():
		child.queue_free()
	for dimension: String in model.secondary_dimensions():
		var icon := TextureRect.new()
		icon.texture = UiGlossary.icon(dimension)
		icon.modulate = UiPalette.dimension_color(dimension)
		icon.custom_minimum_size = Vector2(16, 16)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		%SecondaryIcons.add_child(icon)

	%Art.ratio = ART_RATIOS[mode]
	%Artwork.texture = _load_art(model.artwork_path)

	_refresh_ability_summary(detailed)
	%RulesText.visible = detailed
	%RulesText.text = model.rules_text
	%TagRow.visible = detailed and not model.tags.is_empty()
	for child: Node in %TagRow.get_children():
		child.queue_free()
	if detailed:
		for tag: String in model.tags:
			var chip := Label.new()
			chip.text = UiGlossary.tag_name(tag)
			chip.theme_type_variation = &"Metadata"
			%TagRow.add_child(chip)
	%TraitRows.visible = expanded and not model.traits.is_empty()
	for child: Node in %TraitRows.get_children():
		child.queue_free()
	if expanded:
		var keys: Array = model.traits.keys()
		keys.sort()
		for trait_id: Variant in keys:
			var row := Label.new()
			row.text = UiGlossary.t("%s %s political trait") % [UiGlossary.trait_name(str(trait_id)), UiFormat.signed(float(model.traits[trait_id]))]
			row.theme_type_variation = &"Metadata"
			%TraitRows.add_child(row)

	var states: PackedStringArray = []
	if model.selected:
		states.append(UiGlossary.t("Selected"))
	if not model.enabled and not model.disabled_reason.is_empty():
		states.append(model.disabled_reason)
	var combat_text := combat_state_text(model.combat_state)
	if not combat_text.is_empty():
		states.append(combat_text)
	if model.enhanced:
		states.append(UiGlossary.t("Enhanced"))
	if not drop_state.is_empty():
		states.append(drop_state)
	%StateLabel.text = " · ".join(states)
	%StateRow.visible = not states.is_empty()

	var plain_rules: PackedStringArray = []
	for ability: AbilityViewModel in model.abilities:
		plain_rules.append(ability.rules_text)
	tooltip_text = "%s (%s, %s)\n%s" % [model.display_name, UiGlossary.t("Level %d") % model.level, UiGlossary.t("Era %s") % UiGlossary.era_numeral(model.era), "\n".join(plain_rules)]
	queue_redraw()


func _refresh_ability_summary(detailed: bool) -> void:
	for child: Node in %AbilitySummary.get_children():
		child.queue_free()
	%AbilitySummary.visible = not detailed and not model.abilities.is_empty()
	if detailed or model.abilities.is_empty():
		return
	var primary: AbilityViewModel = model.primary_ability()
	var trigger := Label.new()
	trigger.text = primary.trigger_text if primary.cost_text == UiGlossary.t("Free") else "%s · %s" % [primary.trigger_text, primary.cost_text]
	trigger.theme_type_variation = &"Metadata"
	trigger.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	trigger.clip_text = true
	%AbilitySummary.add_child(trigger)
	var effect := Label.new()
	effect.text = primary.effect_text.left(1).to_upper() + primary.effect_text.substr(1)
	effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	effect.max_lines_visible = 2
	effect.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	effect.add_theme_font_size_override("font_size", UiPalette.FONT_METADATA)
	%AbilitySummary.add_child(effect)
	if model.abilities.size() > 1:
		var more := Label.new()
		more.text = UiGlossary.t("+%d more abilities") % (model.abilities.size() - 1) if model.abilities.size() > 2 else UiGlossary.t("+1 more ability")
		more.theme_type_variation = &"Badge"
		%AbilitySummary.add_child(more)


## Missing or unloadable artwork falls back to the generic placeholder instead of failing.
static func _load_art(path: String) -> Texture2D:
	for candidate: String in [path, UiGlossary.placeholder_art_path("unknown")]:
		if not candidate.is_empty() and ResourceLoader.exists(candidate):
			var texture := load(candidate) as Texture2D
			if texture != null:
				return texture
	return null


func _gui_input(event: InputEvent) -> void:
	if model == null:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			grab_focus()
			selected.emit(model.instance_id)
			accept_event()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			inspect_requested.emit(model.instance_id)
			accept_event()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.is_action("ui_accept") or event.keycode == KEY_SPACE:
			selected.emit(model.instance_id)
			accept_event()
		elif event.keycode == KEY_I or event.keycode == KEY_MENU:
			inspect_requested.emit(model.instance_id)
			accept_event()


func _draw() -> void:
	if has_focus() or hovered:
		var color := UiPalette.PARCHMENT if has_focus() else Color(UiPalette.PARCHMENT, 0.45)
		draw_rect(Rect2(Vector2(-3, -3), size + Vector2(6, 6)), color, false, 2.0)


func _get_drag_data(at_position: Vector2) -> Variant:
	return make_drag_data(at_position)


## Public so slots can forward drag handling while keeping this card as the drag source.
func make_drag_data(_at_position: Vector2) -> Variant:
	if model == null or not model.movable or mode == Mode.COMBAT or model.instance_id < 0:
		return null
	# The preview may only be set during an active drag; otherwise it would be orphaned.
	if is_inside_tree() and get_viewport().gui_is_dragging():
		var preview := PanelContainer.new()
		preview.theme_type_variation = &"SelectedCard"
		var label := Label.new()
		label.text = model.display_name
		preview.add_child(label)
		set_drag_preview(preview)
	return {"kind": "card_instance", "instance_id": model.instance_id}


static func is_card_payload(data: Variant) -> bool:
	return data is Dictionary and str(data.get("kind", "")) == "card_instance" and data.get("instance_id") is int


static func _ignore_child_input(node: Node) -> void:
	for child: Node in node.get_children():
		if child is Control:
			(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ignore_child_input(child)
