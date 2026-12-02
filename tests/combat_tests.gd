extends SceneTree


func _initialize() -> void:
	var failures: Array[String] = run(ContentCatalog.new())
	for failure: String in failures:
		printerr(failure)
	print("Combat tests: %d failures" % failures.size())
	quit(0 if failures.is_empty() else 1)


static func run(catalog: ContentCatalog) -> Array[String]:
	var failures: Array[String] = []
	_defaults_and_replay(failures)
	_damage_and_resources(failures)
	_costs_and_conditions(failures)
	_triggers(failures)
	_operations(failures)
	_pressure_and_allies(failures)
	_canonical_conditions_and_selectors(failures)
	_timeout_and_pressure_mapping(failures)
	_cooldowns_free_activation_and_threat(failures)
	_status_expiry_and_limits(failures)
	_government_effect_metadata(failures)
	_objectives(failures)
	_governments(failures)
	_supplied_content(catalog, failures)
	return failures


static func _defaults_and_replay(failures: Array[String]) -> void:
	var catalog: ContentCatalog = ContentCatalog.new()
	var engine: CombatEngine = CombatEngine.new(catalog)
	var snapshot: Dictionary = _snapshot([])
	var first: Dictionary = engine.simulate(snapshot, snapshot, {}, 42)
	_expect(first["winner"] == "draw" and first["elapsed_ticks"] == 900, "Empty combat draws after 900 ticks", failures)
	for dimension: String in CombatState.DIMENSIONS:
		_expect(first["initial_sides"]["player"]["life"][dimension] == 100.0, "Initial life100: " + dimension, failures)
		_expect(first["initial_sides"]["player"]["resources"][dimension] == 10.0, "Initial resources10: " + dimension, failures)
		_expect(first["final_sides"]["player"]["resources"][dimension] == 100.0, "Baseline generation and cap100: " + dimension, failures)
	_expect(first["checkpoints"].size() == 91, "Checkpoints every ten ticks including initial/final", failures)
	engine.initialize(snapshot, snapshot, {}, 42)
	while engine.step():
		pass
	_expect(JSON.stringify(first) == JSON.stringify(engine.result()), "Step and whole-combat replay must match byte-for-byte", failures)
	var copy: Dictionary = engine.result()
	copy["final_sides"]["player"]["life"]["military"] = -1
	_expect(engine.result()["final_sides"]["player"]["life"]["military"] == 100.0, "Result must be detached from simulator state", failures)


static func _damage_and_resources(failures: Array[String]) -> void:
	var catalog: ContentCatalog = _fixture({
		"defense": [_start([_op("shield", 7, "military"), _op("heal_life", 50, "military"), _op("damage_life", 12, "military")])],
		"attack": [_start([_op("damage", 12, "military", "opponent")])],
	})
	var result: Dictionary = CombatEngine.new(catalog).simulate(_snapshot(["defense"]), _snapshot([]), {"duration_ticks": 1}, 1)
	_expect(result["final_sides"]["player"]["life"]["military"] == 95.0, "Damage consumes shields before life; heal clamps maximum", failures)
	catalog = _fixture({"attack": [_start([_op("damage", 12, "military", "opponent", true), _op("gain_resource", 2, "economic", "self", false)])]})
	result = CombatEngine.new(catalog).simulate(_snapshot(["attack"], 3), _snapshot([]), {"duration_ticks": 1}, 2)
	_expect(result["final_sides"]["rival"]["life"]["military"] == 82.0, "Level3 explicitly scalable damage gains50percent", failures)
	_expect(is_equal_approx(result["final_sides"]["player"]["resources"]["economic"], 12.1), "Unscalable resource effect does not scale", failures)
	var input: Dictionary = _snapshot(["attack"])
	var original: String = JSON.stringify(input)
	CombatEngine.new(catalog).simulate(input, input, {"duration_ticks": 10}, 9)
	_expect(JSON.stringify(input) == original, "Combat must not mutate supplied snapshot", failures)
	_expect(EffectExecutor.amount(7, 2, true) == 8000, "Level2 scalable7 floors displayed units to8", failures)
	_expect(EffectExecutor.amount(7, 3, true) == 10000, "Level3 scalable7 floors displayed units to10", failures)
	_expect(EffectExecutor.amount(7, 3, false) == 7000, "Unmarked7 stays7", failures)


