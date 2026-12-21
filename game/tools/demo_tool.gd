extends Node
## Development-only demo capture driver.
##
## Plays a deterministic sequence through the real build so Movie Maker can
## record it. Dormant unless --demo is passed.
##
## Usage:
##   Godot --path game --resolution 640x360 --write-movie demo.avi \
##         --fixed-fps 30 -- --demo

var _active := false


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument == "--demo":
			_active = true

	if not _active:
		set_process(false)
		return

	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_run()


func _run() -> void:
	for frame in 4:
		await get_tree().process_frame

	# The title screen is the project entry; the demo drives the game scene.
	var scene := get_tree().current_scene
	if scene is TitleScreen:
		get_tree().change_scene_to_file("res://scenes/main.tscn")
		for frame in 480:
			await get_tree().process_frame
			scene = get_tree().current_scene
			if scene != null and scene.get_node_or_null("Player") != null:
				break

	scene = get_tree().current_scene
	if scene == null:
		push_error("[Demo] No current scene")
		get_tree().quit(1)
		return

	var player := scene.get_node_or_null("Player") as Node3D
	var mission := scene.get_node_or_null("Mission")
	var save_manager := get_node_or_null("/root/SaveManager")
	if player == null or mission == null:
		push_error("[Demo] Player or mission missing")
		get_tree().quit(1)
		return

	var camera_rig := player.get_node_or_null("CameraRig") as Node3D

	# 1. Establish the city.
	if camera_rig:
		camera_rig.rotation.y = -PI * 0.5
	await _wait(2.5)

	# 2. Walk, sprint, and jump down the street.
	Input.action_press("move_forward")
	await _wait(0.9)
	Input.action_press("sprint")
	await _wait(1.6)
	Input.action_press("jump")
	await _wait(0.12)
	Input.action_release("jump")
	await _wait(1.4)
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await _wait(0.6)

	# 3. Pick up the package.
	player.global_position = Vector3(18.0, 0.2, 20.5)
	if camera_rig:
		camera_rig.rotation.y = -0.25
	await _wait(1.8)
	_interact(mission)
	await _wait(2.2)

	# 4. Take the car and drive.
	var cars := get_tree().get_nodes_in_group("cars")
	if not cars.is_empty():
		var car := cars[0] as Node3D
		player.call("enter_vehicle", car)
		if camera_rig:
			camera_rig.rotation.y = car.rotation.y
		await _wait(1.0)
		Input.action_press("move_forward")
		await _wait(4.5)
		Input.action_release("move_forward")
		Input.action_press("move_back")
		await _wait(1.0)
		Input.action_release("move_back")
		await _wait(0.8)
		player.call("exit_vehicle")
		await _wait(0.6)

	# 5. Deliver the package.
	player.global_position = Vector3(72.0, 0.2, 20.5)
	if camera_rig:
		camera_rig.rotation.y = 0.0
	await _wait(1.8)
	_interact(mission)
	await _wait(2.4)

	# 6. Save and load to prove persistence.
	if save_manager:
		save_manager.call("save_game")
		await _wait(1.6)
		save_manager.call("load_game")
		await _wait(2.2)

	# 7. Final look at the city.
	if camera_rig:
		var start_yaw := camera_rig.rotation.y
		var tween := create_tween()
		tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tween.tween_property(camera_rig, "rotation:y", start_yaw + 1.1, 6.0)
		await tween.finished
	await _wait(1.0)

	print("[Demo] Sequence complete")
	get_tree().quit()


func _interact(target: Node) -> void:
	var event := InputEventAction.new()
	event.action = "interact"
	event.pressed = true
	target.call("_unhandled_input", event)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
