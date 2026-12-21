extends Node
## HUD composition acceptance probe.
##
## Covers the Step 4 split: every widget is present under the facade, the
## public fields still point at the widget nodes, managers stay attached to
## their text widgets, and the status/vitals/vehicle/combat/feed/death
## behaviour is unchanged. Run:
##   Godot --headless --path game res://tests/hud_test.tscn
## Exits non-zero on failure so CI can gate on it.

var failures := 0
var check_count := 0


func _ready() -> void:
	SaveManager.use_test_storage()
	SaveManager.autosave_enabled = false
	InputGlyphs.set_device(InputGlyphs.KEYBOARD)
	_clean_save()
	await _run()
	_cleanup()
	if failures == 0:
		print("[HUD] %d checks passed." % check_count)
		get_tree().quit(0)
	else:
		push_error("[HUD] %d check(s) failed." % failures)
		get_tree().quit(1)


func _run() -> void:
	await _check_composition_and_facade()
	await _check_status_and_clock()
	await _check_vitals_and_vehicle()
	await _check_radio_and_driving()
	await _check_combat_and_interaction()
	await _check_feed_and_death()


func _check_composition_and_facade() -> void:
	var hud := HUD.new()
	add_child(hud)
	await _wait_frames(2)

	var root := hud.get_node_or_null("Root") as Control
	_check(root != null, "the HUD builds its root control")
	_check(hud.is_in_group("hud"), "the HUD joins the hud group")
	_check(hud.layer == 10, "the HUD stays on its dedicated canvas layer")

	_check(hud.damage is HudDamage, "the damage widget is a HudDamage")
	_check(hud.status is HudStatus, "the status widget is a HudStatus")
	_check(hud.objective is HudObjective, "the objective widget is a HudObjective")
	_check(hud.clock is HudClock, "the clock widget is a HudClock")
	_check(hud.vitals is HudVitals, "the vitals widget is a HudVitals")
	_check(hud.vehicle is HudVehicle, "the vehicle widget is a HudVehicle")
	_check(hud.combat is HudCombat, "the combat widget is a HudCombat")
	_check(hud.interaction is HudInteraction, "the interaction widget is a HudInteraction")
	_check(hud.feed is HudFeed, "the feed widget is a HudFeed")
	_check(hud.death is HudDeath, "the death widget is a HudDeath")

	var widgets := {
		"Damage": hud.damage,
		"Status": hud.status,
		"Objective": hud.objective,
		"Clock": hud.clock,
		"Vitals": hud.vitals,
		"Vehicle": hud.vehicle,
		"Combat": hud.combat,
		"Interaction": hud.interaction,
		"Feed": hud.feed,
		"Death": hud.death,
	}
	var wired := true
	var ignores_mouse := true
	for widget_name in widgets:
		var widget: Control = widgets[widget_name]
		if widget == null or widget.name != widget_name or widget.get_parent() != root:
			wired = false
		if widget != null and widget.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			ignores_mouse = false
	_check(wired, "every widget sits under Root under its own name")
	_check(ignores_mouse, "the split widgets never capture the mouse")

	_check(hud.money_label == hud.status.money_label, "money_label is the status widget's label")
	_check(hud.police_panel == hud.status.police_panel, "police_panel stays exposed")
	_check(hud.police_label == hud.status.police_label, "police_label stays exposed")
	_check(
		hud.police_detail_label == hud.status.police_detail_label,
		"police_detail_label stays exposed"
	)
	_check(hud.police_bar == hud.status.police_bar, "police_bar stays exposed")
	_check(hud.story_panel == hud.status.story_panel, "story_panel stays exposed")
	_check(hud.story_label == hud.status.story_label, "story_label stays exposed")

	_check(hud.objective_label == hud.objective.objective_label, "objective_label stays exposed")
	_check(
		hud.objective_manager == hud.objective.objective_manager,
		"the objective manager lives on the objective widget"
	)

	_check(hud.clock_panel == hud.clock.clock_panel, "clock_panel stays exposed")
	_check(hud.clock_label == hud.clock.clock_label, "clock_label stays exposed")
	_check(hud.weather_label == hud.clock.weather_label, "weather_label stays exposed")
	_check(hud.view_label == hud.clock.view_label, "view_label stays exposed")

	_check(hud.vitals_panel == hud.vitals.vitals_panel, "vitals_panel stays exposed")
	_check(hud.health_bar == hud.vitals.health_bar, "health_bar stays exposed")
	_check(hud.health_value_label == hud.vitals.health_value_label, "health_value_label stays exposed")
	_check(hud.condition_label == hud.vitals.condition_label, "condition_label stays exposed")

	_check(hud.speed_label == hud.vehicle.speed_label, "speed_label stays exposed")
	_check(
		hud.vehicle_condition_label == hud.vehicle.vehicle_condition_label,
		"vehicle_condition_label stays exposed"
	)
	_check(hud.radio_label == hud.vehicle.radio_label, "radio_label stays exposed")

	_check(hud.target_panel == hud.combat.target_panel, "target_panel stays exposed")
	_check(hud.target_name_label == hud.combat.target_name_label, "target_name_label stays exposed")
	_check(hud.target_bar == hud.combat.target_bar, "target_bar stays exposed")
	_check(hud.weapon_panel == hud.combat.weapon_panel, "weapon_panel stays exposed")
	_check(hud.weapon_label == hud.combat.weapon_label, "weapon_label stays exposed")
	_check(hud.ammo_label == hud.combat.ammo_label, "ammo_label stays exposed")
	_check(hud.crosshair == hud.combat.crosshair, "crosshair stays exposed")
	_check(hud.hitmarker == hud.combat.hitmarker, "hitmarker stays exposed")

	_check(hud.prompt_label == hud.interaction.prompt_label, "prompt_label stays exposed")
	_check(hud.hint_label == hud.interaction.hint_label, "hint_label stays exposed")
	_check(
		hud.prompt_manager == hud.interaction.prompt_manager,
		"the prompt manager lives on the interaction widget"
	)

	_check(hud.dialogue_panel == hud.feed.dialogue_panel, "dialogue_panel stays exposed")
	_check(
		hud.dialogue_speaker_label == hud.feed.dialogue_speaker_label,
		"dialogue_speaker_label stays exposed"
	)
	_check(
		hud.dialogue_text_label == hud.feed.dialogue_text_label,
		"dialogue_text_label stays exposed"
	)
	_check(hud.toast_label == hud.feed.toast_label, "toast_label stays exposed")
	_check(hud._toast_tag == hud.feed.toast_tag, "the legacy toast tag hook still resolves")
	_check(hud.toast_tween == null, "no toast tween exists before the first message")

	_check(hud.damage_overlay == hud.damage.damage_overlay, "damage_overlay stays exposed")
	_check(hud.death_overlay == hud.death.death_overlay, "death_overlay stays exposed")
	_check(hud.death_title_label == hud.death.death_title_label, "death_title_label stays exposed")
	_check(hud.death_detail_label == hud.death.death_detail_label, "death_detail_label stays exposed")
	_check(hud.death_hint_label == hud.death.death_hint_label, "death_hint_label stays exposed")

	_check(hud._hitmarker_lines.size() == 4, "the legacy hitmarker hook has four ticks")
	_check(
		hud._hitmarker_lines[0] == hud.combat.hitmarker_lines[0],
		"the legacy hitmarker hook points at the combat widget's ticks"
	)
	_check(
		hud._notification_color(GameState.CATEGORY_STORY)
		== hud.feed.notification_color(GameState.CATEGORY_STORY),
		"the legacy notification colour hook matches the feed widget"
	)
	_check(
		hud._notification_color(GameState.CATEGORY_STORY)
		!= hud._notification_color(GameState.CATEGORY_SYSTEM),
		"story notifications keep their own colour"
	)
	_check(hud.objective_label.text == "First Job", "the objective starts from its base text")
	_check(hud.prompt_label.text.is_empty(), "the prompt starts blank")

	_check(
		GameState.money_changed.is_connected(hud._on_money_changed),
		"the HUD listens for wallet changes"
	)
	_check(
		GameState.toast.is_connected(hud.toast),
		"the HUD listens for global toasts"
	)
	_check(
		InputGlyphs.device_changed.is_connected(hud._on_device_changed),
		"the HUD listens for input device changes"
	)

	hud.queue_free()
	await _wait_frames(2)


