class_name CombatEngine
extends RefCounted
## Fixed-step, seeded combat. Public life/resources use displayed units.
## Internally all quantities use 1/1000 units; timer intervals are integer ticks.

const SCALE: int = 1000
const DEFAULT_DURATION: int = 900
const TICKS_PER_SECOND: int = 10
const MAX_EVENTS_PER_TICK: int = 4096
const DIMENSIONS: Array[String] = ["military", "economic", "diplomatic", "cultural"]
const DEFAULT_LIFE: Dictionary = {"military": 100, "economic": 100, "diplomatic": 100, "cultural": 100}
const DEFAULT_RESOURCES: Dictionary = {"military": 10, "economic": 10, "diplomatic": 10, "cultural": 10}

var _catalog: ContentCatalog
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _sides: Array[Dictionary] = []
var _initial_sides: Array[Dictionary] = []
var _encounter: Dictionary = {}
var _events: Array[Dictionary] = []
var _checkpoints: Array[Dictionary] = []
var _pending: Array[Dictionary] = []
var _tick: int = 0
var _seed: int = 0
var _finished: bool = true
var _winner: String = ""
var _reason: String = ""
var _event_budget: int = 0
var _processing: bool = false
var _objective: Dictionary = {}
var _activations: int = 0
var _reaction_path: Array[String] = []
var _initial_priority: int = 0
var _warned_limits: Dictionary = {}


func _init(catalog: ContentCatalog) -> void:
	_catalog = catalog


func simulate(player_snapshot: Dictionary, rival_snapshot: Dictionary, encounter_definition: Dictionary, seed: int) -> Dictionary:
	initialize(player_snapshot, rival_snapshot, encounter_definition, seed)
	while step():
		pass
	return result()


func initialize(player_snapshot: Dictionary, rival_snapshot: Dictionary, encounter_definition: Dictionary, seed: int) -> void:
	_seed = seed
	_rng.seed = seed
	_encounter = encounter_definition.duplicate(true)
	_sides.clear()
	_initial_sides.clear()
	_events.clear()
	_checkpoints.clear()
	_pending.clear()
	_tick = 0
	_finished = false
	_winner = ""
	_reason = ""
	_event_budget = 0
	_activations = 0
	_reaction_path.clear()
	_warned_limits.clear()
	_initial_priority = _rng.randi_range(0, 1)
	_processing = false
	_objective = _objective_definition()
	_sides.append(_make_side(player_snapshot, "player"))
	_sides.append(_make_side(rival_snapshot, "rival"))
	for side: Dictionary in _sides:
		_initial_sides.append(_public_side(side))
	var starts: Array[Dictionary] = []
	for side_index: int in range(2):
		for source: Dictionary in _sides[side_index]["sources"]:
			for index: int in range(source["abilities"].size()):
				var raw: Variant = source["abilities"][index].get("trigger", "timer")
				var kind: String = str(raw.get("type", "")) if raw is Dictionary else str(raw)
				if kind == "battle_start":
					starts.append({"source": source, "side": side_index, "ability": index, "due_tick": 0, "slot": int(source.get("slot_index", 999)), "insertion": starts.size()})
	_sort_actions(starts)
	for action: Dictionary in starts:
		_fire_trigger(int(action["side"]), action["source"], "battle_start", {}, int(action["ability"]))
		_settle_action()
		if _finished:
			break
	_check_finish()
	_checkpoint()


## Returns true while more simulation steps remain.
func step() -> bool:
	if _finished:
		return false
	_tick += 1
	_event_budget = 0
	_activations = 0
	_reaction_path.clear()
	_warned_limits.clear()
	for side_index: int in range(2):
		_expire_statuses(side_index)
	for side_index: int in range(2):
		for dimension: String in DIMENSIONS:
			var penalty: int = 0
			if dimension == "economic":
				penalty += mini(300, int(_status(side_index, "devastation") * 0.03))
			if dimension == "military":
				penalty += mini(300, int(_status(side_index, "unrest") * 0.03))
			var base_generation: int = SCALE + int(_sides[side_index]["generation"].get(dimension, 0))
			var generation: int = maxi(SCALE / 4, int(base_generation * (1.0 - float(penalty) / SCALE)))
			var carried: int = generation + int(_sides[side_index]["generation_carry"].get(dimension, 0))
			_sides[side_index]["generation_carry"][dimension] = carried % TICKS_PER_SECOND
			_change_resource(side_index, dimension, carried / TICKS_PER_SECOND, {"id": "baseline"}, "baseline_generation")
		if _tick % 100 == 0:
			_pay_upkeep(side_index)
	# All timer actions are selected from the same tick-start state. Their costs
	# and conditions are checked again at execution, so resources cannot overspend.
	var due: Array[Dictionary] = []
	for side_index: int in range(2):
		var sources: Array = _sides[side_index]["sources"].duplicate()
		for source: Dictionary in sources:
			if not bool(source.get("active", true)):
				continue
			_collect_due(due, side_index, source)
	_sort_actions(due)
	for action: Dictionary in due:
		_fire_trigger(int(action["side"]), action["source"], "timer", {}, int(action["ability"]))
		_settle_action()
		if _finished:
			break
	if not _finished:
		_check_finish()
	var interval: int = maxi(1, int(_encounter.get("checkpoint_interval_ticks", 10)))
	if _tick % interval == 0 or _finished:
		_checkpoint()
	return not _finished


func _sort_actions(due: Array[Dictionary]) -> void:
	due.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["due_tick"] != b["due_tick"]:
			return a["due_tick"] < b["due_tick"]
		if a["side"] != b["side"]:
			return (int(a["side"]) + _tick + _initial_priority) % 2 < (int(b["side"]) + _tick + _initial_priority) % 2
		if a["slot"] != b["slot"]:
			return a["slot"] < b["slot"]
		if a["ability"] != b["ability"]:
			return a["ability"] < b["ability"]
		if a["source"]["id"] != b["source"]["id"]:
			var a_id: String = str(a["source"]["id"])
			var b_id: String = str(b["source"]["id"])
			return int(a_id) < int(b_id) if a_id.is_valid_int() and b_id.is_valid_int() else a_id < b_id
		return a["insertion"] < b["insertion"]
	)


func _settle_action() -> void:
	_check_finish(false)
	if _finished:
		return
	_drain_events()
	if not _finished:
		_check_thresholds()
	_check_finish(false)


