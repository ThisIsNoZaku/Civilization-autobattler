class_name Dimensions
extends RefCounted

enum Type { MILITARY, ECONOMIC, DIPLOMATIC, CULTURAL }

const NAMES: Array[String] = ["military", "economic", "diplomatic", "cultural"]

static func to_name(dimension: Type) -> String:
	return NAMES[int(dimension)]

static func from_name(dimension: String) -> int:
	return NAMES.find(dimension)

static func zero() -> Dictionary:
	var result: Dictionary = {}
	for dimension in NAMES:
		result[dimension] = 0
	return result

static func normalized(value: Dictionary) -> Dictionary:
	var result: Dictionary = zero()
	for dimension in NAMES:
		result[dimension] = int(value.get(dimension, 0))
	return result
