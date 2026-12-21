## Shared HUD art: a neon-noir civic-terminal palette, chamfered panel skins,
## and small vector glyphs. Everything is generated at runtime from original
## geometry, so the UI needs no third-party textures or fonts.
class_name UIStyle
extends RefCounted

const INK := Color("#05070B")
const PANEL := Color("#0B1018")
const PANEL_TOP := Color("#141C29")
const EDGE := Color("#2A3442")
const GOLD := Color("#F5C451")
const TEAL := Color("#6FE3C1")
const DANGER := Color("#E5484D")
const TEXT := Color("#F2F0EA")
const DIM := Color("#8B9AA7")
const BLUE := Color("#7CC7FF")

const PANEL_SIZE := 64
const PANEL_MARGIN := 16
const CHAMFER := 11

static var _panel_cache: Dictionary = {}


## A 9-slice panel with a clipped top-right and bottom-left corner, a dark
## vertical wash, a hairline edge, and a 3 px accent rail on the left.
## Results are cached per accent/alpha/margin so tier changes are cheap.
static func panel_box(
	accent: Color,
	content_margin := 12.0,
	alpha := 0.90
) -> StyleBoxTexture:
	var key := "%s|%.2f|%.2f" % [accent.to_html(), content_margin, alpha]
	var cached: StyleBoxTexture = _panel_cache.get(key)
	if cached != null:
		return cached

	var image := Image.create(PANEL_SIZE, PANEL_SIZE, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.0, 0.0, 0.0, 0.0))
	var fill := PANEL
	fill.a = alpha
	var top := PANEL_TOP
	top.a = alpha
	for y in PANEL_SIZE:
		var wash := float(y) / float(PANEL_SIZE - 1)
		var row := top.lerp(fill, wash)
		for x in PANEL_SIZE:
			if not _inside_panel(x, y):
				continue
			image.set_pixel(x, y, row)

	# Hairline along every outer edge, including the two clipped corners.
	for y in PANEL_SIZE:
		for x in PANEL_SIZE:
			if not _inside_panel(x, y):
				continue
			if (
				x == 0 or y == 0 or x == PANEL_SIZE - 1 or y == PANEL_SIZE - 1
				or not _inside_panel(x - 1, y)
				or not _inside_panel(x + 1, y)
				or not _inside_panel(x, y - 1)
				or not _inside_panel(x, y + 1)
			):
				image.set_pixel(x, y, _with_alpha(accent, 0.38))

	# Accent rail. It runs the full left edge and stops inside the chamfer.
	for y in PANEL_SIZE:
		for x in 3:
			if _inside_panel(x, y):
				image.set_pixel(x, y, _with_alpha(accent, 0.86))

	# A faint inset rule gives the panel a machined, double-walled edge.
	for y in range(4, PANEL_SIZE - 4):
		for x in range(4, PANEL_SIZE - 4):
			if x != 4 and x != PANEL_SIZE - 5 and y != 4 and y != PANEL_SIZE - 5:
				continue
			if not _inside_panel(x, y):
				continue
			image.set_pixel(x, y, _with_alpha(accent, 0.10))

	# Two short corner ticks: one on the square top-left, one on the square
	# bottom-right. They keep the silhouette from reading as a plain card.
	for x in range(7, 15):
		image.set_pixel(x, 0, _with_alpha(accent, 0.62))
	for x in range(PANEL_SIZE - 15, PANEL_SIZE - 7):
		image.set_pixel(x, PANEL_SIZE - 1, _with_alpha(accent, 0.62))

	var box := StyleBoxTexture.new()
	box.texture = ImageTexture.create_from_image(image)
	box.set_texture_margin_all(PANEL_MARGIN)
	box.set_content_margin_all(content_margin)
	box.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	box.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	_panel_cache[key] = box
	return box


