class_name TitleScreen
extends Control
## Front door of the game: New Game, Continue, Settings, and Quit over an
## original procedural night skyline. This is the project's main scene; the
## gameplay scene (main.tscn) is loaded from here.
##
## Continue reads the newest readable save through SaveManager and asks the
## game scene to restore it once its systems are wired. Settings reuses the
## pause menu's shared SettingsPanel. Everything is reachable by keyboard,
## mouse, or controller; focus moves through the built-in ui_* actions and
## every hint follows the active input device.

signal new_game_requested
signal continue_requested(slot: int)
signal quit_requested

const GAME_SCENE := "res://scenes/main.tscn"
const NO_SAVE_REASON := "No saved game yet — start a new one."

var new_game_button: Button
var continue_button: Button
var settings_button: Button
var quit_button: Button
var continue_note_label: Label
var hint_label: Label
var version_label: Label
var brand_block: Control
var menu_panel: Control
var settings_overlay: Control
var settings_panel: SettingsPanel
var settings_back_button: Button
var settings_hint_label: Label

## Test seams: the title suite inspects the flow without replacing its own
## scene or terminating the test process.
var auto_change_scene := true
var auto_quit := true

var _latest_slot := -1


func _ready() -> void:
	add_to_group("title_screen")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	InputGlyphs.device_changed.connect(_on_device_changed)
	_refresh_saves()
	_refresh_hint()
	call_deferred("_focus_default")
	print("[Title] Sodium ready")


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	_draw_backdrop()


## Original night skyline: a sodium-hazed dusk over layered building
## silhouettes with lit windows and a wet foreground. Drawn from geometry so
## the title screen needs no external art dependency.
func _draw_backdrop() -> void:
	var w := size.x
	var h := size.y
	if w <= 0.0 or h <= 0.0:
		return
	var horizon := h * 0.72
	var bands := 28
	for band in bands:
		var t0 := float(band) / float(bands)
		var t1 := float(band + 1) / float(bands)
		var top := Color("#050912").lerp(Color("#111A2B"), t0)
		top = top.lerp(Color("#3A2A26"), pow(t0, 3.0) * 0.45)
		draw_rect(Rect2(0.0, h * t0, w, h * (t1 - t0) + 1.0), top)

	# Sodium glow pockets behind the skyline.
	var glow_x := [w * 0.18, w * 0.52, w * 0.82]
	for index in glow_x.size():
		var center := Vector2(float(glow_x[index]), horizon - h * 0.06)
		for ring in 7:
			var radius := w * (0.07 + 0.05 * ring)
			var alpha := 0.055 - 0.006 * ring
			draw_circle(center, radius, Color(0.95, 0.62, 0.32, alpha))

	# Two skyline layers: far towers in haze, near blocks darker with windows.
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261220
	var far_x := -w * 0.02
	while far_x < w:
		var far_w := rng.randf_range(w * 0.035, w * 0.075)
		var far_h := rng.randf_range(h * 0.12, h * 0.34)
		var tower := Rect2(far_x, horizon - far_h, far_w, far_h + h * 0.08)
		draw_rect(tower, Color(0.055, 0.075, 0.115, 0.9))
		if rng.randf() < 0.25:
			var mast := Vector2(far_x + far_w * 0.46, horizon - far_h - h * 0.035)
			draw_rect(Rect2(mast.x, mast.y, 2.0, h * 0.035), Color(0.42, 0.52, 0.62, 0.55))
			draw_circle(mast + Vector2(1.0, -3.0), 3.0, Color(0.92, 0.32, 0.28, 0.85))
		far_x += far_w + rng.randf_range(2.0, 10.0)

	var near_x := -w * 0.03
	while near_x < w:
		var near_w := rng.randf_range(w * 0.05, w * 0.11)
		var near_h := rng.randf_range(h * 0.16, h * 0.46)
		var block := Rect2(near_x, horizon - near_h, near_w, near_h + h * 0.2)
		draw_rect(block, Color(0.028, 0.040, 0.064, 0.98))
		# Lit windows on a loose grid, mostly dim teal with a few warm rooms.
		var cols := int(near_w / 13.0)
		var rows := int(near_h / 15.0)
		for row in rows:
			for col in cols:
				if rng.randf() > 0.34:
					continue
				var wx := block.position.x + 6.0 + col * 13.0
				var wy := block.position.y + 8.0 + row * 15.0
				var warm := rng.randf() < 0.3
				var lit := Color(0.98, 0.76, 0.42, 0.75) if warm else Color(0.42, 0.86, 0.78, 0.55)
				draw_rect(Rect2(wx, wy, 4.0, 6.0), lit)
		near_x += near_w + rng.randf_range(4.0, 16.0)

	# Wet foreground with teal and amber reflection streaks.
	draw_rect(Rect2(0.0, horizon, w, h - horizon), Color(0.020, 0.030, 0.046, 1.0))
	for index in 26:
		var streak_x := rng.randf_range(0.0, w)
		var streak_y := horizon + rng.randf_range(8.0, maxf(9.0, h - horizon - 8.0))
		var streak_w := rng.randf_range(18.0, 96.0)
		var streak_color := (
			Color(0.27, 0.85, 0.75, 0.12) if rng.randf() < 0.55
			else Color(0.98, 0.72, 0.36, 0.10)
		)
		draw_rect(Rect2(streak_x, streak_y, streak_w, 2.0), streak_color)

	# Faint framing rules tie the backdrop to the HUD's terminal chrome.
	draw_line(Vector2(0.0, 28.0), Vector2(w, 28.0), Color(0.27, 0.85, 0.75, 0.16), 1.0)
	draw_line(Vector2(0.0, h - 28.0), Vector2(w, h - 28.0), Color(0.27, 0.85, 0.75, 0.12), 1.0)


