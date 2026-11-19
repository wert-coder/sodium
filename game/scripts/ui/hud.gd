class_name HUD
extends CanvasLayer
## Slice HUD, built in code for fast iteration.
## Displays money, health, objective, prompts, speed, and toasts. Owns no game state.

var money_label: Label
var objective_label: Label
var prompt_label: Label
var speed_label: Label
var health_bar: ProgressBar
var toast_label: Label
var hint_label: Label
var toast_tween: Tween
var _objective_raw := ""
var _prompt_raw := ""


func _ready() -> void:
	layer = 10
	add_to_group("hud")
	_build_ui()
	InputGlyphs.device_changed.connect(_on_device_changed)
	GameState.money_changed.connect(_on_money_changed)
	GameState.toast.connect(toast)
	_on_money_changed(GameState.money)
	set_health(100.0)
	set_speed(0.0)
	_apply_text()
	_refresh_hint()


func _build_ui() -> void:
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var title := Label.new()
	title.text = "NIGHTFALL CITY"
	title.position = Vector2(24, 18)
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", Color("#9AA3B2"))
	root.add_child(title)

	money_label = Label.new()
	money_label.position = Vector2(24, 36)
	money_label.add_theme_font_size_override("font_size", 30)
	money_label.add_theme_color_override("font_color", Color("#F5C451"))
	root.add_child(money_label)

	var objective_panel := PanelContainer.new()
	objective_panel.anchor_left = 1.0
	objective_panel.anchor_right = 1.0
	objective_panel.offset_left = -364.0
	objective_panel.offset_right = -24.0
	objective_panel.offset_top = 20.0
	objective_panel.offset_bottom = 124.0
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.035, 0.045, 0.065, 0.82)
	panel_style.border_color = Color(0.27, 0.85, 0.75, 0.55)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(6)
	panel_style.set_content_margin_all(14)
	objective_panel.add_theme_stylebox_override("panel", panel_style)
	root.add_child(objective_panel)

	objective_label = Label.new()
	objective_label.text = "First Job"
	_objective_raw = "First Job"
	objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective_label.add_theme_font_size_override("font_size", 18)
	objective_label.add_theme_color_override("font_color", Color("#F2F0EA"))
	objective_panel.add_child(objective_label)

	var health_caption := Label.new()
	health_caption.text = "HEALTH"
	health_caption.anchor_top = 1.0
	health_caption.anchor_bottom = 1.0
	health_caption.offset_left = 24.0
	health_caption.offset_top = -74.0
	health_caption.offset_right = 124.0
	health_caption.offset_bottom = -54.0
	health_caption.add_theme_font_size_override("font_size", 12)
	health_caption.add_theme_color_override("font_color", Color("#9AA3B2"))
	root.add_child(health_caption)

	health_bar = ProgressBar.new()
	health_bar.anchor_top = 1.0
	health_bar.anchor_bottom = 1.0
	health_bar.offset_left = 24.0
	health_bar.offset_top = -50.0
	health_bar.offset_right = 244.0
	health_bar.offset_bottom = -32.0
	health_bar.show_percentage = false
	health_bar.max_value = 100.0
	health_bar.value = 100.0
	var bar_background := StyleBoxFlat.new()
	bar_background.bg_color = Color(0.08, 0.09, 0.12, 0.85)
	bar_background.set_corner_radius_all(3)
	health_bar.add_theme_stylebox_override("background", bar_background)
	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = Color("#E5484D")
	bar_fill.set_corner_radius_all(3)
	health_bar.add_theme_stylebox_override("fill", bar_fill)
	root.add_child(health_bar)

	prompt_label = Label.new()
	prompt_label.anchor_left = 0.5
	prompt_label.anchor_right = 0.5
	prompt_label.anchor_top = 1.0
	prompt_label.anchor_bottom = 1.0
	prompt_label.offset_left = -300.0
	prompt_label.offset_right = 300.0
	prompt_label.offset_top = -120.0
	prompt_label.offset_bottom = -88.0
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.add_theme_font_size_override("font_size", 20)
	prompt_label.add_theme_color_override("font_color", Color("#6FE3C1"))
	root.add_child(prompt_label)

	hint_label = Label.new()
	hint_label.text = (
		"WASD move · Shift sprint · Space jump · F vehicle · E interact · R retry · "
		+ "M map · F5/F9 save/load"
	)
	hint_label.anchor_left = 0.5
	hint_label.anchor_right = 0.5
	hint_label.anchor_top = 1.0
	hint_label.anchor_bottom = 1.0
	hint_label.offset_left = -420.0
	hint_label.offset_right = 420.0
	hint_label.offset_top = -52.0
	hint_label.offset_bottom = -24.0
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.add_theme_font_size_override("font_size", 12)
	hint_label.add_theme_color_override("font_color", Color(0.6, 0.64, 0.70, 0.75))
	root.add_child(hint_label)

	speed_label = Label.new()
	speed_label.anchor_left = 1.0
	speed_label.anchor_right = 1.0
	speed_label.anchor_top = 1.0
	speed_label.anchor_bottom = 1.0
	speed_label.offset_left = -220.0
	speed_label.offset_right = -24.0
	speed_label.offset_top = -80.0
	speed_label.offset_bottom = -44.0
	speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	speed_label.add_theme_font_size_override("font_size", 22)
	speed_label.add_theme_color_override("font_color", Color("#7CC7FF"))
	root.add_child(speed_label)

	toast_label = Label.new()
	toast_label.anchor_left = 0.5
	toast_label.anchor_right = 0.5
	toast_label.anchor_top = 0.0
	toast_label.anchor_bottom = 0.0
	toast_label.offset_left = -320.0
	toast_label.offset_right = 320.0
	toast_label.offset_top = 84.0
	toast_label.offset_bottom = 116.0
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.add_theme_font_size_override("font_size", 20)
	toast_label.add_theme_color_override("font_color", Color("#6FE3C1"))
	toast_label.modulate.a = 0.0
	root.add_child(toast_label)

	var crosshair := ColorRect.new()
	crosshair.anchor_left = 0.5
	crosshair.anchor_right = 0.5
	crosshair.anchor_top = 0.5
	crosshair.anchor_bottom = 0.5
	crosshair.offset_left = -2.0
	crosshair.offset_right = 2.0
	crosshair.offset_top = -2.0
	crosshair.offset_bottom = 2.0
	crosshair.color = Color(1, 1, 1, 0.55)
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(crosshair)