static func _costs_and_conditions(failures: Array[String]) -> void:
	var burst: Dictionary = _timer([_op("damage", 10, "military", "opponent")], 1)
	burst["cost"] = {"military": 12}
	var catalog: ContentCatalog = _fixture({"burst": [burst]})
	var engine: CombatEngine = CombatEngine.new(catalog)
	engine.initialize(_snapshot(["burst"]), _snapshot([]), {"duration_ticks": 21}, 4)
	for index: int in range(19):
		engine.step()
	_expect(engine.result()["final_sides"]["rival"]["life"]["military"] == 100.0, "Unaffordable due ability does not fire", failures)
	engine.step()
	_expect(engine.result()["final_sides"]["rival"]["life"]["military"] == 90.0, "Unaffordable due ability retries next tick without cooldown reset", failures)
	var conditional: Dictionary = _start([_op("damage", 9, "cultural", "opponent")])
	conditional["cost"] = {"military": 2}
	conditional["status_cost"] = {"dependency": 2}
	conditional["status_cost_target"] = "enemy"
	var failed: Dictionary = CombatEngine.new(_fixture({"a": [conditional]})).simulate(_snapshot(["a"]), _snapshot([]), {"duration_ticks": 1}, 2)
	_expect(is_equal_approx(failed["final_sides"]["player"]["resources"]["military"], 10.1), "Failed status cost cannot consume resources", failures)
	var apply: Dictionary = {"op": "apply_status", "status": "dependency", "amount": 2, "selector": "opponent"}
	catalog = _fixture({"a": [_start([apply]), conditional]})
	var paid: Dictionary = CombatEngine.new(catalog).simulate(_snapshot(["a"]), _snapshot([]), {"duration_ticks": 1}, 2)
	_expect(paid["final_sides"]["rival"]["life"]["cultural"] == 91.0, "Enemy status costs are payable atomically", failures)
	_expect(paid["final_sides"]["rival"]["statuses"]["dependency"] == 0.0, "Status costs consume enemy counters", failures)
	var all_conditions: Array = [
		{"type": "resource_at_least", "dimension": "military", "amount": 10},
		{"type": "life_above", "dimension": "military", "amount": 99},
		{"type": "trait_count", "trait": "militarist", "amount": 1},
		{"type": "government_is", "government_id": "none"},
		{"type": "adjacent_trait", "trait": "militarist"},
	]
	var conditions_ability: Dictionary = _start([_op("damage", 5, "cultural", "opponent")])
	conditions_ability["conditions"] = all_conditions
	catalog = _fixture({"a": [conditions_ability], "b": []})
	catalog.cards["a"]["traits"] = {"militarist": 1}
	catalog.cards["b"]["traits"] = {"militarist": 1}
	var checked: Dictionary = CombatEngine.new(catalog).simulate(_snapshot(["a", "b"]), _snapshot([]), {"duration_ticks": 1}, 2)
	_expect(checked["final_sides"]["rival"]["life"]["cultural"] == 95.0, "Canonical resource/life/trait/government/adjacency conditions", failures)


static func _triggers(failures: Array[String]) -> void:
	var react: Dictionary = {"trigger": "event_count", "event_tag": "military_activation", "every": 2, "effects": [_op("gain_resource", 3, "cultural")]}
	var threshold: Dictionary = {"trigger": "life_threshold", "dimension": "military", "threshold": 99, "once": true, "effects": [_op("heal_life", 1, "military")]}
	var catalog: ContentCatalog = _fixture({"a": [_timer([_op("damage", 1, "military", "opponent")], 1)], "b": [react, threshold]})
	catalog.cards["a"]["dimensions"] = ["military"]
	var result: Dictionary = CombatEngine.new(catalog).simulate(_snapshot(["a", "b"]), _snapshot(["a"]), {"duration_ticks": 30}, 42)
	_expect(is_equal_approx(result["final_sides"]["player"]["resources"]["cultural"], 16.0), "Event-count reacts to card dimension tags every two events", failures)
	_expect(result["final_sides"]["player"]["life"]["military"] == 98.0, "Once life threshold fires only once", failures)
	var loop: Dictionary = {"trigger": "event_count", "event_tag": "ping", "every": 1, "effects": [{"op": "emit_event", "event_tag": "ping"}]}
	catalog = _fixture({"a": [_start([{"op": "emit_event", "event_tag": "ping"}]), loop], "b": [loop]})
	result = CombatEngine.new(catalog).simulate(_snapshot(["a", "b"]), _snapshot([]), {"duration_ticks": 1}, 42)
	_expect(result["reason"] != "event_limit" and result["events"].size() < 100, "Reactive chains cannot recursively activate themselves", failures)


