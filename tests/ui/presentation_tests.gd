extends RefCounted
## Presentation-layer tests: formatting, view-model construction and navigation mapping.

const Fixture := preload("res://tests/ui/fixtures/board_fixture.gd")


static func run(catalog: ContentCatalog) -> Array[String]:
	var failures: Array[String] = []
	_check(failures, UiFormat.clock(605) == "01:00", "clock must format ticks as MM:SS")
	_check(failures, UiFormat.rate(-0.5) == "-0.5/s" and UiFormat.rate(1) == "+1/s", "rate must be signed per second")
	_check(failures, UiFormat.cost_text({}) == "Free", "empty cost must read Free")
	_check(failures, UiFormat.cost_text({"military": 3, "economic": 2}) == "3 Command + 2 Wealth",
		"multi-resource costs must list each resource in canonical order")
	_check(failures, UiFormat.cost_text({}, {"threat": 1}, "enemy").contains("(enemy)"), "enemy status costs must be labelled")
	_check(failures, UiFormat.effect_text({"op": "made_up_op"}).contains("unknown effect"), "unknown effects must be visible, not silent")
	_check(failures, UiFormat.outcome_title({"winner": "draw"}) == "Draw", "draws must be named as draws")
	_check(failures, UiFormat.outcome_title({"winner": "player", "reason": "zero_life",
		"final_sides": {"rival": {"life": {"military": 10, "economic": 0}}}}).contains("Economic Dominance"),
		"zero-life victories must name the depleted dimension")
	_check(failures, UiGlossary.placeholder_art_path("no_such_category").ends_with("unknown.svg"), "missing art must fall back to unknown placeholder")
	_check(failures, UiGlossary.icon("no_such_icon") == null, "missing icons must return null instead of failing")

	var factory := ViewModelFactory.new(catalog)
	var passive := factory.ability_view({"trigger": "battle_start", "effects": []})
	_check(failures, passive.is_passive() and passive.cooldown_ticks == -1, "passive abilities must not show a cooldown")

	for era: int in [0, 1, 2]:
		var run: RunController = Fixture.controller(catalog, era, "presentation_%d" % era)
		var board := factory.board(run, run.state.civilization.active_instance_ids)
		var expected: int = RunController.ACTIVE_SLOTS[era]
		_check(failures, board.active_slots.size() == expected, "era %d board must expose exactly %d slots" % [era, expected])
		_check(failures, board.dimensions.size() == 4 and board.dimensions[0].dimension_id == "military"
			and board.dimensions[3].dimension_id == "cultural", "dimensions must be in canonical order")
		_cleanup("presentation_%d" % era)

	var run: RunController = Fixture.controller(catalog, 0, "presentation")
	var committed: Array[int] = run.state.civilization.active_instance_ids.duplicate()
	var revision := run.revision
	var partial: Array[int] = committed.slice(0, 3)
	var preview := run.preview_board(partial)
	_check(failures, bool(preview.valid) and run.state.civilization.active_instance_ids == committed and run.revision == revision,
		"preview_board must not mutate committed state")
	var empty_board := factory.board(run, [] as Array[int])
	_check(failures, empty_board.active_count() == 0 and empty_board.active_slots.size() == 8 and not empty_board.valid,
		"an empty pending board must render empty slots and be invalid to confirm")
	var duplicates: Array[int] = []
	var definition := run.state.civilization.owned_cards[0].definition_id
	for index: int in range(3):
		duplicates.append(run._grant(definition).instance_id)
	_check(failures, not bool(run.preview_board(duplicates).valid), "copy cap must be enforced in previews")
	var long_board := factory.board(run, committed)
	_check(failures, long_board.civilization_name == Fixture.LONG_NAME.left(40), "civilization name must flow (capped at 40 chars) into the board model")
	var multi := Fixture.multi_ability_definition(catalog)
	if not multi.is_empty():
		_check(failures, factory.offer(multi).abilities.size() >= 2, "multi-ability cards must expose every ability")
	run.state.phase = "event"
	run.state.pending_event = {"choices": [{"label": "Grant", "action": "grant", "definition_id": definition}]}
	var choices := factory.event_choices(run)
	_check(failures, choices.size() == 1 and choices[0].cards.size() == 1 and not choices[0].effects.is_empty(),
		"event choices must describe the offered card and its consequence")
	_cleanup("presentation")

	_check(failures, NavigationController.screen_path("board").ends_with("board.tscn")
		and NavigationController.screen_path("finished") == NavigationController.screen_path("results")
		and NavigationController.screen_path("menu").ends_with("main_menu.tscn"), "phases must map to screens")
	_check(failures, UiLayout.mode_for_width(1920) == UiLayout.Mode.WIDE and UiLayout.mode_for_width(1100) == UiLayout.Mode.COMPACT
		and UiLayout.mode_for_width(800) == UiLayout.Mode.TABLET and UiLayout.mode_for_width(600) == UiLayout.Mode.NARROW,
		"layout breakpoints must follow logical width")
	_check(failures, is_equal_approx(UiLayout.effective_scale(Vector2(1280, 720)), 0.8),
		"small windows must clamp to the minimum readable scale")
	return failures


static func _check(failures: Array[String], condition: bool, message: String) -> void:
	if not condition:
		failures.append("presentation: " + message)


static func _cleanup(name: String) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://tests/%s.json" % name))
