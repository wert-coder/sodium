extends Node
## Accessibility acceptance probe.
##
## Covers the Step 5 pass: persisted subtitle size and background, colour-blind
## HUD cues, reduced camera motion and flash brightness, the shared settings
## panel controls, and the pause-menu aliases. Run:
##   Godot --headless --path game res://tests/accessibility_test.tscn
## Exits non-zero on failure so CI can gate on it.

const PLAYER_SCENE := "res://scenes/player/player.tscn"

var failures := 0
var check_count := 0
var _original_accessibility: Dictionary = {}
var _original_audio: Dictionary = {}
var _original_camera: Dictionary = {}


func _ready() -> void:
	_capture_originals()
	AccessibilitySettings.use_test_storage()
	AccessibilitySettings.clear_test_storage()
	AccessibilitySettings.load_settings()
	await _run()
	_cleanup()
	if failures == 0:
		print("[ACCESS] %d checks passed." % check_count)
		get_tree().quit(0)
	else:
		push_error("[ACCESS] %d check(s) failed." % failures)
		get_tree().quit(1)


func _run() -> void:
	await _check_storage_and_defaults()
	await _check_settings_panel()
	await _check_pause_aliases()
	await _check_subtitles()
	await _check_colourblind_status()
	await _check_colourblind_vitals()
	await _check_reduced_motion()
	await _check_camera_reduced_motion()


func _check_storage_and_defaults() -> void:
	_check(
		AccessibilitySettings.settings_path() == AccessibilitySettings.TEST_SETTINGS_PATH,
		"the suite uses test accessibility storage"
	)
	_check(
		is_equal_approx(AccessibilitySettings.get_subtitle_scale(), 1.0),
		"subtitles start at 100%"
	)
	_check(not AccessibilitySettings.solid_subtitles(), "subtitles start translucent")
	_check(not AccessibilitySettings.is_colorblind_cues(), "colour-blind cues start off")
	_check(not AccessibilitySettings.is_reduce_motion(), "reduced motion starts off")

	AccessibilitySettings.set_subtitle_scale(0.5)
	_check(
		is_equal_approx(AccessibilitySettings.get_subtitle_scale(), 1.0),
		"subtitle scale clamps below 100%"
	)
	AccessibilitySettings.set_subtitle_scale(2.0)
	_check(
		is_equal_approx(AccessibilitySettings.get_subtitle_scale(), 1.5),
		"subtitle scale clamps above 150%"
	)
	AccessibilitySettings.set_subtitle_scale(1.25)
	_check(
		is_equal_approx(AccessibilitySettings.get_subtitle_scale(), 1.25),
		"subtitle scale keeps an in-range value"
	)

	var events: Array = []
	var handler := func(key: String, value: Variant) -> void:
		events.append([key, value])
	AccessibilitySettings.changed.connect(handler)
	AccessibilitySettings.set_solid_subtitles(true)
	AccessibilitySettings.set_colorblind_cues(true)
	AccessibilitySettings.set_reduce_motion(true)
	AccessibilitySettings.changed.disconnect(handler)
	_check(
		events.has(["solid_subtitles", true])
			and events.has(["colorblind_cues", true])
			and events.has(["reduce_motion", true]),
		"every accessibility change emits its key and value"
	)

	AccessibilitySettings.save_settings()
	_check(
		FileAccess.file_exists(AccessibilitySettings.settings_path()),
		"accessibility settings write a profile file"
	)
	AccessibilitySettings.reset_to_defaults(false)
	_check(
		is_equal_approx(AccessibilitySettings.get_subtitle_scale(), 1.0)
			and not AccessibilitySettings.solid_subtitles()
			and not AccessibilitySettings.is_colorblind_cues()
			and not AccessibilitySettings.is_reduce_motion(),
		"reset restores every accessibility default"
	)
	AccessibilitySettings.load_settings()
	_check(
		is_equal_approx(AccessibilitySettings.get_subtitle_scale(), 1.25)
			and AccessibilitySettings.solid_subtitles()
			and AccessibilitySettings.is_colorblind_cues()
			and AccessibilitySettings.is_reduce_motion(),
		"accessibility settings round-trip through the profile file"
	)

	AccessibilitySettings.reset_to_defaults(false)
	AccessibilitySettings.clear_test_storage()
	_check(
		not FileAccess.file_exists(AccessibilitySettings.settings_path()),
		"the test profile file is cleaned up"
	)


