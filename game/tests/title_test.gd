extends Node
## Title-screen acceptance probe.
##
## Covers the title entry scene, the no-save/enabled Continue state, newest-save
## selection across the autosave and manual slots (including ties and corrupt
## slots), New Game leaving saves intact, a real Continue restore through the
## main scene with the autosave guard proven, shared settings applied live and
## closed with cancel, the quit signal path, and device-following hints. Run:
##   Godot --headless --path game res://tests/title_test.tscn
## Exits non-zero on failure so CI can gate on it.

const TITLE_SCENE := "res://scenes/title.tscn"
const MAIN_SCENE := "res://scenes/main.tscn"
const SAVE_REASON := "No saved game yet — start a new one."

var failures := 0
var check_count := 0
var _original_audio: Dictionary = {}
var _original_camera: Dictionary = {}
var _quit_seen := false
var _new_game_seen := false
var _continue_slot := -1


func _ready() -> void:
	SaveManager.use_test_storage()
	SaveManager.autosave_enabled = false
	GuidedStart.use_test_storage()
	GuidedStart.clear_storage()
	_capture_settings()
	await _run()
	_restore_settings()
	_clean_save()
	GuidedStart.clear_storage()
	GuidedStart.use_default_storage()
	SaveManager.use_test_storage()
	if failures == 0:
		print("[TITLE] %d checks passed." % check_count)
		get_tree().quit(0)
	else:
		push_error("[TITLE] %d check(s) failed." % failures)
		get_tree().quit(1)


func _run() -> void:
	_clean_save()
	_check_entry_scene()
	await _check_empty_title()
	await _check_new_game_keeps_saves_and_continue_guard()

	var save_state := await _check_save_selection()
	if save_state.is_empty():
		return
	await _check_new_game_request()
	await _check_continue_restores_save(save_state)


func _check_entry_scene() -> void:
	_check(
		str(ProjectSettings.get_setting("application/run/main_scene", "")) == TITLE_SCENE,
		"the project entry scene is the title screen"
	)
	_check(ResourceLoader.exists(TITLE_SCENE), "title scene file exists")
	_check(ResourceLoader.exists(MAIN_SCENE), "game scene file exists")
	_check(TitleScreen.GAME_SCENE == MAIN_SCENE, "title loads the existing game scene")
	var title_packed := load(TITLE_SCENE) as PackedScene
	_check(title_packed != null, "title scene loads as a PackedScene")
	var main_packed := load(MAIN_SCENE) as PackedScene
	_check(main_packed != null, "title's game scene resolves to a PackedScene")


