class_name UiGlossary
extends RefCounted
## Central player-facing vocabulary. Labels pass through TranslationServer for localization.

const DIMENSIONS: Array[String] = ["military", "economic", "diplomatic", "cultural"]
const DIMENSION_NAMES: Dictionary = {
	"military": "Military", "economic": "Economic", "diplomatic": "Diplomatic", "cultural": "Cultural"}
const LIFE_NAMES: Dictionary = {
	"military": "Sovereignty", "economic": "Prosperity", "diplomatic": "Legitimacy", "cultural": "Identity"}
const RESOURCE_NAMES: Dictionary = {
	"military": "Command", "economic": "Wealth", "diplomatic": "Influence", "cultural": "Inspiration"}
const STATUS_NAMES: Dictionary = {
	"threat": "Threat", "devastation": "Devastation", "dependency": "Dependency",
	"isolation": "Isolation", "unrest": "Unrest"}
const STATUS_DESCRIPTIONS: Dictionary = {
	"threat": "Military pressure (max 20). Decays by 1 every 5 seconds; coercive abilities can spend it.",
	"devastation": "Reduces Wealth generation by 3% per stack, up to 30% (max 10). Decays by 1 every 10 seconds.",
	"dependency": "Increases Wealth costs by 3% per stack, up to 30% (max 10). Decays by 1 every 10 seconds.",
	"isolation": "Reduces ally output by 3% per stack, up to 30% (max 10). Decays by 1 every 10 seconds.",
	"unrest": "Reduces Command generation by 3% per stack, up to 30% (max 10). Decays by 1 every 10 seconds.",
}
const ERA_NUMERALS: Array[String] = ["I", "II", "III", "IV"]
const ERA_NAMES: Array[String] = ["Classical", "Medieval", "Renaissance", "Modern"]
const ICON_DIRECTORY := "res://assets/ui/icons/"
const PLACEHOLDER_DIRECTORY := "res://assets/ui/placeholders/"

static var _icons: Dictionary = {}


static func t(text: String) -> String:
	return TranslationServer.translate(text)


static func dimension_name(dimension_id: String) -> String:
	return t(DIMENSION_NAMES.get(dimension_id, dimension_id.capitalize()))


static func life_name(dimension_id: String) -> String:
	return t(LIFE_NAMES.get(dimension_id, dimension_id.capitalize()))


static func resource_name(dimension_id: String) -> String:
	if dimension_id == "lowest":
		return t("lowest resource")
	return t(RESOURCE_NAMES.get(dimension_id, dimension_id.capitalize()))


static func status_name(status_id: String) -> String:
	return t(STATUS_NAMES.get(status_id, status_id.replace("_", " ").capitalize()))


static func status_description(status_id: String) -> String:
	return t(STATUS_DESCRIPTIONS.get(status_id, ""))


static func category_name(category: String) -> String:
	return t(category.capitalize())


static func trait_name(trait_id: String) -> String:
	return t(trait_id.capitalize())


static func tag_name(tag: String) -> String:
	return t(tag.replace("_", " ").capitalize())


static func era_numeral(era_index: int) -> String:
	return ERA_NUMERALS[clampi(era_index, 0, ERA_NUMERALS.size() - 1)]


static func era_name(era_index: int) -> String:
	return t(ERA_NAMES[clampi(era_index, 0, ERA_NAMES.size() - 1)])


static func icon_path(key: String) -> String:
	return ICON_DIRECTORY + key + ".svg"


## Returns null rather than failing when an icon is missing.
static func icon(key: String) -> Texture2D:
	if _icons.has(key):
		return _icons[key]
	var path := icon_path(key)
	var texture: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
	_icons[key] = texture
	return texture


static func placeholder_art_path(category: String) -> String:
	var path := PLACEHOLDER_DIRECTORY + category + ".svg"
	return path if ResourceLoader.exists(path) else PLACEHOLDER_DIRECTORY + "unknown.svg"