func _check_settings_panel() -> void:
	var panel := SettingsPanel.new()
	add_child(panel)
	await _wait_frames(1)

	_check(panel.subtitle_slider != null, "the shared panel exposes the subtitle slider")
	_check(panel.solid_subtitles_check != null, "the shared panel exposes solid subtitles")
	_check(panel.colorblind_check != null, "the shared panel exposes colour-blind cues")
	_check(panel.reduce_motion_check != null, "the shared panel exposes reduced motion")

	panel.subtitle_slider.value = 150.0
	_check(
		is_equal_approx(AccessibilitySettings.get_subtitle_scale(), 1.5),
		"the subtitle slider applies live"
	)
	_check(panel._subtitle_value_label.text == "150%", "the subtitle slider shows its value")

	panel.solid_subtitles_check.button_pressed = true
	_check(AccessibilitySettings.solid_subtitles(), "solid subtitles apply live")
	panel.colorblind_check.button_pressed = true
	_check(AccessibilitySettings.is_colorblind_cues(), "colour-blind cues apply live")
	panel.reduce_motion_check.button_pressed = true
	_check(AccessibilitySettings.is_reduce_motion(), "reduced motion applies live")

	panel.reset_button.pressed.emit()
	_check(
		is_equal_approx(AccessibilitySettings.get_subtitle_scale(), 1.0)
			and not AccessibilitySettings.solid_subtitles()
			and not AccessibilitySettings.is_colorblind_cues()
			and not AccessibilitySettings.is_reduce_motion(),
		"reset restores the accessibility defaults"
	)
	_check(
		is_equal_approx(panel.subtitle_slider.value, 100.0)
			and not panel.solid_subtitles_check.button_pressed
			and not panel.colorblind_check.button_pressed
			and not panel.reduce_motion_check.button_pressed,
		"reset refreshes every accessibility control"
	)

	panel.queue_free()
	await _wait_frames(1)


func _check_pause_aliases() -> void:
	var pause := PauseMenu.new()
	add_child(pause)
	await _wait_frames(1)
	_check(pause.settings_panel != null, "pause builds the shared settings panel")
	if pause.settings_panel != null:
		_check(
			pause.subtitle_slider == pause.settings_panel.subtitle_slider,
			"pause exposes the subtitle slider"
		)
		_check(
			pause.solid_subtitles_check == pause.settings_panel.solid_subtitles_check,
			"pause exposes solid subtitles"
		)
		_check(
			pause.colorblind_check == pause.settings_panel.colorblind_check,
			"pause exposes colour-blind cues"
		)
		_check(
			pause.reduce_motion_check == pause.settings_panel.reduce_motion_check,
			"pause exposes reduced motion"
		)
	pause.queue_free()
	await _wait_frames(1)


func _check_subtitles() -> void:
	var feed := HudFeed.new()
	add_child(feed)
	await _wait_frames(1)

	_check(
		feed.dialogue_text_label.get_theme_font_size("font_size")
			== HudFeed.DIALOGUE_BASE_FONT,
		"subtitles start at the base font size"
	)
	_check(
		is_equal_approx(
			feed.dialogue_panel.offset_top,
			HudFeed.DIALOGUE_BOTTOM - HudFeed.DIALOGUE_BASE_HEIGHT
		),
		"subtitles start at the base band height"
	)
	_check(
		feed.dialogue_panel.get_theme_stylebox("panel")
			== UIStyle.panel_box(UIStyle.TEAL, 10.0, HudFeed.DIALOGUE_BASE_ALPHA),
		"subtitles start translucent"
	)

	AccessibilitySettings.set_subtitle_scale(1.5)
	_check(
		feed.dialogue_text_label.get_theme_font_size("font_size") == 26,
		"the subtitle text follows the saved scale"
	)
	_check(
		feed.dialogue_speaker_label.get_theme_font_size("font_size") == 15,
		"the speaker label follows the saved scale"
	)
	_check(
		is_equal_approx(
			feed.dialogue_panel.offset_top,
			HudFeed.DIALOGUE_BOTTOM - HudFeed.DIALOGUE_BASE_HEIGHT
				- HudFeed.DIALOGUE_SCALE_GROWTH * 0.5
		),
		"the subtitle band grows upward with the text"
	)

	AccessibilitySettings.set_solid_subtitles(true)
	_check(
		feed.dialogue_panel.get_theme_stylebox("panel")
			== UIStyle.panel_box(UIStyle.TEAL, 10.0, HudFeed.DIALOGUE_SOLID_ALPHA),
		"solid subtitles remove the translucent backing"
	)

	AccessibilitySettings.set_subtitle_scale(1.0)
	AccessibilitySettings.set_solid_subtitles(false)
	_check(
		feed.dialogue_text_label.get_theme_font_size("font_size")
			== HudFeed.DIALOGUE_BASE_FONT
			and feed.dialogue_panel.get_theme_stylebox("panel")
			== UIStyle.panel_box(UIStyle.TEAL, 10.0, HudFeed.DIALOGUE_BASE_ALPHA),
		"subtitle defaults return when the options are cleared"
	)

	feed.queue_free()
	await _wait_frames(1)


