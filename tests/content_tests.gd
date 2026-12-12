class_name ContentTests
extends RefCounted

const CARD_NAMES := [
	["Legion", "Fortified City", "Raiding Parties", "Horse Archers", "Display of Force", "Tribute Demand",
	"River Valley", "Irrigation", "Grain Storage", "Merchant Fleet", "Trade Monopoly", "Coinage",
	"Citizen Assembly", "City-State Ally", "Merchant Ally", "Diplomatic Mission", "Defensive Pact", "Client States",
	"Philosophy", "Academy", "Civic Duty", "Temple Complex", "Foreign Customs", "Popular Unrest",
	"Military Roads", "Naval Patrol", "Siege Engineers", "Warrior Aristocracy", "Militia", "Deterrent Fleet",
	"Natural Harbor", "Iron Mines", "Pastoralism", "Land Surveying", "Royal Granaries", "Market District",
	"Clan Alliances", "Royal Roads", "Tribute System", "Civil Administration", "Imperial Tolerance", "Arbitration",
	"Divine Kingship", "Priesthood", "Monumental Architecture", "Public Debate", "Theater", "Martial Tradition"],
	["Heavy Cavalry", "Castles", "Privateers", "Merchant Guilds", "Banking Houses", "Trade Caravans",
	"Feudal Contracts", "Merchant Leagues", "Religious Orders", "Monasteries", "House of Wisdom", "Sacred Law"],
	["Standing Army", "Gunpowder Artillery", "Naval Blockade", "Stock Exchange", "Chartered Companies", "Maritime Insurance",
	"Royal Bureaucracy", "Dynastic Marriage", "Ambassadors", "Printing Press", "Religious Reform", "Scientific Academies"],
	["Conscription", "Aircraft Carriers", "Gunboat Diplomacy", "Heavy Industry", "Financial Markets", "Automation",
	"Parliament", "International Organizations", "Military Alliances", "Universal Suffrage", "Broadcasting", "Research Universities"],
]
const GOVERNMENT_IDS := ["council", "military_republic", "merchant_republic", "sacred_monarchy",
	"warrior_confederation", "administrative_monarchy", "feudal_monarchy", "absolute_monarchy",
	"parliamentary_democracy", "military_autocracy", "corporate_oligarchy", "technocratic_republic"]


static func run(catalog: ContentCatalog) -> Array[String]:
	var failures: Array[String] = []
	_expect(catalog.errors.is_empty(), "Catalog must load without errors: %s" % str(catalog.errors), failures)
	_expect(catalog.cards.size() == 132, "Expected exactly 132 card definitions", failures)
	_expect(catalog.civilizations.size() == 6, "Expected exactly six civilizations", failures)
	_expect(catalog.governments.size() == 12, "Expected exactly twelve governments", failures)
	_expect(catalog.events.size() == 8, "Expected exactly eight event templates", failures)
	var counts := [0, 0, 0, 0]
	var dimension_counts: Array[Dictionary] = [{}, {}, {}, {}]
	var names: Dictionary = {}
	var defense: Dictionary = {}
	var triggers: Dictionary = {}
	var status_cost_seen := false
	for id: String in catalog.cards:
		var card := catalog.get_card(id)
		_expect(ContentValidator.validate_card(card).is_empty(), "Invalid card: " + id, failures)
		_expect(card.get("id") == id, "Card key differs from definition id", failures)
		_expect(card.is_read_only(), "Card definitions must be read-only: " + id, failures)
		_expect(card["abilities"].is_read_only(), "Nested definition arrays must be read-only", failures)
		_expect(not names.has(card["name"]), "Duplicate card name", failures)
		names[card["name"]] = true
		var era := int(card["era"])
		counts[era] += 1
		var dimension: String = card["dimensions"][0]
		dimension_counts[era][dimension] = int(dimension_counts[era].get(dimension, 0)) + 1
		if card.has("civilization_id"):
			_expect(not catalog.get_civilization(str(card["civilization_id"])).is_empty(), "Exclusive card must reference a civilization: " + id, failures)
		else:
			_expect(card["name"] in CARD_NAMES[era], "Unexpected card name/era: " + card["name"], failures)
		for ability: Dictionary in card["abilities"]:
			triggers[ability["trigger"]] = true
			status_cost_seen = status_cost_seen or not ability.get("status_cost", {}).is_empty()
			for effect: Dictionary in ability["effects"]:
				status_cost_seen = status_cost_seen or not effect.get("status_cost", {}).is_empty()
				if effect["op"] in ["heal_life", "shield"] and effect["target"] == "self":
					defense[dimension + ":" + effect["dimension"]] = true
				if effect.get("status") == "threat" and effect["op"] == "add_status":
					_expect(effect["target"] == "self", "Threat must accumulate on its owner: " + id, failures)
	_expect(counts == [60, 24, 24, 24], "Expected 60/24/24/24 cards, got " + str(counts), failures)
	for era in range(4):
		for name: String in CARD_NAMES[era]:
			_expect(names.has(name), "Missing required card " + name, failures)
		for dimension: String in ContentCatalog.DIMENSIONS:
			_expect(dimension_counts[era].get(dimension, 0) == (15 if era == 0 else 6), "Incorrect primary-dimension card count", failures)
			for other: String in ContentCatalog.DIMENSIONS:
				if dimension != other:
					_expect(defense.has(dimension + ":" + other), "%s lacks defense against %s" % [dimension, other], failures)
	for trigger: String in ContentValidator.TRIGGERS:
		_expect(triggers.has(trigger), "Catalog must exercise " + trigger, failures)
	_expect(status_cost_seen, "Catalog must exercise atomic status consumption", failures)
	_expect(catalog.get_card("not_a_real_card").is_empty(), "Unknown card should return empty dictionary", failures)
	_governments(catalog, failures)
	_civilizations(catalog, failures)
	_ghosts(catalog, failures)
	_samples(catalog, failures)
	_threat_synergy(catalog, failures)
	_negative_cases(catalog, failures)
	return failures


