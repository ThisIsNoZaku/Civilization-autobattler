class_name ContentValidator
extends RefCounted

const DIMENSIONS := ["military", "economic", "diplomatic", "cultural"]
const OPS := ["damage_life", "heal_life", "gain_resource", "drain_resource", "steal_resource", "add_status", "remove_status", "suppress_card", "modify_cooldown", "modify_generation", "modify_damage", "change_loyalty", "activate_card", "shield"]
const SELECTORS := ["self", "enemy", "self_ally", "enemy_ally", "highest_cost_card", "highest_damage_card", "tagged_card"]
const STATUSES := ["threat", "devastation", "dependency", "isolation", "unrest"]
const CONDITIONS := ["resource_at_least", "life_below", "life_above", "status_at_least", "has_tag", "ally_count_at_least", "government_is", "military_strength_greater"]
const TRIGGERS := ["timer", "battle_start", "event_count", "life_threshold"]


static func validate_card(value: Variant) -> PackedStringArray:
	var errors: PackedStringArray = []
	if not value is Dictionary:
		return PackedStringArray(["card must be an object"])
	_fields(value, ["id", "name", "era", "category", "dimensions", "traits", "tags", "abilities", "rarity"], ["description", "upkeep", "upkeep_dimension", "loyalty", "civilization_id"], errors)
	_id(value.get("id"), errors)
	if value.has("civilization_id"):
		_id(value.get("civilization_id"), errors)
	_text(value.get("name"), "name", errors)
	_era(value.get("era"), "era", errors)
	if value.get("category") not in ContentCatalog.CATEGORIES:
		errors.append("unknown card category")
	if value.get("rarity") not in ["common", "uncommon", "rare"]:
		errors.append("unknown card rarity")
	_strings(value.get("dimensions"), "dimensions", DIMENSIONS, errors, false)
	_mapping(value.get("traits"), "traits", ContentCatalog.TRAITS, errors, 1)
	_strings(value.get("tags"), "tags", ContentCatalog.TAGS, errors)
	if value.get("category") == "ally":
		if not _integer(value.get("upkeep"), 0):
			errors.append("ally upkeep must be a nonnegative integer")
		if value.get("upkeep_dimension", "diplomatic") not in DIMENSIONS:
			errors.append("unknown upkeep dimension")
	elif value.has("upkeep"):
		errors.append("only allies may have upkeep")
	if value.has("loyalty") and (not _integer(value["loyalty"], 0) or value["loyalty"] > 5):
		errors.append("loyalty must be an integer from zero to five")
	_abilities(value.get("abilities"), errors)
	return errors


static func validate_civilization(value: Variant, cards: Dictionary) -> PackedStringArray:
	var errors: PackedStringArray = []
	if not value is Dictionary:
		return PackedStringArray(["civilization must be an object"])
	_fields(value, ["id", "name", "description", "specialties", "exclusive_card_ids"], [], errors)
	_id(value.get("id"), errors)
	_text(value.get("name"), "name", errors)
	_text(value.get("description"), "description", errors)
	_strings(value.get("specialties"), "specialties", DIMENSIONS, errors, false)
	if value.get("specialties") is Array and value.specialties.size() != 2:
		errors.append("civilization must have exactly two specialties")
	var card_ids: Variant = value.get("exclusive_card_ids")
	if not card_ids is Array or card_ids.size() != 8:
		errors.append("civilization must have exactly eight exclusive cards")
		return errors
	var seen: Dictionary = {}
	var era_counts := [0, 0, 0, 0]
	for card_id: Variant in card_ids:
		if not card_id is String or seen.has(card_id):
			errors.append("exclusive_card_ids must contain unique card IDs")
			continue
		seen[card_id] = true
		var card: Dictionary = cards.get(card_id, {})
		if card.is_empty():
			errors.append("unknown exclusive card '%s'" % str(card_id))
			continue
		if str(card.get("civilization_id", "")) != str(value.get("id", "")):
			errors.append("exclusive card '%s' has a different civilization owner" % card_id)
		var era: int = int(card.get("era", -1))
		if era < 0 or era >= era_counts.size():
			errors.append("exclusive card '%s' has an invalid era" % card_id)
			continue
		era_counts[era] += 1
		var matches_specialty := false
		var specialties: Array = value.get("specialties", []) if value.get("specialties", []) is Array else []
		for dimension in card.get("dimensions", []):
			if dimension in specialties:
				matches_specialty = true
		if not matches_specialty:
			errors.append("exclusive card '%s' does not match a civilization specialty" % card_id)
	if era_counts != [2, 2, 2, 2]:
		errors.append("civilization must have two exclusive cards in each era")
	return errors


