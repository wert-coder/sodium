class_name PauseMenu
extends CanvasLayer
## Pause overlay with audio, camera, and session controls.
##
## Esc toggles the menu. While open the scene tree is paused and the mouse is
## released; controls use PROCESS_MODE_ALWAYS so the menu keeps working. All
## volume changes go through AudioManager and camera changes through
## CameraSettings, never the engine singletons directly.

var sliders: Dictionary = {}
var mute_button: CheckButton
var sensitivity_slider: HSlider
var invert_check: CheckButton
var fov_slider: HSlider
var save_button: Button
var load_button: Button
var slot_option: OptionButton
var slot_meta_label: Label
var slot_thumbnail: TextureRect
var autosave_load_button: Button
var resume_button: Button
var map_button: Button
var jobs_button: Button
var phone_button: Button
var quit_button: Button
var status_label: Label
var hint_label: Label
var version_label: Label
var _value_labels: Dictionary = {}
var _controls_rows: Array[Dictionary] = []
var _syncing := false


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("pause_menu")
	_build_ui()
	_sync_from_settings()
	AudioManager.volumes_changed.connect(_sync_from_settings)
	AudioManager.mute_changed.connect(_on_mute_changed)
	CameraSettings.changed.connect(_on_camera_setting_changed)
	InputGlyphs.device_changed.connect(_on_device_changed)
	visible = false


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("release_mouse"):
		# The map owns Esc while it is open; it must close the map, not open
		# the pause menu underneath it. Also ignore the event if another UI
		# handler (the map) already consumed it this frame.
		if get_viewport().is_input_handled():
			return
		var map_screen := get_tree().get_first_node_in_group("map_screen") as MapScreen
		if map_screen != null and map_screen.is_open():
			return
		if _modal_open():
			return
		toggle()
		get_viewport().set_input_as_handled()
		return
	if visible and event.is_action_pressed("cancel"):
		# Circle/B closes the menu without moving focus off the current button.
		close()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func open() -> void:
	if visible:
		return
	# The map screen, contract desk, and shop own the paused UI while open;
	# opening the pause menu underneath one would stack two full-screen layers.
	var map_screen := get_tree().get_first_node_in_group("map_screen") as MapScreen
	if map_screen != null and map_screen.is_open():
		return
	if _modal_open():
		return
	SaveManager.cache_thumbnail()
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.play("ui_click", -8.0)
	Sfx.set_engine_paused(true)
	_show_status("")
	_sync_from_settings()
	_sync_slots()
	if resume_button != null:
		resume_button.grab_focus()


func close() -> void:
	visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Sfx.play("ui_click", -8.0, 1.05)
	Sfx.set_engine_paused(false)
	_show_status("")


func is_open() -> bool:
	return visible


## True while a child modal already owns the paused input and mouse.
func _modal_open() -> bool:
	for group in ["job_log", "shop_menu", "phone"]:
		var modal := get_tree().get_first_node_in_group(group)
		if modal == null:
			continue
		if modal.has_method("is_open") and bool(modal.call("is_open")):
			return true
	return false