static func _civilizations(catalog: ContentCatalog, failures: Array[String]) -> void:
	var pairs: Dictionary = {}
	for civilization in catalog.civilizations:
		_expect(civilization.is_read_only(), "Civilization definitions must be read-only", failures)
		var specialties: Array = civilization.get("specialties", []).duplicate()
		specialties.sort()
		var pair := "%s+%s" % [specialties[0], specialties[1]]
		_expect(not pairs.has(pair), "Civilization specialty pairs must be unique", failures)
		pairs[pair] = true
		var era_counts := [0, 0, 0, 0]
		for id in civilization.get("exclusive_card_ids", []):
			var card := catalog.get_card(str(id))
			_expect(str(card.get("civilization_id", "")) == str(civilization.get("id", "")), "Exclusive card owner must match its civilization", failures)
			if not card.is_empty():
				era_counts[int(card.get("era", 0))] += 1
		_expect(era_counts == [2, 2, 2, 2], "Each civilization must have two exclusive cards in every era", failures)
	_expect(pairs.size() == 6, "All six unique specialty pairs must be represented", failures)


static func _governments(catalog: ContentCatalog, failures: Array[String]) -> void:
	var ids: Array[String] = []
	for government in catalog.governments:
		ids.append(government["id"])
		_expect(ContentValidator.validate_government(government).is_empty(), "Invalid government: " + government["id"], failures)
		_expect(government.is_read_only(), "Government definitions must be read-only", failures)
		var needed: Dictionary = government["required_traits"].duplicate(true)
		var chosen: Array = []
		var copies: Dictionary = {}
		for slot in range(ContentCatalog.CAPACITIES[int(government["min_era"])]):
			var best_id := ""
			var best_score := 0
			for id: String in catalog.cards:
				var card: Dictionary = catalog.cards[id]
				if card["era"] > government["min_era"] or copies.get(id, 0) >= 2:
					continue
				var score := 0
				for key: String in needed:
					score += mini(int(needed[key]), int(card["traits"].get(key, 0)))
				if score > best_score:
					best_id = id
					best_score = score
			if best_id.is_empty():
				break
			copies[best_id] = int(copies.get(best_id, 0)) + 1
			chosen.append({"definition_id": best_id, "instance_id": slot + 1, "level": 1, "slot_index": slot})
			for key: String in needed:
				needed[key] = maxi(0, int(needed[key]) - int(catalog.cards[best_id]["traits"].get(key, 0)))
		for remaining: Variant in needed.values():
			_expect(int(remaining) == 0, "Government requirements must be attainable: " + government["id"], failures)
		var resolution := GovernmentResolver.new(catalog).resolve(chosen, int(government["min_era"]), government["id"])
		_expect(resolution["reasons"][government["id"]].is_empty(), "Constructed qualifying government rejected", failures)
	ids.sort()
	var expected: Array = GOVERNMENT_IDS.duplicate()
	expected.sort()
	_expect(ids == expected, "Government IDs must match the specified twelve governments", failures)
	for event in catalog.events:
		_expect(ContentValidator.validate_event(event).is_empty(), "Invalid event template", failures)
		_expect(event.is_read_only(), "Event definitions must be read-only", failures)


