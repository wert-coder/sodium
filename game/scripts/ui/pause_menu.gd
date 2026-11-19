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
var quit_button: Button
var status_label: Label
var hint_label: Label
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
	# The map screen owns the paused UI while it is open; opening the pause
	# menu underneath it would stack two full-screen layers.
	var map_screen := get_tree().get_first_node_in_group("map_screen") as MapScreen
	if map_screen != null and map_screen.is_open():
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
	panel.custom_minimum_size = Vector2(640.0, 0.0)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.035, 0.045, 0.065, 0.97)
	panel_style.border_color = Color(0.27, 0.85, 0.75, 0.7)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(8)
	panel_style.set_content_margin_all(20)
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)

	# The 720p base window is the tightest supported layout. Audio and camera
	# share a row, and the slot thumbnail sits beside its metadata, so every
	# control (including Quit) stays on screen without scrolling.
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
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

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 24)
	box.add_child(columns)

	var audio_column := VBoxContainer.new()
	audio_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	audio_column.add_theme_constant_override("separation", 6)
	columns.add_child(audio_column)

	var audio_heading := Label.new()
	audio_heading.text = "AUDIO"
	audio_heading.add_theme_font_size_override("font_size", 12)
	audio_heading.add_theme_color_override("font_color", Color("#45E0D0"))
	audio_column.add_child(audio_heading)

	_add_slider_row(audio_column, "Master", "Master")
	_add_slider_row(audio_column, "Music", "Music")
	_add_slider_row(audio_column, "SFX", "SFX")

	mute_button = CheckButton.new()
	mute_button.text = "Mute all"
	mute_button.toggled.connect(_on_mute_toggled)
	audio_column.add_child(mute_button)

	var camera_column := VBoxContainer.new()
	camera_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	camera_column.add_theme_constant_override("separation", 6)
	columns.add_child(camera_column)

	var camera_heading := Label.new()
	camera_heading.text = "CAMERA"
	camera_heading.add_theme_font_size_override("font_size", 12)
	camera_heading.add_theme_color_override("font_color", Color("#45E0D0"))
	camera_column.add_child(camera_heading)

	sensitivity_slider = _add_setting_slider(
		camera_column, "Sensitivity", 10.0, 300.0, 5.0, "%", _on_sensitivity_changed
	)
	invert_check = CheckButton.new()
	invert_check.text = "Invert Y"
	invert_check.toggled.connect(_on_invert_toggled)
	camera_column.add_child(invert_check)
	fov_slider = _add_setting_slider(
		camera_column,
		"Field of view",
		CameraSettings.MIN_FOV,
		CameraSettings.MAX_FOV,
		1.0,
		"°",
		_on_fov_changed
	)

	var separator_two := HSeparator.new()
	box.add_child(separator_two)

	var saves_heading := Label.new()
	saves_heading.text = "SAVES"
	saves_heading.add_theme_font_size_override("font_size", 12)
	saves_heading.add_theme_color_override("font_color", Color("#45E0D0"))
	box.add_child(saves_heading)

	var slot_row := HBoxContainer.new()
	slot_row.add_theme_constant_override("separation", 12)
	box.add_child(slot_row)

	var slot_label := Label.new()
	slot_label.text = "Slot"
	slot_label.custom_minimum_size = Vector2(84.0, 0.0)
	slot_row.add_child(slot_label)

	slot_option = OptionButton.new()
	slot_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slot_option.item_selected.connect(_on_slot_selected)
	slot_row.add_child(slot_option)

	var detail := HBoxContainer.new()
	detail.add_theme_constant_override("separation", 12)
	box.add_child(detail)

	slot_thumbnail = TextureRect.new()
	slot_thumbnail.custom_minimum_size = Vector2(128.0, 72.0)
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
	slot_meta_label.add_theme_color_override("font_color", Color("#9AA3B2"))
	detail.add_child(slot_meta_label)

	var buttons := GridContainer.new()
	buttons.columns = 2
	buttons.add_theme_constant_override("h_separation", 12)
	buttons.add_theme_constant_override("v_separation", 8)
	box.add_child(buttons)

	save_button = Button.new()
	save_button.text = "Save slot"
	save_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_button.pressed.connect(_on_save_pressed)
	buttons.add_child(save_button)

	load_button = Button.new()
	load_button.text = "Load slot"
	load_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	load_button.pressed.connect(_on_load_pressed)
	buttons.add_child(load_button)

	autosave_load_button = Button.new()
	autosave_load_button.text = "Load autosave"
	autosave_load_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	autosave_load_button.pressed.connect(_on_load_autosave_pressed)
	buttons.add_child(autosave_load_button)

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
	reset_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_button.pressed.connect(_on_reset_pressed)
	buttons.add_child(reset_button)

	status_label = Label.new()
	status_label.text = ""
	status_label.custom_minimum_size = Vector2(0.0, 16.0)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.add_theme_font_size_override("font_size", 12)
	status_label.add_theme_color_override("font_color", Color("#45E0D0"))
	box.add_child(status_label)

	hint_label = Label.new()
	hint_label.text = "Esc to resume. Settings save automatically."
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.add_theme_font_size_override("font_size", 11)
	hint_label.add_theme_color_override("font_color", Color("#7C8494"))
	box.add_child(hint_label)
	_refresh_hint()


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
