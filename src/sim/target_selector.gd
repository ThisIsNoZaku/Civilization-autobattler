class_name TargetSelector
extends RefCounted


static func side_index(actor: int, selector: String) -> int:
	match selector.to_lower():
		"player": return 0
		"rival": return 1
		"enemy", "opponent", "other", "rival_life", "enemy_ally", "highest_cost_card", "highest_damage_card": return 1 - actor
	return actor


static func lowest(side: Dictionary, field: String) -> String:
	var selected: String = CombatState.DIMENSIONS[0]
	for dimension: String in CombatState.DIMENSIONS:
		if int(side[field].get(dimension, 0)) < int(side[field].get(selected, 0)):
			selected = dimension
	return selected


static func sources(side: Dictionary, selector: String, origin: Dictionary, rng: RandomNumberGenerator, options: Dictionary = {}) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var slot: int = int(origin.get("slot_index", -100))
	for candidate: Dictionary in side["sources"]:
		if not candidate.has("slot_index"):
			continue
		var candidate_slot: int = int(candidate["slot_index"])
		if bool(options.get("exclude_self", false)) and str(candidate["id"]) == str(origin["id"]):
			continue
		if options.has("exclude_instance_id") and str(candidate["id"]) == str(options["exclude_instance_id"]):
			continue
		if options.has("category") and str(candidate["definition"].get("category", "")) != str(options["category"]):
			continue
		if options.has("dimension") and selector in ["highest_cost_card", "highest_damage_card", "tagged_card"] and str(options["dimension"]) not in candidate["definition"].get("dimensions", []):
			continue
		if options.has("dimensions"):
			var matching_dimension: bool = false
			for dimension: Variant in options["dimensions"]:
				if dimension in candidate["definition"].get("dimensions", []):
					matching_dimension = true
			if not matching_dimension:
				continue
		if selector == "adjacent" and absi(candidate_slot - slot) != 1:
			continue
		if selector == "left" and candidate_slot != slot - 1:
			continue
		if selector == "right" and candidate_slot != slot + 1:
			continue
		if selector == "self" and str(candidate["id"]) != str(origin["id"]):
			continue
		if selector in ["all_allies", "random_ally", "self_ally", "enemy_ally"] and not CardRuntime.is_ally(candidate):
			continue
		if selector == "tagged_card" and options.has("tag") and str(options["tag"]) not in candidate["definition"].get("tags", []):
			continue
		result.append(candidate)
	if selector == "random_ally" and not result.is_empty():
		return [result[rng.randi_range(0, result.size() - 1)]]
	if selector in ["highest_cost_card", "highest_damage_card"]:
		result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var a_score: float = _card_score(a, selector)
			var b_score: float = _card_score(b, selector)
			if not is_equal_approx(a_score, b_score):
				return a_score > b_score
			if int(a.get("slot_index", 0)) != int(b.get("slot_index", 0)):
				return int(a.get("slot_index", 0)) < int(b.get("slot_index", 0))
			var a_id: String = str(a["id"])
			var b_id: String = str(b["id"])
			return int(a_id) < int(b_id) if a_id.is_valid_int() and b_id.is_valid_int() else a_id < b_id
		)
	if selector in ["enemy", "opponent", "other", "rival_life", "player", "rival"]:
		result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if int(a["slot_index"]) != int(b["slot_index"]):
				return int(a["slot_index"]) < int(b["slot_index"])
			var a_id: String = str(a["id"])
			var b_id: String = str(b["id"])
			return int(a_id) < int(b_id) if a_id.is_valid_int() and b_id.is_valid_int() else a_id < b_id
		)
	if selector in ["enemy", "opponent", "other", "rival_life", "player", "rival", "self_ally", "enemy_ally", "highest_cost_card", "highest_damage_card", "tagged_card"] and not result.is_empty():
		return [result[0]]
	return result


static func _card_score(source: Dictionary, selector: String) -> float:
	var total: float = 0.0
	for ability: Dictionary in source["abilities"]:
		if selector == "highest_cost_card":
			var costs: Dictionary = ability.get("cost", ability.get("resource_cost", {}))
			for value: Variant in costs.values():
				total += float(value)
		else:
			for effect: Dictionary in ability.get("effects", ability.get("ops", [])):
				if str(effect.get("op", "")) in ["damage_life", "damage"]:
					total += float(effect.get("amount", 0))
	return total
