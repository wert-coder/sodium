extends Node
## Car radio acceptance probe for E4-7.
##
## Exercises the station registry, generated audio, the stream's bus, car
## power/resume rules, track and ident sequencing, the HUD readout, pause
## handling, the Radio slider, session-only state, and death cleanup. Run:
##   Godot --headless --path game res://tests/radio_test.tscn
## Exits non-zero on failure so CI can gate on it.

const CarScene := preload("res://scenes/vehicles/car.tscn")

var failures := 0
var scene: Node = null
var player: PlayerController = null
var hud: HUD = null
var car: Car = null
var second_car: Car = null


func _ready() -> void:
	SaveManager.use_test_storage()
	SaveManager.autosave_enabled = false
	Radio.reset_for_test()
	var packed := load("res://scenes/main.tscn") as PackedScene
	scene = packed.instantiate()
	add_child(scene)
	await _wait_physics(20)

	player = get_tree().get_first_node_in_group("player") as PlayerController
	hud = scene.get_node_or_null("HUD") as HUD
	if player == null or hud == null:
		_fail("main scene did not expose the player and HUD")
		_finish()
		return

	_check_input()
	_check_registry()
	await _check_car_lifecycle()
	await _check_track_sequence()
	await _check_power_across_cars()
	await _check_pause()
	_check_pause_slider()
	_check_save_is_clean()
	await _check_death()
	_check(Radio.toggle() == false, "the power key is inert outside a car")
	_check(Radio.next_track() == false, "next-track is inert outside a car")

	_finish()


func _check_input() -> void:
	_check(InputMap.has_action("radio_toggle"), "the input map carries a radio toggle")
	_check(
		InputSetup.has_keyboard_binding("radio_toggle"),
		"the radio toggle has a keyboard binding"
	)
	_check(
		InputSetup.has_gamepad_binding("radio_toggle"),
		"the radio toggle has a gamepad binding"
	)
	_check(InputGlyphs.glyph("radio_toggle") == "T", "T is the radio key")
	_check(
		InputGlyphs.hud_hint(true).contains("radio"),
		"the driving hint names the stereo control"
	)


func _check_registry() -> void:
	_check(Radio.station_count() == 1, "one station ships in the prototype")
	_check(Radio.station_name() == "SODIUM FM", "the station is SODIUM FM")
	_check(Radio.station_frequency() == "88.4", "the station sits at 88.4")
	_check(Radio.station_tagline() != "", "the station carries a tagline")
	_check(Radio.track_count() >= 3, "the station has a rotating playlist")
	var titles := Radio.track_titles()
	_check(titles.size() == Radio.track_count(), "every track exposes a title")
	var unique := {}
	for title in titles:
		unique[title] = true
	_check(unique.size() == titles.size(), "the playlist has no duplicate titles")

	var audible := true
	for stream in Radio.station_audio():
		if not Sfx.is_stream_audible(stream as AudioStreamWAV):
			audible = false
	_check(audible, "the ident and every track carry audio")
	_check(Radio.stream_bus() == "Radio", "the station stream rides the Radio bus")
	var radio_bus := AudioServer.get_bus_index("Radio")
	_check(radio_bus >= 0, "the Radio bus exists")
	if radio_bus >= 0:
		_check(AudioServer.get_bus_send(radio_bus) == "Music", "Radio sends to Music")
	_check(AudioManager.MIXER_BUSES.has("Radio"), "the mixer exposes the Radio bus")
	_check(not Radio.in_vehicle(), "the radio is idle outside a car")
	_check(not Radio.is_playing(), "the station is silent before the first car")


func _check_car_lifecycle() -> void:
	car = _spawn_car(Vector3(-15.0, 0.2, 45.0))
	player.global_position = Vector3(-12.0, 0.4, 45.0)
	await _wait_physics(2)
	player.enter_vehicle(car)
	await _wait_physics(3)

	_check(player.in_vehicle, "the player takes the first test car")
	_check(Radio.in_vehicle(), "the radio follows the driver into the car")
	_check(Radio.power_on(), "the stereo starts powered")
	_check(Radio.is_playing(), "the station starts with the car")
	_check(Radio.track_index() == 0, "a fresh session opens on the first track")
	_check(Radio.track_title() == Radio.track_title_at(0), "the first title is the live one")
	_check(hud.radio_label != null, "the HUD builds a radio readout")
	if hud.radio_label != null:
		_check(hud.radio_label.visible, "the readout appears while driving")
		_check(
			hud.radio_label.text.contains(Radio.station_frequency()),
			"the readout shows the station frequency"
		)
		_check(
			hud.radio_label.text.contains(Radio.track_title()),
			"the readout shows the current track"
		)

	_check(Radio.toggle(), "the power key toggles in a car")
	await _wait_frames(1)
	_check(not Radio.power_on() and not Radio.is_playing(), "toggling off silences the stereo")
	if hud.radio_label != null:
		_check(hud.radio_label.text == "RADIO OFF", "the readout reports the stereo is off")
	_check(Radio.toggle(), "the power key switches back on")
	_check(Radio.is_playing(), "toggling on resumes the station")

	var resumed_title := Radio.track_title()
	player.exit_vehicle()
	await _wait_physics(4)
	_check(not Radio.in_vehicle(), "the radio leaves the car with the player")
	_check(not Radio.is_playing(), "stepping out stops the stereo")
	_check(not hud.radio_label.visible, "the readout leaves with the player")

	player.enter_vehicle(car)
	await _wait_physics(3)
	_check(Radio.in_vehicle(), "the next car re-attaches the radio")
	_check(Radio.is_playing(), "the station resumes in the next car")
	_check(Radio.track_title() == resumed_title, "resume keeps the same track")