func _build_ui() -> void:
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)

	var dim := ColorRect.new()
	dim.color = Color(0.008, 0.012, 0.020, 0.76)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(1080.0, 0.0)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.022, 0.031, 0.042, 0.985)
	panel_style.border_color = Color(0.27, 0.85, 0.75, 0.42)
	panel_style.set_border_width_all(1)
	panel_style.set_border_width(SIDE_LEFT, 3)
	panel_style.set_corner_radius_all(16)
	panel_style.shadow_color = Color(0.0, 0.0, 0.0, 0.58)
	panel_style.shadow_size = 24
	panel_style.set_content_margin_all(28)
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)

	var layout := HBoxContainer.new()
	layout.add_theme_constant_override("separation", 26)
	panel.add_child(layout)

	# ---- Session rail -----------------------------------------------------
	var rail := VBoxContainer.new()
	rail.custom_minimum_size = Vector2(248.0, 0.0)
	rail.add_theme_constant_override("separation", 9)
	layout.add_child(rail)

	var eyebrow := Label.new()
	eyebrow.text = "SODIUM // SESSION"
	eyebrow.add_theme_font_size_override("font_size", 11)
	eyebrow.add_theme_color_override("font_color", Color("#45E0D0"))
	rail.add_child(eyebrow)

	var title := Label.new()
	title.text = "PAUSED"
	title.add_theme_font_size_override("font_size", 46)
	title.add_theme_color_override("font_color", Color("#F2F0EA"))
	rail.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "The city keeps its lights on."
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.add_theme_font_size_override("font_size", 13)
	subtitle.add_theme_color_override("font_color", Color("#93A2AE"))
	rail.add_child(subtitle)

	var rail_rule := ColorRect.new()
	rail_rule.custom_minimum_size = Vector2(0.0, 1.0)
	rail_rule.color = Color(0.27, 0.85, 0.75, 0.20)
	rail.add_child(rail_rule)

	resume_button = _make_menu_button("RESUME", "primary", 50.0)
	resume_button.pressed.connect(close)
	rail.add_child(resume_button)

	map_button = _make_menu_button("OPEN CITY MAP", "secondary", 42.0)
	map_button.pressed.connect(_on_map_pressed)
	rail.add_child(map_button)

	jobs_button = _make_menu_button("JOBS & LOG", "secondary", 42.0)
	jobs_button.pressed.connect(_on_jobs_pressed)
	rail.add_child(jobs_button)

	phone_button = _make_menu_button("PHONE", "secondary", 42.0)
	phone_button.pressed.connect(_on_phone_pressed)
	rail.add_child(phone_button)

	quit_button = _make_menu_button("QUIT TO DESKTOP", "danger", 42.0)
	quit_button.pressed.connect(_on_quit_pressed)
	rail.add_child(quit_button)

	var rail_spacer := Control.new()
	rail_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rail.add_child(rail_spacer)

	hint_label = Label.new()
	hint_label.text = "Esc to resume. Settings save automatically."
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.add_theme_font_size_override("font_size", 11)
	hint_label.add_theme_color_override("font_color", Color("#7A8996"))
	rail.add_child(hint_label)
	_refresh_hint()

	# Demo builds need a reportable identity; the value comes from the project
	# settings so the pause menu and the exported package cannot drift apart.
	version_label = Label.new()
	version_label.name = "VersionLabel"
	version_label.text = "SODIUM %s" % str(
		ProjectSettings.get_setting("application/config/version", "dev")
	)
	version_label.add_theme_font_size_override("font_size", 10)
	version_label.add_theme_color_override("font_color", Color("#55636E"))
	rail.add_child(version_label)

	# ---- Settings and saves ----------------------------------------------
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 12)
	layout.add_child(content)

	var content_header := HBoxContainer.new()
	content_header.add_theme_constant_override("separation", 12)
	content.add_child(content_header)

	var settings_title := Label.new()
	settings_title.text = "SETTINGS & SAVES"
	settings_title.add_theme_font_size_override("font_size", 14)
	settings_title.add_theme_color_override("font_color", Color("#45E0D0"))
	content_header.add_child(settings_title)

	var header_spacer := Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_header.add_child(header_spacer)

	var auto_label := Label.new()
	auto_label.text = "APPLIED LIVE"
	auto_label.add_theme_font_size_override("font_size", 10)
	auto_label.add_theme_color_override("font_color", Color("#71808C"))
	content_header.add_child(auto_label)

	var settings_row := HBoxContainer.new()
	settings_row.add_theme_constant_override("separation", 12)
	settings_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(settings_row)

	var audio_card := _section_card(settings_row, "AUDIO")
	_add_slider_row(audio_card, "Master", "Master")
	_add_slider_row(audio_card, "Music", "Music")
	_add_slider_row(audio_card, "SFX", "SFX")
	_add_slider_row(audio_card, "Radio", "Radio")
	_add_slider_row(audio_card, "Ambience", "Ambience")
	mute_button = CheckButton.new()
	mute_button.text = "Mute all"
	mute_button.toggled.connect(_on_mute_toggled)
	audio_card.add_child(mute_button)

	var camera_card := _section_card(settings_row, "CAMERA")
	sensitivity_slider = _add_setting_slider(
		camera_card, "Sensitivity", 10.0, 300.0, 5.0, "%", _on_sensitivity_changed
	)
	invert_check = CheckButton.new()
	invert_check.text = "Invert Y"
	invert_check.toggled.connect(_on_invert_toggled)
	camera_card.add_child(invert_check)
	fov_slider = _add_setting_slider(
		camera_card,
		"Field of view",
		CameraSettings.MIN_FOV,
		CameraSettings.MAX_FOV,
		1.0,
		"°",
		_on_fov_changed
	)

	var saves_card := _section_card(content, "SAVES")
	saves_card.add_theme_constant_override("separation", 7)

	var slot_row := HBoxContainer.new()
	slot_row.add_theme_constant_override("separation", 10)
	saves_card.add_child(slot_row)

	var slot_label := Label.new()
	slot_label.text = "Slot"
	slot_label.custom_minimum_size = Vector2(56.0, 0.0)
	slot_label.add_theme_color_override("font_color", Color("#9AA8B3"))
	slot_row.add_child(slot_label)

	slot_option = OptionButton.new()
	slot_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slot_option.item_selected.connect(_on_slot_selected)
	_style_option(slot_option)
	slot_row.add_child(slot_option)

	var detail := HBoxContainer.new()
	detail.add_theme_constant_override("separation", 12)
	saves_card.add_child(detail)

	slot_thumbnail = TextureRect.new()
	slot_thumbnail.custom_minimum_size = Vector2(112.0, 63.0)
	slot_thumbnail.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slot_thumbnail.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	slot_thumbnail.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	slot_thumbnail.texture = null
	detail.add_child(slot_thumbnail)

	slot_meta_label = Label.new()
	slot_meta_label.text = ""
	slot_meta_label.custom_minimum_size = Vector2(0.0, 46.0)
	slot_meta_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slot_meta_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	slot_meta_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	slot_meta_label.add_theme_font_size_override("font_size", 11)
	slot_meta_label.add_theme_color_override("font_color", Color("#9AA8B3"))
	detail.add_child(slot_meta_label)

	var save_buttons := HBoxContainer.new()
	save_buttons.add_theme_constant_override("separation", 8)
	saves_card.add_child(save_buttons)

	save_button = _make_menu_button("SAVE SLOT", "secondary", 34.0)
	save_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_button.pressed.connect(_on_save_pressed)
	save_buttons.add_child(save_button)

	load_button = _make_menu_button("LOAD SLOT", "secondary", 34.0)
	load_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	load_button.pressed.connect(_on_load_pressed)
	save_buttons.add_child(load_button)

	autosave_load_button = _make_menu_button("LOAD AUTOSAVE", "secondary", 34.0)
	autosave_load_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	autosave_load_button.pressed.connect(_on_load_autosave_pressed)
	save_buttons.add_child(autosave_load_button)

	var reset_button := _make_menu_button("RESET SETTINGS", "ghost", 30.0)
	reset_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_button.pressed.connect(_on_reset_pressed)
	saves_card.add_child(reset_button)

	status_label = Label.new()
	status_label.text = ""
	status_label.custom_minimum_size = Vector2(0.0, 16.0)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.add_theme_font_size_override("font_size", 11)
	status_label.add_theme_color_override("font_color", Color("#45E0D0"))
	content.add_child(status_label)

	# ---- Controls reference ---------------------------------------------
	var controls := VBoxContainer.new()
	controls.custom_minimum_size = Vector2(238.0, 0.0)
	controls.add_theme_constant_override("separation", 10)
	layout.add_child(controls)

	var controls_title := Label.new()
	controls_title.text = "CONTROLS"
	controls_title.add_theme_font_size_override("font_size", 14)
	controls_title.add_theme_color_override("font_color", Color("#45E0D0"))
	controls.add_child(controls_title)

	var foot_card := _section_card(controls, "ON FOOT")
	_add_control_line(foot_card, "Move", "move")
	_add_control_line(foot_card, "Run", "sprint")
	_add_control_line(foot_card, "Attack", "attack")
	_add_control_line(foot_card, "Block / aim", "block")
	_add_control_line(foot_card, "Grab", "grab")
	_add_control_line(foot_card, "Reload", "reload")
	_add_control_line(foot_card, "Interact", "interact")
	_add_control_line(foot_card, "Vehicle", "enter_vehicle")

	var drive_card := _section_card(controls, "DRIVING")
	_add_control_line(drive_card, "Throttle", "accelerate")
	_add_control_line(drive_card, "Brake", "brake_reverse")
	_add_control_line(drive_card, "Steer", "move")
	_add_control_line(drive_card, "Handbrake", "handbrake")
	_add_control_line(drive_card, "Radio", "radio_toggle")
	_add_control_line(drive_card, "Exit", "enter_vehicle")

	var system_card := _section_card(controls, "SYSTEM")
	_add_control_line(system_card, "Map", "toggle_map")
	_add_control_line(system_card, "Jobs & log", "toggle_jobs")
	_add_control_line(system_card, "Phone", "toggle_phone")
	_add_control_line(system_card, "Resume", "release_mouse")
	_refresh_controls()


