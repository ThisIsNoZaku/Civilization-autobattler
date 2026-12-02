class_name CombatState
extends RefCounted

const SCALE: int = 1000
const TICKS_PER_SECOND: int = 10
const MAX_TICKS: int = 900
const MAX_ACTIVATIONS_PER_TICK: int = 128
const MAX_REACTION_DEPTH: int = 8
const DIMENSIONS: Array[String] = ["military", "economic", "diplomatic", "cultural"]


static func displayed(fixed: Dictionary) -> Dictionary:
	var output: Dictionary = {}
	var keys: Array = fixed.keys()
	keys.sort()
	for key: Variant in keys:
		output[str(key).to_lower()] = float(fixed[key]) / SCALE
	return output


static func fixed(value: Variant) -> int:
	return int(round(float(value) * SCALE)) if value is float or value is int else 0
