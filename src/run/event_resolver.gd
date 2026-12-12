class_name EventResolver
extends RefCounted

var catalog: ContentCatalog

func _init(content: ContentCatalog) -> void:
	catalog = content

func draw(era: int, civilization: Civilization, rng: RandomNumberGenerator) -> Dictionary:
	var templates: Array[Dictionary] = []
	for template in catalog.events:
		if int(template.get("era", 0)) <= era:
			templates.append(template)
	if templates.is_empty():
		return {}
	var event: Dictionary = templates[rng.randi_range(0, templates.size() - 1)].duplicate(true)
	var choices: Array[Dictionary] = []
	for template in event.get("choices", []):
		var choice: Dictionary = template.duplicate(true)
		var action := str(choice.get("action", "grant"))
		if action == "upgrade":
			var targets: Array[CardInstance] = []
			for card in civilization.owned_cards:
				if card.level < 3 and _matches(catalog.get_card(card.definition_id), choice):
					targets.append(card)
			if not targets.is_empty():
				var target := targets[rng.randi_range(0, targets.size() - 1)]
				choice.target_instance_id = target.instance_id
				choice.label = str(choice.get("label", "Upgrade")) + ": " + str(catalog.get_card(target.definition_id).get("name", target.definition_id))
				choice.description = str(choice.get("description", "")) + " (Level %d → %d)" % [target.level, target.level + 1]
				choices.append(choice)
				continue
			action = "grant"
		var candidates: Array[String] = []
		for id in catalog.cards:
			var definition := catalog.get_card(str(id))
			if int(definition.get("era", 0)) <= era and catalog.card_available_to_civilization(definition, civilization.profile_id) and _matches(definition, choice):
				candidates.append(str(id))
		if candidates.is_empty():
			for id in catalog.cards:
				var definition := catalog.get_card(str(id))
				if int(definition.get("era", 0)) <= era and catalog.card_available_to_civilization(definition, civilization.profile_id):
					candidates.append(str(id))
		candidates.sort()
		if candidates.is_empty():
			continue
		var definition_id := catalog.choose_card_id(candidates, civilization.profile_id, rng)
		choice.action = action
		choice.definition_id = definition_id
		choice.label = str(choice.get("label", "Recruit")) + ": " + str(catalog.get_card(definition_id).get("name", definition_id))
		if action == "replace" and not civilization.owned_cards.is_empty():
			var targets: Array[CardInstance] = []
			for target in civilization.owned_cards:
				var copies := 0
				for active in civilization.active_cards():
					if str(active.definition_id) == definition_id and int(active.instance_id) != target.instance_id:
						copies += 1
				if target.slot_index < 0 or copies < 2:
					targets.append(target)
			if not targets.is_empty():
				var target := targets[rng.randi_range(0, targets.size() - 1)]
				choice.target_instance_id = target.instance_id
				choice.description = str(choice.get("description", "")) + " Replaces " + str(catalog.get_card(target.definition_id).get("name", target.definition_id)) + "."
			else:
				choice.action = "grant"
		else:
			choice.action = "grant"
		choices.append(choice)
	event.choices = choices
	return event

func _matches(card: Dictionary, choice: Dictionary) -> bool:
	var dimensions: Array = choice.get("dimensions", [])
	if not dimensions.is_empty():
		var shares_dimension := false
		for dimension in dimensions:
			if dimension in card.get("dimensions", []):
				shares_dimension = true
		if not shares_dimension:
			return false
	var tags: Array = choice.get("tags", [])
	if not tags.is_empty():
		var shares_tag := false
		for tag in tags:
			if tag in card.get("tags", []) or tag in card.get("traits", []):
				shares_tag = true
		if not shares_tag:
			return false
	return true
