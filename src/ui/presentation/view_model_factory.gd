class_name ViewModelFactory
extends RefCounted
## Converts authoritative run state and content definitions into read-only presentation snapshots.
## Never mutates the run and never re-implements simulation or government rules.

const BASELINE_GENERATION: float = 1.0
const RESOURCE_CAP: float = 100.0

var catalog: ContentCatalog


func _init(content: ContentCatalog) -> void:
	catalog = content


func card(instance: Dictionary, slot_index: int = -1, movable: bool = false) -> CardViewModel:
	var definition_id := str(instance.get("definition_id", ""))
	var model := offer(definition_id, int(instance.get("level", 1)))
	model.instance_id = int(instance.get("instance_id", -1))
	model.slot_index = slot_index
	model.movable = movable
	return model


## Builds a card that is not yet owned (draft offer or event reward).
func offer(definition_id: String, level: int = 1) -> CardViewModel:
	var definition := catalog.get_card(definition_id)
	var model := CardViewModel.new()
	model.definition_id = definition_id
	model.level = clampi(level, 1, 3)
	if definition.is_empty():
		model.display_name = UiGlossary.t("Unknown card (%s)") % definition_id
		model.enabled = false
		model.disabled_reason = UiGlossary.t("This card is missing from the content catalog.")
		model.artwork_path = UiGlossary.placeholder_art_path("unknown")
		return model
	model.display_name = str(definition.get("name", definition_id))
	model.era = int(definition.get("era", 0))
	model.category = str(definition.get("category", ""))
	model.dimensions = PackedStringArray(definition.get("dimensions", []))
	model.primary_dimension = model.dimensions[0] if not model.dimensions.is_empty() else ""
	model.tags = PackedStringArray(definition.get("tags", []))
	var traits: Variant = definition.get("traits", {})
	if traits is Dictionary:
		model.traits = traits.duplicate()
	var artwork := str(definition.get("artwork", ""))
	model.artwork_path = artwork if not artwork.is_empty() and ResourceLoader.exists(artwork) else UiGlossary.placeholder_art_path(model.category)
	var rules: PackedStringArray = []
	for ability: Dictionary in definition.get("abilities", []):
		var ability_model := ability_view(ability, model.level)
		model.abilities.append(ability_model)
		rules.append(UiFormat.escape_bbcode(ability_model.rules_text))
	model.rules_text = "\n".join(rules)
	return model


func ability_view(ability: Dictionary, level: int = 1) -> AbilityViewModel:
	var model := AbilityViewModel.new()
	model.ability_id = str(ability.get("id", ""))
	model.trigger_text = UiFormat.trigger_text(ability)
	model.cooldown_ticks = -1 if UiFormat.is_passive(ability) else int(ability.get("cooldown_ticks", 10))
	model.cost_text = UiFormat.cost_text(ability.get("cost", {}), ability.get("status_cost", {}), str(ability.get("status_cost_target", "self")))
	model.effect_text = UiFormat.ability_text(ability, level)
	model.rules_text = UiFormat.ability_rules(ability, level)
	return model


## `active_ids` is the proposed arrangement; pass the committed one when nothing is pending.
func board(controller: RunController, active_ids: Array[int], selection: int = -1) -> BoardViewModel:
	var model := BoardViewModel.new()
	var view: Dictionary = controller.view()
	var state := controller.state
	model.revision = controller.revision
	model.notice = str(view.get("notice", ""))
	model.selection = selection
	if state == null:
		return model
	model.civilization_name = state.civilization.name
	model.era_index = state.era_index
	model.era_name = UiGlossary.era_name(state.era_index)
	model.encounter_index = state.encounter_index
	var encounter: Dictionary = view.get("encounter", {})
	model.encounter_name = str(encounter.get("name", ""))
	model.encounter_description = str(encounter.get("description", ""))
	model.is_optional = bool(view.get("is_optional", false))
	model.capacity = int(view.get("active_slots", RunController.ACTIVE_SLOTS[state.era_index]))
	var movable: bool = state.phase in ["event", "board"]
	var active_instances: Array[Dictionary] = []
	for slot: int in range(model.capacity):
		var card_model: CardViewModel = null
		if slot < active_ids.size():
			var instance := state.civilization.find_card(active_ids[slot])
			if instance != null:
				var entry := instance.to_dict()
				entry.slot_index = slot
				active_instances.append(entry)
				card_model = card(entry, slot, movable)
				card_model.selected = card_model.instance_id == selection
		model.active_slots.append(card_model)
	for instance: CardInstance in state.civilization.owned_cards:
		if instance.instance_id in active_ids:
			continue
		var reserve := card(instance.to_dict(), -1, movable)
		reserve.selected = reserve.instance_id == selection
		model.reserve_cards.append(reserve)
	var preview: Dictionary = controller.preview_board(active_ids)
	model.valid = bool(preview.get("valid", false))
	model.invalid_reason = str(preview.get("reason", ""))
	model.government = government(preview.get("government", state.civilization.government), active_instances)
	model.dimensions = board_dimensions(active_instances)
	if state.phase == "board":
		model.available_actions = PackedStringArray(["confirm_board", "start_conflict"])
		if model.is_optional:
			model.available_actions.append("skip_optional")
	return model


