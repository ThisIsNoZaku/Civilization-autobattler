class_name EffectExecutor
extends RefCounted
## Shared arithmetic policy: scalable operations alone receive level scaling.


static func amount(raw: Variant, level: int, scalable: bool) -> int:
	var base: int = 0
	if raw is Array:
		base = 0 if raw.is_empty() else CombatState.fixed(raw[mini(level - 1, raw.size() - 1)])
	elif raw is Dictionary:
		base = CombatState.fixed(float(raw.get("base", raw.get("value", 0))) + float(raw.get("per_level", 0)) * (level - 1))
	else:
		base = CombatState.fixed(raw)
	if not scalable:
		return base
	var scaled: float = base * (1.0 + 0.25 * (level - 1))
	# Explicit fractional parameters (e.g. generation rates) retain precision.
	if base % CombatState.SCALE != 0:
		return int(floor(scaled))
	return int(floor(scaled / CombatState.SCALE)) * CombatState.SCALE


static func damage_multiplier(additive_bonus: float) -> float:
	return clampf(1.0 + additive_bonus, 0.0, 3.0)
