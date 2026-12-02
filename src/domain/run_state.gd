class_name RunState
extends RefCounted

const SCHEMA_VERSION: int = 1
const CONTENT_VERSION: String = "0.1"
var run_id: String = ""
var seed_value: int = 0
var rng_state: String = ""
var phase: String = "event"
var era_index: int = 0
var encounter_index: int = 0
var event_index: int = 0
var next_instance_id: int = 1
var civilization: Civilization = Civilization.new()
var pending_event: Dictionary = {}
var era_results: Array[Dictionary] = []
var history: Array[Dictionary] = []
var latest_result: Dictionary = {}

func to_dict() -> Dictionary:
	return {
		"schema_version": SCHEMA_VERSION, "content_version": CONTENT_VERSION,
		"run_id": run_id, "seed": str(seed_value), "rng_state": rng_state,
		"phase": phase, "era_index": era_index, "encounter_index": encounter_index,
		"event_index": event_index, "next_instance_id": next_instance_id,
		"civilization": civilization.to_dict(), "pending_event": pending_event.duplicate(true),
		"era_results": era_results.duplicate(true), "history": history.duplicate(true),
		"latest_result": latest_result.duplicate(true)
	}

static func from_dict(data: Dictionary) -> RunState:
	var result := RunState.new()
	result.run_id = str(data.get("run_id", ""))
	result.seed_value = int(data.get("seed", "0"))
	result.rng_state = str(data.get("rng_state", ""))
	result.phase = str(data.get("phase", "event"))
	result.era_index = int(data.get("era_index", 0))
	result.encounter_index = int(data.get("encounter_index", 0))
	result.event_index = int(data.get("event_index", 0))
	result.next_instance_id = int(data.get("next_instance_id", 1))
	result.civilization = Civilization.from_dict(data.get("civilization", {}))
	result.pending_event = data.get("pending_event", {}).duplicate(true)
	for choice in result.pending_event.get("choices", []):
		if choice.has("target_instance_id"):
			choice.target_instance_id = int(choice.target_instance_id)
	for entry in data.get("era_results", []):
		result.era_results.append(entry.duplicate(true))
	for entry in data.get("history", []):
		result.history.append(entry.duplicate(true))
	result.latest_result = data.get("latest_result", {}).duplicate(true)
	return result
