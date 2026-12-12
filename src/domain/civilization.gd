class_name Civilization
extends RefCounted

var owned_cards: Array[CardInstance] = []
var active_instance_ids: Array[int] = []
var government: Dictionary = {"id": "council"}
var legacy: Dictionary = {}
var civilization_id: String = ""
var profile_id: String = ""
var name: String = "Your civilization"
var government_id: String:
	get:
		return str(government.get("id", "council"))
	set(value):
		government["id"] = value

func find_card(id: int) -> CardInstance:
	for card in owned_cards:
		if card.instance_id == id:
			return card
	return null

func active_cards() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for id in active_instance_ids:
		var card := find_card(id)
		if card != null:
			result.append(card.to_dict())
	return result

func to_dict() -> Dictionary:
	var cards: Array[Dictionary] = []
	for card in owned_cards:
		cards.append(card.to_dict())
	return {"civilization_id": civilization_id, "profile_id": profile_id, "name": name, "owned_cards": cards, "active_instance_ids": active_instance_ids.duplicate(), "government_id": government_id, "government": government.duplicate(true), "legacy": legacy.duplicate(true)}

static func from_dict(data: Dictionary) -> Civilization:
	var result := Civilization.new()
	result.civilization_id = str(data.get("civilization_id", ""))
	result.profile_id = str(data.get("profile_id", ""))
	result.name = str(data.get("name", "Your civilization"))
	for card in data.get("owned_cards", []):
		result.owned_cards.append(CardInstance.from_dict(card))
	for id in data.get("active_instance_ids", []):
		result.active_instance_ids.append(int(id))
	result.government = data.get("government", {"id": str(data.get("government_id", "council"))}).duplicate(true)
	result.legacy = data.get("legacy", {}).duplicate(true)
	return result