func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.name = "Margin"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 88)
	margin.add_theme_constant_override("margin_right", 88)
	margin.add_theme_constant_override("margin_top", 64)
	margin.add_theme_constant_override("margin_bottom", 48)
	add_child(margin)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 32)
	margin.add_child(columns)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 10)
	columns.add_child(left)

	brand_block = VBoxContainer.new()
	brand_block.name = "Brand"
	brand_block.add_theme_constant_override("separation", 2)
	left.add_child(brand_block)

	var eyebrow := Label.new()
	eyebrow.text = "NIGHTFALL CITY // SODIUM"
	eyebrow.add_theme_font_size_override("font_size", 12)
	eyebrow.add_theme_color_override("font_color", UIStyle.TEAL)
	brand_block.add_child(eyebrow)

	var title := Label.new()
	title.text = "SODIUM"
	title.add_theme_font_size_override("font_size", 92)
	title.add_theme_color_override("font_color", UIStyle.TEXT)
	brand_block.add_child(title)

	var tagline := Label.new()
	tagline.text = "The city keeps its lights on."
	tagline.add_theme_font_size_override("font_size", 16)
	tagline.add_theme_color_override("font_color", Color("#B4C0C9"))
	brand_block.add_child(tagline)

	var title_gap := Control.new()
	title_gap.custom_minimum_size = Vector2(0.0, 30.0)
	left.add_child(title_gap)

	menu_panel = PanelContainer.new()
	menu_panel.name = "MenuPanel"
	menu_panel.custom_minimum_size = Vector2(392.0, 0.0)
	menu_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	menu_panel.add_theme_stylebox_override(
		"panel", UIStyle.panel_box(UIStyle.TEAL, 22.0, 0.93)
	)
	left.add_child(menu_panel)

	var menu := VBoxContainer.new()
	menu.add_theme_constant_override("separation", 10)
	menu_panel.add_child(menu)

	var menu_eyebrow := Label.new()
	menu_eyebrow.text = "MAIN MENU"
	menu_eyebrow.add_theme_font_size_override("font_size", 10)
	menu_eyebrow.add_theme_color_override("font_color", Color("#7C8C99"))
	menu.add_child(menu_eyebrow)

	new_game_button = UIStyle.menu_button("NEW GAME", "primary", 52.0)
	new_game_button.name = "NewGameButton"
	new_game_button.pressed.connect(start_new_game)
	menu.add_child(new_game_button)

	continue_button = UIStyle.menu_button("CONTINUE", "secondary", 46.0)
	continue_button.name = "ContinueButton"
	continue_button.pressed.connect(continue_latest)
	menu.add_child(continue_button)

	continue_note_label = Label.new()
	continue_note_label.name = "ContinueNote"
	continue_note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	continue_note_label.add_theme_font_size_override("font_size", 11)
	continue_note_label.add_theme_color_override("font_color", Color("#93A2AE"))
	menu.add_child(continue_note_label)

	settings_button = UIStyle.menu_button("SETTINGS", "secondary", 46.0)
	settings_button.name = "SettingsButton"
	settings_button.pressed.connect(open_settings)
	menu.add_child(settings_button)

	quit_button = UIStyle.menu_button("QUIT", "danger", 42.0)
	quit_button.name = "QuitButton"
	quit_button.pressed.connect(request_quit)
	menu.add_child(quit_button)

	var footer_spacer := Control.new()
	footer_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(footer_spacer)

	hint_label = Label.new()
	hint_label.name = "HintLabel"
	hint_label.add_theme_font_size_override("font_size", 12)
	hint_label.add_theme_color_override("font_color", Color("#8B9AA7"))
	left.add_child(hint_label)

	var right := VBoxContainer.new()
	right.alignment = BoxContainer.ALIGNMENT_END
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	columns.add_child(right)

	version_label = Label.new()
	version_label.name = "VersionLabel"
	version_label.text = "SODIUM %s" % str(
		ProjectSettings.get_setting("application/config/version", "dev")
	)
	version_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	version_label.add_theme_font_size_override("font_size", 10)
	version_label.add_theme_color_override("font_color", Color("#6B7B88"))
	right.add_child(version_label)

	_build_settings_overlay()