func _section_card(parent: Container, heading_text: String) -> VBoxContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.038, 0.052, 0.066, 0.94)
	style.border_color = Color(0.16, 0.25, 0.30, 0.90)
	style.set_border_width_all(1)
	style.set_corner_radius_all(9)
	style.set_content_margin_all(13)
	card.add_theme_stylebox_override("panel", style)
	parent.add_child(card)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	card.add_child(box)

	var heading := Label.new()
	heading.text = heading_text
	heading.add_theme_font_size_override("font_size", 11)
	heading.add_theme_color_override("font_color", Color("#45E0D0"))
	box.add_child(heading)
	return box


## One reference row in the pause menu's controls card. The key text follows
## the active device, so the menu swaps from WASD to stick labels when a pad
## is picked up.
func _add_control_line(box: VBoxContainer, label_text: String, action: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)

	var name_label := Label.new()
	name_label.text = label_text
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.add_theme_font_size_override("font_size", 12)
	name_label.add_theme_color_override("font_color", Color("#A6B3BE"))
	row.add_child(name_label)

	var key_label := Label.new()
	key_label.text = InputGlyphs.glyph(action)
	key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	key_label.add_theme_font_size_override("font_size", 12)
	key_label.add_theme_color_override("font_color", Color("#F2F0EA"))
	row.add_child(key_label)
	_controls_rows.append({"label": key_label, "action": action})


