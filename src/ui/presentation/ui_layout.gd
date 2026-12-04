class_name UiLayout
extends RefCounted
## Breakpoints use effective logical width after scaling, never raw physical width.

enum Mode { WIDE, COMPACT, TABLET, NARROW }

const REFERENCE_SIZE := Vector2(1920, 1080)
## Lower bound on physical-per-logical scale so body text stays readable on small windows;
## below it the logical viewport grows narrower and the layout reflows instead.
const MIN_SCALE := 0.8
const MIN_UI_SCALE := 0.85
const MAX_UI_SCALE := 1.5


static func mode_for_width(logical_width: float) -> Mode:
	if logical_width >= 1440.0:
		return Mode.WIDE
	if logical_width >= 1024.0:
		return Mode.COMPACT
	if logical_width >= 768.0:
		return Mode.TABLET
	return Mode.NARROW


## The single effective scale (physical px per logical px) for a window.
static func effective_scale(window_size: Vector2, ui_scale: float = 1.0) -> float:
	var stretch: float = minf(window_size.x / REFERENCE_SIZE.x, window_size.y / REFERENCE_SIZE.y)
	return maxf(stretch, MIN_SCALE) * clampf(ui_scale, MIN_UI_SCALE, MAX_UI_SCALE)


## content_scale_factor to apply on top of Godot's canvas_items stretch so the result equals effective_scale.
static func content_scale_factor(window_size: Vector2, ui_scale: float = 1.0) -> float:
	var stretch: float = minf(window_size.x / REFERENCE_SIZE.x, window_size.y / REFERENCE_SIZE.y)
	if stretch <= 0.0:
		return 1.0
	return effective_scale(window_size, ui_scale) / stretch


static func logical_width(window_size: Vector2, ui_scale: float = 1.0) -> float:
	return window_size.x / effective_scale(window_size, ui_scale)