func _check_status_and_clock() -> void:
	var hud := HUD.new()
	add_child(hud)
	await _wait_frames(1)

	GameState.set_money(1234)
	_check(hud.money_label.text == "$1234", "the wallet label follows the money signal")
	GameState.set_money(GameState.STARTING_MONEY)

	hud.set_clock(9.5, "CLEAR")
	_check(hud.clock_label.text == "09:30", "the clock formats a 24-hour time")
	_check(hud.weather_label.text == "DAY · CLEAR", "the clock appends the day phase")
	_check(hud.phase_for_clock() == "DAY", "the phase helper reads the rendered clock")
	hud.set_clock(21.5, "CLEAR")
	_check(hud.clock_label.text == "21:30", "the clock keeps evening hours")
	_check(hud.weather_label.text == "NIGHT · CLEAR", "the clock names the night phase")
	_check(hud.phase_for_clock() == "NIGHT", "the phase helper names night")

	hud.set_weather("Rain", "rain")
	_check(hud.weather_label.text == "NIGHT · Rain", "the weather update keeps the phase")
	_check(
		hud.weather_label.get_theme_color("font_color") == Color("#75A9D0"),
		"rain tints the weather readout"
	)
	hud.set_weather("Clear", "clear")
	_check(
		hud.weather_label.get_theme_color("font_color") == Color("#F2C879"),
		"clear weather restores the warm tint"
	)

	hud.set_view_mode(CameraRig.View.FIRST)
	_check(
		hud.view_label.text == CameraRig.view_name(CameraRig.View.FIRST),
		"the view label follows the camera mode"
	)
	hud.set_view_mode(CameraRig.View.THIRD)
	_check(hud.view_label.text == "THIRD PERSON", "the view label returns to third person")

	hud.set_story_line("ACT 1 · CHAPTER 2")
	_check(hud.story_panel.visible, "a story line reveals the act strip")
	_check(hud.story_label.text == "ACT 1 · CHAPTER 2", "the story strip shows the act text")
	hud.set_story_line("")
	_check(not hud.story_panel.visible, "an empty story line hides the act strip")

	hud.set_police_district(CityGenerator.District.COMMERCIAL)
	hud.set_police_heat(CityGenerator.District.COMMERCIAL, 50.0, 2)
	_check(
		hud.police_label.text == "LOWLINE · WANTED",
		"the police panel names the district and state"
	)
	_check(hud.police_bar.value == 50.0, "the police bar follows district heat")
	_check(hud.police_detail_label.text == "50 / 100 HEAT", "the heat readout is numeric")
	hud.set_police_heat(CityGenerator.District.DOWNTOWN, 99.0, 3)
	_check(hud.police_bar.value == 50.0, "heat from another district is ignored")

	hud.queue_free()
	await _wait_frames(2)


