extends VBoxContainer

const CHOICE_SCENE: PackedScene = preload("res://scenes/components/event_choice.tscn")


func setup(controller: RunController, refresh: Callable) -> void:
	var model: Dictionary = controller.view()
	var title := Label.new()
	title.text = str(model.get("event_title", "A civilization takes shape"))
	title.add_theme_font_size_override("font_size", 24)
	add_child(title)
	var description := Label.new()
	description.text = str(model.get("event_description", "Choose your next development."))
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(description)
	var choices: Array = model.get("choices", [])
	for index: int in range(choices.size()):
		var choice: Dictionary = choices[index]
		var button: Button = CHOICE_SCENE.instantiate() as Button
		button.text = str(choice.get("label", "Choose")) + "\n" + str(choice.get("description", ""))
		var definition_id: String = str(choice.get("definition_id", ""))
		if definition_id.is_empty() and choice.has("target_instance_id"):
			for instance: Dictionary in model.get("owned_cards", []):
				if int(instance.get("instance_id", -1)) == int(choice["target_instance_id"]):
					definition_id = str(instance.get("definition_id", ""))
					break
		var definition: Dictionary = controller.catalog.get_card(definition_id)
		if not definition.is_empty():
			button.text += "\n" + str(definition.get("description", definition.get("abilities", [])))
			button.text += "\nPolitical traits: " + str(definition.get("traits", {}))
		button.pressed.connect(func() -> void:
			controller.choose_event(index)
			refresh.call()
		)
		add_child(button)
	var summary := Label.new()
	summary.text = "Owned cards: %d • Active capacity: %d\n%s" % [
		model.get("owned_cards", []).size(), int(model.get("active_slots", 8)),
		"Earlier-era cards remain usable. Reserve is unlimited. Upgrade levels are capped at 3."]
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(summary)