func result() -> Dictionary:
	return {
		"winner": _winner, "reason": _reason, "elapsed_ticks": _tick,
		"initial_sides": {"player": _initial_sides[0].duplicate(true), "rival": _initial_sides[1].duplicate(true)} if _initial_sides.size() == 2 else {},
		"final_sides": {"player": _public_side(_sides[0]), "rival": _public_side(_sides[1])} if _sides.size() == 2 else {},
		"objective_result": _objective_result(), "events": _events.duplicate(true),
		"checkpoints": _checkpoints.duplicate(true), "content_version": "0.1",
		"seed": _seed,
	}


func _make_side(snapshot: Dictionary, id: String) -> Dictionary:
	var modifiers: Dictionary = snapshot.get("initial_modifiers", {})
	var life_definition: Dictionary = modifiers.get("life", snapshot.get("life", DEFAULT_LIFE))
	var life: Dictionary = _fixed_dictionary(life_definition)
	for dimension: String in DEFAULT_LIFE:
		if not life.has(dimension):
			life[dimension] = _fixed(DEFAULT_LIFE[dimension])
	var resources: Dictionary = _fixed_dictionary(modifiers.get("resources", snapshot.get("resources", DEFAULT_RESOURCES)))
	for dimension: String in DIMENSIONS:
		if not resources.has(dimension):
			resources[dimension] = 10 * SCALE
		resources[dimension] = mini(100 * SCALE, int(resources[dimension]))
	var side: Dictionary = {
		"id": id, "display_name": snapshot.get("display_name", id),
		"government_id": snapshot.get("government_id", "council"),
		"life": life, "max_life": life.duplicate(true), "resources": resources,
		"statuses": {}, "status_expiries": [], "shields": {}, "allies": [],
		"sources": [], "event_counts": {}, "metrics": {"stolen": 0, "identity_damage": 0, "threat": 0},
		"traits": {}, "modifiers": modifiers.duplicate(true), "generation": _fixed_dictionary(modifiers.get("generation", {})),
		"generation_carry": {}, "modifier_expiries": [], "cost_modifiers": [],
	}
	var cards: Array = snapshot.get("active_cards", [])
	cards = cards.duplicate(true)
	cards.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.get("slot_index", 0)) != int(b.get("slot_index", 0)):
			return int(a.get("slot_index", 0)) < int(b.get("slot_index", 0))
		var a_id: String = str(a.get("instance_id", ""))
		var b_id: String = str(b.get("instance_id", ""))
		return int(a_id) < int(b_id) if a_id.is_valid_int() and b_id.is_valid_int() else a_id < b_id
	)
	for instance: Dictionary in cards:
		var definition_id: String = str(instance.get("definition_id", instance.get("id", "")))
		var definition: Dictionary = _catalog.get_card(definition_id).duplicate(true)
		if definition.is_empty():
			continue
		var level: int = maxi(1, int(instance.get("level", 1)))
		var levels: Variant = definition.get("levels", [])
		if levels is Array and not levels.is_empty():
			var upgrade: Variant = levels[mini(level - 1, levels.size() - 1)]
			if upgrade is Dictionary:
				definition.merge(upgrade, true)
		var source: Dictionary = _make_source(definition, str(instance.get("instance_id", definition_id)), level)
		source["definition_id"] = definition_id
		source["instance_id"] = instance.get("instance_id", definition_id)
		source["slot_index"] = int(instance.get("slot_index", 0))
		side["sources"].append(source)
		_collect_traits(side["traits"], definition.get("traits", []), 1)
	for government: Dictionary in _catalog.governments:
		if str(government.get("id", "")) == str(side["government_id"]):
			side["sources"].append(_make_source(government, "government:" + str(side["government_id"]), 1))
			side["cost_modifiers"] = government.get("passive_modifiers", []).duplicate(true)
			break
	var initial_statuses: Dictionary = modifiers.get("statuses", {})
	for status: Variant in _keys(initial_statuses):
		side["statuses"][str(status).to_lower()] = maxi(0, _fixed(initial_statuses[status]))
	return side


func _make_source(definition: Dictionary, id: String, level: int) -> Dictionary:
	return CardRuntime.create(definition, id, level)


func _collect_due(due: Array[Dictionary], side_index: int, source: Dictionary) -> void:
	for index: int in range(source["abilities"].size()):
		var ability: Dictionary = source["abilities"][index]
		var raw_trigger: Variant = ability.get("trigger", {"type": "timer"})
		var trigger: Dictionary = ability.duplicate(true) if raw_trigger is String else raw_trigger
		if raw_trigger is String:
			trigger["type"] = raw_trigger
		if str(trigger.get("type", "timer")) != "timer":
			continue
		var interval: int = _interval(trigger, ability, source, side_index)
		var state: Dictionary = source["state"].get(str(index), {"fired": false, "last_tick": 0})
		var due_tick: int = int(state.get("next_due", int(state["last_tick"]) + interval if bool(state["fired"]) else maxi(1, int(trigger.get("delay_ticks", trigger.get("initial_delay_ticks", interval))))))
		if _tick >= due_tick:
			due.append({"source": source, "side": side_index, "ability": index, "due_tick": due_tick,
				"priority": int(ability.get("priority", 0)), "slot": int(source.get("slot_index", 999)), "insertion": due.size()})