func _check_colourblind_status() -> void:
	var status := HudStatus.new()
	add_child(status)
	await _wait_frames(1)
	status.set_police_district(0)
	status.set_police_heat(0, 80.0, 3)
	_check(
		_color_close(status.police_label.get_theme_color("font_color"), HudStatus.POLICE_COLORS[3]),
		"the default heat ramp keeps its red top tier"
	)
	_check(
		_color_close(status.police_bar.fill_color, HudStatus.POLICE_COLORS[3]),
		"the default heat bar follows the same ramp"
	)

	AccessibilitySettings.set_colorblind_cues(true)
	_check(
		_color_close(
			status.police_label.get_theme_color("font_color"),
			HudStatus.COLORBLIND_POLICE_COLORS[3]
		),
		"colour-blind cues switch the top heat tier"
	)
	status.set_police_heat(0, 40.0, 1)
	_check(
		_color_close(
			status.police_label.get_theme_color("font_color"),
			HudStatus.COLORBLIND_POLICE_COLORS[1]
		),
		"the colour-blind ramp applies to lower tiers too"
	)

	AccessibilitySettings.set_colorblind_cues(false)
	_check(
		_color_close(status.police_label.get_theme_color("font_color"), HudStatus.POLICE_COLORS[1]),
		"clearing colour-blind cues restores the default heat ramp"
	)
	status.queue_free()
	await _wait_frames(1)


func _check_colourblind_vitals() -> void:
	var vitals := HudVitals.new()
	add_child(vitals)
	await _wait_frames(1)

	vitals.set_health(20.0)
	_check(
		_color_close(
			vitals.health_bar.fill_color, UIStyle.DANGER.lerp(UIStyle.GOLD, 20.0 / 30.0)
		),
		"the default health ramp keeps its red floor"
	)
	_check(
		vitals.health_value_label.get_theme_color("font_color") == Color("#F08A8D"),
		"the default critical readout keeps its warning tint"
	)

	AccessibilitySettings.set_colorblind_cues(true)
	_check(
		_color_close(
			vitals.health_bar.fill_color,
			HudVitals.COLORBLIND_HEALTH_CRITICAL.lerp(
				HudVitals.COLORBLIND_HEALTH_WARN, 20.0 / 30.0
			)
		),
		"colour-blind cues switch the critical health ramp"
	)
	_check(
		vitals.health_value_label.get_theme_color("font_color")
			== HudVitals.COLORBLIND_CRITICAL_TEXT,
		"the colour-blind critical readout uses the high-contrast text"
	)

	vitals.set_health(45.0)
	_check(
		_color_close(
			vitals.health_bar.fill_color,
			HudVitals.COLORBLIND_HEALTH_WARN.lerp(
				HudVitals.COLORBLIND_HEALTH_GOOD, 0.5
			)
		),
		"the colour-blind ramp blends through the mid tier"
	)
	vitals.set_health(100.0)
	_check(
		vitals.health_bar.fill_color == HudVitals.COLORBLIND_HEALTH_GOOD,
		"healthy bars use the colour-blind good tier"
	)

	AccessibilitySettings.set_colorblind_cues(false)
	_check(
		vitals.health_bar.fill_color == UIStyle.TEAL,
		"clearing colour-blind cues restores the default health ramp"
	)
	vitals.queue_free()
	await _wait_frames(1)


