class_name UiFormat
extends RefCounted
## Shared formatters. All player-facing numbers and generated rules text pass through here.

const TICKS_PER_SECOND: int = 10


static func t(text: String) -> String:
	return TranslationServer.translate(text)


static func number(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return str(int(roundf(value)))
	var text := "%.2f" % value
	return text.rstrip("0").rstrip(".")


static func signed(value: float) -> String:
	if value > 0.0 and not is_zero_approx(value):
		return "+" + number(value)
	if value < 0.0 and not is_zero_approx(value):
		return "-" + number(absf(value))
	return "0"


static func fixed_to_units(value: int) -> float:
	return float(value) / CombatState.SCALE


static func duration(ticks: int) -> String:
	return t("%ss") % number(float(ticks) / TICKS_PER_SECOND)


static func clock(ticks: int) -> String:
	var seconds: int = maxi(0, ticks) / TICKS_PER_SECOND
	return "%02d:%02d" % [seconds / 60, seconds % 60]


static func rate(per_second: float) -> String:
	return t("%s/s") % signed(per_second)


static func life_value(current: float, maximum: float) -> String:
	return "%s / %s" % [number(current), number(maximum)]


## Multi-resource and status costs are listed separately and never collapsed into one figure.
static func cost_text(cost: Dictionary, status_cost: Dictionary = {}, status_target: String = "self") -> String:
	var parts: PackedStringArray = []
	for dimension: String in UiGlossary.DIMENSIONS:
		if cost.has(dimension) and float(cost[dimension]) > 0.0:
			parts.append("%s %s" % [number(float(cost[dimension])), UiGlossary.resource_name(dimension)])
	var keys: Array = status_cost.keys()
	keys.sort()
	for status: Variant in keys:
		var label := "%s %s" % [number(float(status_cost[status])), UiGlossary.status_name(str(status))]
		if status_target == "enemy":
			label = t("%s (enemy)") % label
		parts.append(label)
	return t("Free") if parts.is_empty() else " + ".join(parts)


static func is_passive(ability: Dictionary) -> bool:
	return str(ability.get("trigger", "timer")) != "timer"


static func trigger_text(ability: Dictionary) -> String:
	match str(ability.get("trigger", "timer")):
		"timer":
			return t("Every %s") % duration(int(ability.get("cooldown_ticks", 10)))
		"battle_start":
			return t("At clash start")
		"event_count":
			var every: int = maxi(1, int(ability.get("every", 1)))
			var tag := _event_tag_text(str(ability.get("event_tag", "activation")))
			return t("After every %s") % tag if every == 1 else t("After every %s %s") % [_ordinal(every), tag]
		"life_threshold":
			var dimension := str(ability.get("dimension", "military"))
			var prefix := t("Once") + " " if bool(ability.get("once", true)) else ""
			return prefix + t("when %s falls to %s") % [UiGlossary.life_name(dimension), number(float(ability.get("threshold", 50)))]
	return t("Passive")


static func ability_text(ability: Dictionary, level: int = 1) -> String:
	var effects: PackedStringArray = []
	for effect: Dictionary in ability.get("effects", ability.get("ops", [])):
		effects.append(effect_text(effect, level))
	return "; ".join(effects)


## Full one-line rules: trigger, cost and effects.
static func ability_rules(ability: Dictionary, level: int = 1) -> String:
	var cost := cost_text(ability.get("cost", {}), ability.get("status_cost", {}), str(ability.get("status_cost_target", "self")))
	var prefix := trigger_text(ability)
	if cost != t("Free"):
		prefix += t(", spend %s") % cost
	var conditions := conditions_text(ability.get("conditions", []))
	if not conditions.is_empty():
		prefix += " " + conditions
	return "%s: %s." % [prefix, ability_text(ability, level)]


static func effect_text(effect: Dictionary, level: int = 1) -> String:
	var op := str(effect.get("op", ""))
	var dimension := str(effect.get("dimension", ""))
	var amount := effect_amount(effect, level)
	var amount_text := number(amount)
	var target := str(effect.get("target", "self"))
	var text := ""
	match op:
		"damage_life":
			text = t("deal %s %s damage to %s") % [amount_text, UiGlossary.life_name(dimension), target_text(target)]
		"heal_life":
			text = t("restore %s %s") % [amount_text, UiGlossary.life_name(dimension)]
			if target != "self":
				text += " " + t("to %s") % target_text(target)
		"gain_resource":
			text = t("gain %s %s") % [amount_text, UiGlossary.resource_name(dimension)] if dimension != "lowest" \
				else t("gain %s of your lowest resource") % amount_text
			if target != "self":
				text += " " + t("for %s") % target_text(target)
		"drain_resource":
			text = t("drain %s %s from %s") % [amount_text, UiGlossary.resource_name(dimension), target_text(target)]
		"steal_resource":
			text = t("steal %s %s from %s") % [amount_text, UiGlossary.resource_name(dimension), target_text(target)]
		"add_status":
			var status := UiGlossary.status_name(str(effect.get("status", "")))
			text = t("gain %s %s") % [amount_text, status] if target == "self" else t("apply %s %s to %s") % [amount_text, status, target_text(target)]
		"remove_status":
			text = t("remove %s %s from %s") % [amount_text, UiGlossary.status_name(str(effect.get("status", ""))), target_text(target)]
		"suppress_card":
			text = t("suppress %s") % selector_text(effect)
		"modify_cooldown":
			var factor := float(effect.get("factor", 1.0))
			var change := int(roundf(absf(1.0 - factor) * 100.0))
			text = (t("speed up %s by %d%%") if factor < 1.0 else t("slow %s by %d%%")) % [selector_text(effect), change]
		"modify_generation":
			text = t("%s %s generation") % [rate(amount), UiGlossary.resource_name(dimension)]
			if target != "self":
				text += " " + t("for %s") % target_text(target)
		"modify_damage":
			text = t("increase damage by %s%%") % number(amount * 100.0 if amount < 1.0 else amount)
		"change_loyalty":
			text = t("%s loyalty for %s") % [signed(amount), target_text(target)]
		"activate_card":
			text = t("activate %s") % selector_text(effect)
		"shield":
			text = t("shield %s %s") % [amount_text, UiGlossary.life_name(dimension)]
		_:
			# Content validation rejects unknown operations; never render them as blank rules.
			text = t("[unknown effect: %s]") % op
	if effect.has("duration_ticks"):
		text += " " + t("for %s") % duration(int(effect["duration_ticks"]))
	var status_cost: Dictionary = effect.get("status_cost", {})
	if not status_cost.is_empty():
		text += " " + t("by spending %s") % cost_text({}, status_cost, str(effect.get("status_cost_target", "self")))
	var conditions := conditions_text(effect.get("conditions", []))
	if not conditions.is_empty():
		text += " " + conditions
	return text


## Uses the simulation's own level-scaling arithmetic so displayed amounts match combat.
static func effect_amount(effect: Dictionary, level: int = 1) -> float:
	var raw: Variant = effect.get("amount", effect.get("value", 0))
	return fixed_to_units(EffectExecutor.amount(raw, maxi(1, level), bool(effect.get("scalable", false))))


static func target_text(target: String) -> String:
	match target:
		"self":
			return t("your civilization")
		"enemy":
			return t("the enemy")
		"self_ally":
			return t("your allies")
		"enemy_ally":
			return t("enemy allies")
	return t(target.replace("_", " "))


static func selector_text(effect: Dictionary) -> String:
	var owner := t("your") if str(effect.get("target", "self")) == "self" else t("the enemy's")
	match str(effect.get("selector", "")):
		"highest_cost_card":
			return t("%s highest-cost card") % owner
		"highest_damage_card":
			return t("%s highest-damage card") % owner
		"tagged_card":
			return t("%s %s card") % [owner, UiGlossary.tag_name(str(effect.get("tag", "")))]
	return t("%s cards") % owner


static func conditions_text(conditions: Variant) -> String:
	if not conditions is Array or conditions.is_empty():
		return ""
	var parts: PackedStringArray = []
	for condition: Variant in conditions:
		if condition is Dictionary:
			parts.append(condition_text(condition))
	return t("if %s") % t(" and ").join(parts)


static func condition_text(condition: Dictionary) -> String:
	var owner := t("the enemy has") if str(condition.get("target", "self")) == "enemy" else t("you have")
	var amount := number(float(condition.get("amount", condition.get("value", condition.get("threshold", 1)))))
	match str(condition.get("type", "")):
		"resource_at_least":
			return t("%s at least %s %s") % [owner, amount, UiGlossary.resource_name(str(condition.get("resource", condition.get("dimension", ""))))]
		"life_below":
			return t("%s is below %s") % [UiGlossary.life_name(str(condition.get("dimension", ""))), amount]
		"life_above":
			return t("%s is above %s") % [UiGlossary.life_name(str(condition.get("dimension", ""))), amount]
		"status_at_least":
			return t("%s at least %s %s") % [owner, amount, UiGlossary.status_name(str(condition.get("status", "")))]
		"has_tag":
			return t("%s an active %s card") % [owner, UiGlossary.tag_name(str(condition.get("tag", "")))]
		"ally_count_at_least":
			return t("%s at least %s loyal allies") % [owner, amount]
		"government_is":
			return t("the government is %s") % str(condition.get("government_id", condition.get("value", ""))).replace("_", " ").capitalize()
		"military_strength_greater":
			return t("your military strength is greater")
	return t("a condition is met")


const VICTORY_TITLES: Dictionary = {
	"military": "Military Conquest", "economic": "Economic Dominance",
	"diplomatic": "Diplomatic Subjugation", "cultural": "Cultural Assimilation"}


## Names the outcome from recorded result data only; never inferred from playback.
static func outcome_title(result: Dictionary) -> String:
	var winner := str(result.get("winner", "draw"))
	var reason := str(result.get("reason", ""))
	if winner == "draw":
		return t("Draw")
	var prefix := t("Victory") if winner == "player" else t("Defeat")
	match reason:
		"zero_life":
			var loser := "rival" if winner == "player" else "player"
			var life: Dictionary = result.get("final_sides", {}).get(loser, {}).get("life", {})
			for dimension: String in UiGlossary.DIMENSIONS:
				if life.has(dimension) and float(life[dimension]) <= 0.0:
					return "%s: %s" % [prefix, t(VICTORY_TITLES[dimension])]
			return prefix
		"objective":
			return "%s: %s" % [prefix, t("objective achieved")]
		"timeout":
			return "%s: %s" % [prefix, t("time expired")]
	return prefix


static func outcome_reason(result: Dictionary) -> String:
	match str(result.get("reason", "")):
		"zero_life":
			return t("A life dimension was depleted.")
		"objective":
			return t("The encounter objective was resolved.")
		"timeout":
			return t("Time expired; the lowest remaining life fraction decided the clash, then total life.")
	return ""


## `source_names` maps "side:source_id" to display names; `side_names` maps side ids to civilization names.
static func combat_event_text(event: Dictionary, source_names: Dictionary, side_names: Dictionary) -> String:
	var side := str(event.get("side", ""))
	var actor := str(side_names.get(side, side.capitalize()))
	var source := str(source_names.get("%s:%s" % [side, str(event.get("source", ""))], ""))
	var subject := "%s (%s)" % [actor, source] if not source.is_empty() else actor
	var target := str(side_names.get(str(event.get("target", "")), str(event.get("target", "")).capitalize()))
	var amount := number(float(event.get("amount", 0)))
	var dimension := str(event.get("dimension", event.get("resource", "")))
	match str(event.get("tag", "")):
		"activation":
			return t("%s activated") % subject
		"damage":
			return t("%s dealt %s %s damage to %s") % [subject, amount, UiGlossary.life_name(dimension), target]
		"heal":
			return t("%s restored %s %s") % [subject, amount, UiGlossary.life_name(dimension)]
		"shield":
			return t("%s shielded %s %s") % [subject, amount, UiGlossary.life_name(dimension)]
		"steal":
			return t("%s stole %s %s from %s") % [subject, amount, UiGlossary.resource_name(dimension), target]
		"resource_gain":
			return t("%s gained %s %s") % [subject, amount, UiGlossary.resource_name(dimension)]
		"resource_loss":
			return t("%s drained %s %s from %s") % [subject, amount, UiGlossary.resource_name(dimension), target]
		"ally_upkeep":
			return t("%s paid %s %s upkeep") % [subject, amount, UiGlossary.resource_name(dimension)]
		"status_added", "threat":
			return t("%s added %s %s to %s") % [subject, amount, UiGlossary.status_name(str(event.get("status", "threat"))), target]
		"status_removed", "status_expired":
			return t("%s lost %s %s") % [target if not target.is_empty() else actor, amount, UiGlossary.status_name(str(event.get("status", "")))]
		"loyalty_changed":
			return t("%s loyalty is now %s") % [subject, number(float(event.get("loyalty", event.get("amount", 0))))]
		"card_suppressed":
			return t("%s suppressed a card of %s") % [subject, target]
		"cooldown_modified":
			return t("%s changed cooldowns") % subject
		"generation_modified":
			return t("%s changed %s generation by %s") % [subject, UiGlossary.resource_name(dimension), rate(float(event.get("amount", 0)))]
		"validation_warning":
			return t("Simulation warning: %s") % str(event.get("code", ""))
	return "%s: %s" % [subject, str(event.get("tag", "")).replace("_", " ")]


static func escape_bbcode(text: String) -> String:
	return text.replace("[", "[lb]")


static func _ordinal(value: int) -> String:
	match value:
		2:
			return t("2nd")
		3:
			return t("3rd")
	return t("%dth") % value


static func _event_tag_text(tag: String) -> String:
	if tag == "activation":
		return t("card activation")
	if tag.ends_with("_activation"):
		var dimension := tag.trim_suffix("_activation")
		return t("%s activation") % UiGlossary.dimension_name(dimension).to_lower()
	return t("%s activation") % UiGlossary.tag_name(tag).to_lower()