func _check_empty_title() -> void:
	var title := await _spawn_title()
	if title == null:
		_fail("title scene instantiates")
		return
	_check(title is TitleScreen, "title scene uses TitleScreen")
	_check(title.latest_slot() == -1, "no save means no latest slot")
	_check(title.continue_button.disabled, "Continue is disabled with no saves")
	_check(
		title.continue_note_label.text == SAVE_REASON,
		"Continue explains why it is disabled"
	)
	_check(
		get_viewport().gui_get_focus_owner() == title.new_game_button,
		"New Game takes focus when Continue is unavailable"
	)
	_check(not title.continue_latest(), "Continue refuses when no save exists")
	_check(not SaveManager.has_startup_load(), "refused Continue sets no startup load")
	_check(
		SaveManager.request_startup_load(1) == false,
		"requesting a startup load from an empty slot is refused"
	)
	_check(
		SaveManager.request_startup_load(99) == false,
		"requesting a startup load from an invalid slot is refused"
	)

	# Device-following hints. The active device starts on keyboard in this run.
	InputGlyphs.set_device(InputGlyphs.KEYBOARD)
	_check(title.hint_label.text.contains("Enter"), "keyboard hints show Enter")
	_check(title.hint_label.text.contains("Esc"), "keyboard hints show Esc")
	InputGlyphs.set_device(InputGlyphs.GAMEPAD)
	_check(title.hint_label.text.contains("A Select"), "gamepad hints show the A button")
	_check(title.hint_label.text.contains("B Back"), "gamepad hints show the B button")
	InputGlyphs.set_device(InputGlyphs.KEYBOARD)

	# Shared settings open in a modal, apply live, reset, and close on cancel.
	title.open_settings()
	await _wait_frames(1)
	_check(title.is_settings_open(), "Settings opens the shared panel")
	_check(
		get_viewport().gui_get_focus_owner() == title.settings_back_button,
		"Back takes focus when Settings opens"
	)
	_check(
		title.new_game_button.focus_mode == Control.FOCUS_NONE
			and title.quit_button.focus_mode == Control.FOCUS_NONE,
		"settings modal removes the title buttons from keyboard focus"
	)
	var panel := title.settings_panel
	_check(panel != null, "title exposes the shared SettingsPanel")
	if panel != null:
		panel.sliders["Master"].value = 33.0
		_check(
			is_equal_approx(AudioManager.get_volume("Master"), 0.33),
			"master slider applies to AudioManager live"
		)
		panel.mute_button.button_pressed = true
		_check(AudioManager.is_muted(), "mute toggle applies live")
		panel.mute_button.button_pressed = false
		_check(not AudioManager.is_muted(), "mute toggle releases live")
		panel.fov_slider.value = 82.0
		_check(
			is_equal_approx(CameraSettings.get_fov(), 82.0),
			"FOV slider applies to CameraSettings live"
		)
		panel.sensitivity_slider.value = 150.0
		_check(
			is_equal_approx(CameraSettings.get_mouse_sensitivity(), 1.5),
			"sensitivity slider applies live"
		)
		panel.reset_button.pressed.emit()
		_check(
			is_equal_approx(
				AudioManager.get_volume("Master"), float(AudioManager.DEFAULT_VOLUMES["Master"])
			),
			"Reset restores default master volume"
		)
		_check(
			is_equal_approx(CameraSettings.get_fov(), float(CameraSettings.DEFAULTS["fov"])),
			"Reset restores default FOV"
		)
		_check(
			is_equal_approx(panel.fov_slider.value, 70.0),
			"Reset refreshes the shared slider"
		)
	var cancel := InputEventAction.new()
	cancel.action = "cancel"
	cancel.pressed = true
	get_viewport().push_input(cancel)
	await _wait_frames(1)
	_check(not title.is_settings_open(), "cancel closes the title settings modal")
	_check(
		get_viewport().gui_get_focus_owner() == title.settings_button,
		"closing Settings returns focus to the Settings button"
	)
	_check(
		title.new_game_button.focus_mode == Control.FOCUS_ALL
			and title.continue_button.focus_mode == Control.FOCUS_ALL,
		"closing Settings restores title button focus"
	)

	# Quit path uses a signal seam so the suite does not terminate itself.
	title.auto_quit = false
	title.quit_requested.connect(_on_quit_requested)
	title.request_quit()
	_check(_quit_seen, "Quit emits the quit request")

	await _dispose(title)


func _check_new_game_keeps_saves_and_continue_guard() -> void:
	# A pending continue must be cancelled cleanly by begin_new_game.
	_check(
		not SaveManager.has_startup_load(),
		"no startup load lingers after an empty-title run"
	)
	SaveManager.startup_load_slot = 2
	SaveManager.begin_new_game()
	_check(
		not SaveManager.has_startup_load(),
		"begin_new_game cancels a pending startup load"
	)
	# New Game also arms the one-time guided start; this suite is not testing
	# onboarding, so consume the handoff before it loads the game scene.
	SaveManager.consume_new_game_start()