func _check_vitals_and_vehicle() -> void:
	var hud := HUD.new()
	add_child(hud)
	await _wait_frames(1)

	_check(hud.health_bar.value == 100.0, "the health bar starts full")
	_check(hud.health_value_label.text == "100", "the health readout starts at 100")
	_check(hud.condition_label.text == "STEADY", "the body condition starts steady")

	hud.set_health(25.0)
	_check(hud.health_bar.value == 25.0, "the health bar follows damage")
	_check(hud.health_value_label.text == "25", "the health readout follows damage")
	_check(
		hud.health_value_label.get_theme_color("font_color") == Color("#F08A8D"),
		"low health tints the readout"
	)
	_check(hud.health_bar.fill_color != UIStyle.TEAL, "low health changes the bar colour")
	hud.set_health(80.0)
	_check(hud.health_bar.fill_color == UIStyle.TEAL, "healthy bars return to teal")
	_check(
		hud.health_value_label.get_theme_color("font_color") == Color("#D8E2E8"),
		"healthy readouts return to the pale colour"
	)

	hud.set_condition("BRUISED", Color("#F5C451"))
	_check(hud.condition_label.text == "BRUISED", "the condition label follows its text")
	_check(
		hud.condition_label.get_theme_color("font_color") == Color("#F5C451"),
		"the condition label follows its colour"
	)

	hud.set_speed(42.4)
	_check(hud.speed_label.text == "42 km/h", "the speed readout rounds to whole km/h")
	hud.set_speed(0.2)
	_check(hud.speed_label.text.is_empty(), "a stopped car hides the speed")

	hud.set_driving(true)
	_check(hud.vehicle_condition_label.visible, "driving reveals the body strip")
	_check(
		hud.hint_label.text == InputGlyphs.hud_hint(true),
		"driving switches the controls hint"
	)
	hud.set_vehicle_condition(55.0, "front", "SMOKING", "Kestrel")
	_check(
		hud.vehicle_condition_label.text == "KESTREL · BODY 55% · FRONT · SMOKING",
		"the body strip names the car, panel, and state"
	)
	_check(
		hud.vehicle_condition_label.get_theme_color("font_color") == Color("#F5C451"),
		"a damaged body strip turns amber"
	)
	hud.flash_vehicle_damage("rear")
	_check(
		hud.vehicle_condition_label.text.contains("REAR HIT"),
		"a crash names the panel that was hit"
	)
	_check(
		hud.vehicle_condition_label.get_theme_color("font_color") == UIStyle.DANGER,
		"a crash turns the body strip red"
	)
	hud.flash_damage()
	_check(
		is_equal_approx(hud.damage_overlay.color.a, 0.18),
		"incoming fire tints the damage overlay"
	)
	await get_tree().create_timer(0.85).timeout
	_check(
		hud.vehicle_condition_label.text == "KESTREL · BODY 55% · REAR · SMOKING",
		"the body strip returns after the crash flash"
	)
	_check(
		is_zero_approx(hud.damage_overlay.color.a),
		"the damage overlay fades out"
	)

	hud.set_driving(false)
	_check(not hud.vehicle_condition_label.visible, "leaving the car hides the body strip")
	_check(
		hud.hint_label.text == InputGlyphs.hud_hint(false),
		"leaving the car restores the on-foot hint"
	)

	hud.queue_free()
	await _wait_frames(2)


