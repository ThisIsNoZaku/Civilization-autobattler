class_name RunController
extends RefCounted

signal changed
signal state_changed

const ACTIVE_SLOTS: Array[int] = [8, 8, 10, 12]
var state: RunState
var catalog: ContentCatalog
var last_combat: Dictionary = {}
var notice: String = ""
## Incremented on every published change so presentation commands can detect stale views.
var revision: int = 0
var save_repository: SaveRepository
var ghost_repository: GhostRepository
var _rng := RandomNumberGenerator.new()

func _init(content: ContentCatalog, save_path: String = "user://run.json", ghost_directory: String = "user://ghosts") -> void:
	catalog = content
	save_repository = SaveRepository.new(catalog, save_path)
	ghost_repository = LocalGhostRepository.new(catalog, ghost_directory.path_join("ghosts.json"))

func new_run(seed: int, civilization_name: String = "", profile_id: String = "") -> void:
	if profile_id.is_empty() and not catalog.civilizations.is_empty():
		profile_id = str(catalog.civilizations[0].get("id", ""))
	var profile := catalog.get_civilization(profile_id)
	if not profile_id.is_empty() and profile.is_empty():
		notice = "Choose a valid civilization before starting a new run."
		_emit_changed()
		return
	_rng.seed = seed
	state = RunState.new()
	state.seed_value = seed
	state.run_id = "%s-%s" % [str(Time.get_unix_time_from_system()).replace(".", ""), str(Time.get_ticks_usec())]
	state.civilization.civilization_id = state.run_id
	state.civilization.profile_id = profile_id
	if not civilization_name.strip_edges().is_empty():
		state.civilization.name = civilization_name.strip_edges().left(40)
	else:
		state.civilization.name = str(profile.get("name", "Your civilization"))
	last_combat = {}
	notice = ""
	var available: Array[String] = []
	for id in catalog.cards:
		var definition := catalog.get_card(str(id))
		if int(definition.get("era", 0)) == 0 and catalog.card_available_to_civilization(definition, profile_id):
			available.append(str(id))
	available.sort()
	var starter: Array[String] = []
	for dimension in Dimensions.NAMES:
		for offensive in [true, false]:
			var candidates: Array[String] = []
			for id in available:
				var definition := catalog.get_card(id)
				var dimensions: Array = definition.get("dimensions", [])
				if not dimensions.is_empty() and str(dimensions[0]) == dimension and _damages_dimension(definition, dimension) == offensive and id not in starter:
					candidates.append(id)
			if not candidates.is_empty():
				starter.append(catalog.choose_card_id(candidates, profile_id, _rng))
	for id in available:
		if starter.size() >= 8:
			break
		if id not in starter and catalog.card_available_to_civilization(catalog.get_card(id), profile_id):
			starter.append(id)
	for id in starter:
		var card := _grant(id)
		card.slot_index = state.civilization.active_instance_ids.size()
		state.civilization.active_instance_ids.append(card.instance_id)
	_recompute_government()
	_draw_event()
	_save()
	_emit_changed()

func resume_run() -> bool:
	var loaded := save_repository.load_run()
	if loaded == null:
		notice = save_repository.error_message
		_emit_changed()
		return false
	state = loaded
	_rng.seed = state.seed_value
	_rng.state = int(state.rng_state)
	last_combat = state.latest_result.duplicate(true)
	notice = "Local run resumed."
	_emit_changed()
	return true

func view() -> Dictionary:
	if state == null:
		return {"phase": "finished", "notice": notice, "choices": [], "owned_cards": [], "active_instance_ids": [], "history": [], "era_results": []}
	var owned: Array[Dictionary] = []
	var choices: Array[Dictionary] = []
	for choice in state.pending_event.get("choices", []):
		choices.append(choice.duplicate(true))
	for card in state.civilization.owned_cards:
		var entry := card.to_dict()
		var definition := catalog.get_card(card.definition_id)
		entry.name = str(definition.get("name", card.definition_id))
		entry.card_name = entry.name
		entry.definition = definition.duplicate(true)
		entry.dimensions = definition.get("dimensions", []).duplicate()
		entry.traits = definition.get("traits", {}).duplicate()
		entry.category = str(definition.get("category", "structure"))
		owned.append(entry)
	var era := _era()
	return {
		"phase": state.phase, "era_index": state.era_index, "encounter_index": state.encounter_index,
		"era_name": str(era.get("name", "Era %d" % (state.era_index + 1))),
		"event_index": state.event_index, "event_title": str(state.pending_event.get("title", "")),
		"event_description": str(state.pending_event.get("description", "")),
		"choices": choices,
		"owned_cards": owned, "active_instance_ids": state.civilization.active_instance_ids.duplicate(),
		"active_slots": ACTIVE_SLOTS[state.era_index], "government": state.civilization.government.duplicate(true),
		"era_results": state.era_results.duplicate(true), "history": state.history.duplicate(true),
		"encounter": _encounter(), "is_optional": state.encounter_index == 0,
		"last_combat": last_combat.duplicate(true), "notice": notice
	}