func _refresh_controls() -> void:
	for row in _controls_rows:
		var label := row.get("label") as Label
		var action := str(row.get("action", ""))
		if label != null and not action.is_empty():
			label.text = InputGlyphs.glyph(action)


func _make_menu_button(text: String, kind: String, height: float) -> Button:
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
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", hover)
	return button


func _style_option(option: OptionButton) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.035, 0.050, 0.060, 0.95)
	normal.border_color = Color(0.18, 0.28, 0.33, 0.90)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(6)
	normal.set_content_margin_all(7)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.border_color = Color(0.27, 0.85, 0.75, 0.65)
	option.add_theme_stylebox_override("normal", normal)
	option.add_theme_stylebox_override("hover", hover)
	option.add_theme_stylebox_override("pressed", hover)
	option.add_theme_stylebox_override("focus", hover)
	option.add_theme_color_override("font_color", Color("#D6E0E6"))


func _style_slider(slider: HSlider) -> void:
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
	var grabber := _circle_texture(14, Color("#6FE3C1"))
	slider.add_theme_icon_override("grabber", grabber)
	slider.add_theme_icon_override("grabber_highlight", _circle_texture(14, Color("#B8FFF0")))
	slider.add_theme_icon_override("grabber_disabled", grabber)


func _circle_texture(diameter: int, color: Color) -> Texture2D:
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


func _on_map_pressed() -> void:
	Sfx.play("ui_click", -8.0)
	close()
	var map_screen := get_tree().get_first_node_in_group("map_screen") as MapScreen
	if map_screen != null:
		map_screen.open()


func _on_jobs_pressed() -> void:
	Sfx.play("ui_click", -8.0)
	close()
	var job_log := get_tree().get_first_node_in_group("job_log") as JobLog
	if job_log != null:
		job_log.open()


func _on_phone_pressed() -> void:
	Sfx.play("ui_click", -8.0)
	close()
	var phone := get_tree().get_first_node_in_group("phone") as Phone
	if phone != null:
		phone.open()