static func _operations(failures: Array[String]) -> void:
	var catalog: ContentCatalog = _fixture({"ops": [_start([
		_op("drain_resource", 2, "military", "opponent"),
		_op("steal_resource", 3, "economic", "opponent"),
		{"op": "apply_status", "status": "threat", "amount": 3, "selector": "opponent"},
		{"op": "remove_status", "status": "threat", "amount": 1, "selector": "opponent"},
		{"op": "modify_generation", "dimension": "cultural", "amount": 1, "duration": 1},
		{"op": "emit_event", "event_tag": "fixture"},
	]) ]})
	var result: Dictionary = CombatEngine.new(catalog).simulate(_snapshot(["ops"]), _snapshot([]), {"duration_ticks": 10}, 3)
	_expect(is_equal_approx(result["final_sides"]["rival"]["resources"]["military"], 9.0), "drain_resource", failures)
	_expect(is_equal_approx(result["final_sides"]["player"]["resources"]["economic"], 14.0), "steal_resource credits actor", failures)
	_expect(is_equal_approx(result["final_sides"]["rival"]["resources"]["economic"], 8.0), "steal_resource debits target", failures)
	_expect(result["final_sides"]["rival"]["statuses"]["threat"] == 2.0, "apply_status/remove_status", failures)
	_expect(is_equal_approx(result["final_sides"]["player"]["resources"]["cultural"], 11.9), "Temporary modify_generation expires before expiration tick generation", failures)
	var events: Array = result["events"]
	_expect(events.any(func(event: Dictionary) -> bool: return event["tag"] == "fixture"), "emit_event", failures)
	var support: Dictionary = _start([
		{"op": "modify_cooldown", "factor": 0.5, "selector": "right"},
		{"op": "modify_damage", "amount": 50, "selector": "right"},
		{"op": "activate_card", "selector": "right"},
	])
	catalog = _fixture({"support": [support], "attack": [_timer([_op("damage", 10, "military", "opponent")], 2)]})
	result = CombatEngine.new(catalog).simulate(_snapshot(["support", "attack"]), _snapshot([]), {"duration_ticks": 10}, 3)
	_expect(result["final_sides"]["rival"]["life"]["military"] == 70.0, "modify_cooldown/modify_damage/activate_card", failures)
	catalog = _fixture({"suppress": [_start([{"op": "suppress_card", "duration": 2, "selector": "opponent"}])], "attack": [_timer([_op("damage", 10, "military", "opponent")], 1)]})
	result = CombatEngine.new(catalog).simulate(_snapshot(["suppress"]), _snapshot(["attack"]), {"duration_ticks": 20}, 3)
	_expect(result["final_sides"]["player"]["life"]["military"] == 90.0, "Suppression skips activations but cooldown continues", failures)
	catalog = _fixture({"suppress": [_start([{"op": "suppress_card", "duration_ticks": 100, "target": "enemy"}])], "attack": [_timer([_op("damage_life", 10, "military", "enemy")], 8)]})
	result = CombatEngine.new(catalog).simulate(_snapshot(["suppress"]), _snapshot(["attack"]), {"duration_ticks": 100}, 3)
	_expect(result["final_sides"]["player"]["life"]["military"] == 90.0, "Due80 suppressed until100 activates100 without cooldown reset", failures)
	for target: String in ["enemy", "opponent"]:
		catalog = _fixture({"suppress": [_start([{"op": "suppress_card", "duration_ticks": 20, "target": target}])], "attack": [_timer([_op("damage_life", 10, "military", "enemy")], 1)]})
		result = CombatEngine.new(catalog).simulate(_snapshot(["suppress"]), _snapshot(["attack", "attack"]), {"duration_ticks": 10}, 3)
		var enemy_cards: Array = result["final_sides"]["rival"]["active_cards"]
		_expect(enemy_cards[0]["suppressed_until"] == 20 and enemy_cards[1]["suppressed_until"] == -1 and result["final_sides"]["player"]["life"]["military"] == 90.0,
			"Side-selector card operation selects one stable enemy, not wholeboard: " + target, failures)