func _build_settings_overlay() -> void:
	settings_overlay = Control.new()
	settings_overlay.name = "SettingsOverlay"
	settings_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	settings_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	settings_overlay.visible = false
	add_child(settings_overlay)

	var dim := ColorRect.new()
	dim.color = Color(0.008, 0.012, 0.020, 0.80)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	settings_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	settings_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(760.0, 0.0)
	panel.add_theme_stylebox_override(
		"panel", UIStyle.panel_box(UIStyle.TEAL, 24.0, 0.985)
	)
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	box.add_child(header)

	var title := Label.new()
	title.text = "SETTINGS"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", UIStyle.TEXT)
	header.add_child(title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	var live := Label.new()
	live.text = "APPLIED LIVE"
	live.add_theme_font_size_override("font_size", 10)
	live.add_theme_color_override("font_color", Color("#71808C"))
	header.add_child(live)

	settings_panel = SettingsPanel.new()
	settings_panel.name = "SettingsPanel"
	box.add_child(settings_panel)

	var back_row := HBoxContainer.new()
	back_row.add_theme_constant_override("separation", 12)
	box.add_child(back_row)

	settings_hint_label = Label.new()
	settings_hint_label.add_theme_font_size_override("font_size", 11)
	settings_hint_label.add_theme_color_override("font_color", Color("#7A8996"))
	back_row.add_child(settings_hint_label)

	var back_spacer := Control.new()
	back_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back_row.add_child(back_spacer)

	settings_back_button = UIStyle.menu_button("BACK", "secondary", 38.0)
	settings_back_button.name = "SettingsBackButton"
	settings_back_button.custom_minimum_size = Vector2(148.0, 38.0)
	settings_back_button.pressed.connect(close_settings)
	back_row.add_child(settings_back_button)


func _input(event: InputEvent) -> void:
	if not settings_overlay.visible:
		return
	if event.is_action_pressed("cancel") or event.is_action_pressed("ui_cancel"):
		close_settings()
		get_viewport().set_input_as_handled()


## Reloads the Continue state from disk and refreshes focus when the menu is
## idle. Called on open and after any save or scene change.
func _refresh_saves() -> void:
	_latest_slot = SaveManager.latest_slot()
	var has_save := _latest_slot >= 0
	continue_button.disabled = not has_save
	if not has_save:
		continue_note_label.text = NO_SAVE_REASON
		continue_button.tooltip_text = NO_SAVE_REASON
		return
	var meta := SaveManager.get_slot_metadata(_latest_slot)
	var where := "Autosave" if _latest_slot == SaveManager.AUTOSAVE_SLOT else "Slot %d" % _latest_slot
	var mission := str(meta.get("mission_title", "Free roam"))
	var recap := "%s · %s · $%d" % [where, mission, int(meta.get("money", 0))]
	continue_note_label.text = "Latest: %s" % recap
	continue_button.tooltip_text = "Continue from %s" % recap


func _focus_default() -> void:
	if settings_overlay.visible:
		return
	if continue_button != null and not continue_button.disabled:
		continue_button.grab_focus()
	elif new_game_button != null:
		new_game_button.grab_focus()


func _refresh_hint() -> void:
	if hint_label != null:
		hint_label.text = InputGlyphs.format(
			"{menu_accept} Select · {menu_back} Back · Mouse or stick to navigate"
		)
	if settings_hint_label != null:
		settings_hint_label.text = InputGlyphs.format(
			"{menu_back} Back · Changes save automatically"
		)


func _on_device_changed(_device: String) -> void:
	_refresh_hint()


func latest_slot() -> int:
	return _latest_slot


func start_new_game() -> void:
	Sfx.play("ui_confirm", -8.0)
	SaveManager.begin_new_game()
	new_game_requested.emit()
	if auto_change_scene:
		get_tree().change_scene_to_file(GAME_SCENE)


func continue_latest() -> bool:
	if _latest_slot < 0:
		Sfx.play("error", -8.0)
		_refresh_saves()
		return false
	if not SaveManager.request_startup_load(_latest_slot):
		Sfx.play("error", -8.0)
		_refresh_saves()
		return false
	Sfx.play("ui_confirm", -8.0)
	continue_requested.emit(_latest_slot)
	if auto_change_scene:
		get_tree().change_scene_to_file(GAME_SCENE)
	return true


func open_settings() -> void:
	if settings_overlay.visible:
		return
	Sfx.play("ui_click", -8.0)
	if settings_panel != null:
		settings_panel.sync_from_settings()
	# Keep keyboard and controller focus inside the modal while it is open.
	_set_menu_focus_enabled(false)
	settings_overlay.visible = true
	if settings_back_button != null:
		settings_back_button.grab_focus()


func close_settings() -> void:
	if not settings_overlay.visible:
		return
	Sfx.play("ui_click", -8.0)
	settings_overlay.visible = false
	_set_menu_focus_enabled(true)
	if settings_button != null:
		settings_button.grab_focus()


func _set_menu_focus_enabled(enabled: bool) -> void:
	var mode := Control.FOCUS_ALL if enabled else Control.FOCUS_NONE
	for button in [new_game_button, continue_button, settings_button, quit_button]:
		var control := button as Button
		if control != null:
			control.focus_mode = mode


func is_settings_open() -> bool:
	return settings_overlay != null and settings_overlay.visible


func request_quit() -> void:
	Sfx.play("ui_click", -8.0)
	quit_requested.emit()
	if auto_quit:
		get_tree().quit()
