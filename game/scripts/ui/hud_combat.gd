class_name HudCombat
extends Control
## Combat feedback: weapon/ammo card, reticle, hitmarker, and target strip.
## Display-only; the firearm and melee controllers push state here.

const TARGET_HIDE_SECONDS := 3.0
const HIT_FLASH_SECONDS := 0.12

var target_panel: Control
var target_name_label: Label
var target_bar: SegmentedBar
var weapon_panel: Control
var weapon_label: Label
var ammo_label: Label
var crosshair: ColorRect
var hitmarker: Control
var hitmarker_lines: Array[Line2D] = []
var _crosshair_dot: ColorRect
var _crosshair_ticks: Array[ColorRect] = []
var _hitmarker_tween: Tween
var _target_timer := 0.0
var _hit_flash := 0.0
var _crosshair_color := Color(1, 1, 1, 0.55)
var _weapon_name := "Pistol"
var _magazine := 12
var _reserve := 48
var _weapon_visible := false
var _aiming := false
var _reloading := false
var _firearm_spread := -1.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()


func _build() -> void:
	_build_target()
	_build_weapon()
	_build_crosshair()
	_build_hitmarker()


func _build_target() -> void:
	target_panel = Control.new()
	target_panel.anchor_left = 0.5
	target_panel.anchor_right = 0.5
	target_panel.anchor_top = 1.0
	target_panel.anchor_bottom = 1.0
	target_panel.offset_left = -220.0
	target_panel.offset_right = 220.0
	target_panel.offset_top = -260.0
	target_panel.offset_bottom = -212.0
	target_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	target_panel.visible = false
	add_child(target_panel)

	# The name and health strip need their own card: over a bright storefront
	# the old bare text disappeared into the world.
	var target_back := Panel.new()
	target_back.name = "TargetBack"
	target_back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	target_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	target_back.add_theme_stylebox_override(
		"panel", UIStyle.panel_box(UIStyle.DANGER, 10.0, 0.92)
	)
	target_panel.add_child(target_back)

	target_name_label = Label.new()
	target_name_label.position = Vector2(0, 3)
	target_name_label.size = Vector2(440, 24)
	target_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	target_name_label.add_theme_font_size_override("font_size", 18)
	target_name_label.add_theme_color_override("font_color", UIStyle.GOLD)
	target_panel.add_child(target_name_label)

	target_bar = SegmentedBar.new()
	target_bar.name = "TargetBar"
	target_bar.position = Vector2(14, 31)
	target_bar.size = Vector2(412, 11)
	target_bar.max_value = 100.0
	target_bar.value = 100.0
	target_bar.segments = 10
	target_bar.fill_color = UIStyle.DANGER
	target_panel.add_child(target_bar)


func _build_weapon() -> void:
	weapon_panel = PanelContainer.new()
	weapon_panel.anchor_left = 1.0
	weapon_panel.anchor_right = 1.0
	weapon_panel.anchor_top = 1.0
	weapon_panel.anchor_bottom = 1.0
	weapon_panel.offset_left = -252.0
	weapon_panel.offset_right = -24.0
	weapon_panel.offset_top = -162.0
	weapon_panel.offset_bottom = -100.0
	weapon_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	weapon_panel.add_theme_stylebox_override(
		"panel", UIStyle.panel_box(UIStyle.TEAL, 10.0)
	)
	weapon_panel.visible = false
	add_child(weapon_panel)

	var weapon_box := VBoxContainer.new()
	weapon_box.add_theme_constant_override("separation", 0)
	weapon_panel.add_child(weapon_box)

	var weapon_head := HBoxContainer.new()
	weapon_head.add_theme_constant_override("separation", 5)
	weapon_box.add_child(weapon_head)

	var weapon_icon := UIStyle.Glyph.new()
	weapon_icon.kind = UIStyle.Glyph.Kind.AMMO
	weapon_icon.color = UIStyle.GOLD
	weapon_icon.custom_minimum_size = Vector2(11.0, 11.0)
	weapon_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	weapon_head.add_child(weapon_icon)

	weapon_label = Label.new()
	weapon_label.text = "PISTOL"
	weapon_label.add_theme_font_size_override("font_size", 13)
	weapon_label.add_theme_color_override("font_color", Color("#9AA3B2"))
	weapon_head.add_child(weapon_label)

	ammo_label = Label.new()
	ammo_label.text = "12 / 48"
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_label.add_theme_font_size_override("font_size", 26)
	ammo_label.add_theme_color_override("font_color", Color("#F2F0EA"))
	weapon_box.add_child(ammo_label)