func _check_reduced_motion() -> void:
	var damage := HudDamage.new()
	add_child(damage)
	await _wait_frames(1)

	damage.flash_damage()
	_check(
		is_equal_approx(damage.damage_overlay.color.a, 0.18),
		"damage flashes start at full strength"
	)

	AccessibilitySettings.set_reduce_motion(true)
	damage.flash_damage()
	_check(
		is_equal_approx(
			damage.damage_overlay.color.a,
			0.18 * HudDamage.REDUCED_FLASH_SCALE
		),
		"reduced motion softens the damage flash"
	)
	damage._process(0.15)
	_check(
		is_equal_approx(
			damage.damage_overlay.color.a,
			0.18 * 0.5 * HudDamage.REDUCED_FLASH_SCALE
		),
		"the softened flash still fades over its normal duration"
	)

	AccessibilitySettings.set_reduce_motion(false)
	damage.flash_damage()
	_check(
		is_equal_approx(damage.damage_overlay.color.a, 0.18),
		"clearing reduced motion restores the full flash"
	)
	damage.queue_free()
	await _wait_frames(1)


func _check_camera_reduced_motion() -> void:
	var packed := load(PLAYER_SCENE) as PackedScene
	var player := packed.instantiate() as PlayerController
	add_child(player)
	await _wait_frames(2)
	var rig := player.camera_rig
	_check(rig != null, "the player scene exposes its camera rig")
	if rig == null:
		player.queue_free()
		await _wait_frames(1)
		return

	rig.add_impact_shake(30.0)
	_check(rig.impact_shake() > 0.0, "impacts kick the camera by default")

	AccessibilitySettings.set_reduce_motion(true)
	_check(is_zero_approx(rig.impact_shake()), "reduced motion clears a live shake")
	rig.add_impact_shake(30.0)
	_check(
		is_zero_approx(rig.impact_shake()),
		"reduced motion ignores new impact shake"
	)

	AccessibilitySettings.set_reduce_motion(false)
	rig.add_impact_shake(30.0)
	_check(rig.impact_shake() > 0.0, "clearing reduced motion restores impact shake")

	player.queue_free()
	await _wait_frames(1)


func _capture_originals() -> void:
	_original_accessibility = AccessibilitySettings.get_values()
	_original_audio["muted"] = AudioManager.is_muted()
	for bus_name in AudioManager.BUS_NAMES:
		_original_audio[bus_name] = AudioManager.get_volume(bus_name)
	_original_camera["sensitivity"] = CameraSettings.get_mouse_sensitivity()
	_original_camera["invert_y"] = CameraSettings.is_inverted_y()
	_original_camera["fov"] = CameraSettings.get_fov()


func _cleanup() -> void:
	AccessibilitySettings.clear_test_storage()
	AccessibilitySettings.use_default_storage()
	AccessibilitySettings.set_subtitle_scale(
		float(_original_accessibility.get("subtitle_scale", 1.0))
	)
	AccessibilitySettings.set_solid_subtitles(
		bool(_original_accessibility.get("solid_subtitles", false))
	)
	AccessibilitySettings.set_colorblind_cues(
		bool(_original_accessibility.get("colorblind_cues", false))
	)
	AccessibilitySettings.set_reduce_motion(
		bool(_original_accessibility.get("reduce_motion", false))
	)
	AudioManager.set_muted(bool(_original_audio.get("muted", false)))
	for bus_name in AudioManager.BUS_NAMES:
		AudioManager.set_volume(bus_name, float(_original_audio.get(bus_name, 1.0)))
	CameraSettings.set_mouse_sensitivity(float(_original_camera.get("sensitivity", 1.0)))
	CameraSettings.set_invert_y(bool(_original_camera.get("invert_y", false)))
	CameraSettings.set_fov(float(_original_camera.get("fov", 70.0)))


func _color_close(a: Color, b: Color) -> bool:
	return (
		is_equal_approx(a.r, b.r)
		and is_equal_approx(a.g, b.g)
		and is_equal_approx(a.b, b.b)
		and is_equal_approx(a.a, b.a)
	)


func _wait_frames(count: int) -> void:
	for _index in count:
		await get_tree().process_frame


func _check(condition: bool, label: String) -> void:
	check_count += 1
	if condition:
		print("[PASS] %s" % label)
	else:
		_fail(label)


func _fail(label: String) -> void:
	failures += 1
	push_error("[FAIL] %s" % label)
