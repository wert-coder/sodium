class_name HudVehicle
extends Control
## Driving readouts: speed, body condition strip, and one-line radio station.
## Callers push speed and condition; the radio readout pulls from the Radio
## autoload on demand and when its signals fire.

var speed_label: Label
var vehicle_condition_label: Label
var radio_label: Label
var _driving := false
var _vehicle_condition := 100.0
var _vehicle_zone := ""
var _vehicle_state := ""
var _vehicle_name := ""
var _vehicle_flash := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()


func _build() -> void:
	speed_label = Label.new()
	speed_label.anchor_left = 1.0
	speed_label.anchor_right = 1.0
	speed_label.anchor_top = 1.0
	speed_label.anchor_bottom = 1.0
	speed_label.offset_left = -220.0
	speed_label.offset_right = -24.0
	speed_label.offset_top = -56.0
	speed_label.offset_bottom = -20.0
	speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	speed_label.add_theme_font_size_override("font_size", 26)
	speed_label.add_theme_color_override("font_color", Color("#7CC7FF"))
	add_child(speed_label)

	vehicle_condition_label = Label.new()
	vehicle_condition_label.name = "VehicleConditionLabel"
	vehicle_condition_label.anchor_left = 1.0
	vehicle_condition_label.anchor_right = 1.0
	vehicle_condition_label.anchor_top = 1.0
	vehicle_condition_label.anchor_bottom = 1.0
	vehicle_condition_label.offset_left = -300.0
	vehicle_condition_label.offset_right = -24.0
	vehicle_condition_label.offset_top = -84.0
	vehicle_condition_label.offset_bottom = -58.0
	vehicle_condition_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	vehicle_condition_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	vehicle_condition_label.add_theme_font_size_override("font_size", 14)
	vehicle_condition_label.add_theme_color_override("font_color", Color("#8FB8C9"))
	vehicle_condition_label.visible = false
	add_child(vehicle_condition_label)

	# A dim one-line stereo readout sits above the body strip while driving.
	# It is the only radio UI: no marker, no extra panel, and it disappears the
	# moment the player steps out.
	radio_label = Label.new()
	radio_label.name = "RadioLabel"
	radio_label.anchor_left = 1.0
	radio_label.anchor_right = 1.0
	radio_label.anchor_top = 1.0
	radio_label.anchor_bottom = 1.0
	radio_label.offset_left = -360.0
	radio_label.offset_right = -24.0
	radio_label.offset_top = -112.0
	radio_label.offset_bottom = -86.0
	radio_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	radio_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	radio_label.add_theme_font_size_override("font_size", 13)
	radio_label.add_theme_color_override("font_color", Color("#8FB8C9"))
	radio_label.visible = false
	add_child(radio_label)


func set_driving(value: bool) -> void:
	_driving = value
	if vehicle_condition_label != null:
		vehicle_condition_label.visible = value
	refresh_radio()


## One-line station/track readout for the driven car. Reads the radio autoload
## instead of caching state, so a track change during a long drive updates the
## HUD even if the player never leaves the seat.
func refresh_radio() -> void:
	if radio_label == null:
		return
	radio_label.visible = _driving and Radio.in_vehicle()
	if not radio_label.visible:
		return
	if not Radio.power_on():
		radio_label.text = "RADIO OFF"
		radio_label.add_theme_color_override("font_color", Color("#66727E"))
		return
	radio_label.text = "%s %s · %s" % [
		Radio.station_frequency(), Radio.station_name(), Radio.track_title()
	]
	radio_label.add_theme_color_override("font_color", Color("#8FB8C9"))


func set_speed(kilometers_per_hour: float) -> void:
	if speed_label == null:
		return
	if kilometers_per_hour > 0.5:
		speed_label.text = "%d km/h" % int(round(kilometers_per_hour))
	else:
		speed_label.text = ""


## Vehicle body strip above the speed readout while driving. `zone` is the
## worst damaged panel and is omitted when the body is straight. `state` is
## empty, "STEAMING", "SMOKING", or "STALLED" once engine wear reaches a band.
func set_vehicle_condition(
	value: float,
	zone := "",
	state := "",
	vehicle_name := ""
) -> void:
	_vehicle_condition = clampf(value, 0.0, 100.0)
	_vehicle_zone = zone
	_vehicle_state = state
	_vehicle_name = vehicle_name
	if vehicle_condition_label == null:
		return
	vehicle_condition_label.text = _vehicle_strip_text()
	_apply_vehicle_condition_color()


func _vehicle_strip_text() -> String:
	var text := ""
	if not _vehicle_name.is_empty():
		text = _vehicle_name.to_upper() + " · "
	text += "BODY %d%%" % roundi(_vehicle_condition)
	if not _vehicle_zone.is_empty():
		text += " · %s" % _vehicle_zone.to_upper()
	if not _vehicle_state.is_empty():
		text += " · %s" % _vehicle_state
	return text


## Short amber pulse and a red condition strip on a crash. The condition value
## itself is refreshed by the player after the hit.
func flash_vehicle_damage(zone: String) -> void:
	_vehicle_zone = zone
	_vehicle_flash = 0.7
	if vehicle_condition_label != null:
		var prefix := ""
		if not _vehicle_name.is_empty():
			prefix = _vehicle_name.to_upper() + " · "
		var suffix := ""
		if not _vehicle_state.is_empty():
			suffix = " · " + _vehicle_state
		vehicle_condition_label.text = "%sBODY %d%% · %s HIT%s" % [
			prefix, roundi(_vehicle_condition), zone.to_upper(), suffix
		]
		vehicle_condition_label.add_theme_color_override("font_color", UIStyle.DANGER)


func _apply_vehicle_condition_color() -> void:
	if vehicle_condition_label == null:
		return
	if _vehicle_condition <= 30.0:
		vehicle_condition_label.add_theme_color_override("font_color", UIStyle.DANGER)
	elif _vehicle_condition <= 60.0:
		vehicle_condition_label.add_theme_color_override("font_color", Color("#F5C451"))
	else:
		vehicle_condition_label.add_theme_color_override("font_color", Color("#8FB8C9"))


func _process(delta: float) -> void:
	if _vehicle_flash > 0.0:
		_vehicle_flash = maxf(0.0, _vehicle_flash - delta)
		if _vehicle_flash <= 0.0:
			set_vehicle_condition(
				_vehicle_condition, _vehicle_zone, _vehicle_state, _vehicle_name
			)
