class_name GhostRepository
extends RefCounted

var catalog: ContentCatalog
var path: String
var notice: String = ""
var _bundled_snapshots: Array[Dictionary] = []

func _init(content: ContentCatalog, ghost_path: String = "user://ghosts/ghosts.json") -> void:
	catalog = content
	path = ghost_path
	_bundled_snapshots.assign(catalog.ghosts.duplicate(true))

func valid_snapshot(snapshot: Dictionary) -> bool:
	if snapshot.get("schema_version") != 1 or snapshot.get("content_version") != "0.1":
		return false
	if not snapshot.get("ghost_id") is String or str(snapshot.ghost_id).is_empty() or not snapshot.get("display_name") is String:
		return false
	if not SaveRepository._integer_in(snapshot.get("era_index"), 0, 3) or not snapshot.get("active_cards") is Array:
		return false
	if not snapshot.get("government_id") is String or not snapshot.get("initial_modifiers") is Dictionary or not snapshot.get("seed_metadata") is Dictionary:
		return false
	if not SaveRepository.valid_modifiers(snapshot.initial_modifiers):
		return false
	var slots: int = [8, 8, 10, 12][int(snapshot.era_index)]
	if snapshot.active_cards.is_empty() or snapshot.active_cards.size() > slots:
		return false
	var ids: Dictionary = {}
	var positions: Dictionary = {}
	var definitions: Dictionary = {}
	for card in snapshot.active_cards:
		if not card is Dictionary or not card.get("definition_id") is String:
			return false
		for key in card:
			if key not in ["definition_id", "instance_id", "level", "slot_index"]:
				return false
		var definition := catalog.get_card(card.definition_id)
		if definition.is_empty() or int(definition.get("era", 0)) > int(snapshot.era_index):
			return false
		if not SaveRepository._integer_in(card.get("instance_id"), 1, 1000000) or not SaveRepository._integer_in(card.get("level"), 1, 3) or not SaveRepository._integer_in(card.get("slot_index"), 0, slots - 1):
			return false
		if ids.has(int(card.instance_id)) or positions.has(int(card.slot_index)):
			return false
		ids[int(card.instance_id)] = true
		positions[int(card.slot_index)] = true
		definitions[card.definition_id] = int(definitions.get(card.definition_id, 0)) + 1
		if int(definitions[card.definition_id]) > 2:
			return false
	var resolved := GovernmentResolver.new(catalog).resolve(snapshot.active_cards, int(snapshot.era_index), str(snapshot.government_id))
	return str(resolved.get("id", "")) == str(snapshot.government_id)

func save_snapshot(snapshot: Dictionary) -> bool:
	if not valid_snapshot(snapshot):
		notice = "The local ghost snapshot was rejected."
	return false

func select_opponent(era: int, own_run_id: String, rng: RandomNumberGenerator, _fallback: Dictionary = {}) -> Dictionary:
	notice = ""
	var alternatives: Array[Dictionary] = []
	var snapshots: Array = catalog.ghosts.duplicate(true)
	snapshots.append_array(_user_snapshots())
	for snapshot in snapshots:
		if snapshot is Dictionary and valid_snapshot(snapshot) and int(snapshot.era_index) == era:
			if str(snapshot.get("seed_metadata", {}).get("run_id", "")) != own_run_id and not str(snapshot.ghost_id).begins_with(own_run_id + ":"):
				alternatives.append(snapshot)
	if not alternatives.is_empty():
		return GhostSnapshot.from_dict(alternatives[rng.randi_range(0, alternatives.size() - 1)]).to_dict()
	var fixtures: Array[Dictionary] = []
	for snapshot in _bundled_snapshots:
		if valid_snapshot(snapshot) and int(snapshot.era_index) == era:
			fixtures.append(snapshot)
	if not fixtures.is_empty():
		notice = "No suitable local opponent was available; using a bundled same-era ghost."
		return GhostSnapshot.from_dict(fixtures[rng.randi_range(0, fixtures.size() - 1)]).to_dict()
	notice = "No valid same-era bundled ghost is available."
	return {}

func _user_snapshots() -> Array[Dictionary]:
	return []