func _check_save_selection() -> Dictionary:
	# Build real saves from a real game scene so Continue restores genuine data.
	var main := (load(MAIN_SCENE) as PackedScene).instantiate()
	add_child(main)
	await _wait_frames(10)
	var player := get_tree().get_first_node_in_group("player") as PlayerController
	if player == null:
		_fail("game scene exposes a player to save")
		await _dispose(main)
		return {}

	GameState.set_money(1111)
	SaveManager.save_game(1, true)
	GameState.set_money(2222)
	SaveManager.save_game(0, true)
	GameState.set_money(3333)
	var target_pos := Vector3(22.0, 0.2, 58.0)
	player.global_position = target_pos
	await _wait_frames(2)
	SaveManager.save_game(3, true)
	var saved_pos := player.global_position
	await _dispose(main)

	_check(SaveManager.get_slot_metadata(1).get("exists", false), "slot 1 was written")
	_check(SaveManager.get_slot_metadata(0).get("exists", false), "autosave slot was written")
	_check(SaveManager.get_slot_metadata(3).get("exists", false), "slot 3 was written")
	_check(not SaveManager.get_slot_metadata(2).get("exists", false), "slot 2 stays empty")

	# Newest across autosave + manual slots, then ties prefer the manual slot.
	_set_saved_at(1, 1000)
	_set_saved_at(0, 2000)
	_set_saved_at(3, 1500)
	_check(SaveManager.latest_slot() == 0, "autosave wins when it is newest")

	var title := await _spawn_title()
	_check(title != null and title.latest_slot() == 0, "title picks the newest autosave")
	if title != null:
		_check(not title.continue_button.disabled, "Continue is enabled with a save")
		_check(
			title.continue_note_label.text.contains("Autosave"),
			"Continue names the autosave as the latest save"
		)
		_check(
			title.continue_note_label.text.contains("2222"),
			"Continue recaps the autosave's money"
		)
		_check(
			get_viewport().gui_get_focus_owner() == title.continue_button,
			"Continue takes focus when a save exists"
		)
		await _dispose(title)

	_set_saved_at(3, 5000)
	_check(SaveManager.latest_slot() == 3, "a newer manual slot beats the autosave")

	_set_saved_at(1, 6000)
	_set_saved_at(3, 5000)
	_check(SaveManager.latest_slot() == 1, "a timestamp tie prefers the manual slot")

	# Corrupt the newest slot: it must be ignored, not offered to Continue.
	var slot3_valid := _slot_text(3)
	_write_text(SaveManager.get_slot_path(3), "{not valid json")
	var corrupt_meta := SaveManager.get_slot_metadata(3)
	_check(not bool(corrupt_meta.get("exists", true)), "a corrupt slot reports no save")
	_check(bool(corrupt_meta.get("corrupt", false)), "a corrupt slot reports corruption")
	_check(SaveManager.latest_slot() == 1, "a corrupt newest slot is ignored")

	# Restore the valid slot 3 save as the newest for the Continue run.
	_write_text(SaveManager.get_slot_path(3), slot3_valid)
	_set_saved_at(3, 9000)
	_check(SaveManager.latest_slot() == 3, "the restored newest manual slot wins")

	return {
		"saved_pos": saved_pos,
		"slot3_text": _slot_text(3),
		"slot0_text": _slot_text(0),
	}


func _check_new_game_request() -> void:
	var title := await _spawn_title()
	if title == null:
		_fail("title instantiates for New Game")
		return
	title.auto_change_scene = false
	title.new_game_requested.connect(_on_new_game_requested)
	_check(title.latest_slot() == 3, "title sees slot 3 before New Game")
	var slot3_before := _slot_text(3)
	var slot0_before := _slot_text(0)
	SaveManager.playtime_seconds = 42.0
	SaveManager.current_slot = 3
	SaveManager.startup_load_slot = 3
	title.start_new_game()
	_check(_new_game_seen, "New Game emits its request signal")
	_check(SaveManager.playtime_seconds == 0.0, "New Game resets session playtime")
	_check(SaveManager.current_slot == 1, "New Game resets the session slot")
	_check(not SaveManager.has_startup_load(), "New Game cancels any pending startup load")
	_check(_slot_text(3) == slot3_before, "New Game leaves manual saves untouched")
	_check(_slot_text(0) == slot0_before, "New Game leaves the autosave untouched")
	_check(FileAccess.file_exists(SaveManager.get_slot_path(1)), "New Game keeps slot 1")
	await _dispose(title)