static func _pressure_and_allies(failures: Array[String]) -> void:
	var operations: Array = []
	for pressure: String in ["threat", "devastation", "dependency", "isolation", "unrest"]:
		operations.append({"op": "apply_status", "status": pressure, "amount": 99})
	var catalog: ContentCatalog = _fixture({"pressure": [_start(operations)]})
	var result: Dictionary = CombatEngine.new(catalog).simulate(_snapshot(["pressure"]), _snapshot([]), {"duration_ticks": 100}, 2)
	_expect(result["final_sides"]["player"]["statuses"]["threat"] == 18.0, "Threat capped20 and decays each50ticks", failures)
	for pressure: String in ["devastation", "dependency", "isolation", "unrest"]:
		_expect(result["final_sides"]["player"]["statuses"][pressure] == 9.0, "Pressure cap10 and100tick decay: " + pressure, failures)
	catalog = _fixture({"ally": [_timer([_op("gain_resource", 4, "economic")], 1)], "support": [_start([{"op": "change_loyalty", "amount": 2, "selector": "right"}])]})
	catalog.cards["ally"]["category"] = "ally"
	catalog.cards["ally"]["upkeep"] = 100
	var snapshot: Dictionary = _snapshot(["support", "ally"])
	result = CombatEngine.new(catalog).simulate(snapshot, _snapshot([]), {"duration_ticks": 10}, 2)
	_expect(is_equal_approx(result["final_sides"]["player"]["resources"]["economic"], 16.0), "Loyalty5 ally output gains25percent", failures)
	snapshot = _snapshot(["ally"])
	result = CombatEngine.new(catalog).simulate(snapshot, _snapshot([]), {"duration_ticks": 300}, 2)
	_expect(result["final_sides"]["player"]["active_cards"][0]["loyalty"] == 0, "Unpaid100tick upkeep decreases loyalty to0", failures)


static func _objectives(failures: Array[String]) -> void:
	var cases: Dictionary = {
		"raid": [_op("steal_resource", 5, "economic", "opponent")],
		"coercion": [{"op": "add_status", "status": "threat", "amount": 8, "target": "self"}, _op("damage_life", 30, "diplomatic", "enemy")],
		"cultural_influence": [_op("damage", 40, "cultural", "opponent")],
		"deterrence": [],
	}
	for kind: String in cases:
		var catalog: ContentCatalog = _fixture({"a": [_start(cases[kind])]})
		var encounter: Dictionary = {"objective": kind, "duration_ticks": 10}
		if kind == "raid":
			encounter["target"] = 5
		var result: Dictionary = CombatEngine.new(catalog).simulate(_snapshot(["a"]), _snapshot([]), encounter, 2)
		_expect(result["winner"] == "player" and result["objective_result"]["success"] and result["reason"] == "objective", "Specialized objective success: " + kind, failures)
	var catalog: ContentCatalog = _fixture({"a": [_start([_op("damage", 100, "military", "opponent")])]})
	var result: Dictionary = CombatEngine.new(catalog).simulate(_snapshot(["a"]), _snapshot(["a"]), {}, 4)
	_expect(result["winner"] in ["player", "rival"] and result["reason"] == "zero_life", "First lethal independent action wins; defeated side cannot execute", failures)
	catalog = _fixture({"a": [_start([_op("damage_life", 100, "military", "both")])]})
	result = CombatEngine.new(catalog).simulate(_snapshot(["a"]), _snapshot([]), {}, 4)
	_expect(result["winner"] == "draw" and result["reason"] == "zero_life", "Both sides zero during one atomic action use total-fraction tie-break", failures)
	catalog = _fixture({"a": [_start([_op("damage_life", 100, "military", "both"), _op("damage_life", 20, "cultural", "enemy")])]})
	result = CombatEngine.new(catalog).simulate(_snapshot(["a"]), _snapshot([]), {}, 4)
	_expect(result["winner"] == "player" and result["reason"] == "zero_life", "Atomic mutualcollapse chooses higher totalfraction before drawing", failures)
	for kind: String in ["raid", "coercion", "cultural_influence", "deterrence"]:
		catalog = _fixture({"a": [_start([_op("damage_life", 100, "military", "enemy")])]})
		var encounter: Dictionary = {"objective": kind, "duration_ticks": 10}
		if kind == "deterrence":
			encounter["target"] = 101
		result = CombatEngine.new(catalog).simulate(_snapshot(["a"]), _snapshot([]), encounter, 4)
		_expect(result["winner"] == "rival" and result["reason"] == "timeout" and not result["objective_result"]["success"] and result["elapsed_ticks"] == 10,
			"Unrelated enemy zero-life cannot bypass specialized objective: " + kind, failures)
	catalog = _fixture({"a": [_start([_op("damage_life", 100, "military", "enemy"), _op("steal_resource", 5, "economic", "enemy")])]})
	result = CombatEngine.new(catalog).simulate(_snapshot(["a"]), _snapshot([]), {"objective": "raid", "target": 5}, 4)
	_expect(result["winner"] == "player" and result["reason"] == "objective" and result["objective_result"]["success"], "Specialized goal satisfied in same action as enemy depletion wins by objective", failures)
	catalog = _fixture({"a": [_start([_op("damage_life", 100, "military", "self"), _op("steal_resource", 5, "economic", "enemy")])]})
	result = CombatEngine.new(catalog).simulate(_snapshot(["a"]), _snapshot([]), {"objective": "raid", "target": 5}, 4)
	_expect(result["winner"] == "rival" and result["reason"] == "zero_life" and not result["objective_result"]["success"], "Player collapse fails specialized objective even when goal completes in same action", failures)


