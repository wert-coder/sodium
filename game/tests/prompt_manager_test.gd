extends Node
## Prompt-manager acceptance probe.
##
## Covers priority arbitration, tie behavior, clearing, freed-source cleanup,
## HUD glyph rendering, the context/activity/critical tiers, and a real game
## scene where mission failure stays visible over a shop and an active side
## job, then gives way again after retry. Run:
##   Godot --headless --path game res://tests/prompt_manager_test.tscn
## Exits non-zero on failure so CI can gate on it.

const MAIN_SCENE := "res://scenes/main.tscn"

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
		print("[PROMPT] %d checks passed." % check_count)
		get_tree().quit(0)
	else:
		push_error("[PROMPT] %d check(s) failed." % failures)
		get_tree().quit(1)


func _run() -> void:
	await _check_manager_arbitration()
	await _check_hud_rendering()
	await _check_game_failure_priority()


func _check_manager_arbitration() -> void:
	var manager := PromptManager.new()
	_check(manager.resolve().is_empty(), "an empty manager resolves to blank")
	_check(manager.set_base("Base prompt"), "setting a base reports a change")
	_check(not manager.set_base("Base prompt"), "repeating the base is a no-op")
	_check(manager.resolve() == "Base prompt", "the base renders when no claim exists")
	_check(manager.resolve_claim().is_empty(), "an unclaimed channel has no winning claim")

	var source_a := Node.new()
	var source_b := Node.new()
	add_child(source_a)
	add_child(source_b)

	_check(
		manager.set_override("{interact} — Bench", source_a),
		"adding a claim reports a change"
	)
	_check(
		manager.resolve() == "{interact} — Bench",
		"a claim overrides the base"
	)
	_check(
		manager.active_priority() == PromptManager.PRIORITY_ACTIVITY,
		"claims default to the activity tier"
	)
	_check(
		not manager.set_override(
			"{interact} — Bench", source_a, PromptManager.PRIORITY_ACTIVITY
		),
		"repeating the same claim is a no-op"
	)
	_check(manager.claim_count() == 1, "a repeated claim stays one entry")
	_check(manager.has_override(), "an active claim is detected")
	_check(
		not manager.has_override(source_a),
		"a source is excluded from its own override check"
	)

	# Priority beats registration order. Context registered later still loses
	# to an earlier activity claim; a critical claim beats both.
	_check(
		manager.set_override("{interact} — Street", source_b, PromptManager.PRIORITY_CONTEXT),
		"a context claim registers at the lower tier"
	)
	_check(
		manager.resolve() == "{interact} — Bench",
		"activity outranks a newer context claim"
	)
	_check(
		manager.set_override("R — Retry mission", source_b, PromptManager.PRIORITY_CRITICAL),
		"changing a source to critical reports a change"
	)
	_check(
		manager.resolve() == "R — Retry mission",
		"critical outranks activity"
	)
	_check(
		manager.resolve_claim().get("priority", 0) == PromptManager.PRIORITY_CRITICAL,
		"the winning claim reports its priority"
	)
	_check(
		manager.set_override("", source_b),
		"clearing a claim reports a change"
	)
	_check(manager.resolve() == "{interact} — Bench", "clearing critical restores activity")
	_check(not manager.set_override("", source_b), "clearing a missing claim is a no-op")

	# Equal priorities keep registration order: a source updating its own text
	# does not become newer than a source registered after it.
	_check(
		manager.set_override("{interact} — Board", source_b),
		"a second activity claim registers"
	)
	_check(
		manager.resolve() == "{interact} — Board",
		"the most recently registered activity claim wins a tie"
	)
	_check(
		manager.set_override("{interact} — Board updated", source_b),
		"updating an existing claim reports a change"
	)
	_check(
		manager.resolve() == "{interact} — Board updated",
		"an updated active claim keeps winning"
	)
	_check(
		manager.set_override("", source_b),
		"clearing the newer claim succeeds"
	)
	_check(
		manager.resolve() == "{interact} — Bench",
		"the earlier activity claim returns"
	)

	# A freed source must never keep a stale label alive.
	var freed := Node.new()
	add_child(freed)
	_check(
		manager.set_override("Critical ghost", freed, PromptManager.PRIORITY_CRITICAL),
		"a temporary source can own a critical claim"
	)
	_check(manager.resolve() == "Critical ghost", "the temporary source wins while alive")
	freed.free()
	_check(manager.resolve() == "{interact} — Bench", "a freed source drops its claim")
	_check(manager.claim_count() == 1, "freed claims are pruned from the count")
	_check(
		manager.set_override("", source_a),
		"clearing the last live claim reports a change"
	)
	_check(manager.resolve() == "Base prompt", "clearing the last claim restores the base")

	# Null sources key on the manager itself, matching HUD's default owner.
	_check(manager.set_override("Self claim"), "a null source uses the manager as owner")
	_check(manager.resolve() == "Self claim", "the null-source claim renders")
	_check(manager.set_override(""), "the null-source claim clears")
	_check(manager.resolve() == "Base prompt", "the base returns after clearing null")

	source_a.queue_free()
	source_b.queue_free()
	await _wait_frames(1)


