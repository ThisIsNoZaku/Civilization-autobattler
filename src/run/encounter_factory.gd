class_name EncounterFactory
extends RefCounted

var catalog: ContentCatalog

func _init(content: ContentCatalog) -> void:
	catalog = content

func create(era_index: int, encounter_index: int) -> Dictionary:
	var key := "optional_encounter" if encounter_index == 0 else "mandatory_encounter"
	var encounter: Dictionary = {}
	if era_index >= 0 and era_index < catalog.eras.size():
		encounter = catalog.eras[era_index].get(key, {}).duplicate(true)
	if encounter.is_empty():
		return {"id": "fallback_dominance", "name": "Era Clash", "objective": "dominance", "duration_ticks": 900}
	if not encounter.has("duration_ticks"):
		encounter.duration_ticks = 900
	return encounter