func _on_money_changed(amount: int) -> void:
	if money_label:
		money_label.text = "$%d" % amount


func set_objective(text: String) -> void:
	if _objective_raw == text and objective_label != null:
		return
	_objective_raw = text
	_apply_text()


func set_prompt(text: String) -> void:
	if _prompt_raw == text and prompt_label != null:
		return
	_prompt_raw = text
	_apply_text()


## Replaces `{action}` tokens with the active device's glyphs. Raw strings are
## kept so a device change can re-render the same objective and prompt.
func _apply_text() -> void:
	if objective_label != null:
		objective_label.text = InputGlyphs.format(_objective_raw)
	if prompt_label != null:
		prompt_label.text = InputGlyphs.format(_prompt_raw)


func _refresh_hint() -> void:
	if hint_label != null:
		hint_label.text = InputGlyphs.hud_hint()


func _on_device_changed(_device: String) -> void:
	_refresh_hint()
	_apply_text()


func set_speed(kilometers_per_hour: float) -> void:
	if speed_label == null:
		return
	if kilometers_per_hour > 0.5:
		speed_label.text = "%d km/h" % int(round(kilometers_per_hour))
	else:
		speed_label.text = ""


func set_health(value: float) -> void:
	if health_bar:
		health_bar.value = clampf(value, 0.0, 100.0)


func toast(message: String) -> void:
	if toast_label == null:
		return
	if toast_tween and toast_tween.is_valid():
		toast_tween.kill()

	toast_label.text = message
	toast_label.modulate.a = 1.0
	toast_tween = create_tween()
	toast_tween.tween_interval(1.6)
	toast_tween.tween_property(toast_label, "modulate:a", 0.0, 0.5)
