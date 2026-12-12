class_name ContentCatalog
extends RefCounted

const CONTENT_VERSION := "0.1"
const DIMENSIONS := ["military", "economic", "diplomatic", "cultural"]
const ERA_NAMES := ["Classical", "Medieval", "Renaissance", "Modern"]
const CAPACITIES := [8, 8, 10, 12]
const TRAITS := ["republican", "militarist", "commercial", "monarchical", "religious", "confederal", "centralized", "aristocratic", "popular", "scholarly"]
const CATEGORIES := ["territory", "technology", "value", "institution", "ally"]
const EVENT_TAGS := ["military_activation", "economic_activation", "diplomatic_activation", "cultural_activation", "army", "trade", "religious", "war", "raid", "coercion", "deterrence", "damage", "heal", "activation", "technology"]
const TAGS := [
	"agriculture", "ally", "architecture", "army", "art", "cavalry", "citizen",
	"civic", "coercion", "commerce", "conditional", "defense", "dependency",
	"deterrence", "devastation", "diplomacy", "education", "faith", "festival",
	"generation", "healing", "industry", "infrastructure", "isolation", "law",
	"leadership", "naval", "noble", "offensive", "philosophy", "production",
	"raid", "religious", "resource", "ritual", "science", "siege", "threat",
	"trade", "unrest", "upkeep", "war",
]

var cards: Dictionary = {}
var civilizations: Array[Dictionary] = []
var governments: Array[Dictionary] = []
var events: Array[Dictionary] = []
var ghosts: Array[Dictionary] = []
var errors: PackedStringArray = []
var eras: Array[Dictionary] = []


func get_card(id: String) -> Dictionary:
	return cards.get(id, {})


func get_civilization(id: String) -> Dictionary:
	for civilization in civilizations:
		if str(civilization.get("id", "")) == id:
			return civilization
	return {}


func card_available_to_civilization(card: Dictionary, civilization_id: String) -> bool:
	var owner := str(card.get("civilization_id", ""))
	return owner.is_empty() or owner == civilization_id


func choose_card_id(candidates: Array[String], civilization_id: String, rng: RandomNumberGenerator) -> String:
	if candidates.is_empty():
		return ""
	var specialties: Array = get_civilization(civilization_id).get("specialties", [])
	var total_weight := 0
	for id in candidates:
		var definition := get_card(id)
		var favored := false
		for dimension in definition.get("dimensions", []):
			if dimension in specialties:
				favored = true
				break
		total_weight += 2 if favored else 1
	var roll := rng.randi_range(1, total_weight)
	for id in candidates:
		var definition := get_card(id)
		var favored := false
		for dimension in definition.get("dimensions", []):
			if dimension in specialties:
				favored = true
				break
		roll -= 2 if favored else 1
		if roll <= 0:
			return id
	return candidates.back()


func load_all() -> bool:
	cards.clear()
	civilizations.clear()
	governments.clear()
	events.clear()
	ghosts.clear()
	errors.clear()
	eras.clear()
	for era_index in range(ERA_NAMES.size()):
		eras.append({
			"id": ERA_NAMES[era_index].to_lower(),
			"name": ERA_NAMES[era_index],
			"active_slots": CAPACITIES[era_index],
			"optional_encounter": {
				"id": "%s_optional" % ERA_NAMES[era_index].to_lower(),
				"name": ["Border Raid", "Trade Ultimatum", "Armed Deterrence", "Cultural Mission"][era_index],
				"description": [
					"Steal at least 20 total economic resources before time expires.",
					"Build 8 own threat and reduce enemy diplomatic life to 70 or less.",
					"Survive 60 seconds with at least 50 military life.",
					"Deal at least 40 total cultural damage before time expires.",
				][era_index],
				"objective": ["raid", "coercion", "deterrence", "cultural_influence"][era_index],
				"target": [20, 8, 50, 40][era_index],
				"duration_ticks": 600,
			},
			"mandatory_encounter": {
				"id": "%s_dominance" % ERA_NAMES[era_index].to_lower(),
				"name": "%s Dominance" % ERA_NAMES[era_index],
				"description": "Break any enemy life dimension, or win the lowest-life-fraction comparison after 90 seconds.",
				"objective": "dominance",
				"target": 0,
				"duration_ticks": 900,
			},
		})
	for path in _json_paths("res://data/cards"):
		var parsed: Variant = _read_json(path)
		if not parsed is Array:
			errors.append("%s: expected an array of card definitions" % path)
			continue
		for definition: Variant in parsed:
			var issues := ContentValidator.validate_card(definition)
			_append_errors(path, issues)
			if not issues.is_empty():
				continue
			var id: String = definition["id"]
			if cards.has(id):
				errors.append("%s: duplicate card id '%s'" % [path, id])
			else:
				cards[id] = definition
	_load_civilizations()
	_load_definitions("res://data/governments.json", "government", governments)
	_load_definitions("res://data/events.json", "event", events)
	for path in _json_paths("res://data/ghosts"):
		var parsed: Variant = _read_json(path)
		if not parsed is Array:
			errors.append("%s: expected an array of ghost snapshots" % path)
			continue
		for definition: Variant in parsed:
			var issues := ContentValidator.validate_ghost(definition, cards, governments)
			_append_errors(path, issues)
			if issues.is_empty():
				ghosts.append(definition)
	_check_unique(governments, "government")
	_check_unique(civilizations, "civilization")
	_check_unique(events, "event")
	_check_unique(ghosts, "ghost", "ghost_id")
	for definition: Dictionary in cards.values():
		_freeze(definition)
	for definitions in [civilizations, governments, events, ghosts]:
		for definition: Dictionary in definitions:
			_freeze(definition)
	return errors.is_empty()


