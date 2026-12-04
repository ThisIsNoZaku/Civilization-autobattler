class_name DimensionViewModel
extends RefCounted
## One of the four canonical dimensions. Board mode describes next-clash capacity;
## combat mode describes live values. Threat is a status, never a dimension.

var dimension_id: String = ""
var life_current: float = 0.0
var life_max: float = 0.0
var resource_current: float = 0.0
var resource_cap: float = 100.0
var baseline_generation: float = 0.0
## Unconditional, permanent generation changes known from content; never dynamic engine output.
var known_static_generation: float = 0.0
var shield: float = 0.0
var explanation: String = ""


func generation() -> float:
	return baseline_generation + known_static_generation