func _check_track_sequence() -> void:
	var first_title := Radio.track_title()
	Radio.finish_stream_for_test()
	await _wait_frames(1)
	_check(Radio.ident_playing(), "a finished track goes to station imaging")
	_check(Radio.track_title() == first_title, "the readout holds while the ident plays")

	Radio.finish_stream_for_test()
	await _wait_frames(1)
	_check(not Radio.ident_playing(), "the ident hands over to a track")
	_check(Radio.track_index() == 1, "the playlist advances after the ident")
	_check(Radio.track_title() != first_title, "the station does not repeat back-to-back")
	if hud.radio_label != null:
		_check(
			hud.radio_label.text.contains(Radio.track_title()),
			"the HUD follows the track change"
		)

	var second_title := Radio.track_title()
	_check(Radio.next_track(), "next-track advances immediately")
	_check(Radio.track_title() != second_title, "next-track changes the song")
	Radio.finish_stream_for_test()
	Radio.finish_stream_for_test()
	await _wait_frames(1)
	_check(Radio.track_index() == 0, "the playlist wraps after the last track")
	_check(Radio.is_playing(), "the station keeps playing through the wrap")


func _check_power_across_cars() -> void:
	_check(Radio.toggle(), "the station can be switched off mid-drive")
	player.exit_vehicle()
	await _wait_physics(4)

	second_car = _spawn_car(Vector3(-6.0, 0.2, 45.0))
	await _wait_physics(2)
	player.enter_vehicle(second_car)
	await _wait_physics(3)
	_check(Radio.in_vehicle(), "the second test car takes the driver")
	_check(not Radio.power_on() and not Radio.is_playing(), "power stays off in the next car")
	if hud.radio_label != null:
		_check(hud.radio_label.text == "RADIO OFF", "the next car shows the stereo off")
	_check(Radio.toggle(), "the stereo can be switched on in the next car")
	_check(Radio.is_playing(), "powering on in the new car starts the station")


func _check_pause() -> void:
	get_tree().paused = true
	await get_tree().process_frame
	_check(Radio.stream_paused(), "the stereo pauses with the game tree")
	_check(not Radio.is_playing(), "a paused stereo is not reported as playing")
	get_tree().paused = false
	await get_tree().process_frame
	_check(not Radio.stream_paused(), "closing the menu resumes the stereo")
	_check(Radio.is_playing(), "the station is audible again after unpause")


func _check_pause_slider() -> void:
	var menu := scene.get_node_or_null("PauseMenu") as PauseMenu
	_check(menu != null, "the main scene carries a pause menu")
	if menu == null:
		return
	var slider := menu.sliders.get("Radio") as HSlider
	_check(slider != null, "the pause menu exposes a Radio slider")
	if slider == null:
		return
	var before := AudioManager.get_volume("Radio")
	slider.value = 31.0
	_check(is_equal_approx(AudioManager.get_volume("Radio"), 0.31), "the Radio slider changes the bus live")
	AudioManager.set_volume("Radio", before)


func _check_save_is_clean() -> void:
	_check(SaveManager.save_game(0, true), "a save succeeds while the station is live")
	var path := SaveManager.get_slot_path(0)
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	_check(parsed is Dictionary, "the saved slot reads back as JSON")
	if parsed is Dictionary:
		_check(
			not (parsed as Dictionary).has("radio"),
			"the station is session-only and never enters the save"
		)


func _check_death() -> void:
	player.take_blast(999.0, Vector3.ZERO, player.global_position)
	await _wait_physics(3)
	_check(player.dead, "the test ends the driver")
	_check(not Radio.in_vehicle(), "death leaves the seat")
	_check(not Radio.is_playing(), "death silences the stereo")
	_check(not hud.radio_label.visible, "death removes the stereo readout")


func _spawn_car(position: Vector3) -> Car:
	var spawned := CarScene.instantiate() as Car
	scene.add_child(spawned)
	spawned.global_position = position
	# The probe is about audio state, not handing: freeze the shell and take it
	# out of collision so ambient traffic cannot push the test cars around.
	spawned.set_physics_process(false)
	spawned.collision_layer = 0
	return spawned


func _wait_physics(count: int) -> void:
	for _index in count:
		await get_tree().physics_frame


func _wait_frames(count: int) -> void:
	for _index in count:
		await get_tree().process_frame


func _check(condition: bool, label: String) -> void:
	if condition:
		print("[PASS] %s" % label)
	else:
		_fail(label)


func _fail(label: String) -> void:
	failures += 1
	push_error("[FAIL] %s" % label)


func _finish() -> void:
	if failures == 0:
		print("[RADIO] All checks passed.")
		get_tree().quit(0)
	else:
		push_error("[RADIO] %d check(s) failed." % failures)
		get_tree().quit(1)
