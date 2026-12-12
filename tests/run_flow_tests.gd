extends SceneTree

func _initialize() -> void:
	var catalog := ContentCatalog.new()
	if not catalog.load_all():
		printerr("Run flow tests: content did not load: ", catalog.errors)
		quit(1)
		return
	var failures := run(catalog)
	for failure in failures:
		printerr(failure)
	print("Run flow tests: %d failures" % failures.size())
	quit(0 if failures.is_empty() else 1)

static func run(catalog: ContentCatalog) -> Array[String]:
	var failures: Array[String] = []
	var factory := EncounterFactory.new(catalog)
	var encounter := factory.create(0, 0)
	var original_encounter := encounter.duplicate(true)
	encounter.objective = "mutated_for_test"
	_check(factory.create(0, 0) == original_encounter, "Encounter factory returns detached content definitions.", failures)
	var fallback_encounter := EncounterFactory.new(ContentCatalog.new()).create(0, 1)
	_check(fallback_encounter.objective == "dominance" and int(fallback_encounter.duration_ticks) == 900, "Missing encounter definition falls back to 90-second dominance.", failures)
	var directory := "user://tests/run_flow_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var save_path := directory.path_join("run.json")
	var ghosts_path := directory.path_join("ghosts")
	var controller := RunController.new(catalog, save_path, ghosts_path)
	controller.new_run(9223372036854775000, "", "iron_ledger")
	_check(controller.state.civilization.civilization_id == controller.state.run_id and not controller.state.civilization.name.is_empty(), "Civilization has persistent identity and display name.", failures)
	_check(controller.state.civilization.profile_id == "iron_ledger" and controller.state.civilization.name == "Iron Ledger", "New run retains the selected civilization profile.", failures)
	_check(controller.state.civilization.government_id == str(controller.state.civilization.government.id) and controller.state.civilization.to_dict().government_id == controller.state.civilization.government_id, "Civilization government ID stays synchronized and is serialized explicitly.", failures)
	_check(controller.state != null and controller.state.phase == "event", "New run starts in the event phase.", failures)
	_check(controller.state.civilization.owned_cards.size() == 8, "Balanced starter contains eight instances.", failures)
	_check(controller.state.civilization.active_instance_ids.size() == 8, "Starter board uses all eight slots.", failures)
	var represented: Dictionary = {}
	for instance in controller.state.civilization.owned_cards:
		for dimension in catalog.get_card(instance.definition_id).get("dimensions", []):
			represented[dimension] = true
	for dimension in Dimensions.NAMES:
		_check(represented.has(dimension), "Starter represents " + dimension, failures)
		var primary_count := 0
		var has_offense := false
		for instance in controller.state.civilization.owned_cards:
			var definition := catalog.get_card(instance.definition_id)
			if str(definition.get("dimensions", [""])[0]) == dimension:
				primary_count += 1
				has_offense = has_offense or controller._damages_dimension(definition, dimension)
		_check(primary_count == 2 and has_offense, "Starter has two primary %s cards including an offensive option." % dimension, failures)
	var initial_choices: Array = controller.view().choices
	for choice in initial_choices:
		var choice_id := str(choice.get("definition_id", ""))
		if not choice_id.is_empty() and catalog.get_card(choice_id).has("civilization_id"):
			_check(str(catalog.get_card(choice_id).civilization_id) == "iron_ledger", "Event choices must exclude other civilizations' exclusive cards.", failures)
	var other := RunController.new(catalog, directory.path_join("other.json"), directory.path_join("other_ghosts"))
	other.new_run(9223372036854775000, "", "iron_ledger")
	_check(initial_choices == other.view().choices, "Same seed produces the same event draft.", failures)
	var other_profile := catalog.get_civilization("harbor_exchange")
	var harbor_card_id := str(other_profile.exclusive_card_ids[0])
	_check(catalog.card_available_to_civilization(catalog.get_card(harbor_card_id), "harbor_exchange"), "A civilization can recruit its exclusive cards.", failures)
	_check(not catalog.card_available_to_civilization(catalog.get_card(harbor_card_id), "iron_ledger"), "Other civilizations cannot recruit exclusive cards.", failures)
	var favored := RandomNumberGenerator.new()
	favored.seed = 9876
	var neutral := RandomNumberGenerator.new()
	neutral.seed = 9876
	var weighted_candidates: Array[String] = ["classical.legion", "classical.philosophy"]
	var favored_count := 0
	var neutral_count := 0
	for index in range(4000):
		if catalog.choose_card_id(weighted_candidates, "iron_ledger", favored) == "classical.legion":
			favored_count += 1
		if catalog.choose_card_id(weighted_candidates, "", neutral) == "classical.legion":
			neutral_count += 1
	_check(favored_count > neutral_count + 500, "Specialty cards receive a modest, measurable selection-weight boost.", failures)
	var replacement_target := other.state.civilization.owned_cards[0]
	var replacement_id := other.state.civilization.owned_cards[1].definition_id
	var replacement_slot := replacement_target.slot_index
	var owned_count := other.state.civilization.owned_cards.size()
	other.state.pending_event = {"title": "Replacement test", "description": "", "choices": [{"label": "Replace", "description": "", "action": "replace", "target_instance_id": replacement_target.instance_id, "definition_id": replacement_id}]}
	_check(other.choose_event(0) and replacement_target.definition_id == replacement_id and replacement_target.slot_index == replacement_slot and other.state.civilization.owned_cards.size() == owned_count, "Replacement preserves identity, active slot, and owned count.", failures)
	other.state.pending_event = {"title": "Upgrade test", "description": "", "choices": [{"label": "Upgrade", "description": "", "action": "upgrade", "target_instance_id": replacement_target.instance_id}]}
	_check(other.choose_event(0) and replacement_target.level == 2, "Explicit upgrade action increases an existing instance level.", failures)
	other.state.pending_event = {"title": "Grant test", "description": "", "choices": [{"label": "Grant", "description": "", "action": "grant", "definition_id": replacement_id}]}
	_check(other.choose_event(0) and other.state.civilization.owned_cards.size() == owned_count + 1 and other.state.civilization.owned_cards.back().slot_index == -1, "Grant adds a fresh reserve instance without changing the board.", failures)
	var resumed := RunController.new(catalog, save_path, ghosts_path)
	_check(resumed.resume_run(), "Valid run can resume.", failures)
	if resumed.state != null:
		_check(resumed.state.seed_value == controller.state.seed_value, "Int64 seed survives JSON without precision loss.", failures)
		_check(resumed.state.civilization.profile_id == "iron_ledger", "Save/load preserves the chosen civilization.", failures)
		_check(resumed.state.rng_state == controller.state.rng_state, "RNG state survives JSON as a string.", failures)
		_check(resumed.view().choices == initial_choices, "Resume preserves pending randomized choices.", failures)
	_check(not controller.choose_event(-1) and not controller.choose_event(999), "Out-of-bounds event choices are rejected.", failures)
	var ids: Array[int] = controller.state.civilization.active_instance_ids.duplicate()
	var bad_ids: Array[int] = [999999]
	_check(not controller.set_board(bad_ids), "Unknown board instances are rejected.", failures)
	bad_ids = [ids[0], ids[0]]
	_check(not controller.set_board(bad_ids), "Repeated instance IDs are rejected.", failures)
	_check(controller.state.civilization.active_instance_ids == ids, "Invalid boards are transactional.", failures)
	var reduced: Array[int] = ids.duplicate()
	reduced.remove_at(0)
	_check(controller.set_board(reduced), "A smaller board is accepted.", failures)
	_check(controller.state.civilization.find_card(ids[1]).slot_index == 0, "Board order maps deterministically to stable slot indices.", failures)
	_check(controller.set_board(ids), "Removed instance can return to an available slot.", failures)
	var reordered: Array[int] = ids.duplicate()
	reordered.reverse()
	_check(controller.set_board(reordered) and controller.state.civilization.find_card(reordered[0]).slot_index == 0, "Requested board reordering is honored.", failures)
	controller.set_board(ids)
	var id_to_copy := controller.state.civilization.owned_cards[0].definition_id
	var copies: Array[int] = []
	for index in range(3):
		var instance := CardInstance.new(id_to_copy, controller.state.next_instance_id)
		controller.state.next_instance_id += 1
		controller.state.civilization.owned_cards.append(instance)
		copies.append(instance.instance_id)
	_check(not controller.set_board(copies), "Three copies of one definition are rejected.", failures)
	for id in copies:
		controller.state.civilization.owned_cards.erase(controller.state.civilization.find_card(id))
	var conflict_count := 0
	for era in range(4):
		_check(controller.state.era_index == era, "Era sequence advances to %d." % era, failures)
		_check(int(controller.view().active_slots) == [8, 8, 10, 12][era], "Era %d has the correct board limit." % era, failures)
		for event_index in range(4):
			_check(controller.state.phase == "event", "Era %d event %d is available." % [era, event_index], failures)
			var chosen := _first_safe_choice(controller)
			_check(chosen >= 0 and controller.choose_event(chosen), "Era %d event %d resolves." % [era, event_index], failures)
		_check(controller.state.phase == "board", "Four events lead to board preparation.", failures)
		_check(not controller.choose_event(0), "No fifth event can be chosen.", failures)
		if era == 1:
			_check(controller.skip_optional(), "Optional conflict may be skipped.", failures)
			_check(not controller.skip_optional(), "Mandatory clash cannot be skipped.", failures)
		else:
			var optional := controller.start_conflict()
			conflict_count += 1
			_check(not optional.is_empty() and controller.state.phase == "combat", "Optional conflict enters combat.", failures)
			_check(not controller.save_repository.save_run(controller.state), "Partial combat cannot be saved.", failures)
			var boundary := controller.save_repository.load_run()
			_check(boundary != null and boundary.phase == "results", "Synchronous combat commits its completed result atomically.", failures)
			controller.continue_run()
			_check(controller.state.phase == "results", "Combat continues to results.", failures)
			controller.continue_run()
			_check(controller.state.phase == "board" and controller.state.encounter_index == 1, "Optional results lead to mandatory board preparation.", failures)
		var mandatory := controller.start_conflict()
		conflict_count += 1
		_check(not mandatory.is_empty() and controller.state.phase == "combat", "Mandatory era clash starts.", failures)
		_check(not controller.skip_optional(), "Combat cannot be skipped.", failures)
		controller.continue_run()
		_check(controller.state.phase == "results", "Mandatory combat shows results even on a loss.", failures)
		controller.continue_run()
	_check(controller.state.phase == "finished", "Four eras finish the run.", failures)
	_check(controller.state.era_results.size() == 4, "Only the four mandatory era clashes create era results.", failures)
	_check(controller.state.history.size() == 16 + conflict_count + 1, "History records events, battles, and skipped optional conflict.", failures)
	var finished := RunController.new(catalog, save_path, ghosts_path)
	_check(finished.resume_run() and finished.state.phase == "finished", "Finished run resumes safely.", failures)
	var data := controller.state.to_dict()
	_check(data.seed is String and data.rng_state is String, "Serialized RNG and seed are strings.", failures)
	var snapshot := controller._snapshot()
	_check(controller.ghost_repository.valid_snapshot(snapshot), "Run snapshot validates against content and government.", failures)
	var invalid_snapshot := snapshot.duplicate(true)
	invalid_snapshot.active_cards[0].definition_id = "missing_definition"
	_check(not controller.ghost_repository.valid_snapshot(invalid_snapshot), "Unknown ghost card definitions are rejected.", failures)
	invalid_snapshot = snapshot.duplicate(true)
	invalid_snapshot.government_id = "nonexistent_government"
	_check(not controller.ghost_repository.valid_snapshot(invalid_snapshot), "Inconsistent ghost governments are rejected.", failures)
	invalid_snapshot = snapshot.duplicate(true)
	invalid_snapshot.active_cards[0].slot_index = 999
	_check(not controller.ghost_repository.valid_snapshot(invalid_snapshot), "Invalid ghost slot boundaries are rejected.", failures)
	for modifiers in [{"unknown": 1}, {"life": {"military": 101}}, {"resources": {"economic": -1}}, {"statuses": {"arbitrary": 1}}, {"resources": {"diplomatic": NAN}}]:
		invalid_snapshot = snapshot.duplicate(true)
		invalid_snapshot.initial_modifiers = modifiers
		_check(not controller.ghost_repository.valid_snapshot(invalid_snapshot), "Invalid or unbounded ghost modifiers are rejected: " + str(modifiers), failures)
	var rng := RandomNumberGenerator.new()
	rng.seed = 123
	var foreign := snapshot.duplicate(true)
	foreign.ghost_id = "foreign-run:3:0"
	foreign.seed_metadata.run_id = "foreign-run"
	_check(controller.ghost_repository.save_snapshot(foreign), "Valid foreign ghost saves locally.", failures)
	var selected := controller.ghost_repository.select_opponent(3, controller.state.run_id, rng, snapshot)
	_check(not selected.is_empty() and str(selected.get("seed_metadata", {}).get("run_id", "")) != controller.state.run_id, "Opponent selection excludes own run when alternatives exist.", failures)
	var fallback_repository := LocalGhostRepository.new(catalog, directory.path_join("missing/ghosts.json"))
	var original_ghosts: Array[Dictionary] = catalog.ghosts.duplicate(true)
	catalog.ghosts.clear()
	var fallback := fallback_repository.select_opponent(3, controller.state.run_id, rng, snapshot)
	_check(not fallback.is_empty() and not fallback_repository.notice.is_empty() and str(fallback.get("ghost_id", "")) != snapshot.ghost_id, "Unavailable live ghosts use a bundled fixture with a visible fallback notice.", failures)
	if not fallback.is_empty():
		fallback.active_cards[0].level = 999
		var independent := fallback_repository.select_opponent(3, controller.state.run_id, rng, snapshot)
		_check(fallback_repository.valid_snapshot(independent), "Fallback fixtures are independent deep copies.", failures)
	catalog.ghosts.assign(original_ghosts)
	var pristine := data.duplicate(true)
	data.schema_version = 999
	_write_json(save_path, data)
	_check(not finished.resume_run(), "Unsupported save schema is rejected.", failures)
	data = pristine.duplicate(true)
	data.civilization.active_instance_ids[0] = 999999
	_write_json(save_path, data)
	_check(not finished.resume_run(), "Unknown saved active IDs are rejected.", failures)
	data = pristine.duplicate(true)
	data.rng_state = 1.0
	_write_json(save_path, data)
	_check(not finished.resume_run(), "Numeric JSON RNG state is rejected to avoid precision loss.", failures)
	data = pristine.duplicate(true)
	data.era_index = 4
	_write_json(save_path, data)
	_check(not finished.resume_run(), "Out-of-range era is rejected.", failures)
	data = pristine.duplicate(true)
	data.civilization.owned_cards[0].level = 4
	_write_json(save_path, data)
	_check(not finished.resume_run(), "Invalid saved card levels are rejected.", failures)
	data = pristine.duplicate(true)
	data.civilization.government.id = "invalid_government"
	_write_json(save_path, data)
	_check(not finished.resume_run(), "Saved government must match active cards.", failures)
	for legacy in [{"arbitrary": 1}, {"traits": {"militarist": -1}}, {"traits": {"republican": 101}}, {"traits": {"unknown": 1}}, {"traits": "invalid"}]:
		data = pristine.duplicate(true)
		data.civilization.legacy = legacy
		_write_json(save_path, data)
		_check(not finished.resume_run(), "Malformed or unbounded legacy is rejected: " + str(legacy), failures)
	_check(not SaveRepository.valid_legacy({"traits": {"militarist": NAN}}), "NaN legacy trait values are rejected.", failures)
	_check(not SaveRepository._valid_int_string("9223372036854775808"), "Out-of-int64-range seed strings are rejected.", failures)
	var nested := RunController.new(catalog, directory.path_join("nested/deep/run.json"), directory.path_join("nested/ghosts"))
	nested.new_run(123)
	_check(FileAccess.file_exists(nested.save_repository.path), "Save repository creates missing parent directories.", failures)
	var event_save := nested.state.to_dict()
	var future_id := ""
	for definition_id in catalog.cards:
		if int(catalog.get_card(str(definition_id)).get("era", 0)) > 0:
			future_id = str(definition_id)
			break
	if not future_id.is_empty():
		event_save.pending_event.choices = [{"label": "Invalid future card", "description": "", "action": "grant", "definition_id": future_id}]
		_write_json(nested.save_repository.path, event_save)
		_check(not nested.resume_run(), "Pending grant cannot contain a future-era definition.", failures)
	event_save = nested.state.to_dict()
	event_save.civilization.owned_cards[0].level = 3
	event_save.pending_event.choices = [{"label": "Invalid upgrade", "description": "", "action": "upgrade", "target_instance_id": event_save.civilization.owned_cards[0].instance_id}]
	_write_json(nested.save_repository.path, event_save)
	_check(not nested.resume_run(), "Pending upgrade cannot exceed level three.", failures)
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	file.store_string("{not json")
	file.close()
	_check(not finished.resume_run(), "Malformed save JSON is rejected without crashing.", failures)
	_remove_tree(directory)
	return failures

static func _first_safe_choice(controller: RunController) -> int:
	var choices: Array = controller.state.pending_event.get("choices", [])
	for index in range(choices.size()):
		if str(choices[index].get("action", "")) != "replace":
			return index
	return 0 if not choices.is_empty() else -1

static func _check(condition: bool, message: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(message)

static func _write_json(path: String, data: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()

static func _remove_tree(path: String) -> void:
	var directory := DirAccess.open(path)
	if directory == null:
		return
	for name in directory.get_files():
		directory.remove(name)
	for name in directory.get_directories():
		_remove_tree(path.path_join(name))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
