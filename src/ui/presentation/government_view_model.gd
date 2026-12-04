class_name GovernmentViewModel
extends RefCounted

var id: String = ""
var name: String = ""
var emblem_path: String = ""
var ability_texts: PackedStringArray = []
var trait_scores: Dictionary = {}
## Government-specific requirement thresholds (trait -> minimum), when declared.
var trait_thresholds: Dictionary = {}
var contributing_card_ids: Array[int] = []
var contributing_card_names: PackedStringArray = []
## -1 when not implemented by the resolver.
var stability_score: int = -1
var eligibility_explanation: String = ""
## Eligible alternatives reported by the resolver: [{id, name, score}].
var potential_transitions: Array[Dictionary] = []
