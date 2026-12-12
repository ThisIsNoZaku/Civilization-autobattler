class_name SaveRepository
extends RefCounted

var path: String
var error_message: String = ""
var catalog: ContentCatalog

func _init(content: ContentCatalog, save_path: String = "user://run.json") -> void:
	catalog = content
	path = save_path

func save_run(run: RunState) -> bool:
	if run.phase == "combat":
		error_message = "Combat is never saved partway through."
		return false
	var data := run.to_dict()
	if not _validate(data):
		return false
	var pending_path := path + ".pending"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var file := FileAccess.open(pending_path, FileAccess.WRITE)
	if file == null:
		error_message = "Unable to write the local save."
		return false
	file.store_string(JSON.stringify(data))
	file.close()
	var error := DirAccess.rename_absolute(ProjectSettings.globalize_path(pending_path), ProjectSettings.globalize_path(path))
	if error != OK:
		error_message = "Unable to finalize the local save."
		return false
	error_message = ""
	return true

func load_run() -> RunState:
	error_message = ""
	if not FileAccess.file_exists(path):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		error_message = "Unable to open the local save."
		return null
	if file.get_length() > 4194304:
		error_message = "The local save is too large."
		return null
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK:
		error_message = "The local save is malformed."
		return null
	var parsed: Variant = parser.data
	if not parsed is Dictionary or not _validate(parsed):
		if error_message.is_empty():
			error_message = "The local save is malformed."
		return null
	var run := RunState.from_dict(parsed)
	var government := GovernmentResolver.new(catalog).resolve(run.civilization.active_cards(), run.era_index, str(run.civilization.government.get("id", "council")), run.civilization.legacy)
	if str(government.get("id", "")) != str(run.civilization.government.get("id", "")):
		error_message = "The saved government does not match its cards."
		return null
	run.civilization.government = government
	return run