static func _inside_panel(x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= PANEL_SIZE or y >= PANEL_SIZE:
		return false
	# Clip the top-right corner.
	if x > PANEL_SIZE - 1 - CHAMFER and y < CHAMFER:
		if (PANEL_SIZE - 1 - x) + y < CHAMFER:
			return false
	# Clip the bottom-left corner.
	if x < CHAMFER and y > PANEL_SIZE - 1 - CHAMFER:
		if x + (PANEL_SIZE - 1 - y) < CHAMFER:
			return false
	return true


static func _with_alpha(color: Color, alpha: float) -> Color:
	return Color(color.r, color.g, color.b, alpha)


## Shared menu button skin used by the title screen and pause menu. Kinds:
## primary, secondary, danger, ghost. Focus reuses the hover box so keyboard,
## controller, and mouse navigation read identically.
static func menu_button(text: String, kind := "secondary", height := 42.0) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0.0, height)
	button.add_theme_font_size_override("font_size", 15 if kind == "primary" else 13)
	button.add_theme_color_override("font_color", Color("#EAF3F1"))
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color("#C8D8D5"))

	var normal := StyleBoxFlat.new()
	normal.set_corner_radius_all(7)
	normal.set_content_margin_all(8)
	normal.border_color = Color(0.27, 0.85, 0.75, 0.35)
	normal.set_border_width_all(1)
	match kind:
		"primary":
			normal.bg_color = Color(0.16, 0.58, 0.51, 0.98)
			normal.border_color = Color(0.45, 0.95, 0.85, 0.75)
		"danger":
			normal.bg_color = Color(0.075, 0.045, 0.050, 0.85)
			normal.border_color = Color(0.72, 0.26, 0.30, 0.55)
			button.add_theme_color_override("font_color", Color("#E8B6B9"))
		"ghost":
			normal.bg_color = Color(0.035, 0.050, 0.060, 0.65)
			normal.border_color = Color(0.16, 0.25, 0.30, 0.60)
		_:
			normal.bg_color = Color(0.055, 0.080, 0.095, 0.95)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = normal.bg_color.lightened(0.10)
	hover.border_color = Color(0.45, 0.95, 0.85, 0.80)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = normal.bg_color.darkened(0.12)
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.035, 0.048, 0.058, 0.70)
	disabled.border_color = Color(0.16, 0.22, 0.26, 0.45)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", hover)
	button.add_theme_stylebox_override("disabled", disabled)
	button.add_theme_color_override("font_disabled_color", Color("#56656F"))
	return button


## Teal slider skin shared by every audio and camera slider.
static func style_slider(slider: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.025, 0.038, 0.050, 0.95)
	track.set_corner_radius_all(3)
	track.content_margin_top = 3.0
	track.content_margin_bottom = 3.0
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.27, 0.85, 0.75, 0.80)
	fill.set_corner_radius_all(3)
	fill.content_margin_top = 3.0
	fill.content_margin_bottom = 3.0
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill)
	var grabber := circle_texture(14, Color("#6FE3C1"))
	slider.add_theme_icon_override("grabber", grabber)
	slider.add_theme_icon_override("grabber_highlight", circle_texture(14, Color("#B8FFF0")))
	slider.add_theme_icon_override("grabber_disabled", grabber)


static func circle_texture(diameter: int, color: Color) -> Texture2D:
	var image := Image.create(diameter, diameter, false, Image.FORMAT_RGBA8)
	var center := Vector2(diameter, diameter) * 0.5
	var radius := diameter * 0.5
	for y in diameter:
		for x in diameter:
			var distance := Vector2(x + 0.5, y + 0.5).distance_to(center)
			if distance <= radius:
				var alpha := clampf((radius - distance) / 1.5, 0.0, 1.0)
				image.set_pixel(x, y, Color(color.r, color.g, color.b, alpha))
	return ImageTexture.create_from_image(image)


