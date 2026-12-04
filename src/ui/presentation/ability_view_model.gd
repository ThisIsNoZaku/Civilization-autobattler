class_name AbilityViewModel
extends RefCounted
## Read-only ability presentation record. Treat as immutable once built.

var ability_id: String = ""
var trigger_text: String = ""
## -1 for passive or reactive abilities; they never display a fictitious cooldown.
var cooldown_ticks: int = -1
## Combat only; -1 outside combat.
var due_tick: int = -1
var cost_text: String = ""
var effect_text: String = ""
var rules_text: String = ""
var status: String = ""
var activation_count: int = 0


func is_passive() -> bool:
	return cooldown_ticks < 0