static func validate_government(value: Variant) -> PackedStringArray:
	var errors: PackedStringArray = []
	if not value is Dictionary:
		return PackedStringArray(["government must be an object"])
	_fields(value, ["id", "name", "min_era", "max_era", "required_traits", "weights", "priority", "abilities", "incompatible_traits"], ["description", "passive_modifiers"], errors)
	_id(value.get("id"), errors)
	_text(value.get("name"), "name", errors)
	_era(value.get("min_era"), "min_era", errors)
	_era(value.get("max_era"), "max_era", errors)
	if _integer(value.get("min_era"), 0) and _integer(value.get("max_era"), 0) and value["min_era"] > value["max_era"]:
		errors.append("government era range is inverted")
	_mapping(value.get("required_traits"), "required_traits", ContentCatalog.TRAITS, errors, 1)
	_mapping(value.get("weights"), "weights", ContentCatalog.TRAITS, errors, 0)
	_strings(value.get("incompatible_traits"), "incompatible_traits", ContentCatalog.TRAITS, errors)
	if not _integer(value.get("priority"), 0):
		errors.append("priority must be a nonnegative integer")
	_abilities(value.get("abilities"), errors)
	if value.has("passive_modifiers"):
		if not value["passive_modifiers"] is Array:
			errors.append("passive_modifiers must be an array")
		else:
			for modifier: Variant in value["passive_modifiers"]:
				if not modifier is Dictionary:
					errors.append("passive modifier must be an object")
					continue
				_fields(modifier, ["stat", "multiplier"], ["category", "tag", "dimension"], errors)
				if modifier.get("stat") != "cost" or not _positive(modifier.get("multiplier")):
					errors.append("invalid passive cost modifier")
				if modifier.has("category") and modifier["category"] not in ContentCatalog.CATEGORIES:
					errors.append("unknown passive modifier category")
				if modifier.has("tag") and modifier["tag"] not in ContentCatalog.TAGS:
					errors.append("unknown passive modifier tag")
				if modifier.has("dimension") and modifier["dimension"] not in DIMENSIONS:
					errors.append("unknown passive modifier dimension")
	return errors


static func validate_event(value: Variant) -> PackedStringArray:
	var errors: PackedStringArray = []
	if not value is Dictionary:
		return PackedStringArray(["event must be an object"])
	_fields(value, ["id", "title", "description", "choices"], [], errors)
	for field in ["id", "title", "description"]:
		_text(value.get(field), field, errors)
	if not value.get("choices") is Array or value.get("choices", []).size() < 2:
		errors.append("event needs at least two choices")
		return errors
	for choice: Variant in value["choices"]:
		if not choice is Dictionary:
			errors.append("choice must be an object")
			continue
		_fields(choice, ["label", "description", "action"], ["dimensions", "tags"], errors)
		_text(choice.get("label"), "choice.label", errors)
		_text(choice.get("description"), "choice.description", errors)
		if choice.get("action") not in ["grant", "upgrade", "replace"]:
			errors.append("unknown event choice action")
		if choice.has("dimensions"):
			_strings(choice["dimensions"], "choice.dimensions", DIMENSIONS, errors)
		if choice.has("tags"):
			_strings(choice["tags"], "choice.tags", ContentCatalog.TAGS, errors)
	return errors