func _check_hud_rendering() -> void:
	var hud := HUD.new()
	add_child(hud)
	await _wait_frames(2)
	_check(hud.prompt_manager != null, "the HUD owns a prompt manager")
	_check(hud.objective_manager != null, "the HUD owns an objective manager")
	_check(
		hud.objective_label.text == "First Job",
		"the objective starts from its base text"
	)

	var activity := Node.new()
	var critical := Node.new()
	var context := Node.new()
	add_child(activity)
	add_child(critical)
	add_child(context)

	hud.set_prompt("{interact} — Base prompt")
	_check(hud.prompt_label.text == "E — Base prompt", "the base prompt formats its glyph")
	hud.set_prompt_override("{interact} — Shop", activity)
	_check(hud.prompt_label.text == "E — Shop", "an activity claim replaces the base prompt")
	hud.set_prompt_override("{enter_vehicle} — Retry", critical, PromptManager.PRIORITY_CRITICAL)
	_check(hud.prompt_label.text == "F — Retry", "a critical claim wins the prompt")

	InputGlyphs.set_device(InputGlyphs.GAMEPAD)
	_check(
		hud.prompt_label.text == "Y — Retry",
		"switching to gamepad re-renders the winning claim"
	)
	InputGlyphs.set_device(InputGlyphs.KEYBOARD)
	_check(hud.prompt_label.text == "F — Retry", "switching back restores keyboard glyphs")

	hud.set_prompt_override("", critical)
	_check(hud.prompt_label.text == "E — Shop", "clearing critical restores the activity prompt")

	var interactor := StreetInteractor.new()
	interactor.hud = hud
	interactor._set_prompt("{interact} — Sit on bench")
	_check(
		hud.prompt_label.text == "E — Shop",
		"street furniture yields to the active shop claim"
	)
	_check(
		hud.has_prompt_override(interactor),
		"street furniture sees the shop's active claim"
	)
	hud.set_prompt_override("", activity)
	_check(
		hud.prompt_label.text == "E — Sit on bench",
		"context wins when nothing higher is active"
	)
	var newer_activity := Node.new()
	add_child(newer_activity)
	hud.set_prompt_override("E — Activity later", newer_activity)
	_check(
		hud.prompt_label.text == "E — Activity later",
		"a newer activity claim outranks the earlier context claim"
	)
	hud.set_prompt_override("", newer_activity)
	interactor._clear_prompt()
	_check(hud.prompt_label.text == "E — Base prompt", "clearing context restores the base")

	hud.set_prompt_override("{interact} — Temp", context)
	context.free()
	hud._apply_text()
	_check(
		hud.prompt_label.text == "E — Base prompt",
		"freeing a HUD claim source drops the stale prompt"
	)
	_check(not hud.prompt_manager.has_override(), "the freed claim is pruned from the manager")
	interactor.free()

	hud.set_objective("Base objective")
	hud.set_objective_override("Courier run", activity)
	_check(hud.objective_label.text == "Courier run", "an activity objective override wins")
	hud.set_objective_override(
		"Mission failed — test", critical, PromptManager.PRIORITY_CRITICAL
	)
	_check(
		hud.objective_label.text == "Mission failed — test",
		"a critical objective override wins"
	)
	_check(hud.has_objective_override(), "an objective claim is detected")
	_check(
		hud.has_objective_override(activity),
		"excluding the job source still finds the critical objective"
	)
	hud.set_objective_override("", activity)
	_check(
		hud.objective_label.text == "Mission failed — test",
		"clearing the job leaves the critical objective visible"
	)
	_check(
		not hud.has_objective_override(critical),
		"the only remaining objective source is excluded from its own check"
	)
	hud.set_objective_override("Courier run", activity)
	_check(
		hud.objective_label.text == "Mission failed — test",
		"critical still wins after the job objective returns"
	)
	_check(
		hud.has_objective_override(critical),
		"another objective source counts when the critical one is excluded"
	)
	hud.set_objective_override("", critical)
	_check(hud.objective_label.text == "Courier run", "clearing critical restores the job objective")
	hud.set_objective_override("", activity)
	_check(hud.objective_label.text == "Base objective", "clearing activity restores the base objective")

	activity.queue_free()
	critical.queue_free()
	hud.queue_free()
	await _wait_frames(2)


