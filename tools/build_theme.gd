extends SceneTree
## Regenerates the shared theme resource:
## godot --headless --path . --script res://tools/build_theme.gd


func _initialize() -> void:
	var theme := UiThemeBuilder.build()
	var error := ResourceSaver.save(theme, UiPalette.THEME_PATH)
	print("Saved %s: %s" % [UiPalette.THEME_PATH, error_string(error)])
	quit(0 if error == OK else 1)