static func _canonical_conditions_and_selectors(failures: Array[String]) -> void:
	var catalog: ContentCatalog = _fixture({
		"attacker": [_timer([_op("damage_life", 10, "military", "enemy")], 1)],
		"ally": [_timer([_op("gain_resource", 3, "economic")], 1)],
		"support": [_start([{"op": "change_loyalty", "amount": 2, "target": "self_ally"}])],
	})
	catalog.cards["ally"]["category"] = "ally"
	catalog.cards["ally"]["tags"] = ["merchant"]
	var ability: Dictionary = _start([_op("damage_life", 7, "diplomatic", "enemy")])
	ability["conditions"] = [
		{"type": "has_tag", "tag": "merchant"},
		{"type": "ally_count_at_least", "amount": 1},
		{"type": "military_strength_greater"},
		{"type": "life_below", "dimension": "military", "amount": 101},
	]
	catalog.cards["support"]["abilities"].append(ability)
	var result: Dictionary = CombatEngine.new(catalog).simulate(_snapshot(["attacker", "support", "ally"]), _snapshot([]), {"duration_ticks": 10}, 9)
	_expect(result["final_sides"]["rival"]["life"]["diplomatic"] == 93.0, "Canonical has_tag,ally_count_at_least,military_strength_greater,life_below", failures)
	_expect(result["final_sides"]["player"]["active_cards"][2]["loyalty"] == 5, "self_ally selector", failures)
	var origin: Dictionary = CardRuntime.create({}, "100", 1)
	var cheap: Dictionary = CardRuntime.create({"abilities": [{"cost": {"military": 1}, "effects": [_op("damage_life", 8, "military")]}]}, "20", 1)
	var expensive: Dictionary = CardRuntime.create({"abilities": [{"cost": {"military": 9}, "effects": [_op("damage_life", 2, "military")]}], "tags": ["army"]}, "10", 1)
	cheap["slot_index"] = 0
	expensive["slot_index"] = 1
	var side: Dictionary = {"sources": [cheap, expensive]}
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	_expect(TargetSelector.sources(side, "highest_cost_card", origin, rng)[0]["id"] == "10", "highest_cost_card selector", failures)
	_expect(TargetSelector.sources(side, "highest_damage_card", origin, rng)[0]["id"] == "20", "highest_damage_card selector", failures)
	_expect(TargetSelector.sources(side, "tagged_card", origin, rng, {"tag": "army"})[0]["id"] == "10", "tagged_card selector", failures)
	_expect(TargetSelector.sources({"sources": [expensive, cheap]}, "enemy", origin, rng)[0]["id"] == "20", "Default enemy card selection sorts by slot before choosing one", failures)