static func validate_ghost(value: Variant, cards: Dictionary = {}, governments: Array[Dictionary] = []) -> PackedStringArray:
	var errors: PackedStringArray = []
	if not value is Dictionary:
		return PackedStringArray(["ghost must be an object"])
	_fields(value, ["schema_version", "content_version", "ghost_id", "era_index", "display_name", "active_cards", "government_id", "initial_modifiers", "seed_metadata"], [], errors)
	if value.get("schema_version") != 1:
		errors.append("unsupported ghost schema_version")
	if value.get("content_version") != ContentCatalog.CONTENT_VERSION:
		errors.append("unsupported ghost content_version")
	_text(value.get("ghost_id"), "ghost_id", errors)
	_text(value.get("display_name"), "display_name", errors)
	_era(value.get("era_index"), "era_index", errors)
	var era: int = int(value.get("era_index", 0)) if _integer(value.get("era_index"), 0) and value.get("era_index", 0) <= 3 else 0
	for field in ["initial_modifiers", "seed_metadata"]:
		if not value.get(field) is Dictionary:
			errors.append("%s must be an object" % field)
	var known_government := governments.is_empty()
	for government in governments:
		if government.get("id") == value.get("government_id"):
			known_government = true
			if era < government.get("min_era", 0) or era > government.get("max_era", 3):
				errors.append("ghost government unavailable in era")
	if not known_government:
		errors.append("unknown government_id")
	if not value.get("active_cards") is Array or value.get("active_cards", []).is_empty():
		errors.append("active_cards must be a nonempty array")
		return errors
	if value["active_cards"].size() > ContentCatalog.CAPACITIES[era]:
		errors.append("ghost exceeds active capacity")
	var instances: Dictionary = {}
	var slots: Dictionary = {}
	var copies: Dictionary = {}
	for item: Variant in value["active_cards"]:
		if not item is Dictionary:
			errors.append("active card must be an object")
			continue
		_fields(item, ["definition_id", "instance_id", "level", "slot_index"], [], errors)
		_text(item.get("definition_id"), "definition_id", errors)
		if not _integer(item.get("instance_id"), 1):
			errors.append("instance_id must be a positive integer")
		if not _integer(item.get("level"), 1) or item.get("level", 0) > 3:
			errors.append("level must be an integer from one to three")
		if not _integer(item.get("slot_index"), 0) or item.get("slot_index", 0) >= ContentCatalog.CAPACITIES[era]:
			errors.append("invalid slot_index")
		if instances.has(item.get("instance_id")):
			errors.append("duplicate instance_id")
		if slots.has(item.get("slot_index")):
			errors.append("duplicate slot_index")
		instances[item.get("instance_id")] = true
		slots[item.get("slot_index")] = true
		var definition_id: String = str(item.get("definition_id", ""))
		copies[definition_id] = int(copies.get(definition_id, 0)) + 1
		if copies[definition_id] > 2:
			errors.append("ghost exceeds two copies of a definition")
		if not cards.is_empty():
			if not cards.has(definition_id):
				errors.append("unknown card definition_id")
			elif cards[definition_id]["era"] > era:
				errors.append("ghost includes a later-era card")
	return errors


static func validate_ability(value: Variant) -> PackedStringArray:
	var errors: PackedStringArray = []
	if not value is Dictionary:
		return PackedStringArray(["ability must be an object"])
	_fields(value, ["id", "trigger", "cost", "effects"], ["cooldown_ticks", "conditions", "status_cost", "status_cost_target", "event_tag", "every", "dimension", "threshold", "once"], errors)
	_id(value.get("id"), errors)
	var trigger: Variant = value.get("trigger")
	if trigger not in TRIGGERS:
		errors.append("unknown trigger")
	elif trigger == "timer" and not _integer(value.get("cooldown_ticks"), 10):
		errors.append("timer cooldown_ticks must be an integer of at least ten")
	elif trigger == "event_count":
		_text(value.get("event_tag"), "event_tag", errors)
		if value.get("event_tag") not in ContentCatalog.EVENT_TAGS:
			errors.append("unknown event tag")
		if not _integer(value.get("every"), 1):
			errors.append("event_count.every must be a positive integer")
	elif trigger == "life_threshold":
		if value.get("dimension") not in DIMENSIONS:
			errors.append("unknown threshold dimension")
		if not _number(value.get("threshold")) or value.get("threshold", -1) < 0 or value.get("threshold", 101) > 100:
			errors.append("threshold must be between zero and one hundred")
		if not value.get("once") is bool:
			errors.append("life_threshold.once must be boolean")
	_mapping(value.get("cost"), "cost", DIMENSIONS, errors, 0)
	_optional_costs(value, errors)
	_conditions(value.get("conditions", []), errors)
	if not value.get("effects") is Array or value.get("effects", []).is_empty():
		errors.append("effects must be a nonempty array")
	else:
		for effect: Variant in value["effects"]:
			_validate_effect(effect, errors)
	return errors