func government(resolved: Dictionary, active_cards: Array[Dictionary]) -> GovernmentViewModel:
	var model := GovernmentViewModel.new()
	model.id = str(resolved.get("id", "council"))
	var definition := government_definition(model.id)
	model.name = str(definition.get("name", model.id.replace("_", " ").capitalize()))
	model.emblem_path = UiGlossary.icon_path("government")
	for ability: Dictionary in definition.get("abilities", []):
		model.ability_texts.append(UiFormat.ability_rules(ability))
	if model.ability_texts.is_empty() and definition.has("description"):
		model.ability_texts.append(str(definition["description"]))
	var traits: Dictionary = resolved.get("traits", {})
	for trait_id: String in ContentCatalog.TRAITS:
		if int(traits.get(trait_id, 0)) != 0:
			model.trait_scores[trait_id] = int(traits[trait_id])
	var required: Variant = definition.get("required_traits", {})
	if required is Dictionary:
		model.trait_thresholds = required.duplicate()
	var relevant: Dictionary = {}
	for key: Variant in definition.get("weights", {}).keys():
		relevant[str(key)] = true
	for key: Variant in model.trait_thresholds.keys():
		relevant[str(key)] = true
	for instance: Dictionary in active_cards:
		var card_traits: Variant = catalog.get_card(str(instance.get("definition_id", ""))).get("traits", {})
		if card_traits is Dictionary:
			for key: Variant in card_traits.keys():
				if relevant.has(str(key)):
					model.contributing_card_ids.append(int(instance.get("instance_id", -1)))
					model.contributing_card_names.append(str(catalog.get_card(str(instance.get("definition_id", ""))).get("name", "")))
					break
	if resolved.has("stability"):
		model.stability_score = int(resolved["stability"])
	if model.trait_thresholds.is_empty():
		model.eligibility_explanation = UiGlossary.t("Default government; no political requirements.")
	else:
		var parts: PackedStringArray = []
		for key: Variant in _sorted_keys(model.trait_thresholds):
			parts.append("%s %d/%d" % [UiGlossary.trait_name(str(key)), int(traits.get(str(key), 0)), int(model.trait_thresholds[key])])
		model.eligibility_explanation = UiGlossary.t("Requires %s.") % ", ".join(parts)
	var reasons: Dictionary = resolved.get("reasons", {})
	var scores: Dictionary = resolved.get("scores", {})
	for candidate: Dictionary in catalog.governments:
		var candidate_id := str(candidate.get("id", ""))
		if candidate_id == model.id or not reasons.has(candidate_id) or not (reasons[candidate_id] as Array).is_empty():
			continue
		model.potential_transitions.append({"id": candidate_id, "name": str(candidate.get("name", candidate_id)), "score": int(scores.get(candidate_id, 0))})
	model.potential_transitions.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.score > b.score if a.score != b.score else str(a.id) < str(b.id))
	return model


func event_choices(controller: RunController) -> Array[EventChoiceViewModel]:
	var result: Array[EventChoiceViewModel] = []
	if controller.state == null:
		return result
	var choices: Array = controller.state.pending_event.get("choices", [])
	for index: int in range(choices.size()):
		var choice: Dictionary = choices[index]
		var model := EventChoiceViewModel.new()
		model.index = index
		model.title = str(choice.get("label", UiGlossary.t("Choose")))
		model.description = str(choice.get("description", ""))
		var action := str(choice.get("action", ""))
		var target: CardInstance = controller.state.civilization.find_card(int(choice.get("target_instance_id", -1)))
		match action:
			"grant":
				model.cards.append(offer(str(choice.get("definition_id", ""))))
				model.effects.append(UiGlossary.t("Adds the card to your reserve; government is unchanged until it is placed on the board."))
			"upgrade":
				if target != null:
					var upgraded := card({"definition_id": target.definition_id, "instance_id": target.instance_id, "level": target.level + 1}, target.slot_index)
					model.cards.append(upgraded)
					model.effects.append(UiGlossary.t("Upgrades %s from level %d to %d.") % [upgraded.display_name, target.level, mini(3, target.level + 1)])
			"replace":
				model.cards.append(offer(str(choice.get("definition_id", ""))))
				if target != null:
					var replaced := card(target.to_dict(), target.slot_index)
					model.effects.append(UiGlossary.t("Replaces %s (level %d) in place; the new card starts at level 1.") % [replaced.display_name, target.level])
					if target.slot_index >= 0:
						model.effects.append(UiGlossary.t("The replaced card is active, so your government may change."))
		for card_model: CardViewModel in model.cards:
			if not card_model.enabled:
				model.available = false
				model.unavailable_reason = card_model.disabled_reason
		result.append(model)
	return result


