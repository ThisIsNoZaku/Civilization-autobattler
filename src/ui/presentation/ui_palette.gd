class_name UiPalette
extends RefCounted
## Shared design tokens. Dimension colors are accents, never body text on arbitrary backgrounds.

const BACKGROUND := Color("#171C23")
const PANEL := Color("#252D36")
const RAISED := Color("#37414B")
const PARCHMENT := Color("#E5D8BD")
const GOLD := Color("#BE9B5B")
const TEXT := Color("#F0EADF")
const MUTED := Color("#B5BEC8")
const SUCCESS := Color("#8BBF8B")
const WARNING := Color("#E8B86A")
const DIMENSION_COLORS: Dictionary = {
	"military": Color("#C65348"),
	"economic": Color("#D5AA49"),
	"diplomatic": Color("#5895C5"),
	"cultural": Color("#A17AC9"),
}

const SPACE_XS := 4
const SPACE_S := 8
const SPACE_M := 12
const SPACE_L := 16
const SPACE_XL := 24
const SPACE_XXL := 32

const FONT_TITLE := 48
const FONT_ERA := 36
const FONT_SECTION := 24
const FONT_CARD_TITLE := 20
const FONT_BODY := 18
const FONT_METADATA := 15

const MIN_TARGET := 44
const RADIUS := 8

const THEME_PATH := "res://assets/ui/themes/base_theme.tres"


static func dimension_color(dimension_id: String) -> Color:
	return DIMENSION_COLORS.get(dimension_id, GOLD)
