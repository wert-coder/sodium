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
var resume_button: Button
var quit_button: Button
var status_label: Label
var _value_labels: Dictionary = {}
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
	visible = false


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("release_mouse"):
		toggle()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func open() -> void:
	if visible:
		return
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.play("ui_click", -8.0)
	Sfx.set_engine_paused(true)
	_show_status("")
	_sync_from_settings()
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


func _build_ui() -> void:
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)

	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.015, 0.025, 0.68)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(500.0, 0.0)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.035, 0.045, 0.065, 0.97)
	panel_style.border_color = Color(0.27, 0.85, 0.75, 0.7)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(8)
	panel_style.set_content_margin_all(26)
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)

	var title := Label.new()
	title.text = "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color("#F5C451"))
	box.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "NIGHTFALL CITY"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 12)
	subtitle.add_theme_color_override("font_color", Color("#9AA3B2"))
	box.add_child(subtitle)

	var separator := HSeparator.new()
	box.add_child(separator)

	var audio_heading := Label.new()
	audio_heading.text = "AUDIO"
	audio_heading.add_theme_font_size_override("font_size", 12)
	audio_heading.add_theme_color_override("font_color", Color("#45E0D0"))
	box.add_child(audio_heading)

	_add_slider_row(box, "Master", "Master")
	_add_slider_row(box, "Music", "Music")
	_add_slider_row(box, "SFX", "SFX")

	mute_button = CheckButton.new()
	mute_button.text = "Mute all"
	mute_button.toggled.connect(_on_mute_toggled)
	box.add_child(mute_button)

	var camera_heading := Label.new()
	camera_heading.text = "CAMERA"
	camera_heading.add_theme_font_size_override("font_size", 12)
	camera_heading.add_theme_color_override("font_color", Color("#45E0D0"))
	box.add_child(camera_heading)

	sensitivity_slider = _add_setting_slider(
		box, "Sensitivity", 10.0, 300.0, 5.0, "%", _on_sensitivity_changed
	)
	invert_check = CheckButton.new()
	invert_check.text = "Invert Y"
	invert_check.toggled.connect(_on_invert_toggled)
	box.add_child(invert_check)
	fov_slider = _add_setting_slider(
		box,
		"Field of view",
		CameraSettings.MIN_FOV,
		CameraSettings.MAX_FOV,
		1.0,
		"°",
		_on_fov_changed
	)

	var separator_two := HSeparator.new()
	box.add_child(separator_two)

	var buttons := GridContainer.new()
	buttons.columns = 2
	buttons.add_theme_constant_override("h_separation", 12)
	buttons.add_theme_constant_override("v_separation", 8)
	box.add_child(buttons)

	save_button = Button.new()
	save_button.text = "Save game"
	save_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_button.pressed.connect(_on_save_pressed)
	buttons.add_child(save_button)

	load_button = Button.new()
	load_button.text = "Load game"
	load_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	load_button.pressed.connect(_on_load_pressed)
	buttons.add_child(load_button)

	resume_button = Button.new()
	resume_button.text = "Resume"
	resume_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	resume_button.pressed.connect(close)
	buttons.add_child(resume_button)

	quit_button = Button.new()
	quit_button.text = "Quit to desktop"
	quit_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quit_button.pressed.connect(_on_quit_pressed)
	buttons.add_child(quit_button)

	var reset_button := Button.new()
	reset_button.text = "Reset settings"
	reset_button.pressed.connect(_on_reset_pressed)
	box.add_child(reset_button)

	status_label = Label.new()
	status_label.text = ""
	status_label.custom_minimum_size = Vector2(0.0, 16.0)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.add_theme_font_size_override("font_size", 12)
	status_label.add_theme_color_override("font_color", Color("#45E0D0"))
	box.add_child(status_label)

	var hint := Label.new()
	hint.text = "Esc to resume. Settings save automatically."
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color("#7C8494"))
	box.add_child(hint)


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
	slider.custom_minimum_size = Vector2(220.0, 24.0)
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
	slider.custom_minimum_size = Vector2(220.0, 24.0)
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


func _on_save_pressed() -> void:
	Sfx.play("ui_click", -10.0)
	var saved := SaveManager.save_game()
	_show_status("Game saved" if saved else "Save failed")


func _on_load_pressed() -> void:
	Sfx.play("ui_click", -10.0)
	var loaded := SaveManager.load_game()
	_show_status("Game loaded" if loaded else "No save loaded")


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