func _build_crosshair() -> void:
	# The named crosshair rect is a transparent layout proxy: tests and the
	# firearm read its spread from the offsets, while the visible reticle is
	# drawn by a centre dot and four ticks.
	crosshair = ColorRect.new()
	crosshair.anchor_left = 0.5
	crosshair.anchor_right = 0.5
	crosshair.anchor_top = 0.5
	crosshair.anchor_bottom = 0.5
	crosshair.offset_left = -2.0
	crosshair.offset_right = 2.0
	crosshair.offset_top = -2.0
	crosshair.offset_bottom = 2.0
	crosshair.color = Color(0.0, 0.0, 0.0, 0.0)
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(crosshair)

	_crosshair_dot = ColorRect.new()
	_crosshair_dot.name = "CrosshairDot"
	_crosshair_dot.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair_dot.offset_left = -2.0
	_crosshair_dot.offset_right = 2.0
	_crosshair_dot.offset_top = -2.0
	_crosshair_dot.offset_bottom = 2.0
	_crosshair_dot.color = _crosshair_color
	_crosshair_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_crosshair_dot)

	for index in 4:
		var tick := ColorRect.new()
		tick.name = "CrosshairTick%d" % index
		tick.set_anchors_preset(Control.PRESET_CENTER)
		tick.color = _crosshair_color
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(tick)
		_crosshair_ticks.append(tick)


## Four diagonal ticks around the reticle. Body hits are pale and quick;
## headshots are larger, red, and hold slightly longer.
func _build_hitmarker() -> void:
	hitmarker = Control.new()
	hitmarker.name = "Hitmarker"
	hitmarker.set_anchors_preset(Control.PRESET_CENTER)
	hitmarker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hitmarker.visible = false
	add_child(hitmarker)
	for direction in [
		Vector2(-1.0, -1.0),
		Vector2(1.0, -1.0),
		Vector2(-1.0, 1.0),
		Vector2(1.0, 1.0),
	]:
		var tick := Line2D.new()
		tick.name = "Tick"
		tick.width = 2.0
		tick.antialiased = true
		tick.default_color = Color.WHITE
		tick.points = PackedVector2Array([direction * 5.0, direction * 12.0])
		hitmarker.add_child(tick)
		hitmarker_lines.append(tick)


func _process(delta: float) -> void:
	if _target_timer > 0.0:
		_target_timer -= delta
		if _target_timer <= 0.0 and target_panel:
			target_panel.visible = false
	if _hit_flash > 0.0:
		_hit_flash -= delta
		if _hit_flash <= 0.0:
			sync_crosshair()


## Shows a defeated-target health strip for a few seconds after a melee hit.
func show_target(target_name: String, current: float, maximum: float) -> void:
	if target_panel == null:
		return
	target_panel.visible = true
	target_name_label.text = target_name
	target_bar.max_value = maxf(maximum, 1.0)
	target_bar.value = clampf(current, 0.0, maximum)
	_target_timer = TARGET_HIDE_SECONDS


func flash_hit() -> void:
	_hit_flash = HIT_FLASH_SECONDS
	_tint_crosshair(UIStyle.GOLD)
	_show_hitmarker(false)


## Stronger, red hit marker for a headshot.
func flash_headshot() -> void:
	_hit_flash = HIT_FLASH_SECONDS * 1.5
	_tint_crosshair(UIStyle.DANGER)
	_show_hitmarker(true)


func _show_hitmarker(headshot: bool) -> void:
	if hitmarker == null:
		return
	if _hitmarker_tween != null and _hitmarker_tween.is_valid():
		_hitmarker_tween.kill()
	var color := UIStyle.DANGER if headshot else Color(0.92, 0.98, 1.0)
	for tick in hitmarker_lines:
		tick.default_color = color
		tick.width = 2.8 if headshot else 2.0
	hitmarker.visible = true
	hitmarker.modulate = Color(1, 1, 1, 1)
	hitmarker.scale = Vector2.ONE * (1.45 if headshot else 1.2)
	_hitmarker_tween = create_tween()
	_hitmarker_tween.set_parallel(true)
	_hitmarker_tween.tween_property(hitmarker, "scale", Vector2.ONE, 0.12)
	_hitmarker_tween.tween_property(
		hitmarker,
		"modulate:a",
		0.0,
		0.24 if headshot else 0.2
	)
	_hitmarker_tween.chain().tween_callback(func() -> void: hitmarker.visible = false)


