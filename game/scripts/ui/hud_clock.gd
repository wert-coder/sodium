class_name HudClock
extends Control
## Top-centre clock, weather, and camera view readout. The clock phase is
## appended so the player can tell dawn from dusk at a glance.

var clock_panel: PanelContainer
var clock_label: Label
var weather_label: Label
var view_label: Label
var _clock_icon: UIStyle.Glyph


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()


func _build() -> void:
	clock_panel = PanelContainer.new()
	clock_panel.name = "ClockPanel"
	clock_panel.anchor_left = 0.5
	clock_panel.anchor_right = 0.5
	clock_panel.offset_left = -112.0
	clock_panel.offset_right = 112.0
	clock_panel.offset_top = 16.0
	clock_panel.offset_bottom = 74.0
	clock_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clock_panel.add_theme_stylebox_override(
		"panel", UIStyle.panel_box(UIStyle.BLUE, 8.0, 0.78)
	)
	add_child(clock_panel)

	var clock_box := VBoxContainer.new()
	clock_box.add_theme_constant_override("separation", 0)
	clock_panel.add_child(clock_box)

	var clock_row := HBoxContainer.new()
	clock_row.alignment = BoxContainer.ALIGNMENT_CENTER
	clock_row.add_theme_constant_override("separation", 6)
	clock_box.add_child(clock_row)

	_clock_icon = UIStyle.Glyph.new()
	_clock_icon.kind = UIStyle.Glyph.Kind.MOON
	_clock_icon.color = UIStyle.BLUE
	_clock_icon.custom_minimum_size = Vector2(16.0, 16.0)
	_clock_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	clock_row.add_child(_clock_icon)

	clock_label = Label.new()
	clock_label.text = "21:30"
	clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clock_label.add_theme_font_size_override("font_size", 24)
	clock_label.add_theme_color_override("font_color", Color("#E8EDF4"))
	clock_row.add_child(clock_label)

	weather_label = Label.new()
	weather_label.text = "CLEAR"
	weather_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	weather_label.add_theme_font_size_override("font_size", 11)
	weather_label.add_theme_color_override("font_color", Color("#F2C879"))
	clock_box.add_child(weather_label)

	view_label = Label.new()
	view_label.name = "ViewLabel"
	view_label.text = "THIRD PERSON"
	view_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	view_label.add_theme_font_size_override("font_size", 10)
	view_label.add_theme_color_override("font_color", Color("#8B9AA7"))
	clock_box.add_child(view_label)


## 24-hour clock at the top of the screen. The phase is appended so the player
## can tell dawn from dusk at a glance.
func set_clock(hour: float, weather: String) -> void:
	if clock_label == null:
		return
	var hours := int(fposmod(hour, 24.0))
	var minutes := int(fposmod(hour, 1.0) * 60.0)
	var phase := "NIGHT"
	if hour >= 5.0 and hour < 8.0:
		phase = "DAWN"
	elif hour >= 8.0 and hour < 17.0:
		phase = "DAY"
	elif hour >= 17.0 and hour < 20.0:
		phase = "DUSK"
	clock_label.text = "%02d:%02d" % [hours, minutes]
	weather_label.text = "%s · %s" % [phase, weather]
	if _clock_icon != null:
		_clock_icon.kind = (
			UIStyle.Glyph.Kind.SUN if phase == "DAY"
			else UIStyle.Glyph.Kind.MOON
		)
		_clock_icon.color = UIStyle.GOLD if phase == "DAY" else UIStyle.BLUE


## Compact view indicator under the clock. The prompt is also repeated as a
## toast on toggle, but the persistent label prevents "which view am I in?"
## confusion after loading a save.
func set_view_mode(mode: int) -> void:
	if view_label == null:
		return
	view_label.text = CameraRig.view_name(mode)


func set_weather(label: String, state: String) -> void:
	if weather_label == null:
		return
	weather_label.text = "%s · %s" % [phase_for_clock(), label]
	match state:
		"rain":
			weather_label.add_theme_color_override("font_color", Color("#75A9D0"))
		"storm":
			weather_label.add_theme_color_override("font_color", Color("#C6A0F2"))
		"fog":
			weather_label.add_theme_color_override("font_color", Color("#A7B0BD"))
		"overcast":
			weather_label.add_theme_color_override("font_color", Color("#AEBBC9"))
		_:
			weather_label.add_theme_color_override("font_color", Color("#F2C879"))


func phase_for_clock() -> String:
	if clock_label == null:
		return "NIGHT"
	var parts := clock_label.text.split(":")
	if parts.size() != 2:
		return "NIGHT"
	var hour := float(parts[0]) + float(parts[1]) / 60.0
	if hour >= 5.0 and hour < 8.0:
		return "DAWN"
	if hour >= 8.0 and hour < 17.0:
		return "DAY"
	if hour >= 17.0 and hour < 20.0:
		return "DUSK"
	return "NIGHT"