static func _ghosts(catalog: ContentCatalog, failures: Array[String]) -> void:
	var patterns: Array[Dictionary] = [{}, {}, {}, {}]
	var counts := [0, 0, 0, 0]
	for ghost in catalog.ghosts:
		_expect(ContentValidator.validate_ghost(ghost, catalog.cards, catalog.governments).is_empty(), "Invalid ghost " + ghost["ghost_id"], failures)
		var era := int(ghost["era_index"])
		counts[era] += 1
		var pattern: Array[String] = []
		for card: Dictionary in ghost["active_cards"]:
			pattern.append("%s:%s:%s" % [card["definition_id"], card["level"], card["slot_index"]])
		patterns[era]["|".join(pattern)] = true
		var resolution := GovernmentResolver.new(catalog).resolve(ghost["active_cards"], era, ghost["government_id"])
		_expect(resolution["id"] == ghost["government_id"], "Ghost %s government: expected %s, resolved %s" % [ghost["ghost_id"], ghost["government_id"], resolution["id"]], failures)
	for era in range(4):
		_expect(counts[era] >= 4 and patterns[era].size() >= 4, "Need four distinct valid ghosts per era", failures)


static func _samples(catalog: ContentCatalog, failures: Array[String]) -> void:
	var samples := [
		["legion", 80, "military", 4], ["fortified_city", 80, "military", 3],
		["raiding_parties", 60, "military", 3], ["horse_archers", 70, "military", 4],
		["display_of_force", 50, "military", 2], ["tribute_demand", 80, "military", 2],
		["river_valley", 50, "", 0], ["irrigation", 80, "economic", 3],
		["grain_storage", 80, "economic", 3], ["merchant_fleet", 60, "economic", 3],
		["trade_monopoly", 100, "economic", 8], ["coinage", 80, "economic", 2],
		["citizen_assembly", 70, "diplomatic", 3], ["city_state_ally", 80, "diplomatic", 3],
		["merchant_ally", 80, "diplomatic", 3], ["diplomatic_mission", 70, "diplomatic", 4],
		["defensive_pact", 90, "diplomatic", 4], ["client_states", 100, "diplomatic", 5],
		["philosophy", 60, "cultural", 2], ["academy", 80, "cultural", 3],
		["civic_duty", 70, "cultural", 3], ["temple_complex", 80, "cultural", 3],
		["foreign_customs", 70, "cultural", 4], ["popular_unrest", 90, "cultural", 4],
	]
	for sample: Array in samples:
		var card := catalog.get_card("classical." + sample[0])
		if card.is_empty():
			continue
		var ability: Dictionary = card["abilities"][0]
		_expect(ability["cooldown_ticks"] == sample[1], "Sample cooldown mismatch: " + sample[0], failures)
		if sample[2] == "":
			_expect(ability["cost"].is_empty(), "River Valley must activate for free", failures)
		else:
			_expect(ability["cost"].size() == 1 and int(ability["cost"].get(sample[2], -1)) == sample[3], "Sample cost mismatch: " + sample[0], failures)
	var legion := catalog.get_card("classical.legion")
	_expect(legion["traits"].size() == 2 and int(legion["traits"].get("republican", 0)) == 2 and int(legion["traits"].get("militarist", 0)) == 2, "Legion political traits must match the sample", failures)
	_expect(legion["abilities"][0]["effects"][0]["amount"] == 12, "Legion must deal twelve base damage", failures)
	var tribute: Dictionary = catalog.get_card("classical.tribute_demand")["abilities"][0]
	_expect(int(tribute["status_cost"].get("threat", 0)) == 4 and tribute["status_cost_target"] == "self", "Tribute must consume four own threat", failures)
	var unrest: Dictionary = catalog.get_card("classical.popular_unrest")["abilities"][0]["effects"][1]
	_expect(int(unrest["status_cost"].get("dependency", 0)) == 2 and unrest["status_cost_target"] == "enemy", "Popular Unrest consumes enemy dependency", failures)


