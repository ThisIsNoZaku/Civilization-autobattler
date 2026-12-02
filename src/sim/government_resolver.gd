class_name GovernmentResolver
extends RefCounted
## Integer trait scores; eligible incumbents require a two-point challenger lead.

var _catalog: ContentCatalog


func _init(catalog: ContentCatalog) -> void:
	_catalog = catalog


func resolve(cards: Array, era: int, current_id: String = "council", legacy: Dictionary = {}) -> Dictionary:
	var traits: Dictionary = {}
	for item: Variant in cards:
		if item is Object and item.has_method("to_dict"):
			item = item.to_dict()
		if not item is Dictionary:
			continue
		var instance: Dictionary = item
		var definition: Dictionary = _catalog.get_card(str(instance.get("definition_id", instance.get("id", ""))))
		_add_traits(traits, definition.get("traits", []), 1)
		_add_traits(traits, instance.get("bonus_traits", {}), 1)
	var legacy_traits: Variant = legacy.get("traits", {})
	_add_traits(traits, legacy_traits, 1)
	var scores: Dictionary = {}
	var reasons: Dictionary = {}
	var eligible: Array[Dictionary] = []
	for government: Dictionary in _catalog.governments:
		var id: String = str(government.get("id", ""))
		var failures: Array[String] = []
		if era < int(government.get("min_era", 0)) or era > int(government.get("max_era", 999)):
			failures.append("era")
		var required: Variant = government.get("required_traits", {})
		if required is Array:
			for trait_key: Variant in required:
				if int(traits.get(str(trait_key), 0)) <= 0:
					failures.append("requires:%s" % str(trait_key))
		elif required is Dictionary:
			for trait_key: Variant in _sorted_keys(required):
				if int(traits.get(str(trait_key), 0)) < int(required[trait_key]):
					failures.append("requires:%s" % str(trait_key))
		var score: int = 0
		var weights: Dictionary = government.get("weights", {})
		for trait_key: Variant in _sorted_keys(weights):
			score += int(traits.get(str(trait_key), 0)) * int(weights[trait_key])
		scores[id] = score
		reasons[id] = failures
		if failures.is_empty():
			eligible.append({"id": id, "score": score, "priority": int(government.get("priority", 0))})
	eligible.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["score"] != b["score"]:
			return a["score"] > b["score"]
		if a["priority"] != b["priority"]:
			return a["priority"] > b["priority"]
		return str(a["id"]) < str(b["id"])
	)
	var selected: String = str(eligible[0]["id"]) if not eligible.is_empty() else "council"
	for candidate: Dictionary in eligible:
		if str(candidate["id"]) == current_id:
			if float(eligible[0]["score"]) < float(candidate["score"]) + 2.0:
				selected = current_id
			break
	var incompatibility: float = 0.0
	var compatibility: float = 0.0
	for government: Dictionary in _catalog.governments:
		if str(government.get("id", "")) != selected:
			continue
		var incompatible: Variant = government.get("incompatible_traits", [])
		if incompatible is Array:
			for trait_key: Variant in incompatible:
				incompatibility += float(traits.get(str(trait_key), 0))
		elif incompatible is Dictionary:
			for trait_key: Variant in _sorted_keys(incompatible):
				incompatibility += float(traits.get(str(trait_key), 0)) * float(incompatible[trait_key])
		var weights: Dictionary = government.get("weights", {})
		for trait_key: Variant in _sorted_keys(weights):
			compatibility += maxf(0.0, float(traits.get(str(trait_key), 0)) * float(weights[trait_key]))
	var stability: int = clampi(int(round((compatibility - incompatibility) * 10.0)), 0, 100)
	return {"id": selected, "scores": scores, "traits": traits, "reasons": reasons, "stability": stability}


func _add_traits(destination: Dictionary, source: Variant, multiplier: int) -> void:
	if source is Dictionary:
		for key: Variant in _sorted_keys(source):
			destination[str(key)] = int(destination.get(str(key), 0)) + int(source[key]) * multiplier
	elif source is Array:
		for trait_key: Variant in source:
			if trait_key is Dictionary:
				var id: String = str(trait_key.get("id", trait_key.get("trait", "")))
				destination[id] = int(destination.get(id, 0)) + int(trait_key.get("amount", trait_key.get("value", 1))) * multiplier
			else:
				destination[str(trait_key)] = int(destination.get(str(trait_key), 0)) + multiplier


func _sorted_keys(value: Dictionary) -> Array:
	var keys: Array = value.keys()
	keys.sort()
	return keys
