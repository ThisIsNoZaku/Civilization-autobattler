class_name EventChoiceViewModel
extends RefCounted

var index: int = -1
var title: String = ""
var description: String = ""
## Deterministic, known consequences only.
var effects: PackedStringArray = []
var cards: Array[CardViewModel] = []
var available: bool = true
var unavailable_reason: String = ""
var selected: bool = false
