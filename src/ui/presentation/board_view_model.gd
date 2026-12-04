class_name BoardViewModel
extends RefCounted
## Read-only board snapshot. Active life values are next-clash capacity, not carried damage.

var civilization_name: String = ""
var era_index: int = 0
var era_name: String = ""
var encounter_index: int = 0
var encounter_count: int = 2
var encounter_name: String = ""
var encounter_description: String = ""
var is_optional: bool = false
var capacity: int = 8
## Exactly `capacity` entries; null marks an empty slot.
var active_slots: Array[CardViewModel] = []
var reserve_cards: Array[CardViewModel] = []
var government: GovernmentViewModel
var dimensions: Array[DimensionViewModel] = []
var legacy_instance_id: int = -1
var available_actions: PackedStringArray = []
var selection: int = -1
var revision: int = 0
var valid: bool = true
var invalid_reason: String = ""
var notice: String = ""


func find_card(instance_id: int) -> CardViewModel:
	for card: CardViewModel in active_slots:
		if card != null and card.instance_id == instance_id:
			return card
	for card: CardViewModel in reserve_cards:
		if card.instance_id == instance_id:
			return card
	return null


func active_count() -> int:
	var count: int = 0
	for card: CardViewModel in active_slots:
		if card != null:
			count += 1
	return count