func set_weapon_name(weapon_name: String) -> void:
	_weapon_name = weapon_name
	if weapon_label:
		weapon_label.text = weapon_name.to_upper()


## Shows or hides the ammo panel and tightens the reticle while a gun is out.
func set_weapon_visible(visible: bool) -> void:
	_weapon_visible = visible
	if weapon_panel:
		weapon_panel.visible = visible
	sync_crosshair()


func set_ammo(magazine: int, reserve: int) -> void:
	_magazine = magazine
	_reserve = reserve
	_refresh_ammo_text()


func set_aiming(aiming: bool) -> void:
	_aiming = aiming
	sync_crosshair()


## Live cone radius from the firearm (radians). The reticle grows as the
## player moves or fires quickly and tightens when they stop and aim.
func set_firearm_spread(spread: float) -> void:
	if absf(spread - _firearm_spread) < 0.0004:
		return
	_firearm_spread = spread
	sync_crosshair()


func set_reloading(reloading: bool) -> void:
	_reloading = reloading
	_refresh_ammo_text()


func _refresh_ammo_text() -> void:
	if ammo_label == null:
		return
	if _reloading:
		ammo_label.text = "RELOADING"
	else:
		ammo_label.text = "%d / %d" % [_magazine, _reserve]


func sync_crosshair() -> void:
	var spread := 2.0
	if _weapon_visible:
		_crosshair_color = Color(0.45, 0.95, 0.85, 0.9) if _aiming else Color(1, 1, 1, 0.72)
		spread = 2.5 if _aiming else 5.0
		if _firearm_spread >= 0.0:
			spread = clampf(2.0 + _firearm_spread / 0.06 * 6.0, 2.0, 9.0)
	else:
		_crosshair_color = Color(1, 1, 1, 0.55)
	if crosshair:
		crosshair.offset_left = -spread
		crosshair.offset_right = spread
		crosshair.offset_top = -spread
		crosshair.offset_bottom = spread
		crosshair.color = Color(0.0, 0.0, 0.0, 0.0)
	_paint_crosshair()
	_layout_crosshair(spread)


func _tint_crosshair(color: Color) -> void:
	_crosshair_color = color
	_paint_crosshair()


func _paint_crosshair() -> void:
	if _crosshair_dot != null:
		_crosshair_dot.color = _crosshair_color
	var tick_color := Color(
		_crosshair_color.r,
		_crosshair_color.g,
		_crosshair_color.b,
		minf(1.0, _crosshair_color.a + 0.25)
	)
	for tick in _crosshair_ticks:
		tick.color = tick_color


func _layout_crosshair(spread: float) -> void:
	var gap := spread + 2.0
	var length := 7.0
	var thickness := 2.0
	for index in _crosshair_ticks.size():
		var tick := _crosshair_ticks[index]
		tick.visible = _weapon_visible
		match index:
			0:
				tick.offset_left = -thickness * 0.5
				tick.offset_right = thickness * 0.5
				tick.offset_top = -(gap + length)
				tick.offset_bottom = -gap
			1:
				tick.offset_left = -thickness * 0.5
				tick.offset_right = thickness * 0.5
				tick.offset_top = gap
				tick.offset_bottom = gap + length
			2:
				tick.offset_left = -(gap + length)
				tick.offset_right = -gap
				tick.offset_top = -thickness * 0.5
				tick.offset_bottom = thickness * 0.5
			3:
				tick.offset_left = gap
				tick.offset_right = gap + length
				tick.offset_top = -thickness * 0.5
				tick.offset_bottom = thickness * 0.5
	if _crosshair_dot != null:
		var dot := 2.0 if _weapon_visible else 2.5
		_crosshair_dot.offset_left = -dot
		_crosshair_dot.offset_right = dot
		_crosshair_dot.offset_top = -dot
		_crosshair_dot.offset_bottom = dot