func choose_event(index: int) -> bool:
	if state == null or state.phase != "event":
		return false
	var choices: Array = state.pending_event.get("choices", [])
	if index < 0 or index >= choices.size():
		return false
	var choice: Dictionary = choices[index]
	var action := str(choice.get("action", ""))
	var card_id := str(choice.get("definition_id", ""))
	if action in ["grant", "replace"] and (catalog.get_card(card_id).is_empty() or int(catalog.get_card(card_id).get("era", 0)) > state.era_index):
		return false
	if action == "upgrade":
		var target := state.civilization.find_card(int(choice.get("target_instance_id", -1)))
		if target == null or target.level >= 3:
			return false
		target.level += 1
	elif action == "replace":
		var target := state.civilization.find_card(int(choice.get("target_instance_id", -1)))
		if target == null or catalog.get_card(card_id).is_empty():
			return false
		var count := 0
		for active in state.civilization.active_cards():
			if active.definition_id == card_id and int(active.instance_id) != target.instance_id:
				count += 1
		if target.slot_index >= 0 and count >= 2:
			return false
		target.definition_id = card_id
		target.level = 1
	elif action == "grant":
		if catalog.get_card(card_id).is_empty():
			return false
		_grant(card_id)
	else:
		return false
	state.history.append({"type": "event", "era_index": state.era_index, "event_index": state.event_index, "choice": str(choice.get("label", ""))})
	state.event_index += 1
	notice = str(choice.get("label", "Choice accepted"))
	if state.event_index >= 4:
		state.pending_event = {}
		state.phase = "board"
	else:
		_draw_event()
	_recompute_government()
	_save()
	_emit_changed()
	return true

func set_board(instance_ids: Array[int]) -> bool:
	if state == null or state.phase not in ["event", "board"]:
		return false
	var problem := _board_problem(instance_ids)
	if not problem.is_empty():
		return _reject(problem)
	for card in state.civilization.owned_cards:
		card.slot_index = instance_ids.find(card.instance_id)
	state.civilization.active_instance_ids.assign(instance_ids)
	_recompute_government()
	notice = "Board saved."
	_save()
	_emit_changed()
	return true

## Validates and resolves a proposed board exactly as set_board would, without committing it.
func preview_board(instance_ids: Array[int]) -> Dictionary:
	if state == null:
		return {"valid": false, "reason": "No run is active.", "government": {}, "revision": revision}
	var problem := _board_problem(instance_ids)
	if state.phase not in ["event", "board"]:
		problem = "The board cannot be changed during this phase."
	var cards: Array[Dictionary] = []
	for id in instance_ids:
		var card := state.civilization.find_card(id)
		if card != null:
			var entry := card.to_dict()
			entry.slot_index = cards.size()
			cards.append(entry)
	var government := GovernmentResolver.new(catalog).resolve(cards, state.era_index, str(state.civilization.government.get("id", "council")), state.civilization.legacy)
	return {"valid": problem.is_empty(), "reason": problem, "government": government, "revision": revision}

func _board_problem(instance_ids: Array[int]) -> String:
	if instance_ids.is_empty() or instance_ids.size() > ACTIVE_SLOTS[state.era_index]:
		return "Choose between one and %d active cards." % ACTIVE_SLOTS[state.era_index]
	var seen: Dictionary = {}
	var definitions: Dictionary = {}
	for id in instance_ids:
		var card := state.civilization.find_card(id)
		if card == null or seen.has(id):
			return "The board contains an unknown or repeated instance."
		seen[id] = true
		definitions[card.definition_id] = int(definitions.get(card.definition_id, 0)) + 1
		if int(definitions[card.definition_id]) > 2:
			return "At most two copies of a card definition may be active."
	return ""

