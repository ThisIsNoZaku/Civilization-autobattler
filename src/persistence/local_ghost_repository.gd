class_name LocalGhostRepository
extends GhostRepository

func _init(content: ContentCatalog, ghost_path: String = "user://ghosts/ghosts.json") -> void:
	super(content, ghost_path)

func save_snapshot(snapshot: Dictionary) -> bool:
	if not valid_snapshot(snapshot):
		notice = "The local ghost snapshot was rejected."
		return false
	var snapshots := _user_snapshots()
	for index in range(snapshots.size() - 1, -1, -1):
		if snapshots[index].ghost_id == snapshot.ghost_id:
			snapshots.remove_at(index)
	snapshots.append(snapshot.duplicate(true))
	if snapshots.size() > 200:
		snapshots = snapshots.slice(snapshots.size() - 200)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var file := FileAccess.open(path + ".pending", FileAccess.WRITE)
	if file == null:
		notice = "Unable to save the local ghost."
		return false
	file.store_string(JSON.stringify({"schema_version": 1, "content_version": "0.1", "snapshots": snapshots}))
	file.close()
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(path + ".pending"), ProjectSettings.globalize_path(path)) != OK:
		notice = "Unable to finalize the local ghost."
		return false
	notice = ""
	return true

func _user_snapshots() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not FileAccess.file_exists(path):
		return result
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > 4194304:
		return result
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK:
		return result
	var data: Variant = parser.data
	if not data is Dictionary or data.get("schema_version") != 1 or data.get("content_version") != "0.1" or not data.get("snapshots") is Array:
		return result
	for snapshot in data.snapshots:
		if snapshot is Dictionary and valid_snapshot(snapshot):
			result.append(GhostSnapshot.from_dict(snapshot).to_dict())
	return result
