class_name CombatViewModel
extends RefCounted
## One combatant's projected state at a playback tick.

var side_id: String = ""
var name: String = ""
var government_name: String = ""
var current_tick: int = 0
var dimensions: Array[DimensionViewModel] = []
## Status id -> displayed stack amount.
var statuses: Dictionary = {}
var objective: String = ""