func _fire_trigger(side_index: int, source: Dictionary, trigger_type: String, event: Dictionary, only_ability: int = -1, free: bool = false) -> void:
	if not bool(source.get("active", true)):
		return
	if int(source.get("suppressed_until", -1)) > _tick:
		return
	if CardRuntime.is_ally(source) and int(source.get("loyalty", 3)) <= 0:
		return
	if trigger_type == "activate" and int(source.get("last_immediate_tick", -1)) == _tick:
		return
	var abilities: Array = source["abilities"]
	for index: int in range(abilities.size()):
		if only_ability >= 0 and index != only_ability:
			continue
		if not abilities[index] is Dictionary:
			continue
		var ability: Dictionary = abilities[index]
		var raw_trigger: Variant = ability.get("trigger", {"type": "timer"})
		var trigger: Dictionary = ability.duplicate(true) if raw_trigger is String else raw_trigger
		if raw_trigger is String:
			trigger["type"] = raw_trigger
		var kind: String = str(trigger.get("type", trigger.get("kind", "timer")))
		if kind != trigger_type and not (trigger_type == "activate" and kind == "timer"):
			continue
		var key: String = str(index)
		var activation_key: String = str(side_index) + ":" + str(source["id"]) + ":" + key
		var ancestry: Array = event.get("ancestry", _reaction_path)
		if activation_key in ancestry:
			continue
		if ancestry.size() >= CombatState.MAX_REACTION_DEPTH or _activations >= CombatState.MAX_ACTIVATIONS_PER_TICK:
			_validation_warning("reaction_depth" if ancestry.size() >= CombatState.MAX_REACTION_DEPTH else "activation_limit")
			continue
		var state: Dictionary = source["state"].get(key, {"fired": false, "last_tick": 0, "count": 0})
		source["state"][key] = state
		if bool(trigger.get("once", kind == "battle_start" or kind == "life_threshold")) and bool(state["fired"]):
			continue
		if kind == "timer" and trigger_type != "activate":
			var interval: int = _interval(trigger, ability, source, side_index)
			var first_tick: int = maxi(1, int(trigger.get("delay_ticks", trigger.get("initial_delay_ticks", interval))))
			var due_tick: int = int(state.get("next_due", int(state["last_tick"]) + interval if bool(state["fired"]) else first_tick))
			if _tick < due_tick:
				continue
			if _status(side_index, "stun") > 0 or _status(side_index, "stunned") > 0:
				continue
			if _status(side_index, "silence") > 0 and not str(source["id"]).begins_with("government:"):
				continue
		elif kind == "event_count":
			var tag: String = str(trigger.get("event_tag", trigger.get("tag", "")))
			if not _event_matches(tag, event):
				continue
			var scope: String = str(trigger.get("scope", "self"))
			if scope == "self" and int(event.get("side_index", -1)) != side_index:
				continue
			if (scope == "opponent" or scope == "enemy") and int(event.get("side_index", -1)) == side_index:
				continue
			state["count"] = int(state["count"]) + 1
			if int(state["count"]) % maxi(1, int(trigger.get("every", 1))) != 0:
				continue
		elif kind == "life_threshold":
			var target_side: int = _target_index(side_index, trigger.get("target", "self"))
			var dimension: String = str(trigger.get("dimension", "military")).to_lower()
			var current: int = int(_sides[target_side]["life"].get(dimension, 0))
			var threshold: int = _fixed(trigger.get("threshold", 50))
			if bool(trigger.get("percent", false)):
				threshold = int(int(_sides[target_side]["max_life"].get(dimension, 0)) * float(trigger.get("threshold", 50)) / 100.0)
			if not _compare(current, threshold, str(trigger.get("comparison", "<="))):
				continue
		if not _conditions(ability.get("conditions", ability.get("condition", [])), side_index, source, event):
			continue
		var previous_path: Array[String] = _reaction_path.duplicate()
		_reaction_path.clear()
		for ancestor: Variant in ancestry:
			_reaction_path.append(str(ancestor))
		_reaction_path.append(activation_key)
		if not free and not _pay_cost(ability, side_index, source):
			_reaction_path = previous_path
			continue
		_activations += 1
		if trigger_type == "activate":
			source["last_immediate_tick"] = _tick
		if trigger_type != "activate":
			state["fired"] = true
			state["last_tick"] = _tick
			if kind == "timer":
				state["next_due"] = _tick + _interval(trigger, ability, source, side_index)
		var tags: Array = source["definition"].get("tags", []).duplicate()
		tags.append_array(ability.get("tags", []))
		tags.append("card_activated")
		if source["definition"].has("category"):
			tags.append(str(source["definition"]["category"]))
		for dimension: Variant in source["definition"].get("dimensions", []):
			tags.append(str(dimension))
			tags.append(str(dimension) + "_activation")
		_emit(side_index, "activation", {"source": source["id"], "ability_index": index, "tags": tags})
		var effects: Array = ability.get("effects", ability.get("ops", []))
		for effect: Variant in effects:
			if effect is Dictionary:
				_apply_effect(effect, side_index, source, event)
		_reaction_path = previous_path
		_check_finish(false)
		if _finished:
			return
		if trigger_type == "activate":
			return


func _interval(trigger: Dictionary, ability: Dictionary, source: Dictionary, side_index: int) -> int:
	var definition: Dictionary = source["definition"]
	var interval: int = maxi(1, int(trigger.get("interval_ticks", trigger.get("every_ticks",
		trigger.get("every", ability.get("cooldown_ticks", definition.get("cooldown_ticks", 10)))))))
	if trigger.has("interval"):
		interval = maxi(1, int(round(float(trigger["interval"]) * TICKS_PER_SECOND)))
	elif definition.has("base_interval"):
		interval = maxi(1, int(round(float(definition["base_interval"]) * TICKS_PER_SECOND)))
	interval = maxi(1, int(ceil(interval * float(source.get("interval_factor", 1.0)))))
	var haste: int = _status(side_index, "haste")
	var slow: int = _status(side_index, "slow")
	return maxi(TICKS_PER_SECOND, int(ceil(float(interval) * maxf(0.1, 1.0 + float(slow - haste) / (100.0 * SCALE)))))


func _pay_cost(definition: Dictionary, side_index: int, source: Dictionary) -> bool:
	var costs: Variant = definition.get("cost", definition.get("resource_cost", {}))
	if costs is Dictionary and costs.has("resource"):
		costs = {str(costs["resource"]): costs.get("amount", 0)}
	if not costs is Dictionary:
		costs = {}
	var statuses: Dictionary = definition.get("status_cost", {})
	var status_side: int = _target_index(side_index, definition.get("status_cost_target", definition.get("status_cost_selector", "self")))
	for resource: Variant in _keys(costs):
		if int(_sides[side_index]["resources"].get(str(resource).to_lower(), 0)) < _resource_cost(costs[resource], source, side_index, str(resource)):
			return false
	for status: Variant in _keys(statuses):
		if _status(status_side, str(status)) < _amount(statuses[status], source):
			return false
	for resource: Variant in _keys(costs):
		var amount: int = maxi(0, _resource_cost(costs[resource], source, side_index, str(resource)))
		_change_resource(side_index, str(resource), -amount, source, "cost")
	for status: Variant in _keys(statuses):
		_change_status(status_side, str(status), -maxi(0, _amount(statuses[status], source)), 0, source, side_index)
	return true