static func _timeout_and_pressure_mapping(failures: Array[String]) -> void:
	var player: Dictionary = _snapshot([])
	var rival: Dictionary = _snapshot([])
	player["initial_modifiers"] = {"life": {"military": 30, "economic": 30, "diplomatic": 30, "cultural": 30}}
	rival["initial_modifiers"] = {"life": {"military": 100, "economic": 100, "diplomatic": 100, "cultural": 1}}
	# All dimensions have fixed100 maxima irrespective of initial modifiers.
	var catalog: ContentCatalog = _fixture({
		"balanced": [_start([_op("damage_life", 70, "military", "enemy"), _op("damage_life", 70, "economic", "enemy"), _op("damage_life", 70, "diplomatic", "enemy"), _op("damage_life", 70, "cultural", "enemy")])],
		"focused": [_start([_op("damage_life", 99, "military", "enemy")])],
	})
	var result: Dictionary = CombatEngine.new(catalog).simulate(_snapshot(["balanced"]), _snapshot(["focused"]), {"duration_ticks": 1}, 5)
	_expect(result["winner"] == "rival", "Timeout compares minimum fraction before total, not average", failures)
	catalog = _fixture({
		"a": [_start([_op("damage_life", 99, "military", "enemy"), _op("damage_life", 50, "economic", "enemy")])],
		"b": [_start([_op("damage_life", 99, "military", "enemy")])],
	})
	result = CombatEngine.new(catalog).simulate(_snapshot(["a"]), _snapshot(["b"]), {"duration_ticks": 1}, 5)
	_expect(result["winner"] == "player", "Equal minimumfractions timeout compares totalfraction", failures)
	catalog = _fixture({"pressure": [_start([{"op": "add_status", "status": "devastation", "amount": 10}, {"op": "add_status", "status": "unrest", "amount": 10}])]})
	result = CombatEngine.new(catalog).simulate(_snapshot(["pressure"]), _snapshot([]), {"duration_ticks": 10}, 5)
	var pools: Dictionary = result["final_sides"]["player"]["resources"]
	_expect(is_equal_approx(pools["military"], 10.7) and is_equal_approx(pools["economic"], 10.7), "Unrest reduces onlyCommand and devastation onlyWealth3percent/stack", failures)
	_expect(is_equal_approx(pools["diplomatic"], 11.0) and is_equal_approx(pools["cultural"], 11.0), "Pressure does not reduceInfluence/Inspiration generation", failures)
	var paid: Dictionary = _start([_op("damage_life", 1, "military", "enemy")])
	paid["cost"] = {"economic": 5, "military": 5}
	catalog = _fixture({"a": [_start([{"op": "add_status", "status": "dependency", "amount": 10}]), paid]})
	result = CombatEngine.new(catalog).simulate(_snapshot(["a"]), _snapshot([]), {"duration_ticks": 1}, 1)
	pools = result["final_sides"]["player"]["resources"]
	_expect(is_equal_approx(pools["economic"], 3.6) and is_equal_approx(pools["military"], 5.1), "Dependency increases onlyWealth cost3percent perstack, costsunscaled", failures)


static func _cooldowns_free_activation_and_threat(failures: Array[String]) -> void:
	var catalog: ContentCatalog = _fixture({
		"support": [_start([{"op": "modify_cooldown", "selector": "right", "amount_ticks": -10}])],
		"attack": [_timer([_op("damage_life", 10, "military", "enemy")], 3)],
	})
	var result: Dictionary = CombatEngine.new(catalog).simulate(_snapshot(["support", "attack"]), _snapshot([]), {"duration_ticks": 50}, 1)
	var attack_ticks: Array[int] = []
	for event: Dictionary in result["events"]:
		if event["tag"] == "damage":
			attack_ticks.append(int(event["tick"]))
	_expect(attack_ticks == [20, 50], "modify_cooldown shifts current due only; later cooldowns retain base30ticks", failures)
	catalog = _fixture({
		"support": [_start([{"op": "activate_card", "selector": "right", "cost_policy": "free"}])],
		"attack": [_timer([_op("damage_life", 10, "military", "enemy")], 8)],
	})
	catalog.cards["attack"]["abilities"][0]["cost"] = {"military": 99}
	result = CombatEngine.new(catalog).simulate(_snapshot(["support", "attack"]), _snapshot([]), {"duration_ticks": 1}, 1)
	_expect(result["final_sides"]["rival"]["life"]["military"] == 90.0, "activate_card explicitfree bypasses unaffordable ability cost", failures)
	_expect(is_equal_approx(result["final_sides"]["player"]["resources"]["military"], 10.1), "Freeactivation cannot consume resourcecost", failures)
	catalog.cards["support"]["abilities"][0]["effects"][0]["cost_policy"] = "pay"
	result = CombatEngine.new(catalog).simulate(_snapshot(["support", "attack"]), _snapshot([]), {"duration_ticks": 1}, 1)
	_expect(result["final_sides"]["rival"]["life"]["military"] == 100.0, "activate_card pay requires normalcosts", failures)
	catalog = _fixture({"a": [_start([{"op": "add_status", "status": "threat", "amount": 20, "target": "enemy"}, _op("damage_life", 10, "military", "enemy")])]})
	result = CombatEngine.new(catalog).simulate(_snapshot(["a"]), _snapshot([]), {"duration_ticks": 1}, 1)
	_expect(result["final_sides"]["rival"]["life"]["military"] == 90.0, "Threat has no implicit damage or damagebonus", failures)
	catalog = _fixture({
		"a": [_start([{"op": "modify_damage", "selector": "right", "amount": 25}])],
		"b": [_timer([_op("damage_life", 8, "military", "enemy")], 1)],
	})
	result = CombatEngine.new(catalog).simulate(_snapshot(["a", "b"]), _snapshot([]), {"duration_ticks": 10}, 1)
	_expect(result["final_sides"]["rival"]["life"]["military"] == 90.0, "modify_damage25 means25percentagepoints, not25times", failures)
	catalog = _fixture({
		"a": [_start([{"op": "activate_card", "selector": "right", "cost_policy": "free"}, {"op": "activate_card", "selector": "right", "cost_policy": "free"}])],
		"b": [_timer([_op("damage_life", 10, "military", "enemy")], 8)],
	})
	result = CombatEngine.new(catalog).simulate(_snapshot(["a", "b"]), _snapshot([]), {"duration_ticks": 1}, 1)
	_expect(result["final_sides"]["rival"]["life"]["military"] == 90.0, "Immediate activation guards samecard oncepertick", failures)