func _add_slider_row(box: VBoxContainer, label_text: String, bus_name: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)

	var name_label := Label.new()
	name_label.text = label_text
	name_label.custom_minimum_size = Vector2(84.0, 0.0)
	row.add_child(name_label)

	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 100.0
	slider.step = 1.0
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size = Vector2(110.0, 24.0)
	_style_slider(slider)
	row.add_child(slider)

	var value_label := Label.new()
	value_label.custom_minimum_size = Vector2(48.0, 0.0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value_label)

	sliders[bus_name] = slider
	_value_labels[bus_name] = value_label
	slider.value_changed.connect(_on_slider_changed.bind(bus_name))


func _add_setting_slider(
	box: VBoxContainer,
	label_text: String,
	min_value: float,
	max_value: float,
	step: float,
	suffix: String,
	on_change: Callable
) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)

	var name_label := Label.new()
	name_label.text = label_text
	name_label.custom_minimum_size = Vector2(84.0, 0.0)
	row.add_child(name_label)

	var slider := HSlider.new()
	slider.min_value = min_value
	slider.max_value = max_value
	slider.step = step
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size = Vector2(110.0, 24.0)
	_style_slider(slider)
	row.add_child(slider)

	var value_label := Label.new()
	value_label.custom_minimum_size = Vector2(48.0, 0.0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value_label)

	slider.value_changed.connect(
		func(value: float) -> void:
			value_label.text = "%d%s" % [int(round(value)), suffix]
			if not _syncing:
				on_change.call(value)
	)
	return slider


func _on_slider_changed(value: float, bus_name: String) -> void:
	var value_label := _value_labels.get(bus_name) as Label
	if value_label != null:
		value_label.text = "%d%%" % int(round(value))
	if _syncing:
		return
	AudioManager.set_volume(bus_name, value / 100.0)


func _on_mute_toggled(pressed: bool) -> void:
	if not _syncing:
		AudioManager.set_muted(pressed)


func _on_mute_changed(muted: bool) -> void:
	if mute_button != null:
		mute_button.set_pressed_no_signal(muted)


func _on_sensitivity_changed(value: float) -> void:
	CameraSettings.set_mouse_sensitivity(value / 100.0)


func _on_invert_toggled(pressed: bool) -> void:
	if not _syncing:
		CameraSettings.set_invert_y(pressed)


func _on_fov_changed(value: float) -> void:
	CameraSettings.set_fov(value)


func _on_camera_setting_changed(_key: String, _value: Variant) -> void:
	_sync_camera()


func _on_device_changed(_device: String) -> void:
	_refresh_hint()
	_refresh_controls()


func _refresh_hint() -> void:
	if hint_label == null:
		return
	if InputGlyphs.is_gamepad():
		hint_label.text = "%s or %s to resume. Settings save automatically." % [
			InputGlyphs.glyph("release_mouse"),
			InputGlyphs.glyph("cancel"),
		]
	else:
		hint_label.text = "Esc to resume. Settings save automatically."


func _on_save_pressed() -> void:
	Sfx.play("ui_click", -10.0)
	var slot := SaveManager.current_slot
	var saved := SaveManager.save_game(slot)
	if saved:
		_show_status("Saved slot %d" % slot)
	else:
		_show_status("Save failed")
	_sync_slots()


func _on_load_pressed() -> void:
	Sfx.play("ui_click", -10.0)
	var slot := SaveManager.current_slot
	var loaded := SaveManager.load_game(slot)
	if loaded:
		_show_status("Loaded slot %d" % slot)
	else:
		_show_status("No save in slot %d" % slot)
	_sync_slots()


func _on_load_autosave_pressed() -> void:
	Sfx.play("ui_click", -10.0)
	var loaded := SaveManager.load_game(SaveManager.AUTOSAVE_SLOT)
	if loaded:
		_show_status("Loaded autosave")
	else:
		_show_status("No autosave yet")
	_sync_slots()


func _on_slot_selected(index: int) -> void:
	if _syncing:
		return
	SaveManager.set_current_slot(slot_option.get_item_id(index))
	Sfx.play("ui_click", -12.0)
	_sync_slot_detail()


func _sync_slots() -> void:
	if slot_option == null:
		return
	_syncing = true
	slot_option.clear()
	for meta in SaveManager.list_slots(false):
		var slot := int(meta.get("slot", 0))
		slot_option.add_item(_slot_option_text(meta), slot)
	if slot_option.item_count == 0:
		_syncing = false
		return
	var index := clampi(SaveManager.current_slot - 1, 0, slot_option.item_count - 1)
	slot_option.select(index)
	_syncing = false
	_sync_slot_detail()