static func _validate_effect(value: Variant, errors: PackedStringArray) -> void:
	if not value is Dictionary:
		errors.append("effect must be an object")
		return
	_fields(value, ["op", "target", "scalable"], ["dimension", "dimensions", "amount", "status", "conditions", "status_cost", "status_cost_target", "duration_ticks", "factor", "amount_ticks", "tag", "selector", "exclude_self", "bonus", "per_ally", "per_tag", "cost_policy", "category"], errors)
	var op: Variant = value.get("op")
	if op not in OPS:
		errors.append("unknown operation")
	if value.get("target") not in SELECTORS:
		errors.append("unknown target selector")
	if value.has("selector") and value["selector"] not in SELECTORS:
		errors.append("unknown selector")
	if not value.get("scalable") is bool:
		errors.append("effect.scalable must be boolean")
	if value.has("tag") and value["tag"] not in ContentCatalog.TAGS:
		errors.append("unknown effect tag")
	if value.has("dimensions"):
		_strings(value["dimensions"], "effect.dimensions", DIMENSIONS, errors, false)
	if value.has("category") and value["category"] not in ContentCatalog.CATEGORIES:
		errors.append("unknown effect category")
	if value.has("per_ally") and not value["per_ally"] is bool:
		errors.append("per_ally must be boolean")
	if value.has("per_tag") and value["per_tag"] not in ContentCatalog.TAGS:
		errors.append("unknown per_tag")
	if value.has("cost_policy") and value["cost_policy"] not in ["free", "pay"]:
		errors.append("unknown activation cost_policy")
	if value.has("duration_ticks") and not _integer(value["duration_ticks"], 1):
		errors.append("duration_ticks must be a positive integer")
	if value.has("exclude_self") and not value["exclude_self"] is bool:
		errors.append("exclude_self must be boolean")
	if op in ["damage_life", "heal_life", "shield", "gain_resource", "drain_resource", "steal_resource", "modify_generation"]:
		var dimensions := DIMENSIONS.duplicate()
		if op == "gain_resource":
			dimensions.append("lowest")
		if value.get("dimension") not in dimensions:
			errors.append("unknown effect dimension")
	if op in ["damage_life", "heal_life", "shield", "gain_resource", "drain_resource", "steal_resource", "add_status", "remove_status"]:
		if not _number(value.get("amount")) or value.get("amount", -1) < 0:
			errors.append("effect amount must be a nonnegative number")
	if op in ["add_status", "remove_status"] and value.get("status") not in STATUSES:
		errors.append("unknown effect status")
	if op == "modify_cooldown":
		if not value.has("factor") and not value.has("amount_ticks"):
			errors.append("modify_cooldown needs factor or amount_ticks")
		if value.has("factor") and not _positive(value["factor"]):
			errors.append("cooldown factor must be positive")
		if value.has("amount_ticks") and not _signed_integer(value["amount_ticks"]):
			errors.append("cooldown amount_ticks must be an integer")
	if op in ["modify_generation", "modify_damage", "change_loyalty"] and not _number(value.get("amount")):
		errors.append("modifier amount must be numeric")
	if op == "change_loyalty" and not _signed_integer(value.get("amount")):
		errors.append("loyalty change must be an integer")
	if op == "suppress_card" and not _integer(value.get("duration_ticks"), 1):
		errors.append("suppression requires duration_ticks")
	_optional_costs(value, errors)
	_conditions(value.get("conditions", []), errors)