static func _status_expiry_and_limits(failures: Array[String]) -> void:
	var catalog: ContentCatalog = _fixture({"a": [_start([
		{"op": "add_status", "status": "threat", "amount": 18},
		{"op": "add_status", "status": "threat", "amount": 5, "duration_ticks": 10},
	])]})
	var result: Dictionary = CombatEngine.new(catalog).simulate(_snapshot(["a"]), _snapshot([]), {"duration_ticks": 10}, 1)
	_expect(result["final_sides"]["player"]["statuses"]["threat"] == 18.0, "Capped temporary status expires actualadded2, notrequested5", failures)
	catalog.cards["a"]["abilities"][0]["effects"][1]["duration_ticks"] = 60
	result = CombatEngine.new(catalog).simulate(_snapshot(["a"]), _snapshot([]), {"duration_ticks": 60}, 1)
	_expect(result["final_sides"]["player"]["statuses"]["threat"] == 18.0, "Decay reduces outstanding expiry amount, preventingdouble removal", failures)
	catalog = _fixture({"a": [_start([{"op": "modify_generation", "dimension": "military", "amount_per_second": -2, "duration_ticks": 100}])]})
	result = CombatEngine.new(catalog).simulate(_snapshot(["a"]), _snapshot([]), {"duration_ticks": 10}, 1)
	_expect(is_equal_approx(result["final_sides"]["player"]["resources"]["military"], 10.25), "Negative temporary generation modifiers respect0.25persecondfloor", failures)
	var cards: Array[String] = []
	var definitions: Dictionary = {}
	for index: int in range(130):
		var id: String = "card%d" % index
		cards.append(id)
		definitions[id] = [_start([])]
	catalog = _fixture(definitions)
	result = CombatEngine.new(catalog).simulate(_snapshot(cards), _snapshot([]), {"duration_ticks": 1}, 1)
	_expect(result["elapsed_ticks"] == 1 and result["reason"] == "timeout", "Activationcap must not prematurely terminatebattle", failures)
	_expect(result["events"].any(func(event: Dictionary) -> bool: return event["tag"] == "validation_warning"), "Activationcap emits validationwarning", failures)


static func _government_effect_metadata(failures: Array[String]) -> void:
	var catalog: ContentCatalog = _fixture({
		"noble": [_timer([_op("gain_resource", 1, "cultural")], 100)],
		"other": [],
	})
	for id: String in ["noble", "other"]:
		catalog.cards[id]["category"] = "ally"
	catalog.cards["noble"]["tags"] = ["noble"]
	catalog.governments = [{
		"id": "generic", "abilities": [{"id": "allytax", "trigger": "battle_start", "effects": [
			{"op": "gain_resource", "dimension": "military", "amount": 1, "per_ally": true, "per_tag": "noble"},
		]}],
	}]
	var snapshot: Dictionary = _snapshot(["noble", "other"])
	snapshot["government_id"] = "generic"
	var result: Dictionary = CombatEngine.new(catalog).simulate(snapshot, _snapshot([]), {"duration_ticks": 1}, 1)
	_expect(is_equal_approx(result["final_sides"]["player"]["resources"]["military"], 11.1), "Government per_ally/per_tag generic loyalally scaling", failures)
	catalog = _fixture({"institution": [_start([_op("damage_life", 1, "military", "enemy")])]})
	catalog.cards["institution"]["abilities"][0]["cost"] = {"military": 10}
	catalog.governments = [{"id": "generic", "passive_modifiers": [{"stat": "cost", "category": "institution", "multiplier": 0.9}], "abilities": []}]
	snapshot = _snapshot(["institution"])
	snapshot["government_id"] = "generic"
	result = CombatEngine.new(catalog).simulate(snapshot, _snapshot([]), {"duration_ticks": 1}, 1)
	_expect(is_equal_approx(result["final_sides"]["player"]["resources"]["military"], 1.1), "Government generic categorycostmodifier applies10percentdiscount", failures)


