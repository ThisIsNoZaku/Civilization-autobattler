class_name GhostSnapshot
extends RefCounted

var ghost_id: String = ""
var era_index: int = 0
var display_name: String = ""
var active_cards: Array[Dictionary] = []
var government_id: String = "council"
var initial_modifiers: Dictionary = {}
var seed_metadata: Dictionary = {}

func to_dict() -> Dictionary:
	return {
		"schema_version": 1, "content_version": "0.1", "ghost_id": ghost_id,
		"era_index": era_index, "display_name": display_name,
		"active_cards": active_cards.duplicate(true), "government_id": government_id,
		"initial_modifiers": initial_modifiers.duplicate(true), "seed_metadata": seed_metadata.duplicate(true)
	}

static func from_dict(data: Dictionary) -> GhostSnapshot:
	var result := GhostSnapshot.new()
	result.ghost_id = str(data.get("ghost_id", ""))
	result.era_index = int(data.get("era_index", 0))
	result.display_name = str(data.get("display_name", "Civilization"))
	for card in data.get("active_cards", []):
		result.active_cards.append(CardInstance.from_dict(card).to_dict())
	result.government_id = str(data.get("government_id", "council"))
	result.initial_modifiers = data.get("initial_modifiers", {}).duplicate(true)
	result.seed_metadata = data.get("seed_metadata", {}).duplicate(true)
	return result
