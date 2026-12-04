class_name CardViewModel
extends RefCounted
## Read-only card snapshot keyed by stable instance ID. Treat as immutable once built.

enum CardState { NONE, CHARGING, READY, RESOURCE_STARVED, SUPPRESSED, DISABLED }

## -1 for offers that are not owned instances yet.
var instance_id: int = -1
var definition_id: String = ""
var display_name: String = ""
var era: int = 0
var category: String = ""
var primary_dimension: String = ""
var dimensions: PackedStringArray = []
var tags: PackedStringArray = []
var level: int = 1
var artwork_path: String = ""
var rules_text: String = ""
var abilities: Array[AbilityViewModel] = []
## Political trait id -> integer contribution.
var traits: Dictionary = {}
## -1 when in reserve.
var slot_index: int = -1
var movable: bool = false
var selected: bool = false
var enabled: bool = true
var disabled_reason: String = ""
var combat_state: CardState = CardState.NONE
var enhanced: bool = false


func secondary_dimensions() -> PackedStringArray:
	return dimensions.slice(1)


func primary_ability() -> AbilityViewModel:
	return abilities[0] if not abilities.is_empty() else null


func with_selection(value: bool) -> CardViewModel:
	var copy: CardViewModel = CardViewModel.new()
	for property: Dictionary in get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			copy.set(property.name, get(property.name))
	copy.selected = value
	return copy