func _check_radio_and_driving() -> void:
	var hud := HUD.new()
	add_child(hud)
	await _wait_frames(1)

	Radio.exit_vehicle()
	hud.set_driving(true)
	_check(not hud.radio_label.visible, "the radio stays hidden outside a car")

	Radio.enter_vehicle()
	hud.vehicle.refresh_radio()
	_check(hud.radio_label.visible, "the radio readout appears in a car")
	_check(
		hud.radio_label.text
		== "%s %s · %s" % [
			Radio.station_frequency(), Radio.station_name(), Radio.track_title()
		],
		"the radio readout names the station and track"
	)
	_check(
		Radio.track_changed.is_connected(hud._on_radio_changed),
		"the HUD listens for track changes"
	)
	_check(
		Radio.power_changed.is_connected(hud._on_radio_power_changed),
		"the HUD listens for radio power changes"
	)
	_check(
		Radio.station_changed.is_connected(hud._on_radio_station_changed),
		"the HUD listens for station changes"
	)

	_check(Radio.toggle(), "the stereo can be switched off in a car")
	_check(hud.radio_label.text == "RADIO OFF", "the radio readout names the off state")
	_check(Radio.toggle(), "the stereo can be switched back on")
	_check(
		hud.radio_label.text.contains(Radio.station_name()),
		"the radio readout returns after power on"
	)

	Radio.exit_vehicle()
	hud.set_driving(false)
	_check(not hud.radio_label.visible, "leaving the car hides the radio readout")
	_check(
		hud.hint_label.text == InputGlyphs.hud_hint(false),
		"leaving the car restores the keyboard hint"
	)

	hud.queue_free()
	await _wait_frames(2)