func _apply_effect(effect: Dictionary, side_index: int, source: Dictionary, event: Dictionary) -> void:
	if not _conditions(effect.get("conditions", effect.get("condition", [])), side_index, source, event):
		return
	if not _pay_cost(effect, side_index, source):
		return
	var op: String = str(effect.get("op", effect.get("type", ""))).to_lower()
	var default_target: String = "opponent" if op in ["damage", "damage_life", "life_damage", "attack", "steal", "steal_resource", "drain_resource", "raid", "threat", "add_threat", "suppress_card"] else "self"
	var raw_target: String = str(effect.get("target", effect.get("selector", default_target))).to_lower()
	var card_selector: String = str(effect.get("selector", effect.get("card_selector", raw_target))).to_lower()
	var selection_options: Dictionary = effect.duplicate()
	if bool(effect.get("exclude_self", false)) and event.has("source"):
		selection_options["exclude_instance_id"] = event["source"]
	var targets: Array[int] = []
	targets.assign([side_index, 1 - side_index] if raw_target in ["both", "all"] else [_target_index(side_index, raw_target)])
	for target: int in targets:
		var amount: int = _effect_amount(effect, source, side_index, target)
		if op not in ["modify_generation", "modify_damage", "modify_cooldown", "change_loyalty"]:
			amount = maxi(0, amount)
		var dimension: String = str(effect.get("dimension", effect.get("life_dimension", "military"))).to_lower()
		if dimension == "lowest":
			dimension = _lowest_dimension(target, "resources" if op in ["gain_resource", "add_resource", "resource"] else "life")
		var resource: String = str(effect.get("resource", effect.get("resource_id", dimension))).to_lower()
		var status: String = str(effect.get("status", effect.get("status_id", ""))).to_lower()
		match op:
			"damage", "damage_life", "life_damage", "attack":
				_damage(target, dimension, amount, side_index, source, effect)
			"heal", "heal_life", "restore_life":
				var before: int = int(_sides[target]["life"].get(dimension, 0))
				var maximum: int = int(_sides[target]["max_life"].get(dimension, before))
				var after: int = mini(maximum, before + amount)
				_sides[target]["life"][dimension] = after
				_emit(side_index, "heal", {"source": source["id"], "target": _sides[target]["id"], "dimension": dimension, "amount": _units(after - before)})
			"resource", "gain_resource", "add_resource", "generate_resource":
				_change_resource(target, resource, amount, source, "resource_gain", side_index)
			"lose_resource", "spend_resource", "remove_resource", "drain_resource":
				_change_resource(target, resource, -amount, source, "resource_loss", side_index)
			"steal", "steal_resource", "raid":
				var stolen: int = mini(amount, int(_sides[target]["resources"].get(resource, 0)))
				_change_resource(target, resource, -stolen, source, "resource_loss", side_index)
				_change_resource(side_index, resource, stolen, source, "resource_gain")
				_sides[side_index]["metrics"]["stolen"] += stolen
				_emit(side_index, "steal", {"source": source["id"], "resource": resource, "amount": _units(stolen), "target": _sides[target]["id"]})
			"status", "add_status", "apply_status":
				_change_status(target, status, amount, _duration(effect), source, side_index)
			"remove_status", "consume_status":
				_change_status(target, status, -amount, 0, source, side_index)
			"cleanse":
				if status.is_empty():
					for key: Variant in _keys(_sides[target]["statuses"]):
						_change_status(target, str(key), -_status(target, str(key)), 0, source, side_index)
				else:
					_change_status(target, status, -_status(target, status), 0, source, side_index)
			"shield":
				var shields: Dictionary = _sides[target]["shields"]
				shields[dimension] = int(shields.get(dimension, 0)) + amount
				_emit(side_index, "shield", {"source": source["id"], "target": _sides[target]["id"], "dimension": dimension, "amount": _units(amount)})
			"threat", "add_threat":
				_sides[side_index]["metrics"]["threat"] += amount
				_change_status(target, "threat", amount, int(effect.get("duration_ticks", 0)), source, side_index)
				_emit(side_index, "threat", {"source": source["id"], "target": _sides[target]["id"], "amount": _units(amount)})
			"modify_stat", "modifier":
				var stat: String = str(effect.get("stat", "damage_bonus"))
				if stat == "generation":
					_sides[target]["generation"][dimension] = int(_sides[target]["generation"].get(dimension, 0)) + amount
				else:
					_sides[target]["modifiers"][stat] = float(_sides[target]["modifiers"].get(stat, 0)) + _units(amount)
				var duration: int = _duration(effect)
				if duration > 0:
					_sides[target]["modifier_expiries"].append({"stat": stat, "dimension": dimension, "amount": amount, "tick": _tick + duration})
				_emit(side_index, "modifier", {"source": source["id"], "stat": stat, "amount": _units(amount)})
			"modify_interval", "modify_cooldown":
				for affected: Dictionary in _selected_sources(target, card_selector, source, selection_options):
					_adjust_due(target, affected, effect)
				_emit(side_index, "cooldown_modified", {"source": source["id"], "target": _sides[target]["id"]})
			"suppress_card":
				for affected: Dictionary in _selected_sources(target, card_selector, source, selection_options):
					affected["suppressed_until"] = maxi(int(affected.get("suppressed_until", -1)), _tick + maxi(1, _duration(effect)))
				_emit(side_index, "card_suppressed", {"source": source["id"], "target": _sides[target]["id"]})
			"modify_generation":
				var generation_amount: int = amount
				_sides[target]["generation"][dimension] = int(_sides[target]["generation"].get(dimension, 0)) + generation_amount
				if _duration(effect) > 0:
					_sides[target]["modifier_expiries"].append({"stat": "generation", "dimension": dimension, "amount": generation_amount, "tick": _tick + _duration(effect)})
				_emit(side_index, "generation_modified", {"source": source["id"], "dimension": dimension, "amount": _units(generation_amount)})
			"modify_damage":
				var bonus: float = _units(amount) / 100.0
				for affected: Dictionary in _selected_sources(target, card_selector, source, selection_options):
					affected["damage_bonus"] = float(affected.get("damage_bonus", 0)) + bonus
					if _duration(effect) > 0:
						affected["modifier_expiries"].append({"stat": "damage_bonus", "amount": bonus, "tick": _tick + _duration(effect)})
				_emit(side_index, "damage_modified", {"source": source["id"], "amount": bonus})
			"change_loyalty":
				var change: int = int(effect.get("amount", 1))
				for affected: Dictionary in _selected_sources(target, card_selector, source, selection_options):
					if CardRuntime.is_ally(affected):
						affected["loyalty"] = clampi(int(affected.get("loyalty", 3)) + change, 0, 5)
				_emit(side_index, "loyalty_changed", {"source": source["id"], "amount": change})
			"activate_card":
				for affected: Dictionary in _selected_sources(target, card_selector, source, selection_options):
					_fire_trigger(target, affected, "activate", {"ancestry": _reaction_path.duplicate()}, int(effect.get("ability_index", -1)), str(effect.get("cost_policy", "pay")) == "free")
			"emit", "event", "emit_event":
				_emit(side_index, str(effect.get("event_tag", effect.get("tag", "custom"))), {"source": source["id"], "amount": _units(amount)})
			_:
				_emit(side_index, "unsupported_effect", {"source": source["id"], "op": op})
		if effect.has("event_tag") and op not in ["emit", "event", "emit_event"]:
			_emit(side_index, str(effect["event_tag"]), {"source": source["id"], "amount": _units(amount)})