## Small original glyphs for HUD headers. Drawn with vector primitives so they
## stay crisp at every resolution and need no atlas.
class Glyph extends Control:
	enum Kind { CASH, HEAT, MISSION, CLOCK, AMMO, PHONE, SUN, MOON, RAIN, FOG }

	var kind := Kind.CASH:
		set(value):
			kind = value
			queue_redraw()
	var color := Color.WHITE:
		set(value):
			color = value
			queue_redraw()

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var s := minf(size.x, size.y)
		match kind:
			Kind.CASH:
				var bill := Color(color.r, color.g, color.b, 0.92)
				draw_rect(Rect2(c + Vector2(-s * 0.42, -s * 0.24), Vector2(s * 0.84, s * 0.42)), bill, false, 1.4)
				draw_rect(Rect2(c + Vector2(-s * 0.34, -s * 0.12), Vector2(s * 0.68, s * 0.42)), bill, false, 1.4)
				draw_circle(c + Vector2(0.0, s * 0.09), s * 0.12, bill)
			Kind.HEAT:
				var shield := PackedVector2Array([
					c + Vector2(0.0, -s * 0.44),
					c + Vector2(s * 0.38, -s * 0.26),
					c + Vector2(s * 0.30, s * 0.18),
					c + Vector2(0.0, s * 0.46),
					c + Vector2(-s * 0.30, s * 0.18),
					c + Vector2(-s * 0.38, -s * 0.26),
				])
				draw_colored_polygon(shield, Color(color.r, color.g, color.b, 0.22))
				draw_polyline(shield + PackedVector2Array([shield[0]]), color, 1.4)
				draw_line(c + Vector2(-s * 0.14, s * 0.02), c + Vector2(0.0, s * 0.16), color, 1.6)
				draw_line(c + Vector2(0.0, s * 0.16), c + Vector2(s * 0.16, -s * 0.10), color, 1.6)
			Kind.MISSION:
				draw_arc(c + Vector2(0.0, -s * 0.12), s * 0.26, 0.0, TAU, 20, color, 1.5)
				draw_circle(c + Vector2(0.0, -s * 0.12), s * 0.09, color)
				draw_colored_polygon(PackedVector2Array([
					c + Vector2(-s * 0.14, s * 0.06),
					c + Vector2(s * 0.14, s * 0.06),
					c + Vector2(0.0, s * 0.44),
				]), color)
			Kind.CLOCK:
				draw_arc(c, s * 0.38, 0.0, TAU, 24, color, 1.5)
				draw_line(c, c + Vector2(0.0, -s * 0.22), color, 1.6)
				draw_line(c, c + Vector2(s * 0.16, s * 0.04), color, 1.6)
			Kind.AMMO:
				draw_rect(Rect2(c + Vector2(-s * 0.13, -s * 0.06), Vector2(s * 0.26, s * 0.42)), color)
				draw_colored_polygon(PackedVector2Array([
					c + Vector2(-s * 0.13, -s * 0.06),
					c + Vector2(s * 0.13, -s * 0.06),
					c + Vector2(s * 0.07, -s * 0.40),
					c + Vector2(-s * 0.07, -s * 0.40),
				]), color)
				draw_line(c + Vector2(-s * 0.20, s * 0.38), c + Vector2(s * 0.20, s * 0.38), color, 1.2)
			Kind.PHONE:
				draw_rect(Rect2(c + Vector2(-s * 0.24, -s * 0.40), Vector2(s * 0.48, s * 0.80)), color, false, 1.4)
				draw_line(c + Vector2(-s * 0.10, -s * 0.30), c + Vector2(s * 0.10, -s * 0.30), color, 1.2)
				draw_circle(c + Vector2(0.0, s * 0.28), s * 0.035, color)
			Kind.SUN:
				draw_circle(c, s * 0.18, color)
				for index in 8:
					var angle := TAU * float(index) / 8.0
					var dir := Vector2(cos(angle), sin(angle))
					draw_line(c + dir * s * 0.28, c + dir * s * 0.42, color, 1.3)
			Kind.MOON:
				# Thick crescent opening to the upper right, with a single
				# sparkle so it reads as a moon rather than a letter C.
				draw_circle(c, s * 0.34, color)
				draw_circle(c + Vector2(s * 0.20, -s * 0.15), s * 0.27, PANEL)
				draw_line(
					c + Vector2(s * 0.30, -s * 0.34),
					c + Vector2(s * 0.44, -s * 0.34), color, 1.2
				)
				draw_line(
					c + Vector2(s * 0.37, -s * 0.41),
					c + Vector2(s * 0.37, -s * 0.27), color, 1.2
				)
			Kind.RAIN:
				draw_arc(c + Vector2(-s * 0.10, -s * 0.12), s * 0.20, PI, TAU, 12, color, 1.4)
				draw_arc(c + Vector2(s * 0.10, -s * 0.12), s * 0.16, PI, TAU, 12, color, 1.4)
				draw_line(c + Vector2(-s * 0.26, -s * 0.12), c + Vector2(s * 0.26, -s * 0.12), color, 1.4)
				for index in 3:
					var x := -s * 0.18 + s * 0.18 * index
					draw_line(c + Vector2(x, s * 0.10), c + Vector2(x - s * 0.05, s * 0.34), color, 1.3)
			Kind.FOG:
				for index in 3:
					var y := -s * 0.18 + s * 0.18 * index
					draw_line(c + Vector2(-s * 0.34, y), c + Vector2(s * 0.34, y), color, 1.4)