func _load_civilizations() -> void:
	var parsed: Variant = _read_json("res://data/civilizations.json")
	if not parsed is Array:
		errors.append("res://data/civilizations.json: expected an array")
		return
	for definition: Variant in parsed:
		var issues := ContentValidator.validate_civilization(definition, cards)
		_append_errors("res://data/civilizations.json", issues)
		if issues.is_empty():
			civilizations.append(definition)
	if civilizations.size() != 6:
		errors.append("res://data/civilizations.json: expected all six specialty pairs")
	var pairs: Dictionary = {}
	for civilization in civilizations:
		var specialties: Array = civilization.get("specialties", []).duplicate()
		specialties.sort()
		var pair := "%s+%s" % [specialties[0], specialties[1]]
		if pairs.has(pair):
			errors.append("res://data/civilizations.json: duplicate specialty pair '%s'" % pair)
		pairs[pair] = true
	var referenced: Dictionary = {}
	for civilization in civilizations:
		for id in civilization.get("exclusive_card_ids", []):
			referenced[str(id)] = true
	for id: String in cards:
		var owner := str(cards[id].get("civilization_id", ""))
		if not owner.is_empty() and (get_civilization(owner).is_empty() or not referenced.has(id)):
			errors.append("card '%s' has an unknown or unreferenced civilization owner" % id)


func _load_definitions(path: String, kind: String, target: Array[Dictionary]) -> void:
	var parsed: Variant = _read_json(path)
	if not parsed is Array:
		errors.append("%s: expected an array" % path)
		return
	for definition: Variant in parsed:
		var issues: PackedStringArray
		if kind == "government":
			issues = ContentValidator.validate_government(definition)
		else:
			issues = ContentValidator.validate_event(definition)
		_append_errors(path, issues)
		if issues.is_empty():
			target.append(definition)


func _read_json(path: String) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		errors.append("%s: could not open file" % path)
		return null
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		errors.append("%s:%d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return null
	return json.data


func _json_paths(path: String) -> PackedStringArray:
	var result: PackedStringArray = []
	var directory := DirAccess.open(path)
	if directory == null:
		errors.append("%s: directory not found" % path)
		return result
	for filename in directory.get_files():
		if filename.ends_with(".json"):
			result.append(path.path_join(filename))
	result.sort()
	return result


func _append_errors(path: String, issues: PackedStringArray) -> void:
	for issue in issues:
		errors.append("%s: %s" % [path, issue])


func _check_unique(definitions: Array[Dictionary], kind: String, key: String = "id") -> void:
	var seen: Dictionary = {}
	for definition in definitions:
		if seen.has(definition[key]):
			errors.append("duplicate %s id '%s'" % [kind, definition[key]])
		seen[definition[key]] = true


func _freeze(value: Variant) -> void:
	if value is Dictionary:
		for nested: Variant in value.values():
			_freeze(nested)
		value.make_read_only()
	elif value is Array:
		for nested: Variant in value:
			_freeze(nested)
		value.make_read_only()