## Board-mode dimension summaries: next-clash capacity and only unconditional, permanent generation.
func board_dimensions(active_cards: Array[Dictionary]) -> Array[DimensionViewModel]:
	var static_generation: Dictionary = {}
	for instance: Dictionary in active_cards:
		var definition := catalog.get_card(str(instance.get("definition_id", "")))
		for ability: Dictionary in definition.get("abilities", []):
			if str(ability.get("trigger", "")) != "battle_start" or not (ability.get("conditions", []) as Array).is_empty():
				continue
			for effect: Dictionary in ability.get("effects", []):
				if str(effect.get("op", "")) == "modify_generation" and str(effect.get("target", "")) == "self" \
						and not effect.has("duration_ticks") and (effect.get("conditions", []) as Array).is_empty():
					var dimension := str(effect.get("dimension", ""))
					static_generation[dimension] = float(static_generation.get(dimension, 0.0)) + UiFormat.effect_amount(effect, int(instance.get("level", 1)))
	var result: Array[DimensionViewModel] = []
	for dimension: String in UiGlossary.DIMENSIONS:
		var model := DimensionViewModel.new()
		model.dimension_id = dimension
		model.life_max = float(CombatEngine.DEFAULT_LIFE.get(dimension, 100))
		model.life_current = model.life_max
		model.resource_current = float(CombatEngine.DEFAULT_RESOURCES.get(dimension, 10))
		model.resource_cap = RESOURCE_CAP
		model.baseline_generation = BASELINE_GENERATION
		model.known_static_generation = float(static_generation.get(dimension, 0.0))
		model.explanation = UiGlossary.t("Each clash starts at %s %s and %s %s; %s regenerates %s before card effects.") % [
			UiFormat.number(model.life_max), UiGlossary.life_name(dimension),
			UiFormat.number(model.resource_current), UiGlossary.resource_name(dimension),
			UiGlossary.resource_name(dimension), UiFormat.rate(model.generation())]
		result.append(model)
	return result


## Projects one side of a recorded combat result. `sides` is a checkpoint or final `sides` dictionary.
func combat_side(result: Dictionary, sides: Dictionary, side_id: String, tick: int) -> CombatViewModel:
	var model := CombatViewModel.new()
	var initial: Dictionary = result.get("initial_sides", {}).get(side_id, {})
	var snapshot: Dictionary = sides.get(side_id, initial)
	model.side_id = side_id
	model.name = str(snapshot.get("display_name", initial.get("display_name", side_id.capitalize())))
	var government_id := str(snapshot.get("government_id", initial.get("government_id", "council")))
	model.government_name = str(government_definition(government_id).get("name", government_id.replace("_", " ").capitalize()))
	model.current_tick = tick
	var maxima: Dictionary = initial.get("life", {})
	var life: Dictionary = snapshot.get("life", maxima)
	var resources: Dictionary = snapshot.get("resources", {})
	var shields: Dictionary = snapshot.get("shields", {})
	for dimension: String in UiGlossary.DIMENSIONS:
		var dimension_model := DimensionViewModel.new()
		dimension_model.dimension_id = dimension
		dimension_model.life_max = float(maxima.get(dimension, CombatEngine.DEFAULT_LIFE.get(dimension, 100)))
		dimension_model.life_current = float(life.get(dimension, dimension_model.life_max))
		dimension_model.resource_current = float(resources.get(dimension, 0.0))
		dimension_model.resource_cap = RESOURCE_CAP
		dimension_model.shield = float(shields.get(dimension, 0.0))
		model.dimensions.append(dimension_model)
	var statuses: Dictionary = snapshot.get("statuses", {})
	for status: Variant in _sorted_keys(statuses):
		if float(statuses[status]) > 0.0:
			model.statuses[str(status)] = float(statuses[status])
	return model


func government_definition(government_id: String) -> Dictionary:
	for definition: Dictionary in catalog.governments:
		if str(definition.get("id", "")) == government_id:
			return definition
	return {}


func _sorted_keys(value: Dictionary) -> Array:
	var keys: Array = value.keys()
	keys.sort()
	return keys