func _check_continue_restores_save(save_state: Dictionary) -> void:
	var title := await _spawn_title()
	if title == null:
		_fail("title instantiates for Continue")
		return
	title.auto_change_scene = false
	title.continue_requested.connect(_on_continue_requested)
	_check(title.latest_slot() == 3, "title refreshes the latest slot to 3")
	_check(
		title.continue_note_label.text.contains("Slot 3"),
		"Continue recap names the winning slot"
	)
	_check(
		title.continue_note_label.text.contains("3333"),
		"Continue recap shows the winning save's money"
	)

	var slot3_before := _slot_text(3)
	var slot0_before := _slot_text(0)
	_check(title.continue_latest(), "Continue accepts the latest save")
	_check(_continue_slot == 3, "Continue requests the latest slot")
	_check(SaveManager.startup_load_slot == 3, "Continue records the startup load intent")
	_check(SaveManager.has_startup_load(), "startup load is pending until the game consumes it")

	# Autosave must stay suppressed until the game scene restores the slot.
	SaveManager.autosave_enabled = true
	_check(
		not SaveManager.autosave("mission start"),
		"autosave is suppressed while a startup load is pending"
	)
	_check(_slot_text(3) == slot3_before, "pending Continue leaves the source save intact")
	_check(_slot_text(0) == slot0_before, "pending Continue leaves the autosave intact")
	await _dispose(title)

	# The game scene consumes the intent after wiring and restores the save.
	var main := (load(MAIN_SCENE) as PackedScene).instantiate()
	add_child(main)
	await _wait_frames(4)
	_check(not SaveManager.has_startup_load(), "game scene consumes the startup load")
	_check(SaveManager.startup_load_slot == -1, "startup slot is consumed once")
	_check(GameState.money == 3333, "Continue restores the saved money")
	var player := get_tree().get_first_node_in_group("player") as PlayerController
	_check(player != null, "continued scene exposes the player")
	if player != null:
		var saved_pos := save_state.get("saved_pos", Vector3.ZERO) as Vector3
		_check(
			player.global_position.distance_to(saved_pos) < 1.0,
			"Continue restores the saved player position"
		)
	var leaked_welcome := false
	var leaked_chapter := false
	for entry in GameState.notifications:
		var message := str(entry.get("message", ""))
		if message.contains("Welcome to Nightfall City"):
			leaked_welcome = true
		if message.begins_with("Act 1 · Chapter"):
			leaked_chapter = true
	_check(not leaked_welcome, "fresh-start welcome toast does not leak into Continue")
	_check(not leaked_chapter, "fresh-start chapter notification does not leak into Continue")

	# The mission-start autosave during scene construction must not have
	# overwritten either save file.
	_check(
		_slot_text(3) == str(save_state.get("slot3_text", "")),
		"Continue leaves the source save byte-for-byte intact"
	)
	_check(
		_slot_text(0) == str(save_state.get("slot0_text", "")),
		"Continue does not clobber the autosave during scene construction"
	)

	# Normal autosaving resumes once the restore is done.
	_check(SaveManager.autosave("post-load"), "autosave resumes after Continue restores")
	_check(
		int(SaveManager.get_slot_metadata(0).get("money", 0)) == 3333,
		"the post-load autosave captures the restored session"
	)
	SaveManager.autosave_enabled = false
	await _dispose(main)


# --- Helpers -----------------------------------------------------------------

func _spawn_title() -> TitleScreen:
	var packed := load(TITLE_SCENE) as PackedScene
	if packed == null:
		return null
	var title := packed.instantiate() as TitleScreen
	add_child(title)
	await _wait_frames(3)
	return title


func _set_saved_at(slot: int, unix: int) -> void:
	var path := SaveManager.get_slot_path(slot)
	if not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var data := parsed as Dictionary
	data["saved_at_unix"] = unix
	_write_text(path, JSON.stringify(data, "\t"))


func _slot_text(slot: int) -> String:
	var path := SaveManager.get_slot_path(slot)
	if not FileAccess.file_exists(path):
		return ""
	return FileAccess.get_file_as_string(path)


func _write_text(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_fail("could not write %s" % path)
		return
	file.store_string(text)
	file.close()


func _dispose(node: Node) -> void:
	if node == null:
		return
	node.queue_free()
	await _wait_frames(2)


func _wait_frames(count: int) -> void:
	for _index in count:
		await get_tree().process_frame


func _on_quit_requested() -> void:
	_quit_seen = true


func _on_new_game_requested() -> void:
	_new_game_seen = true


func _on_continue_requested(slot: int) -> void:
	_continue_slot = slot


func _capture_settings() -> void:
	for bus_name in AudioManager.MIXER_BUSES:
		_original_audio[bus_name] = AudioManager.get_volume(bus_name)
	_original_audio["muted"] = AudioManager.is_muted()
	_original_camera["sensitivity"] = CameraSettings.get_mouse_sensitivity()
	_original_camera["invert_y"] = CameraSettings.is_inverted_y()
	_original_camera["fov"] = CameraSettings.get_fov()


func _restore_settings() -> void:
	AudioManager.set_muted(bool(_original_audio.get("muted", false)))
	for bus_name in AudioManager.MIXER_BUSES:
		if _original_audio.has(bus_name):
			AudioManager.set_volume(bus_name, float(_original_audio[bus_name]))
	CameraSettings.set_mouse_sensitivity(float(_original_camera.get("sensitivity", 1.0)))
	CameraSettings.set_invert_y(bool(_original_camera.get("invert_y", false)))
	CameraSettings.set_fov(float(_original_camera.get("fov", 70.0)))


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