func _check_combat_and_interaction() -> void:
	var hud := HUD.new()
	add_child(hud)
	await _wait_frames(1)

	_check(not hud.weapon_panel.visible, "the weapon card starts hidden")
	_check(hud.ammo_label.text == "12 / 48", "the ammo readout starts loaded")
	_check(hud.crosshair.offset_right == 2.0, "the idle reticle starts tight")
	_check(not hud.hitmarker.visible, "the hitmarker starts hidden")
	_check(not hud.target_panel.visible, "the target strip starts hidden")

	hud.set_weapon_name("smg")
	_check(hud.weapon_label.text == "SMG", "the weapon card uppercases its name")
	hud.set_ammo(7, 21)
	_check(hud.ammo_label.text == "7 / 21", "the ammo readout follows the magazine")
	hud.set_reloading(true)
	_check(hud.ammo_label.text == "RELOADING", "reloading replaces the ammo count")
	hud.set_reloading(false)
	_check(hud.ammo_label.text == "7 / 21", "the ammo count returns after reloading")

	hud.set_weapon_visible(true)
	_check(hud.weapon_panel.visible, "drawing a gun reveals the weapon card")
	_check(hud.crosshair.offset_right == 5.0, "the drawn reticle opens up")
	hud.set_aiming(true)
	_check(hud.crosshair.offset_right == 2.5, "aiming tightens the reticle")
	hud.set_firearm_spread(0.03)
	_check(
		is_equal_approx(hud.crosshair.offset_right, 5.0),
		"live spread opens the reticle"
	)
	hud.set_weapon_visible(false)
	_check(not hud.weapon_panel.visible, "holstering hides the weapon card")
	_check(hud.crosshair.offset_right == 2.0, "the idle reticle returns after holstering")

	hud.flash_hit()
	_check(hud.hitmarker.visible, "a body hit flashes the hitmarker")
	_check(
		hud._hitmarker_lines[0].default_color == Color(0.92, 0.98, 1.0),
		"a body hit keeps the hitmarker pale"
	)
	_check(
		hud.combat._crosshair_color == HUD.ACCENT_COLOR,
		"a body hit tints the reticle gold"
	)
	hud.flash_headshot()
	_check(
		hud._hitmarker_lines[0].default_color == HUD.DANGER_COLOR,
		"a headshot tints the reticle red"
	)
	_check(
		is_equal_approx(hud._hitmarker_lines[0].width, 2.8),
		"a headshot thickens the hitmarker"
	)

	hud.show_target("Bouncer", 40.0, 100.0)
	_check(hud.target_panel.visible, "a melee target reveals the strip")
	_check(hud.target_name_label.text == "Bouncer", "the target strip names the target")
	_check(hud.target_bar.value == 40.0, "the target strip follows target health")
	_check(hud.target_bar.max_value == 100.0, "the target strip keeps its maximum")
	await get_tree().create_timer(3.2).timeout
	_check(not hud.target_panel.visible, "the target strip hides after its timer")

	var claim := Node.new()
	add_child(claim)
	hud.set_prompt("{interact} — Talk")
	_check(hud.prompt_label.text == "E — Talk", "the prompt formats its glyph")
	hud.set_prompt_override("{enter_vehicle} — Drive", claim, PromptManager.PRIORITY_CRITICAL)
	_check(hud.prompt_label.text == "F — Drive", "a critical prompt owns the label")
	InputGlyphs.set_device(InputGlyphs.GAMEPAD)
	_check(hud.prompt_label.text == "Y — Drive", "a device switch re-renders the prompt")
	hud.set_objective("{interact} — Collect the package")
	_check(
		hud.objective_label.text == InputGlyphs.format("{interact} — Collect the package"),
		"a device switch re-renders the objective"
	)
	_check(
		hud.objective_label.text == "X — Collect the package",
		"the gamepad objective uses the interact glyph"
	)
	_check(
		hud.hint_label.text == InputGlyphs.hud_hint(false),
		"a device switch re-renders the controls hint"
	)
	InputGlyphs.set_device(InputGlyphs.KEYBOARD)
	_check(hud.prompt_label.text == "F — Drive", "keyboard glyphs return")
	_check(
		hud.objective_label.text == "E — Collect the package",
		"keyboard objective glyphs return"
	)
	hud.set_prompt_override("", claim)
	_check(hud.prompt_label.text == "E — Talk", "clearing critical restores the base prompt")
	claim.free()

	hud.set_driving(true)
	_check(
		hud.hint_label.text == InputGlyphs.hud_hint(true),
		"driving swaps the controls hint through the interaction widget"
	)
	hud.set_driving(false)

	hud.queue_free()
	await _wait_frames(2)


