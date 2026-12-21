extends Node
## Guided-start acceptance probe.
##
## Covers the New Game handoff, first-run profile storage, the five coach
## steps advancing from real player/mission state, device-following text, skip
## input, non-blocking presentation, Continue/direct-load suppression, and the
## completed profile staying quiet. Run:
##   Godot --headless --path game res://tests/guided_start_test.tscn
## Exits non-zero on failure so CI can gate on it.

const MAIN_SCENE := "res://scenes/main.tscn"
const TITLE_SCENE := "res://scenes/title.tscn"

var failures := 0
var check_count := 0
var _finished_events: Array[bool] = []
var _step_events: Array[String] = []


func _ready() -> void:
	SaveManager.use_test_storage()
	SaveManager.autosave_enabled = false
	GuidedStart.use_test_storage()
	GuidedStart.clear_storage()
	_clean_save()
	await _run()
	_cleanup()
	if failures == 0:
		print("[GUIDE] %d checks passed." % check_count)
		get_tree().quit(0)
	else:
		push_error("[GUIDE] %d check(s) failed." % failures)
		get_tree().quit(1)


func _run() -> void:
	await _check_storage_basics()
	await _check_direct_scene_stays_quiet()
	await _check_continue_stays_quiet()
	await _check_new_game_guided_flow()
	await _check_skip_path()


func _check_storage_basics() -> void:
	_check(
		GuidedStart.storage_path() == GuidedStart.TEST_STORAGE_PATH,
		"the suite uses test profile storage"
	)
	_check(not GuidedStart.has_completed(), "a fresh profile has not seen the guide")
	_check(
		InputMap.has_action("skip_guide"),
		"the skip action is registered"
	)
	_check(
		_action_has_key("skip_guide", KEY_BACKSPACE),
		"Backspace skips the guide"
	)
	_check(
		_action_has_button("skip_guide", JOY_BUTTON_B),
		"the B / Circle button skips the guide"
	)
	var guide := GuidedStart.new()
	add_child(guide)
	await _wait_frames(1)
	_check(not guide.visible, "a guide node starts hidden")
	_check(not guide.is_active(), "a guide node starts inactive")
	_check(guide.layer < 10, "the coach sits below the HUD overlay layer")
	_check(
		guide.begin_if_eligible() == false,
		"the guide refuses to begin without a player and mission"
	)
	guide.queue_free()
	await _wait_frames(1)


func _check_direct_scene_stays_quiet() -> void:
	var main := await _spawn_main()
	if main == null:
		_fail("direct game scene instantiates")
		return
	var guide := main.get_node_or_null("GuidedStart") as GuidedStart
	var player := get_tree().get_first_node_in_group("player") as PlayerController
	var mission := get_tree().get_first_node_in_group("mission") as MissionManager
	_check(guide != null, "the game scene owns a guided start")
	_check(player != null and mission != null, "the game scene exposes player and mission")
	if guide == null or player == null or mission == null:
		await _dispose(main)
		return
	_check(not guide.is_active(), "a direct scene load does not start the coach")
	_check(not guide.visible, "a direct scene load leaves the coach hidden")
	_check(
		not SaveManager.has_new_game_start(),
		"a direct scene load has no New Game handoff"
	)
	_check(not get_tree().paused, "the coach never pauses the tree")
	_check(
		not GuidedStart.has_completed(),
		"a direct scene load does not complete the profile"
	)
	_check(
		SaveManager.save_game(0, true),
		"the direct scene writes a save for the Continue check"
	)
	await _dispose(main)


func _check_continue_stays_quiet() -> void:
	_check(
		SaveManager.request_startup_load(0),
		"Continue accepts the autosave written above"
	)
	_check(
		not SaveManager.has_new_game_start(),
		"Continue clears any New Game handoff"
	)
	var main := await _spawn_main()
	if main == null:
		_fail("continued game scene instantiates")
		return
	var guide := main.get_node_or_null("GuidedStart") as GuidedStart
	_check(guide != null, "the continued scene owns a guided start")
	if guide != null:
		_check(not guide.is_active(), "Continue does not start the coach")
		_check(not guide.visible, "Continue leaves the coach hidden")
	_check(SaveManager.startup_load_slot == -1, "Continue consumes the startup load")
	_check(
		not SaveManager.has_new_game_start(),
		"Continue consumes no New Game handoff"
	)
	_check(
		not GuidedStart.has_completed(),
		"Continue does not complete the profile"
	)
	await _dispose(main)


