extends RefCounted
## Deterministic board-phase controllers for UI tests and layout review.
## Covers 8/10/12-slot eras, multi-ability cards, long names, empty reserve and full boards.

const LONG_NAME := "The Most Serene and Everlasting Confederation of the Northern Rivers"


static func controller(catalog: ContentCatalog, era_index: int = 0, save_name: String = "fixture") -> RunController:
	var run := RunController.new(catalog, "user://tests/%s.json" % save_name, "user://tests/%s_ghosts" % save_name)
	run.new_run(4242, LONG_NAME)
	while run.state.phase == "event":
		run.choose_event(0)
	run.state.era_index = era_index
	return run


## Fills the board to capacity, granting extra cards (max two copies each) as needed.
static func fill_board(run: RunController) -> void:
	var capacity: int = RunController.ACTIVE_SLOTS[run.state.era_index]
	var ids: Array[int] = []
	var copies: Dictionary = {}
	for card: CardInstance in run.state.civilization.owned_cards:
		if ids.size() < capacity and int(copies.get(card.definition_id, 0)) < 2:
			ids.append(card.instance_id)
			copies[card.definition_id] = int(copies.get(card.definition_id, 0)) + 1
	var definitions: Array = run.catalog.cards.keys()
	definitions.sort()
	for id: Variant in definitions:
		if ids.size() >= capacity:
			break
		if int(copies.get(str(id), 0)) == 0:
			ids.append(run._grant(str(id)).instance_id)
			copies[str(id)] = 1
	run.set_board(ids)


## Puts every owned card on the board (up to capacity) so the reserve is empty when possible.
static func empty_reserve(run: RunController) -> void:
	var ids: Array[int] = []
	for card: CardInstance in run.state.civilization.owned_cards:
		ids.append(card.instance_id)
	var capacity: int = RunController.ACTIVE_SLOTS[run.state.era_index]
	while ids.size() > capacity:
		run.state.civilization.owned_cards.remove_at(run.state.civilization.owned_cards.size() - 1)
		ids.pop_back()
	run.set_board(ids)


static func multi_ability_definition(catalog: ContentCatalog) -> String:
	var ids: Array = catalog.cards.keys()
	ids.sort()
	for id: Variant in ids:
		if (catalog.get_card(str(id)).get("abilities", []) as Array).size() >= 2:
			return str(id)
	return ""
