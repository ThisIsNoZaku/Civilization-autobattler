class_name CombatEvent
extends RefCounted


static func create(tick: int, sequence: int, side: String, side_index: int, tag: String, data: Dictionary, depth: int) -> Dictionary:
	var event: Dictionary = data.duplicate(true)
	event.merge({"tick": tick, "sequence": sequence, "side": side, "side_index": side_index, "tag": tag, "depth": depth}, true)
	return event


static func matches(tag: String, event: Dictionary) -> bool:
	return str(event.get("tag", "")) == tag or tag in event.get("tags", [])