func _check_new_game_guided_flow() -> void:
	var title := await _spawn_title()
	if title == null:
		_fail("title scene instantiates for New Game")
		return
	title.auto_change_scene = false
	title.start_new_game()
	_check(
		SaveManager.has_new_game_start(),
		"New Game records the guided-start handoff"
	)
	_check(
		not SaveManager.has_startup_load(),
		"New Game cancels any pending Continue"
	)
	await _dispose(title)

	var main := await _spawn_main()
	if main == null:
		_fail("new game scene instantiates")
		return
	var guide := main.get_node_or_null("GuidedStart") as GuidedStart
	var player := get_tree().get_first_node_in_group("player") as PlayerController
	var mission := get_tree().get_first_node_in_group("mission") as MissionManager
	var hud := get_tree().get_first_node_in_group("hud") as HUD
	_check(guide != null, "the new game scene owns a guided start")
	_check(player != null and mission != null and hud != null, "new game exposes player, mission, HUD")
	if guide == null or player == null or mission == null or hud == null:
		await _dispose(main)
		return
	guide.finished.connect(_on_guide_finished)
	guide.step_changed.connect(_on_guide_step)
	_check(guide.is_active(), "New Game starts the coach")
	_check(
		not SaveManager.has_new_game_start(),
		"the game scene consumes the New Game handoff once"
	)
	_check(guide.current_step_id() == "move", "the coach opens on Move")
	_check(guide.tag_label.text.contains("1 / 5"), "the coach shows its progress")
	_check(not get_tree().paused, "the coach never pauses the tree")
	_check(
		guide.panel.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"the coach ignores the mouse"
	)
	_check(
		get_viewport().gui_get_focus_owner() == null,
		"the coach takes no UI focus"
	)
	_check(guide.body_label.text.contains("WASD"), "keyboard Move uses WASD")
	_check(
		guide.skip_label.text.contains("Backspace"),
		"keyboard skip names Backspace"
	)
	var objective_before := hud.objective_label.text
	var money_before := GameState.money
	_check(
		objective_before.contains("First Job"),
		"the First Job objective is visible during the coach"
	)
	var welcome_seen := false
	for entry in GameState.notifications:
		if str(entry.get("message", "")).contains("Welcome to Nightfall City"):
			welcome_seen = true
	_check(welcome_seen, "the fresh-start welcome still appears")

	InputGlyphs.set_device(InputGlyphs.GAMEPAD)
	_check(guide.body_label.text.contains("Left stick"), "gamepad Move uses the left stick")
	_check(guide.skip_label.text.contains("B"), "gamepad skip names B")
	InputGlyphs.set_device(InputGlyphs.KEYBOARD)
	_check(guide.body_label.text.contains("WASD"), "switching back restores WASD")

	# Move: 4 m of real displacement.
	var start := player.global_position
	player.global_position = start + Vector3(4.5, 0.0, 0.0)
	await _wait_frames(2)
	_check(guide.current_step_id() == "look", "moving 4 m advances to Look")
	_check(mission.state == "pickup", "the coach does not advance the mission")
	_check(GameState.money == money_before, "the coach pays nothing")
	_check(
		hud.objective_label.text.contains("Pick up the package"),
		"the coach does not rewrite the objective"
	)

	# Look: a real camera rotation.
	if player.camera_rig != null:
		player.camera_rig.rotation.y += 0.6
	await _wait_frames(2)
	_check(guide.current_step_id() == "sprint", "turning the camera advances to Sprint")
	_check(guide.body_label.text.contains("Shift"), "keyboard Sprint names Shift")

	# Sprint: real sprint input while the player builds speed.
	Input.action_press("move_forward")
	Input.action_press("sprint")
	for _frame in 60:
		await get_tree().physics_frame
		if guide.current_step_id() != "sprint":
			break
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await _wait_frames(2)
	_check(guide.current_step_id() == "pickup", "real sprinting advances to the pickup")
	_check(mission.state == "pickup", "sprinting does not advance the mission")
	_check(GameState.money == money_before, "sprinting pays nothing")
	_check(
		hud.objective_label.text.contains("Pick up the package"),
		"sprinting does not rewrite the objective"
	)

	# Pickup: use the real mission interaction at its marker.
	player.global_position = mission.current_target_position()
	var interact := InputEventAction.new()
	interact.action = "interact"
	interact.pressed = true
	mission._unhandled_input(interact)
	await _wait_frames(2)
	_check(mission.state == "deliver", "the real pickup advances First Job")
	_check(guide.current_step_id() == "vehicle", "the pickup advances to Take a car")
	_check(guide.body_label.text.contains("F"), "keyboard vehicle hint names F")
	_check(
		_step_events == ["look", "sprint", "pickup", "vehicle"],
		"the coach advances in authored order"
	)

	# Vehicle: a real car entry finishes the coach.
	var car := get_tree().get_first_node_in_group("cars") as Vehicle
	if car != null and car.can_be_entered():
		player.enter_vehicle(car)
	else:
		player.in_vehicle = true
	await _wait_frames(2)
	_check(not guide.is_active(), "entering a car finishes the coach")
	_check(not guide.visible, "the finished coach is hidden")
	_check(GuidedStart.has_completed(), "completing the coach persists the profile")
	_check(_finished_events.size() == 1, "the coach finishes once")
	_check(
		_finished_events.size() == 1 and _finished_events[0] == false,
		"finishing by play reports skipped=false"
	)
	_check(mission.state == "deliver", "the coach does not complete the mission")
	_check(GameState.money == money_before, "the coach still pays nothing")

	# A later guide on the same completed profile stays quiet.
	var later := GuidedStart.new()
	add_child(later)
	await _wait_frames(1)
	later.setup(player, mission)
	_check(
		later.begin_if_eligible() == false,
		"a completed profile suppresses a later New Game coach"
	)
	_check(not later.is_active(), "the suppressed coach stays inactive")
	later.queue_free()
	await _wait_frames(1)

	await _dispose(main)