func start_conflict() -> Dictionary:
	if state == null or state.phase != "board":
		return {}
	_recompute_government()
	var snapshot := _snapshot()
	ghost_repository.save_snapshot(snapshot)
	var opponent := ghost_repository.select_opponent(state.era_index, state.run_id, _rng, snapshot)
	notice = ghost_repository.notice
	if opponent.is_empty():
		_reject("No valid bundled opponent is available for this era.")
		return {}
	var combat_seed := int(_rng.randi())
	_save()
	last_combat = CombatEngine.new(catalog).simulate(snapshot, opponent, _encounter(), combat_seed)
	state.latest_result = {
		"winner": last_combat.get("winner", "draw"), "reason": last_combat.get("reason", ""),
		"elapsed_ticks": last_combat.get("elapsed_ticks", 0), "objective_result": last_combat.get("objective_result", {}),
		"era_index": state.era_index, "encounter_index": state.encounter_index,
		"opponent": opponent.get("display_name", "Ghost"), "objective": _encounter().get("objective", "dominance")
	}
	if state.encounter_index == 1:
		state.era_results.append(state.latest_result.duplicate(true))
	var history_entry := state.latest_result.duplicate(true)
	history_entry.type = "conflict"
	state.history.append(history_entry)
	state.phase = "results"
	_save()
	state.phase = "combat"
	_emit_changed()
	return last_combat

func skip_optional() -> bool:
	if state == null or state.phase != "board" or state.encounter_index != 0:
		return false
	state.history.append({"type": "skip_optional", "era_index": state.era_index})
	state.encounter_index = 1
	notice = "Optional conflict skipped. Prepare for the era clash."
	_save()
	_emit_changed()
	return true

func continue_run() -> void:
	if state == null:
		return
	if state.phase == "combat":
		state.phase = "results"
		notice = "Conflict resolved. Every civilization continues, win or lose."
	elif state.phase == "results":
		if state.encounter_index == 0:
			state.encounter_index = 1
			state.phase = "board"
			notice = "Prepare for the mandatory era clash."
		elif state.era_index == 3:
			state.phase = "finished"
			notice = "Your civilization has completed all four eras."
		else:
			state.era_index += 1
			state.encounter_index = 0
			state.event_index = 0
			state.phase = "event"
			_draw_event()
			_recompute_government()
			notice = "A new era begins."
	else:
		return
	_save()
	_emit_changed()

func _grant(definition_id: String) -> CardInstance:
	var card := CardInstance.new(definition_id, state.next_instance_id)
	state.next_instance_id += 1
	state.civilization.owned_cards.append(card)
	return card

func _damages_dimension(definition: Dictionary, dimension: String) -> bool:
	for ability in definition.get("abilities", []):
		for effect in ability.get("ops", ability.get("effects", [])):
			if str(effect.get("op", "")) in ["damage_life", "damage"] and str(effect.get("dimension", "")) == dimension:
				return true
	return false

func _draw_event() -> void:
	state.pending_event = EventResolver.new(catalog).draw(state.era_index, state.civilization, _rng)

func _recompute_government() -> void:
	state.civilization.government = GovernmentResolver.new(catalog).resolve(state.civilization.active_cards(), state.era_index, str(state.civilization.government.get("id", "council")), state.civilization.legacy)

func _snapshot() -> Dictionary:
	var snapshot := GhostSnapshot.new()
	snapshot.ghost_id = "%s:%d:%d" % [state.run_id, state.era_index, state.encounter_index]
	snapshot.era_index = state.era_index
	snapshot.display_name = state.civilization.name
	snapshot.active_cards = state.civilization.active_cards()
	snapshot.government_id = str(state.civilization.government.get("id", "council"))
	snapshot.seed_metadata = {"run_id": state.run_id, "seed": str(state.seed_value), "rng_state": str(_rng.state)}
	return snapshot.to_dict()

func _era() -> Dictionary:
	if state.era_index < catalog.eras.size():
		return catalog.eras[state.era_index]
	return {}

func _encounter() -> Dictionary:
	return EncounterFactory.new(catalog).create(state.era_index, state.encounter_index)

func _save() -> void:
	state.rng_state = str(_rng.state)
	if not save_repository.save_run(state):
		notice = save_repository.error_message

func _reject(message: String) -> bool:
	notice = message
	_emit_changed()
	return false

func _emit_changed() -> void:
	revision += 1
	changed.emit()
	state_changed.emit()