func _damage(target: int, dimension: String, amount: int, attacker: int, source: Dictionary, effect: Dictionary) -> void:
	var bonus: float = float(_sides[attacker]["modifiers"].get("damage_bonus", 0)) + float(source.get("damage_bonus", 0))
	bonus += _units(_status(target, "vulnerable")) * 0.03
	amount = maxi(0, int(round(amount * EffectExecutor.damage_multiplier(bonus))))
	var armor: int = _status(target, "armor") + _status(target, "fortification")
	if not bool(effect.get("ignore_armor", false)):
		amount = maxi(0, amount - armor)
	var shields: Dictionary = _sides[target]["shields"]
	if not bool(effect.get("ignore_shield", false)):
		var absorbed: int = mini(amount, int(shields.get(dimension, 0)))
		shields[dimension] = int(shields.get(dimension, 0)) - absorbed
		amount -= absorbed
	var before: int = int(_sides[target]["life"].get(dimension, 0))
	var dealt: int = mini(before, amount)
	_sides[target]["life"][dimension] = maxi(0, before - dealt)
	if dimension == "cultural":
		_sides[attacker]["metrics"]["identity_damage"] += dealt
	_emit(attacker, "damage", {"source": source["id"], "target": _sides[target]["id"], "dimension": dimension, "amount": _units(dealt), "tags": effect.get("tags", [])})


func _change_resource(target: int, resource: String, delta: int, source: Dictionary, tag: String, actor: int = -1) -> void:
	resource = resource.to_lower()
	var resources: Dictionary = _sides[target]["resources"]
	var before: int = int(resources.get(resource, 0))
	resources[resource] = clampi(before + delta, 0, 100 * SCALE)
	if tag != "baseline_generation" and int(resources[resource]) != before:
		_emit(target if actor < 0 else actor, tag, {"source": source["id"], "target": _sides[target]["id"], "resource": resource, "amount": _units(absi(int(resources[resource]) - before))})


func _change_status(target: int, status: String, delta: int, duration: int, source: Dictionary, actor: int = -1) -> void:
	status = status.to_lower()
	if status.is_empty():
		return
	var before: int = _status(target, status)
	var after: int = maxi(0, before + delta)
	if status == "threat":
		after = mini(after, 20 * SCALE)
	elif status in ["devastation", "dependency", "isolation", "unrest"]:
		after = mini(after, 10 * SCALE)
	_sides[target]["statuses"][status] = after
	if after > before and duration > 0:
		_sides[target]["status_expiries"].append({"status": status, "amount": after - before, "tick": _tick + duration})
	elif delta < 0:
		var remaining: int = before - after
		for expiry: Dictionary in _sides[target]["status_expiries"]:
			if str(expiry["status"]) == status:
				var removed: int = mini(remaining, int(expiry["amount"]))
				expiry["amount"] -= removed
				remaining -= removed
	_emit(target if actor < 0 else actor, "status_added" if delta > 0 else "status_removed",
		{"source": source["id"], "target": _sides[target]["id"], "status": status, "amount": _units(absi(after - before))})


func _expire_statuses(side_index: int) -> void:
	for source: Dictionary in _sides[side_index]["sources"]:
		var remaining: Array = []
		for modifier: Dictionary in source["modifier_expiries"]:
			if int(modifier["tick"]) > _tick:
				remaining.append(modifier)
			elif str(modifier["stat"]) == "interval_factor":
				source["interval_factor"] = float(source["interval_factor"]) / float(modifier["factor"])
			elif str(modifier["stat"]) == "damage_bonus":
				source["damage_bonus"] = float(source["damage_bonus"]) - float(modifier["amount"])
		source["modifier_expiries"] = remaining
	if _tick % 50 == 0:
		_decay_status(side_index, "threat")
	if _tick % 100 == 0:
		for pressure: String in ["devastation", "dependency", "isolation", "unrest"]:
			_decay_status(side_index, pressure)
	var modifier_expiries: Array = []
	for modifier: Dictionary in _sides[side_index]["modifier_expiries"]:
		if int(modifier["tick"]) > _tick:
			modifier_expiries.append(modifier)
		elif str(modifier["stat"]) == "generation":
			var generation: Dictionary = _sides[side_index]["generation"]
			generation[modifier["dimension"]] = int(generation.get(modifier["dimension"], 0)) - int(modifier["amount"])
		else:
			var modifiers: Dictionary = _sides[side_index]["modifiers"]
			modifiers[modifier["stat"]] = float(modifiers.get(modifier["stat"], 0)) - _units(int(modifier["amount"]))
	_sides[side_index]["modifier_expiries"] = modifier_expiries
	var kept: Array[Dictionary] = []
	for expiry: Dictionary in _sides[side_index]["status_expiries"]:
		if int(expiry["tick"]) <= _tick:
			var status: String = str(expiry["status"])
			_sides[side_index]["statuses"][status] = maxi(0, _status(side_index, status) - int(expiry["amount"]))
			_emit(side_index, "status_expired", {"status": status, "amount": _units(int(expiry["amount"]))})
		elif int(expiry["amount"]) > 0:
			kept.append(expiry)
	_sides[side_index]["status_expiries"] = kept
	for status: String in ["burn", "poison"]:
		if _status(side_index, status) > 0:
			_damage(side_index, "military", _status(side_index, status), 1 - side_index, {"id": status}, {"ignore_armor": true})
	var regeneration: int = _status(side_index, "regeneration")
	if regeneration > 0:
		var life: Dictionary = _sides[side_index]["life"]
		life["military"] = mini(int(_sides[side_index]["max_life"]["military"]), int(life["military"]) + regeneration)


func _pay_upkeep(side_index: int) -> void:
	for source: Dictionary in _sides[side_index]["sources"]:
		if not CardRuntime.is_ally(source):
			continue
		var definition: Dictionary = source["definition"]
		var dimension: String = str(definition.get("upkeep_dimension", "diplomatic"))
		var upkeep: int = _resource_cost(definition.get("upkeep", 0), source, side_index, dimension)
		if int(_sides[side_index]["resources"].get(dimension, 0)) >= upkeep:
			_change_resource(side_index, dimension, -upkeep, source, "ally_upkeep")
		else:
			source["loyalty"] = maxi(0, int(source["loyalty"]) - 1)
			_emit(side_index, "loyalty_changed", {"source": source["id"], "loyalty": source["loyalty"]})