func _validate(data: Dictionary) -> bool:
	error_message = "The local save has an unsupported version or invalid run state."
	if data.get("schema_version") != 1 or data.get("content_version") != "0.1":
		return false
	if not _valid_int_string(data.get("seed")):
		return false
	if not _valid_int_string(data.get("rng_state")):
		return false
	if not data.get("run_id") is String or str(data.run_id).is_empty():
		return false
	if data.get("phase") not in ["event", "board", "results", "finished"]:
		return false
	if not _integer_in(data.get("era_index"), 0, 3) or not _integer_in(data.get("encounter_index"), 0, 1) or not _integer_in(data.get("event_index"), 0, 4):
		return false
	if data.phase == "event" and (int(data.event_index) >= 4 or int(data.encounter_index) != 0):
		return false
	if data.phase in ["board", "results", "finished"] and int(data.event_index) != 4:
		return false
	if data.phase == "finished" and (int(data.era_index) != 3 or int(data.encounter_index) != 1):
		return false
	if not data.get("civilization") is Dictionary:
		return false
	var civ: Dictionary = data.civilization
	if not civ.get("civilization_id") is String or str(civ.civilization_id).is_empty() or not civ.get("name") is String:
		return false
	var profile_id: Variant = civ.get("profile_id", "")
	if not profile_id is String or (not str(profile_id).is_empty() and catalog.get_civilization(str(profile_id)).is_empty()):
		return false
	if not civ.get("owned_cards") is Array or not civ.get("active_instance_ids") is Array or not civ.get("government") is Dictionary or not civ.get("legacy") is Dictionary:
		return false
	if not valid_legacy(civ.legacy) or not civ.government.get("id") is String:
		return false
	if not civ.get("government_id") is String or civ.government_id != civ.government.id:
		return false
	var owned: Dictionary = {}
	var max_id: int = 0
	for card in civ.owned_cards:
		if not card is Dictionary or not card.get("definition_id") is String or catalog.get_card(card.definition_id).is_empty():
			return false
		if not catalog.card_available_to_civilization(catalog.get_card(card.definition_id), str(profile_id)):
			return false
		if not _integer_in(card.get("instance_id"), 1, 1000000) or not _integer_in(card.get("level"), 1, 3) or not _integer_in(card.get("slot_index"), -1, 11):
			return false
		if owned.has(int(card.instance_id)) or int(catalog.get_card(card.definition_id).get("era", 0)) > int(data.era_index):
			return false
		owned[int(card.instance_id)] = card
		max_id = maxi(max_id, int(card.instance_id))
	if owned.is_empty() or not _integer_in(data.get("next_instance_id"), max_id + 1, 1000001):
		return false
	var slots: int = [8, 8, 10, 12][int(data.era_index)]
	if civ.active_instance_ids.is_empty() or civ.active_instance_ids.size() > slots:
		return false
	var seen: Dictionary = {}
	var definitions: Dictionary = {}
	var used_slots: Dictionary = {}
	for id in civ.active_instance_ids:
		if not _integer_in(id, 1, 1000000) or not owned.has(int(id)) or seen.has(int(id)):
			return false
		seen[int(id)] = true
		var card: Dictionary = owned[int(id)]
		var slot: int = int(card.slot_index)
		if slot < 0 or slot >= slots or used_slots.has(slot):
			return false
		used_slots[slot] = true
		definitions[card.definition_id] = int(definitions.get(card.definition_id, 0)) + 1
		if int(definitions[card.definition_id]) > 2:
			return false
	for id in owned:
		if not seen.has(id) and int(owned[id].slot_index) != -1:
			return false
	if not data.get("pending_event") is Dictionary or not data.get("latest_result", {}) is Dictionary:
		return false
	if data.phase == "event":
		var event: Dictionary = data.pending_event
		if not event.get("title") is String or not event.get("description") is String or not event.get("choices") is Array or event.choices.is_empty():
			return false
		for choice in event.choices:
			if not choice is Dictionary or not choice.get("label") is String or not choice.get("description") is String or choice.get("action") not in ["grant", "upgrade", "replace"]:
				return false
			if choice.action in ["grant", "replace"] and (not choice.get("definition_id") is String or catalog.get_card(choice.definition_id).is_empty()):
				return false
			if choice.action in ["grant", "replace"] and not catalog.card_available_to_civilization(catalog.get_card(choice.definition_id), str(profile_id)):
				return false
			if choice.action in ["grant", "replace"] and int(catalog.get_card(choice.definition_id).get("era", 0)) > int(data.era_index):
				return false
			if choice.action in ["upgrade", "replace"] and (not _integer_in(choice.get("target_instance_id"), 1, 1000000) or not owned.has(int(choice.target_instance_id))):
				return false
			if choice.action == "upgrade" and int(owned[int(choice.target_instance_id)].level) >= 3:
				return false
	if not data.get("history") is Array or not data.get("era_results") is Array:
		return false
	var completed_eras := int(data.era_index)
	if data.phase == "finished" or (data.phase == "results" and int(data.encounter_index) == 1):
		completed_eras += 1
	if data.era_results.size() != completed_eras:
		return false
	for entry in data.history + data.era_results:
		if not entry is Dictionary:
			return false
	for index in range(data.era_results.size()):
		var result: Dictionary = data.era_results[index]
		if result.get("winner") not in ["player", "rival", "draw"] or not _integer_in(result.get("era_index"), index, index) or not _integer_in(result.get("encounter_index"), 1, 1):
			return false
	if data.phase in ["results", "finished"]:
		var result: Dictionary = data.get("latest_result", {})
		if result.get("winner") not in ["player", "rival", "draw"] or not _integer_in(result.get("era_index"), int(data.era_index), int(data.era_index)) or not _integer_in(result.get("encounter_index"), int(data.encounter_index), int(data.encounter_index)):
			return false
	error_message = ""
	return true

static func _integer_in(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == floor(float(value)) and float(value) >= minimum and float(value) <= maximum

static func _valid_int_string(value: Variant) -> bool:
	return value is String and value.is_valid_int() and str(int(value)) == value

static func valid_legacy(legacy: Dictionary) -> bool:
	var traits: Array[String] = ["republican", "militarist", "commercial", "monarchical", "religious", "confederal", "centralized", "aristocratic", "popular", "scholarly"]
	for key in legacy:
		if key == "traits":
			if not legacy[key] is Dictionary:
				return false
			for trait_name in legacy[key]:
				if trait_name not in traits or not _integer_in(legacy[key][trait_name], 0, 100):
					return false
		elif key in traits:
			if not _integer_in(legacy[key], 0, 100):
				return false
		else:
			return false
	return true

static func valid_modifiers(modifiers: Dictionary) -> bool:
	for key in modifiers:
		if key not in ["life", "resources", "statuses"] or not modifiers[key] is Dictionary:
			return false
		for dimension in modifiers[key]:
			if key == "statuses":
				if dimension not in ["threat", "devastation", "dependency", "isolation", "unrest"]:
					return false
			elif dimension not in Dimensions.NAMES:
				return false
			var amount: Variant = modifiers[key][dimension]
			if not (amount is int or amount is float) or not is_finite(float(amount)) or float(amount) < (1.0 if key == "life" else 0.0) or float(amount) > 100.0:
				return false
	return true