static func _governments(failures: Array[String]) -> void:
	var catalog: ContentCatalog = _fixture({"a": []})
	catalog.cards["a"]["traits"] = {"militarist": 2}
	catalog.governments = [
		{"id": "council", "min_era": 0, "max_era": 3, "weights": {}, "priority": 0},
		{"id": "army", "min_era": 0, "max_era": 3, "required_traits": {"militarist": 2}, "weights": {"militarist": 1}, "priority": 1, "incompatible_traits": ["popular"]},
		{"id": "future", "min_era": 2, "max_era": 3, "weights": {"militarist": 99}, "priority": 9},
	]
	var resolver: GovernmentResolver = GovernmentResolver.new(catalog)
	var cards: Array = [{"definition_id": "a", "level": 3}]
	var result: Dictionary = resolver.resolve(cards, 0)
	_expect(result["id"] == "army" and result["traits"]["militarist"] == 2, "Government score uses integer traits, never card level", failures)
	_expect(result["stability"] >= 0 and result["stability"] <= 100, "Government stability range0..100", failures)
	_expect(result["stability"] == 20, "Government stability derives from netcompatible contributions, notconstant100baseline", failures)
	catalog.cards["a"]["traits"] = {"militarist": 1}
	result = resolver.resolve(cards, 0, "army")
	_expect(result["id"] == "council", "Ineligible incumbent switches immediately", failures)
	catalog.governments[1]["required_traits"] = {}
	result = resolver.resolve(cards, 0, "council")
	_expect(result["id"] == "council", "Eligible incumbent retained until challenger leads by2", failures)
	catalog.cards["a"]["traits"] = {"militarist": 2}
	result = resolver.resolve([CardInstance.new("a", 1, 3, 0)], 0)
	_expect(result["id"] == "army", "Government resolver accepts domain CardInstance objects", failures)


static func _supplied_content(catalog: ContentCatalog, failures: Array[String]) -> void:
	if catalog.cards.is_empty():
		return
	var ids: Array = catalog.cards.keys()
	ids.sort()
	for id: String in ids:
		var result: Dictionary = CombatEngine.new(catalog).simulate(_snapshot([id]), _snapshot([]), {"duration_ticks": 200}, 31415)
		_expect(not result["events"].any(func(event: Dictionary) -> bool: return event["tag"] == "unsupported_effect"),
			"Every supplied card uses implemented operations: " + id, failures)
	var layout: Array = ids.slice(0, mini(8, ids.size()))
	for government: Dictionary in catalog.governments:
		var snapshot: Dictionary = _snapshot(layout)
		snapshot["government_id"] = government["id"]
		var engine: CombatEngine = CombatEngine.new(catalog)
		var result: Dictionary = engine.simulate(snapshot, snapshot, {"duration_ticks": 200}, 2718)
		_expect(not result["events"].any(func(event: Dictionary) -> bool: return event["tag"] == "unsupported_effect"),
			"Every supplied government uses implemented operations: " + str(government["id"]), failures)
		_expect(JSON.stringify(result) == JSON.stringify(engine.simulate(snapshot, snapshot, {"duration_ticks": 200}, 2718)),
			"Seeded supplied government replay: " + str(government["id"]), failures)


static func _fixture(definitions: Dictionary) -> ContentCatalog:
	var catalog: ContentCatalog = ContentCatalog.new()
	for id: String in definitions:
		catalog.cards[id] = {"id": id, "name": id, "era": 0, "category": "institution", "dimensions": [], "traits": {}, "tags": [], "abilities": definitions[id]}
	return catalog


static func _snapshot(ids: Array, level: int = 1) -> Dictionary:
	var cards: Array[Dictionary] = []
	for index: int in range(ids.size()):
		cards.append({"definition_id": ids[index], "instance_id": index + 1, "level": level, "slot_index": index})
	return {"schema_version": 1, "content_version": "0.1", "government_id": "none", "active_cards": cards, "initial_modifiers": {}}


static func _start(ops: Array) -> Dictionary:
	return {"id": "test", "trigger": "battle_start", "effects": ops}


static func _timer(ops: Array, interval: float) -> Dictionary:
	return {"id": "test", "trigger": "timer", "cooldown_ticks": int(round(interval * 10)), "effects": ops}


static func _op(op: String, amount: float, dimension: String, selector: String = "self", scalable: bool = false) -> Dictionary:
	return {"op": op, "amount": amount, "dimension": dimension, "selector": selector, "scalable": scalable}


static func _expect(condition: bool, message: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(message)