func _emit(side_index: int, tag: String, data: Dictionary) -> void:
	if _event_budget >= MAX_EVENTS_PER_TICK:
		_validation_warning("event_limit")
		return
	_event_budget += 1
	var entry: Dictionary = CombatEvent.create(_tick, _events.size(), str(_sides[side_index]["id"]), side_index, tag, data, _reaction_path.size())
	entry["ancestry"] = _reaction_path.duplicate()
	_events.append(entry)
	_pending.append(entry)
	var counts: Dictionary = _sides[side_index]["event_counts"]
	var counted: Array[String] = [tag]
	for tagged: Variant in entry.get("tags", []):
		if str(tagged) not in counted:
			counted.append(str(tagged))
	for counted_tag: String in counted:
		counts[counted_tag] = int(counts.get(counted_tag, 0)) + 1


func _drain_events() -> void:
	if _processing:
		return
	_processing = true
	var cursor: int = 0
	while cursor < _pending.size() and _event_budget < MAX_EVENTS_PER_TICK and not _finished:
		var event: Dictionary = _pending[cursor]
		cursor += 1
		for side_index: int in range(2):
			var sources: Array = _sides[side_index]["sources"].duplicate()
			for source: Dictionary in sources:
				_fire_trigger(side_index, source, "event_count", event)
				if _finished:
					break
			if _finished:
				break
	_pending.clear()
	_processing = false
	if _event_budget >= MAX_EVENTS_PER_TICK:
		_validation_warning("event_limit")


func _validation_warning(code: String) -> void:
	if _warned_limits.has(code):
		return
	_warned_limits[code] = true
	_events.append({"tick": _tick, "sequence": _events.size(), "tag": "validation_warning", "code": code, "side": "system", "side_index": -1})


func _check_thresholds() -> void:
	for side_index: int in range(2):
		for source: Dictionary in _sides[side_index]["sources"]:
			_fire_trigger(side_index, source, "life_threshold", {})
			if _finished:
				return
	_drain_events()


func _conditions(value: Variant, side_index: int, source: Dictionary, event: Dictionary) -> bool:
	if value is bool:
		return value
	if value is Array:
		for condition: Variant in value:
			if not _conditions(condition, side_index, source, event):
				return false
		return true
	if not value is Dictionary or value.is_empty():
		return true
	var condition: Dictionary = value
	if condition.has("all"):
		return _conditions(condition["all"], side_index, source, event)
	if condition.has("any"):
		for item: Variant in condition["any"]:
			if _conditions(item, side_index, source, event):
				return true
		return false
	if condition.has("not"):
		return not _conditions(condition["not"], side_index, source, event)
	var target: int = _target_index(side_index, condition.get("target", condition.get("selector", "self")))
	var kind: String = str(condition.get("type", condition.get("kind", condition.get("op", ""))))
	var key: String = str(condition.get("resource", condition.get("status", condition.get("dimension", condition.get("trait", condition.get("key", "")))))).to_lower()
	var actual: float = 0.0
	var expected: float = float(condition.get("value", condition.get("amount", condition.get("threshold", 1))))
	var comparison: String = str(condition.get("comparison", condition.get("operator", ">=")))
	if kind.ends_with("_below") or kind.ends_with("_less_than"):
		comparison = "<"
	elif kind.ends_with("_above"):
		comparison = ">"
	elif kind.ends_with("_at_most"):
		comparison = "<="
	match kind:
		"resource", "resource_at_least", "resource_below", "resource_above", "resource_at_most":
			actual = _units(int(_sides[target]["resources"].get(key, 0)))
		"life", "life_threshold", "life_below", "life_above", "life_at_least", "life_at_most":
			actual = _units(int(_sides[target]["life"].get(key, 0)))
		"status", "has_status", "status_at_least", "status_below", "status_at_most":
			actual = _units(_status(target, key))
		"no_status":
			return _status(target, key) == 0
		"trait", "has_trait", "trait_at_least", "trait_count":
			actual = float(_sides[target]["traits"].get(key, 0))
		"adjacent_trait":
			for adjacent: Dictionary in _selected_sources(target, "adjacent", source):
				var source_traits: Variant = adjacent["definition"].get("traits", {})
				if source_traits is Dictionary and float(source_traits.get(key, 0)) > 0:
					return true
				if source_traits is Array and key in source_traits:
					return true
			return false
		"government", "government_is":
			return str(_sides[target]["government_id"]) == str(condition.get("government_id", condition.get("value", "")))
		"ally_count", "allies_at_least", "ally_count_at_least":
			for ally: Dictionary in _sides[target]["sources"]:
				if CardRuntime.is_ally(ally) and int(ally.get("loyalty", 0)) > 0:
					actual += 1.0
		"has_tag":
			var tag: String = str(condition.get("tag", condition.get("value", "")))
			for candidate: Dictionary in _sides[target]["sources"]:
				if tag in candidate["definition"].get("tags", []):
					return true
			return false
		"military_strength_greater":
			return _military_strength(target) > _military_strength(1 - target)
		"event_tag":
			return _event_matches(str(condition.get("event_tag", condition.get("value", ""))), event)
		"event_count":
			actual = float(_sides[target]["event_counts"].get(str(condition.get("event_tag", key)), 0))
		"chance", "random_chance":
			var probability: float = float(condition.get("chance", condition.get("probability", condition.get("value", 1.0))))
			return _rng.randf() < clampf(probability, 0.0, 1.0)
		"level":
			actual = float(source.get("level", 1))
		"tick", "elapsed_ticks":
			actual = float(_tick)
		_:
			return false
	return _compare(actual, expected, comparison)


func _compare(actual: float, expected: float, comparison: String) -> bool:
	match comparison:
		">": return actual > expected
		"<": return actual < expected
		"<=": return actual <= expected
		"==", "=", "eq": return is_equal_approx(actual, expected)
		"!=", "ne": return not is_equal_approx(actual, expected)
		">=", "gte": return actual >= expected
	return false


func _objective_definition() -> Dictionary:
	var raw: Variant = _encounter.get("objective", "dominance")
	var objective: Dictionary = raw.duplicate(true) if raw is Dictionary else {"type": str(raw)}
	if not objective.has("type"):
		objective["type"] = objective.get("id", "dominance")
	for key: String in ["target", "duration_ticks", "legitimacy_threshold", "sovereignty_threshold"]:
		if _encounter.has(key) and not objective.has(key):
			objective[key] = _encounter[key]
	return objective


