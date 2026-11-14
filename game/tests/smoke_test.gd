extends Node
## Headless integration smoke test for the vertical slice.
## Run: Godot --headless --path game res://tests/smoke_test.tscn
## Exits non-zero on failure so CI can gate on it.

var failures := 0
var scene: Node = null
var player: PlayerController = null
var mission: MissionManager = null
var save_manager: Node = null


func _ready() -> void:
	await _run()
	if failures == 0:
		print("[SMOKE] All checks passed.")
		get_tree().quit(0)
	else:
		push_error("[SMOKE] %d check(s) failed." % failures)
		get_tree().quit(1)


func _run() -> void:
	_clean_save()

	var packed := load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		push_error("FAIL: could not load main scene")
		failures += 1
		return

	scene = packed.instantiate()
	add_child(scene)
	await _wait_frames(10)

	player = scene.get_node_or_null("Player") as PlayerController
	mission = scene.get_node_or_null("Mission") as MissionManager
	save_manager = get_node_or_null("/root/SaveManager")
	var hud := scene.get_node_or_null("HUD")

	_check(player != null, "player exists")
	_check(mission != null, "mission exists")
	_check(save_manager != null, "save manager autoload exists")
	_check(hud != null, "HUD exists")
	if player == null or mission == null or save_manager == null:
		return

	_check(GameState.money == 250, "starting money is $250")
	_check(GameState.STARTING_MONEY == 250, "starting money constant resolves")
	_check(mission.state == "pickup", "mission starts at pickup")

	# Mission: pick up.
	player.global_position = MissionManager.PICKUP_POSITION + Vector3(0, 0.2, 0)
	await _wait_frames(2)
	_interact(mission)
	_check(mission.state == "deliver", "pickup advances mission to deliver")

	# Mission: deliver.
	player.global_position = MissionManager.DELIVERY_POSITION + Vector3(0, 0.2, 0)
	await _wait_frames(2)
	_interact(mission)
	_check(mission.state == "done", "delivery completes the mission")
	_check(GameState.money == 750, "delivery pays exactly $500")

	# Save, mutate, load.
	save_manager.save_game()
	_check(FileAccess.file_exists("user://savegame.json"), "save file exists after save")
	GameState.set_money(0)
	mission.load_save_data({"state": "pickup"})
	player.global_position = Vector3.ZERO
	save_manager.load_game()
	await _wait_frames(2)
	_check(GameState.money == 750, "load restores cash")
	_check(mission.state == "done", "load restores mission state")
	_check(player.global_position.distance_to(MissionManager.DELIVERY_POSITION) < 3.0, "load restores player position")

	# Vehicle enter/exit.
	var cars := get_tree().get_nodes_in_group("cars")
	_check(not cars.is_empty(), "drivable cars exist")
	if not cars.is_empty():
		var car := cars[0] as Car
		player.enter_vehicle(car)
		await _wait_frames(3)
		_check(player.in_vehicle, "player enters a vehicle")
		_check(car.driver, "vehicle receives the driver")
		_check(not player.get_node("Visual").visible, "player visual hides while driving")
		player.exit_vehicle()
		await _wait_frames(2)
		_check(not player.in_vehicle, "player exits the vehicle")
		_check(not car.driver, "vehicle clears the driver")
		_check(player.get_node("Visual").visible, "player visual returns on exit")

	# Saving while driving should not trap the player on load.
	if not cars.is_empty():
		player.enter_vehicle(cars[0] as Car)
		await _wait_frames(2)
		save_manager.save_game()
		save_manager.load_game()
		await _wait_frames(2)
		_check(not player.in_vehicle, "loading a driving save restores on foot")

	# Cleanup so the test does not leave progress behind.
	_clean_save()


func _interact(target: MissionManager) -> void:
	var event := InputEventAction.new()
	event.action = "interact"
	event.pressed = true
	target._unhandled_input(event)


func _wait_frames(count: int) -> void:
	for index in count:
		await get_tree().process_frame


func _check(condition: bool, label: String) -> void:
	if condition:
		print("[PASS] %s" % label)
	else:
		failures += 1
		push_error("[FAIL] %s" % label)


func _clean_save() -> void:
	var path := ProjectSettings.globalize_path("user://savegame.json")
	if FileAccess.file_exists("user://savegame.json"):
		DirAccess.remove_absolute(path)