func _check_feed_and_death() -> void:
	var hud := HUD.new()
	add_child(hud)
	await _wait_frames(1)
	GameState.notifications.clear()

	hud.toast("Cash pickup")
	_check(hud.toast_label.text == "Cash pickup", "the toast shows its message")
	_check(
		hud._toast_tag.text == GameState.infer_category("Cash pickup"),
		"the toast shows its inferred category"
	)
	_check(hud.toast_tween != null and hud.toast_tween.is_valid(), "the toast starts a timer")
	var width := hud.get_viewport().get_visible_rect().size.x
	var half := clampf(width * 0.5 - 388.0, 200.0, 340.0)
	_check(hud.feed.toast_panel.offset_left == -half, "the toast fits the viewport width")
	_check(hud.feed.toast_panel.offset_right == half, "the toast stays centred")

	GameState.notify(GameState.CATEGORY_JOB, "Courier run complete")
	_check(hud.toast_label.text == "Courier run complete", "a global toast reaches the HUD")
	_check(hud._toast_tag.text == GameState.CATEGORY_JOB, "the toast follows its category")
	_check(
		hud._toast_tag.get_theme_color("font_color")
		== hud.feed.notification_color(GameState.CATEGORY_JOB),
		"the toast tag uses the category colour"
	)
	_check(
		hud._notification_color(GameState.CATEGORY_STORY) == Color("#E8C56B"),
		"story notifications keep their gold tint"
	)
	_check(
		hud._notification_color(GameState.CATEGORY_SYSTEM) == Color("#B7C4D0"),
		"system notifications keep the neutral tint"
	)

	hud.show_dialogue("Nadia", "Meet me at the lockup.")
	_check(hud.dialogue_panel.visible, "dialogue reveals its band")
	_check(hud.dialogue_speaker_label.text == "Nadia", "dialogue names its speaker")
	_check(
		hud.dialogue_text_label.text == "Meet me at the lockup.",
		"dialogue shows its line"
	)
	hud.clear_dialogue()
	_check(not hud.dialogue_panel.visible, "clearing dialogue hides the band")

	hud.show_death("BUSTED", "$250 fine", "You wake up at the safehouse")
	_check(hud.death_overlay.visible, "the death screen appears")
	_check(hud.death_title_label.text == "BUSTED", "the death screen names the outcome")
	_check(hud.death_detail_label.text == "$250 fine", "the death screen shows its detail")
	_check(hud.death_detail_label.visible, "a non-empty detail stays visible")
	_check(
		hud.death_hint_label.text == "You wake up at the safehouse",
		"the death screen shows its hint"
	)
	_check(is_zero_approx(hud.death_overlay.modulate.a), "the death screen fades in from black")
	await get_tree().create_timer(0.6).timeout
	_check(hud.death_overlay.modulate.a > 0.99, "the death screen finishes fading in")
	hud.hide_death()
	await get_tree().create_timer(0.5).timeout
	_check(not hud.death_overlay.visible, "the death screen hides after fading out")

	hud.show_death("KNOCKED OUT")
	_check(hud.death_detail_label.text.is_empty(), "a default death screen has no detail")
	_check(not hud.death_detail_label.visible, "an empty detail hides its label")
	_check(
		hud.death_hint_label.text == HUD.DEFAULT_RESPAWN_HINT,
		"the default death screen keeps the respawn hint"
	)

	GameState.notifications.clear()
	hud.queue_free()
	await _wait_frames(2)


func _wait_frames(count: int) -> void:
	for _index in count:
		await get_tree().process_frame


func _cleanup() -> void:
	InputGlyphs.set_device(InputGlyphs.KEYBOARD)
	Radio.exit_vehicle()
	GameState.notifications.clear()
	GameState.reset()
	_clean_save()
	SaveManager.use_test_storage()


func _clean_save() -> void:
	var root := ProjectSettings.globalize_path(SaveManager.get_save_dir())
	if DirAccess.dir_exists_absolute(root):
		var dir := DirAccess.open(root)
		if dir != null:
			for file in dir.get_files():
				dir.remove(file)
			for subdir in dir.get_directories():
				DirAccess.remove_absolute(root.path_join(subdir))
		DirAccess.remove_absolute(root)
	for path in [
		SaveManager.get_legacy_path(),
		SaveManager.get_legacy_path() + ".migrated",
	]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _check(condition: bool, label: String) -> void:
	check_count += 1
	if condition:
		print("[PASS] %s" % label)
	else:
		_fail(label)


func _fail(label: String) -> void:
	failures += 1
	push_error("[FAIL] %s" % label)