func _check_finish(allow_timeout: bool = true) -> void:
	if _finished:
		return
	var duration: int = clampi(int(_objective.get("duration_ticks", _encounter.get("duration_ticks", DEFAULT_DURATION))), 1, DEFAULT_DURATION)
	var kind: String = str(_objective.get("type", "dominance"))
	var target: int = _fixed(_objective.get("target", _default_objective_target(kind)))
	var player: Dictionary = _sides[0]
	var rival: Dictionary = _sides[1]
	var player_dead: bool = _collapsed(player)
	var rival_dead: bool = _collapsed(rival)
	if kind == "dominance" and (player_dead or rival_dead):
		_finished = true
		if player_dead and rival_dead:
			var player_total: float = SideState.total_life_fraction(player)
			var rival_total: float = SideState.total_life_fraction(rival)
			_winner = "draw" if is_equal_approx(player_total, rival_total) else ("player" if player_total > rival_total else "rival")
		else:
			_winner = "rival" if player_dead else "player"
		_reason = "zero_life"
		return
	# Specialized encounters require their declared goal. An unrelated depleted
	# rival bar is not victory, while player collapse always fails the objective.
	if kind != "dominance" and player_dead:
		_finished = true
		_winner = "rival"
		_reason = "zero_life"
		return
	var success: bool = false
	match kind:
		"raid":
			success = int(player["metrics"]["stolen"]) >= target
		"coercion":
			success = _status(0, "threat") >= target and int(rival["life"].get("diplomatic", 0)) <= _fixed(_objective.get("legitimacy_threshold", 70))
		"cultural_influence":
			success = int(player["metrics"]["identity_damage"]) >= target
		"deterrence":
			if _tick >= duration:
				success = int(player["life"].get("military", 0)) >= _fixed(_objective.get("sovereignty_threshold", _objective.get("target", 50)))
		"dominance":
			pass
	if success:
		_finished = true
		_winner = "player"
		_reason = "objective"
	elif _tick >= duration and allow_timeout:
		_finished = true
		_reason = "timeout"
		if kind != "dominance":
			_winner = "rival"
		else:
			var player_life: float = SideState.remaining_life_fraction(player)
			var rival_life: float = SideState.remaining_life_fraction(rival)
			if is_equal_approx(player_life, rival_life):
				player_life = SideState.total_life_fraction(player)
				rival_life = SideState.total_life_fraction(rival)
			_winner = "draw" if is_equal_approx(player_life, rival_life) else ("player" if player_life > rival_life else "rival")


func _collapsed(side: Dictionary) -> bool:
	var dimensions: Array = _encounter.get("collapse_dimensions", DIMENSIONS)
	for dimension: Variant in dimensions:
		if int(side["life"].get(str(dimension).to_lower(), SCALE)) <= 0:
			return true
	return false


func _objective_result() -> Dictionary:
	if _sides.size() != 2:
		return {}
	var kind: String = str(_objective.get("type", "dominance"))
	var progress: float = 0.0
	match kind:
		"raid": progress = _units(int(_sides[0]["metrics"]["stolen"]))
		"coercion": progress = _units(_status(0, "threat"))
		"cultural_influence": progress = _units(int(_sides[0]["metrics"]["identity_damage"]))
		"deterrence": progress = float(_tick)
		"dominance": progress = _units(_total_life(_sides[0]) - _total_life(_sides[1]))
	var output: Dictionary = {"type": kind, "success": _finished and _winner == "player", "progress": progress,
		"target": _objective.get("target", _default_objective_target(kind)), "completed": _finished}
	if kind == "deterrence":
		output["target"] = _objective.get("duration_ticks", _encounter.get("duration_ticks", DEFAULT_DURATION))
		output["sovereignty"] = _units(int(_sides[0]["life"]["military"]))
		output["sovereignty_threshold"] = _objective.get("sovereignty_threshold", _objective.get("target", 50))
	elif kind == "coercion":
		output["enemy_legitimacy"] = _units(int(_sides[1]["life"]["diplomatic"]))
		output["legitimacy_threshold"] = _objective.get("legitimacy_threshold", 70)
	return output


func _total_life(side: Dictionary) -> int:
	var total: int = 0
	for value: Variant in side["life"].values():
		total += int(value)
	return total


func _checkpoint() -> void:
	_checkpoints.append({"tick": _tick, "sides": {"player": _public_side(_sides[0]), "rival": _public_side(_sides[1])}})


func _public_side(side: Dictionary) -> Dictionary:
	var cards: Array[Dictionary] = []
	for source: Dictionary in side["sources"]:
		if source.has("definition_id"):
			cards.append({"definition_id": source["definition_id"], "instance_id": source.get("instance_id", source["id"]), "level": source["level"], "slot_index": source["slot_index"], "loyalty": source.get("loyalty", 3), "suppressed_until": source.get("suppressed_until", -1)})
	var allies: Array[Dictionary] = []
	for source: Dictionary in side["sources"]:
		if CardRuntime.is_ally(source):
			allies.append({"instance_id": source.get("instance_id", source["id"]), "loyalty": source["loyalty"], "active": int(source["loyalty"]) > 0})
	return {
		"id": side["id"], "display_name": side["display_name"], "government_id": side["government_id"],
		"life": _display_dictionary(side["life"]), "resources": _display_dictionary(side["resources"]),
		"statuses": _display_dictionary(side["statuses"]), "shields": _display_dictionary(side["shields"]),
		"allies": allies, "active_cards": cards, "metrics": _display_dictionary(side["metrics"]),
	}


