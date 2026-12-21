class_name SettingsPanel
extends VBoxContainer
## Shared audio, camera, and accessibility settings, used by the pause menu
## and the title screen. Every change is applied live through AudioManager,
## CameraSettings, and AccessibilitySettings; the panel never writes engine
## singletons directly.
##
## The owning screen supplies its own heading and any surrounding chrome.
## Public control references stay stable so tests and older callers can drive
## the same widgets the player sees.

signal reset_applied

var sliders: Dictionary = {}
var mute_button: CheckButton
var sensitivity_slider: HSlider
var invert_check: CheckButton
var fov_slider: HSlider
var subtitle_slider: HSlider
var solid_subtitles_check: CheckButton
var colorblind_check: CheckButton
var reduce_motion_check: CheckButton
var reset_button: Button
var _value_labels: Dictionary = {}
var _subtitle_value_label: Label
var _syncing := false


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_build_ui()
	sync_from_settings()
	AudioManager.volumes_changed.connect(sync_from_settings)
	AudioManager.mute_changed.connect(_on_mute_changed)
	CameraSettings.changed.connect(_on_camera_setting_changed)
	AccessibilitySettings.changed.connect(_on_accessibility_setting_changed)


func _build_ui() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(row)

	var audio_card := _section_card(row, "AUDIO")
	_add_slider_row(audio_card, "Master", "Master")
	_add_slider_row(audio_card, "Music", "Music")
	_add_slider_row(audio_card, "SFX", "SFX")
	_add_slider_row(audio_card, "Radio", "Radio")
	_add_slider_row(audio_card, "Ambience", "Ambience")
	mute_button = CheckButton.new()
	mute_button.text = "Mute all"
	mute_button.toggled.connect(_on_mute_toggled)
	audio_card.add_child(mute_button)

	var camera_card := _section_card(row, "CAMERA")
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

	_build_accessibility(self)

	reset_button = UIStyle.menu_button("RESET SETTINGS", "ghost", 30.0)
	reset_button.name = "ResetSettings"
	reset_button.pressed.connect(_on_reset_pressed)
	add_child(reset_button)


## Two compact rows under the audio/camera cards keep the pause menu inside
## 720p while still exposing every accessibility option to keyboard and pad.
## The heading shares the subtitle row so the card stays short enough for a
## 720p pause panel.
func _build_accessibility(parent: Container) -> void:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override(
		"panel", UIStyle.panel_box(UIStyle.EDGE, 13.0, 0.94)
	)
	parent.add_child(card)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	card.add_child(box)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)
	box.add_child(top_row)

	var heading := Label.new()
	heading.text = "ACCESSIBILITY"
	heading.add_theme_font_size_override("font_size", 11)
	heading.add_theme_color_override("font_color", Color("#45E0D0"))
	heading.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_row.add_child(heading)

	var subtitle_label := Label.new()
	subtitle_label.text = "Subtitle size"
	subtitle_label.custom_minimum_size = Vector2(84.0, 0.0)
	top_row.add_child(subtitle_label)

	subtitle_slider = HSlider.new()
	subtitle_slider.name = "SubtitleSizeSlider"
	subtitle_slider.min_value = AccessibilitySettings.MIN_SUBTITLE_SCALE * 100.0
	subtitle_slider.max_value = AccessibilitySettings.MAX_SUBTITLE_SCALE * 100.0
	subtitle_slider.step = 25.0
	subtitle_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	subtitle_slider.custom_minimum_size = Vector2(110.0, 24.0)
	UIStyle.style_slider(subtitle_slider)
	top_row.add_child(subtitle_slider)

	_subtitle_value_label = Label.new()
	_subtitle_value_label.custom_minimum_size = Vector2(44.0, 0.0)
	_subtitle_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top_row.add_child(_subtitle_value_label)
	subtitle_slider.value_changed.connect(_on_subtitle_scale_changed)

	var toggles := HBoxContainer.new()
	toggles.add_theme_constant_override("separation", 14)
	box.add_child(toggles)

	solid_subtitles_check = CheckButton.new()
	solid_subtitles_check.name = "SolidSubtitlesCheck"
	solid_subtitles_check.text = "Solid subtitles"
	solid_subtitles_check.toggled.connect(_on_solid_subtitles_toggled)
	toggles.add_child(solid_subtitles_check)

	colorblind_check = CheckButton.new()
	colorblind_check.name = "ColorblindCuesCheck"
	colorblind_check.text = "Colour-blind cues"
	colorblind_check.toggled.connect(_on_colorblind_cues_toggled)
	toggles.add_child(colorblind_check)

	reduce_motion_check = CheckButton.new()
	reduce_motion_check.name = "ReduceMotionCheck"
	reduce_motion_check.text = "Reduce motion"
	reduce_motion_check.toggled.connect(_on_reduce_motion_toggled)
	toggles.add_child(reduce_motion_check)


func _section_card(parent: Container, heading_text: String) -> VBoxContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override(
		"panel", UIStyle.panel_box(UIStyle.EDGE, 13.0, 0.94)
	)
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
	UIStyle.style_slider(slider)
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
	UIStyle.style_slider(slider)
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
	sync_camera()


func _on_subtitle_scale_changed(value: float) -> void:
	if _subtitle_value_label != null:
		_subtitle_value_label.text = "%d%%" % int(round(value))
	if _syncing:
		return
	AccessibilitySettings.set_subtitle_scale(value / 100.0)


func _on_solid_subtitles_toggled(pressed: bool) -> void:
	if not _syncing:
		AccessibilitySettings.set_solid_subtitles(pressed)


func _on_colorblind_cues_toggled(pressed: bool) -> void:
	if not _syncing:
		AccessibilitySettings.set_colorblind_cues(pressed)


func _on_reduce_motion_toggled(pressed: bool) -> void:
	if not _syncing:
		AccessibilitySettings.set_reduce_motion(pressed)


func _on_accessibility_setting_changed(_key: String, _value: Variant) -> void:
	sync_accessibility()


func _on_reset_pressed() -> void:
	Sfx.play("ui_click", -8.0)
	AudioManager.reset_to_defaults()
	CameraSettings.reset_to_defaults()
	AccessibilitySettings.reset_to_defaults()
	sync_from_settings()
	reset_applied.emit()


## Pulls every control from the saved settings. Called on open and whenever a
## live setting changes, with signals suppressed so syncing never writes back.
func sync_from_settings() -> void:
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
	sync_accessibility()
	_syncing = false


func sync_camera() -> void:
	_syncing = true
	if sensitivity_slider != null:
		sensitivity_slider.value = CameraSettings.get_mouse_sensitivity() * 100.0
	if invert_check != null:
		invert_check.set_pressed_no_signal(CameraSettings.is_inverted_y())
	if fov_slider != null:
		fov_slider.value = CameraSettings.get_fov()
	_syncing = false


## Pulls the accessibility controls from the autoload with signals suppressed.
func sync_accessibility() -> void:
	_syncing = true
	if subtitle_slider != null:
		subtitle_slider.value = AccessibilitySettings.get_subtitle_scale() * 100.0
		if _subtitle_value_label != null:
			_subtitle_value_label.text = "%d%%" % int(round(subtitle_slider.value))
	if solid_subtitles_check != null:
		solid_subtitles_check.set_pressed_no_signal(AccessibilitySettings.solid_subtitles())
	if colorblind_check != null:
		colorblind_check.set_pressed_no_signal(AccessibilitySettings.is_colorblind_cues())
	if reduce_motion_check != null:
		reduce_motion_check.set_pressed_no_signal(AccessibilitySettings.is_reduce_motion())
	_syncing = false
