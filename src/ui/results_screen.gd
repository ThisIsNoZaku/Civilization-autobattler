extends VBoxContainer


func setup(controller: RunController, refresh: Callable) -> void:
	var model: Dictionary = controller.view()
	var finished: bool = str(model.get("phase", "")) == "finished"
	var results: Array = model.get("era_results", [])
	var wins: int = 0
	for entry: Variant in results:
		if (entry is Dictionary and str(entry.get("winner", "")) == "player") or str(entry) == "player":
			wins += 1
	var title := Label.new()
	title.add_theme_font_size_override("font_size", 26)
	if finished:
		title.text = "Perfect civilization!" if wins == 4 else ("A successful civilization" if wins >= 3 else "Your civilization endures")
	else:
		title.text = "Conflict resolved"
	add_child(title)
	var summary := Label.new()
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.text = "Era record: %d / %d wins\n%s" % [wins, results.size(),
		"Three wins are success; four are perfect. No combat damage carries between encounters."]
	if not controller.last_combat.is_empty():
		summary.text += "\nLast conflict: %s (%s) at %.1fs" % [
			str(controller.last_combat.get("winner", "draw")),
			str(controller.last_combat.get("reason", "")),
			float(controller.last_combat.get("elapsed_ticks", 0)) / 10.0]
	add_child(summary)
	if not finished:
		var next := Button.new()
		next.text = "Continue civilization"
		next.pressed.connect(func() -> void:
			controller.continue_run()
			refresh.call()
		)
		add_child(next)
	var history_label := Label.new()
	history_label.text = "Civilization history"
	history_label.add_theme_font_size_override("font_size", 20)
	add_child(history_label)
	var history := RichTextLabel.new()
	history.fit_content = true
	history.custom_minimum_size.y = 200
	var entries: PackedStringArray = []
	for entry: Variant in model.get("history", []):
		entries.append(JSON.stringify(entry) if entry is Dictionary else str(entry))
	history.text = "\n".join(entries)
	add_child(history)