func _check_skip_path() -> void:
	GuidedStart.clear_storage()
	_finished_events.clear()
	_step_events.clear()
	_check(not GuidedStart.has_completed(), "clearing the profile re-arms the coach")
	var title := await _spawn_title()
	if title == null:
		_fail("title scene instantiates for the skip path")
		return
	title.auto_change_scene = false
	title.start_new_game()
	await _dispose(title)

	var main := await _spawn_main()
	if main == null:
		_fail("skip game scene instantiates")
		return
	var guide := main.get_node_or_null("GuidedStart") as GuidedStart
	var player := get_tree().get_first_node_in_group("player") as PlayerController
	var mission := get_tree().get_first_node_in_group("mission") as MissionManager
	_check(guide != null and player != null and mission != null, "skip scene exposes its systems")
	if guide == null or player == null or mission == null:
		await _dispose(main)
		return
	guide.finished.connect(_on_guide_finished)
	_check(guide.is_active(), "the cleared profile starts the coach again")
	var state_before := mission.state
	var money_before := GameState.money
	var skip := InputEventAction.new()
	skip.action = "skip_guide"
	skip.pressed = true
	get_viewport().push_input(skip)
	await _wait_frames(2)
	_check(not guide.is_active(), "the skip action closes the coach")
	_check(not guide.visible, "the skipped coach is hidden")
	_check(GuidedStart.has_completed(), "skipping persists the profile")
	_check(
		_finished_events.size() == 1 and _finished_events[0] == true,
		"the skip reports skipped=true"
	)
	_check(mission.state == state_before, "skipping leaves the mission untouched")
	_check(GameState.money == money_before, "skipping pays nothing")
	_check(not get_tree().paused, "skipping never pauses the tree")
	await _dispose(main)


func _spawn_title() -> TitleScreen:
	var packed := load(TITLE_SCENE) as PackedScene
	if packed == null:
		return null
	var title := packed.instantiate() as TitleScreen
	add_child(title)
	await _wait_frames(3)
	return title


func _spawn_main() -> Node:
	var packed := load(MAIN_SCENE) as PackedScene
	if packed == null:
		return null
	var main := packed.instantiate()
	add_child(main)
	await _wait_frames(8)
	return main


func _action_has_key(action: String, keycode: int) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey and (event as InputEventKey).physical_keycode == keycode:
			return true
	return false


func _action_has_button(action: String, button: int) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadButton:
			if (event as InputEventJoypadButton).button_index == button:
				return true
	return false


func _on_guide_finished(skipped: bool) -> void:
	_finished_events.append(skipped)


func _on_guide_step(step_id: String) -> void:
	_step_events.append(step_id)


func _dispose(node: Node) -> void:
	if node == null:
		return
	node.queue_free()
	await _wait_frames(2)


func _wait_frames(count: int) -> void:
	for _index in count:
		await get_tree().process_frame


func _cleanup() -> void:
	GuidedStart.clear_storage()
	GuidedStart.use_default_storage()
	Input.action_release("move_forward")
	Input.action_release("sprint")
	InputGlyphs.set_device(InputGlyphs.KEYBOARD)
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