func _check_game_failure_priority() -> void:
	var packed := load(MAIN_SCENE) as PackedScene
	if packed == null:
		_fail("main scene loads")
		return
	var main := packed.instantiate()
	add_child(main)
	await _wait_frames(15)
	var player := get_tree().get_first_node_in_group("player") as PlayerController
	var mission := get_tree().get_first_node_in_group("mission") as MissionManager
	var hud := get_tree().get_first_node_in_group("hud") as HUD
	var delivery := get_tree().get_first_node_in_group("delivery_job") as DeliveryJob
	var ammo := main.get_node_or_null("AmmoShop") as ServicePoint
	_check(
		player != null and mission != null and hud != null,
		"the game scene exposes player, mission, and HUD"
	)
	_check(delivery != null and ammo != null, "the game scene exposes a side job and shop")
	if player == null or mission == null or hud == null or delivery == null or ammo == null:
		await _dispose(main)
		return

	player.global_position = ammo.global_position + Vector3(0.0, 0.2, 1.0)
	await _wait_frames(4)
	_check(ammo.is_player_in_range(), "the player stands inside the ammo counter radius")
	var shop_prompt := hud.prompt_label.text
	_check(
		shop_prompt.contains("Buy 24 rounds"),
		"the shop prompt is visible before failure"
	)
	_check(
		delivery.start_job(),
		"an active courier run starts beside the shop"
	)
	await _wait_frames(3)
	_check(
		delivery.active and hud.objective_label.text.contains("Courier run"),
		"the active side job owns the objective before failure"
	)

	mission.fail_mission("Test failure")
	await _wait_frames(2)
	_check(mission.is_failed(), "the mission enters its failed state")
	_check(
		hud.prompt_label.text.contains("Retry mission"),
		"the retry prompt outranks the shop prompt"
	)
	_check(
		not hud.prompt_label.text.contains("Buy 24 rounds"),
		"the shop prompt cannot hide the retry prompt"
	)
	_check(
		hud.objective_label.text.contains("Mission failed — Test failure"),
		"the failure objective outranks the active side job"
	)
	_check(
		not hud.objective_label.text.contains("Courier run"),
		"the side job objective cannot hide the failure"
	)
	_check(
		hud.prompt_manager.active_priority() == PromptManager.PRIORITY_CRITICAL,
		"the HUD reports the critical winning tier"
	)

	# A failed mission round-trips its critical pair through save data. Loading
	# must not fall back to the base line or let the lower-tier claims win.
	var failed_snapshot := mission.get_save_data()
	mission.load_save_data(failed_snapshot)
	await _wait_frames(2)
	_check(mission.is_failed(), "a failed mission round-trips through save data")
	_check(
		hud.prompt_label.text.contains("Retry mission")
		and hud.prompt_manager.active_priority() == PromptManager.PRIORITY_CRITICAL,
		"loading a failed save restores the critical retry prompt"
	)
	_check(
		hud.objective_label.text.contains("Mission failed — Test failure"),
		"loading a failed save restores the failure objective"
	)

	_check(mission.retry_mission(), "retry restores the failed mission")
	await _wait_frames(4)
	_check(not mission.is_failed(), "the mission leaves its failed state")
	_check(
		not hud.prompt_label.text.contains("Retry mission"),
		"retry releases the critical prompt"
	)
	_check(
		not hud.objective_label.text.contains("Mission failed"),
		"retry releases the failure objective"
	)
	_check(
		hud.objective_label.text.contains("Courier run"),
		"the active side job objective returns after retry"
	)
	_check(
		not hud.prompt_label.text.contains("Buy 24 rounds"),
		"the shop prompt stays cleared after retry moves the player"
	)

	player.global_position = ammo.global_position + Vector3(0.0, 0.2, 1.0)
	await _wait_frames(4)
	_check(
		hud.prompt_label.text.contains("Buy 24 rounds"),
		"the shop prompt returns after the player walks back"
	)
	_check(
		hud.objective_label.text.contains("Courier run"),
		"the side job objective stays visible beside the shop prompt"
	)

	await _dispose(main)


func _wait_frames(count: int) -> void:
	for _index in count:
		await get_tree().process_frame


func _dispose(node: Node) -> void:
	if node == null:
		return
	node.queue_free()
	await _wait_frames(2)


func _cleanup() -> void:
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
