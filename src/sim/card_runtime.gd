class_name CardRuntime
extends RefCounted


static func create(definition: Dictionary, id: String, level: int) -> Dictionary:
	var abilities: Array = definition.get("abilities", []).duplicate(true)
	if abilities.is_empty() and definition.has("effects"):
		abilities.append({
			"trigger": definition.get("trigger", {"type": "timer", "interval_ticks": definition.get("cooldown_ticks", 10)}),
			"effects": definition["effects"],
		})
	return {
		"id": id, "level": level, "definition": definition, "abilities": abilities,
		"state": {}, "active": true, "loyalty": 3, "suppressed_until": -1,
		"interval_factor": 1.0, "damage_bonus": 0.0,
		"modifier_expiries": [],
	}


static func is_ally(source: Dictionary) -> bool:
	return str(source.get("definition", {}).get("category", "")) == "ally"


static func output_multiplier(source: Dictionary) -> float:
	if not is_ally(source):
		return 1.0
	var loyalty: int = int(source.get("loyalty", 3))
	if loyalty <= 0:
		return 0.0
	if loyalty <= 2:
		return 0.75
	return 1.25 if loyalty >= 5 else 1.0
