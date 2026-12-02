class_name CardInstance
extends RefCounted

var definition_id: String = ""
var instance_id: int = 0
var level: int = 1
var slot_index: int = -1

func _init(card_id: String = "", id: int = 0, card_level: int = 1, slot: int = -1) -> void:
	definition_id = card_id
	instance_id = id
	level = card_level
	slot_index = slot

func to_dict() -> Dictionary:
	return {"definition_id": definition_id, "instance_id": instance_id, "level": level, "slot_index": slot_index}

static func from_dict(data: Dictionary) -> CardInstance:
	return CardInstance.new(str(data.get("definition_id", "")), int(data.get("instance_id", 0)), int(data.get("level", 1)), int(data.get("slot_index", -1)))