static func _conditions(value: Variant, errors: PackedStringArray) -> void:
	if not value is Array:
		errors.append("conditions must be an AND-array")
		return
	for condition: Variant in value:
		if not condition is Dictionary:
			errors.append("condition must be an object")
			continue
		_fields(condition, ["type"], ["target", "dimension", "status", "tag", "amount", "government_id"], errors)
		var kind: Variant = condition.get("type")
		if kind not in CONDITIONS:
			errors.append("unknown condition")
		if condition.has("target") and condition["target"] not in SELECTORS:
			errors.append("unknown condition target")
		if kind in ["resource_at_least", "life_below", "life_above"] and condition.get("dimension") not in DIMENSIONS:
			errors.append("unknown condition dimension")
		if kind in ["resource_at_least", "life_below", "life_above", "status_at_least", "ally_count_at_least"]:
			if not _number(condition.get("amount")) or condition.get("amount", -1) < 0:
				errors.append("condition amount must be nonnegative")
		if kind == "status_at_least" and condition.get("status") not in STATUSES:
			errors.append("unknown condition status")
		if kind == "has_tag" and condition.get("tag") not in ContentCatalog.TAGS:
			errors.append("unknown condition tag")
		if kind == "government_is":
			_text(condition.get("government_id"), "government_id", errors)


static func _optional_costs(value: Dictionary, errors: PackedStringArray) -> void:
	if value.has("status_cost"):
		_mapping(value["status_cost"], "status_cost", STATUSES, errors, 1)
	if value.has("status_cost_target") and value["status_cost_target"] not in ["self", "enemy"]:
		errors.append("status_cost_target must be self or enemy")


static func _abilities(value: Variant, errors: PackedStringArray) -> void:
	if not value is Array or value.is_empty():
		errors.append("abilities must be a nonempty array")
		return
	var ids: Dictionary = {}
	for ability: Variant in value:
		errors.append_array(validate_ability(ability))
		if ability is Dictionary:
			if ids.has(ability.get("id")):
				errors.append("duplicate ability id")
			ids[ability.get("id")] = true


static func _fields(value: Dictionary, required: Array, optional: Array, errors: PackedStringArray) -> void:
	for key in required:
		if not value.has(key):
			errors.append("missing required field '%s'" % key)
	for key: Variant in value:
		if key not in required and key not in optional:
			errors.append("unknown field '%s'" % str(key))


static func _mapping(value: Variant, field: String, allowed: Array, errors: PackedStringArray, minimum: int) -> void:
	if not value is Dictionary:
		errors.append("%s must be an object" % field)
		return
	for key: Variant in value:
		if key not in allowed or not _integer(value[key], minimum):
			errors.append("%s requires known keys and integers >= %d" % [field, minimum])


static func _strings(value: Variant, field: String, allowed: Array, errors: PackedStringArray, allow_empty: bool = true) -> void:
	if not value is Array:
		errors.append("%s must be an array" % field)
		return
	if not allow_empty and value.is_empty():
		errors.append("%s must not be empty" % field)
	var seen: Dictionary = {}
	for item: Variant in value:
		if not item is String or item not in allowed:
			errors.append("%s has unknown value '%s'" % [field, str(item)])
		if seen.has(item):
			errors.append("%s contains duplicates" % field)
		seen[item] = true


static func _id(value: Variant, errors: PackedStringArray) -> void:
	_text(value, "id", errors)
	if value is String:
		for index in range(value.length()):
			if value[index] not in "abcdefghijklmnopqrstuvwxyz0123456789_.":
				errors.append("id must be lowercase dotted snake_case")
				break


static func _text(value: Variant, field: String, errors: PackedStringArray) -> void:
	if not value is String or value.strip_edges().is_empty():
		errors.append("%s must be a nonempty string" % field)


static func _era(value: Variant, field: String, errors: PackedStringArray) -> void:
	if not _integer(value, 0) or value > 3:
		errors.append("%s must be an integer from zero to three" % field)


static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


static func _integer(value: Variant, minimum: int) -> bool:
	return _signed_integer(value) and float(value) >= minimum


static func _signed_integer(value: Variant) -> bool:
	return _number(value) and float(value) == floor(float(value))


static func _positive(value: Variant) -> bool:
	return _number(value) and float(value) > 0
