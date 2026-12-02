class_name SideState
extends RefCounted


static func starting_dimensions(amount: int) -> Dictionary:
	var result: Dictionary = {}
	for dimension: String in CombatState.DIMENSIONS:
		result[dimension] = amount * CombatState.SCALE
	return result


static func remaining_life_fraction(side: Dictionary) -> float:
	var minimum: float = 1.0
	for dimension: String in CombatState.DIMENSIONS:
		var maximum: int = maxi(1, int(side["max_life"].get(dimension, 100000)))
		minimum = minf(minimum, float(side["life"].get(dimension, 0)) / maximum)
	return minimum


static func total_life_fraction(side: Dictionary) -> float:
	var total: float = 0.0
	for dimension: String in CombatState.DIMENSIONS:
		var maximum: int = maxi(1, int(side["max_life"].get(dimension, 100000)))
		total += float(side["life"].get(dimension, 0)) / maximum
	return total