static func _negative_cases(catalog: ContentCatalog, failures: Array[String]) -> void:
	for invalid: Variant in [null, [], {}, "not a card"]:
		_expect(not ContentValidator.validate_card(invalid).is_empty(), "Reject malformed card", failures)
	_expect(not ContentValidator.validate_government({}).is_empty(), "Reject incomplete government", failures)
	_expect(not ContentValidator.validate_event({}).is_empty(), "Reject incomplete event", failures)
	_expect(not ContentValidator.validate_ghost({}).is_empty(), "Reject incomplete ghost", failures)
	var base := {"id": "test", "trigger": "timer", "cooldown_ticks": 20, "cost": {}, "effects": [{"op": "damage_life", "target": "enemy", "dimension": "military", "amount": 1, "scalable": true}]}
	_expect(ContentValidator.validate_ability(base).is_empty(), "Accept valid canonical ability", failures)
	for modification: Dictionary in [{"trigger": "execute_script"}, {"cooldown_ticks": 0}, {"cooldown_ticks": 1.5}, {"cooldown_ticks": true}, {"cost": {"mana": 1}}, {"status_cost": {"zeal": 1}}, {"status_cost": {"threat": -1}}, {"conditions": [{"type": "expression", "expression": "true"}]}, {"expression": "OS.execute('x')"}]:
		var invalid := base.duplicate(true)
		invalid.merge(modification, true)
		_expect(not ContentValidator.validate_ability(invalid).is_empty(), "Reject malformed ability: " + str(modification), failures)
	for modification: Dictionary in [{"op": "eval"}, {"op": "damage"}, {"target": "all_nodes"}, {"dimension": "mana"}, {"amount": "level * 3"}, {"amount": -1}, {"scalable": 1}, {"script": "evil.gd"}, {"selector": "random_card"}]:
		var invalid := base.duplicate(true)
		invalid["effects"][0].merge(modification, true)
		_expect(not ContentValidator.validate_ability(invalid).is_empty(), "Reject malformed effect: " + str(modification), failures)
	var unknown_status := base.duplicate(true)
	unknown_status["effects"] = [{"op": "add_status", "target": "enemy", "status": "execute", "amount": 1, "scalable": false}]
	_expect(not ContentValidator.validate_ability(unknown_status).is_empty(), "Reject unknown statuses", failures)
	var card: Dictionary = catalog.get_card("classical.city_state_ally").duplicate(true)
	card["upkeep"] = 1.5
	_expect(not ContentValidator.validate_card(card).is_empty(), "Reject fractional upkeep", failures)
	card = catalog.get_card("classical.legion").duplicate(true)
	card["traits"] = {"unrecognized": 2}
	_expect(not ContentValidator.validate_card(card).is_empty(), "Reject unknown political traits", failures)
	if not catalog.ghosts.is_empty():
		var ghost: Dictionary = catalog.ghosts[0].duplicate(true)
		ghost["active_cards"].append(ghost["active_cards"][0].duplicate(true))
		_expect(not ContentValidator.validate_ghost(ghost, catalog.cards, catalog.governments).is_empty(), "Reject duplicate ghost instances and slots", failures)
		ghost = catalog.ghosts[0].duplicate(true)
		ghost["active_cards"][0]["definition_id"] = "missing"
		_expect(not ContentValidator.validate_ghost(ghost, catalog.cards, catalog.governments).is_empty(), "Reject nonexistent ghost card", failures)
		ghost = catalog.ghosts[0].duplicate(true)
		ghost["active_cards"][0]["instance_id"] = "not_an_integer"
		_expect(not ContentValidator.validate_ghost(ghost, catalog.cards, catalog.governments).is_empty(), "Reject invalid instance id", failures)
		ghost = catalog.ghosts[0].duplicate(true)
		ghost["content_version"] = "future"
		_expect(not ContentValidator.validate_ghost(ghost, catalog.cards, catalog.governments).is_empty(), "Reject incompatible content version", failures)


static func _threat_synergy(catalog: ContentCatalog, failures: Array[String]) -> void:
	var empty := {
		"schema_version": 1, "content_version": "0.1", "ghost_id": "test.empty",
		"era_index": 0, "display_name": "Test", "active_cards": [],
		"government_id": "council", "initial_modifiers": {}, "seed_metadata": {},
	}
	var tribute := empty.duplicate(true)
	tribute["active_cards"] = [
		{"definition_id": "classical.tribute_demand", "instance_id": 1, "level": 1, "slot_index": 0},
	]
	var unfunded := CombatEngine.new(catalog).simulate(tribute, empty, {"duration_ticks": 110}, 71)
	_expect(unfunded["final_sides"]["rival"]["life"]["diplomatic"] == 100.0, "Tribute cannot fire without own threat", failures)
	var funded := empty.duplicate(true)
	funded["active_cards"] = [
		{"definition_id": "classical.display_of_force", "instance_id": 1, "level": 1, "slot_index": 0},
		{"definition_id": "classical.tribute_demand", "instance_id": 2, "level": 1, "slot_index": 1},
	]
	var result := CombatEngine.new(catalog).simulate(funded, empty, {"duration_ticks": 110}, 71)
	_expect(result["final_sides"]["rival"]["life"]["diplomatic"] == 92.0, "Display of Force must enable Tribute Demand's eight-damage burst", failures)
	_expect(result["final_sides"]["player"]["resources"]["economic"] > result["final_sides"]["rival"]["resources"]["economic"], "Enabled Tribute Demand must steal economic resources", failures)
	_expect(result["final_sides"]["rival"]["statuses"].get("threat", 0) == 0, "Display of Force must not grant enemy threat", failures)


static func _expect(condition: bool, message: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(message)