func _effect_amount(effect: Dictionary, source: Dictionary, actor: int, target: int) -> int:
	var amount: int = EffectExecutor.amount(effect.get("amount", effect.get("amount_per_second", effect.get("bonus", effect.get("value", 0)))), int(source.get("level", 1)), bool(effect.get("scalable", false)))
	if CardRuntime.is_ally(source):
		amount = int(round(amount * CardRuntime.output_multiplier(source) * maxf(0.0, 1.0 - _units(_status(actor, "isolation")) * 0.03)))
	var scaling: Variant = effect.get("scaling", {})
	if scaling is Dictionary and not scaling.is_empty():
		var scaling_side: int = actor if str(scaling.get("target", "self")) == "self" else target
		var per: float = float(scaling.get("multiplier", scaling.get("per", 1)))
		if scaling.has("status"):
			amount += int(round(_status(scaling_side, str(scaling["status"])) * per))
		elif scaling.has("resource"):
			amount += int(round(int(_sides[scaling_side]["resources"].get(str(scaling["resource"]).to_lower(), 0)) * per))
		elif scaling.has("trait"):
			amount += _fixed(float(_sides[scaling_side]["traits"].get(str(scaling["trait"]), 0)) * per)
	if effect.has("per_ally"):
		var count: int = 0
		var filters: Dictionary = effect["per_ally"] if effect["per_ally"] is Dictionary else {}
		for candidate: Dictionary in _sides[actor]["sources"]:
			if not CardRuntime.is_ally(candidate) or int(candidate.get("loyalty", 0)) < int(filters.get("loyalty_at_least", 3)):
				continue
			if filters.has("tag") and str(filters["tag"]) not in candidate["definition"].get("tags", []):
				continue
			if effect.has("per_tag") and str(effect["per_tag"]) not in candidate["definition"].get("tags", []):
				continue
			count += 1
		amount *= count
	return amount


func _amount(raw: Variant, source: Dictionary) -> int:
	var level: int = maxi(1, int(source.get("level", 1)))
	if raw is Array:
		return 0 if raw.is_empty() else _fixed(raw[mini(level - 1, raw.size() - 1)])
	if raw is Dictionary:
		return _fixed(float(raw.get("base", raw.get("value", 0))) + float(raw.get("per_level", 0)) * (level - 1))
	return _fixed(raw)


func _fixed(raw: Variant) -> int:
	return CombatState.fixed(raw)


func _units(raw: int) -> float:
	return float(raw) / SCALE


func _fixed_dictionary(raw: Dictionary) -> Dictionary:
	var fixed: Dictionary = {}
	for key: Variant in _keys(raw):
		fixed[str(key).to_lower()] = maxi(0, _fixed(raw[key]))
	return fixed


func _display_dictionary(raw: Dictionary) -> Dictionary:
	return CombatState.displayed(raw)


func _target_index(actor: int, raw: Variant) -> int:
	return TargetSelector.side_index(actor, str(raw))


func _status(side_index: int, status: String) -> int:
	return int(_sides[side_index]["statuses"].get(status.to_lower(), 0))


func _event_matches(tag: String, event: Dictionary) -> bool:
	return CombatEvent.matches(tag, event)


func _keys(dictionary: Dictionary) -> Array:
	var keys: Array = dictionary.keys()
	keys.sort()
	return keys


func _duration(definition: Dictionary) -> int:
	return maxi(0, int(definition.get("duration_ticks", round(float(definition.get("duration", 0)) * TICKS_PER_SECOND))))


func _lowest_dimension(side_index: int, field: String) -> String:
	return TargetSelector.lowest(_sides[side_index], field)


func _selected_sources(target: int, selector: String, origin: Dictionary, options: Dictionary = {}) -> Array[Dictionary]:
	return TargetSelector.sources(_sides[target], selector, origin, _rng, options)


func _resource_cost(raw: Variant, source: Dictionary, side_index: int, dimension: String) -> int:
	var multiplier: float = 1.0 + _units(_status(side_index, "dependency")) * 0.03 if dimension == "economic" else 1.0
	var definition: Dictionary = source.get("definition", {})
	for modifier: Dictionary in _sides[side_index]["cost_modifiers"]:
		if str(modifier.get("stat", "")) != "cost":
			continue
		if modifier.has("category") and str(modifier["category"]) != str(definition.get("category", "")):
			continue
		if modifier.has("tag") and str(modifier["tag"]) not in definition.get("tags", []):
			continue
		if modifier.has("dimension") and str(modifier["dimension"]) != dimension:
			continue
		multiplier *= float(modifier.get("multiplier", 1.0))
	return maxi(0, int(ceil(_amount(raw, source) * multiplier)))


func _default_objective_target(kind: String) -> int:
	match kind:
		"raid": return 20
		"coercion": return 8
		"deterrence": return 50
		"cultural_influence": return 40
	return 0


func _decay_status(side_index: int, status: String) -> void:
	if _status(side_index, status) > 0:
		_change_status(side_index, status, -SCALE, 0, {"id": "decay"})


func _military_strength(side_index: int) -> float:
	var strength: float = 0.0
	for source: Dictionary in _sides[side_index]["sources"]:
		if not bool(source.get("active", true)):
			continue
		for ability: Dictionary in source["abilities"]:
			for effect: Dictionary in ability.get("effects", ability.get("ops", [])):
				if str(effect.get("op", "")) in ["damage", "damage_life"] and str(effect.get("dimension", "")) == "military":
					strength += _units(_effect_amount(effect, source, side_index, 1 - side_index))
	return strength


func _adjust_due(side_index: int, source: Dictionary, effect: Dictionary) -> void:
	for index: int in range(source["abilities"].size()):
		if effect.has("ability_index") and int(effect["ability_index"]) != index:
			continue
		var ability: Dictionary = source["abilities"][index]
		var raw: Variant = ability.get("trigger", "timer")
		var trigger: Dictionary = ability.duplicate(true) if raw is String else raw
		if raw is String:
			trigger["type"] = raw
		if str(trigger.get("type", "")) != "timer":
			continue
		var interval: int = _interval(trigger, ability, source, side_index)
		var state: Dictionary = source["state"].get(str(index), {"fired": false, "last_tick": 0, "count": 0})
		var due: int = int(state.get("next_due", int(state["last_tick"]) + interval))
		if effect.has("amount_ticks"):
			due += int(effect["amount_ticks"])
		elif effect.has("factor") or effect.has("multiplier"):
			due = _tick + int(ceil((due - _tick) * float(effect.get("factor", effect.get("multiplier", 1.0)))))
		else:
			due += int(effect.get("amount", 0))
		state["next_due"] = maxi(_tick + TICKS_PER_SECOND, due)
		source["state"][str(index)] = state


func _collect_traits(destination: Dictionary, raw: Variant, level: int) -> void:
	if raw is Dictionary:
		for key: Variant in _keys(raw):
			destination[str(key).to_lower()] = float(destination.get(str(key).to_lower(), 0)) + float(raw[key]) * level
	elif raw is Array:
		for trait_value: Variant in raw:
			var key: String = str(trait_value).to_lower()
			if trait_value is Dictionary:
				key = str(trait_value.get("id", trait_value.get("trait", ""))).to_lower()
			var value: float = float(trait_value.get("value", trait_value.get("amount", 1))) if trait_value is Dictionary else 1.0
			destination[key] = float(destination.get(key, 0)) + value * level