func _sync_slot_detail() -> void:
	if slot_option == null or slot_meta_label == null:
		return
	var index := slot_option.selected
	if index < 0:
		return
	var slot := slot_option.get_item_id(index)
	SaveManager.set_current_slot(slot)
	var meta := SaveManager.get_slot_metadata(slot)
	if not bool(meta.get("exists", false)):
		if bool(meta.get("corrupt", false)):
			slot_meta_label.text = "Unreadable save and no backup. Pick another slot."
		else:
			slot_meta_label.text = "Empty slot — saving writes here."
		_set_slot_thumbnail("")
		return

	var state := str(meta.get("mission_state", ""))
	var state_text := "Free roam"
	if state == "done":
		state_text = "Mission complete"
	elif not state.is_empty():
		state_text = "Step: %s" % state.capitalize()
	var recovered := " · backup recovered" if bool(meta.get("recovered", false)) else ""
	slot_meta_label.text = "%s · %s%s\n$%d · %s played · %s" % [
		str(meta.get("mission_title", "Free roam")),
		state_text,
		recovered,
		int(meta.get("money", 0)),
		_format_playtime(float(meta.get("playtime_seconds", 0.0))),
		_format_timestamp(int(meta.get("saved_at_unix", 0))),
	]
	_set_slot_thumbnail(str(meta.get("thumbnail", "")))


func _slot_option_text(meta: Dictionary) -> String:
	var slot := int(meta.get("slot", 0))
	if bool(meta.get("exists", false)):
		return "Slot %d — %s" % [slot, str(meta.get("mission_title", "Free roam"))]
	if bool(meta.get("corrupt", false)):
		return "Slot %d — unreadable" % slot
	return "Slot %d — empty" % slot


func _set_slot_thumbnail(path: String) -> void:
	if slot_thumbnail == null:
		return
	slot_thumbnail.texture = null
	slot_thumbnail.visible = false
	if path.is_empty() or not FileAccess.file_exists(path):
		return
	var image := Image.load_from_file(path)
	if image == null or image.is_empty():
		return
	slot_thumbnail.texture = ImageTexture.create_from_image(image)
	slot_thumbnail.visible = true


func _format_playtime(seconds: float) -> String:
	var total := int(maxf(seconds, 0.0))
	var hours := int(total / 3600)
	var minutes := int((total % 3600) / 60)
	return "%02d:%02d:%02d" % [hours, minutes, total % 60]


func _format_timestamp(unix: int) -> String:
	if unix <= 0:
		return "—"
	return Time.get_datetime_string_from_unix_time(unix, true)


func _on_quit_pressed() -> void:
	Sfx.play("ui_click", -8.0)
	get_tree().quit()


func _on_reset_pressed() -> void:
	Sfx.play("ui_click", -8.0)
	AudioManager.reset_to_defaults()
	CameraSettings.reset_to_defaults()
	_show_status("Settings reset")


func _sync_from_settings() -> void:
	_syncing = true
	for bus_name in sliders:
		var slider := sliders[bus_name] as HSlider
		if slider == null:
			continue
		slider.value = AudioManager.get_volume(bus_name) * 100.0
		var value_label := _value_labels.get(bus_name) as Label
		if value_label != null:
			value_label.text = "%d%%" % int(round(slider.value))
	if mute_button != null:
		mute_button.set_pressed_no_signal(AudioManager.is_muted())
	if sensitivity_slider != null:
		sensitivity_slider.value = CameraSettings.get_mouse_sensitivity() * 100.0
	if invert_check != null:
		invert_check.set_pressed_no_signal(CameraSettings.is_inverted_y())
	if fov_slider != null:
		fov_slider.value = CameraSettings.get_fov()
	_syncing = false


func _sync_camera() -> void:
	_syncing = true
	if sensitivity_slider != null:
		sensitivity_slider.value = CameraSettings.get_mouse_sensitivity() * 100.0
	if invert_check != null:
		invert_check.set_pressed_no_signal(CameraSettings.is_inverted_y())
	if fov_slider != null:
		fov_slider.value = CameraSettings.get_fov()
	_syncing = false


func _show_status(text: String) -> void:
	if status_label != null:
		status_label.text = text
