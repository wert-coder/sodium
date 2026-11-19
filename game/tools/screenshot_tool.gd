extends Node
## Development-only screenshot harness.
##
## Runs inside the normal game loop (unlike a --script MainLoop, which skips
## autoloads), so gameplay scripts compile and behave exactly as they do in a
## real session. It stays dormant unless --screenshot=<scenario> is passed.
##
## Usage:
##   Godot --path game -- --screenshot=pickup
##   Godot --path game -- --screenshot=car
##   Godot --path game -- --screenshot=spawn
##   Godot --path game -- --screenshot=sidewalk
##   Godot --path game -- --screenshot=pause
##   Godot --path game -- --screenshot=failed
##   Godot --path game -- --screenshot=traffic
##
## Output: user://nightfall_screenshot_<scenario>.png

const WARMUP_FRAMES := 90

var _scenario := ""
var _active := false


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--screenshot="):
			_scenario = argument.get_slice("=", 1)
			_active = true

	if not _active:
		set_process(false)
		return

	_run()


func _run() -> void:
	# Let the main scene instantiate and finish its first physics frames.
	for frame in 4:
		await get_tree().process_frame

	var scene := get_tree().current_scene
	if scene == null:
		push_error("[Screenshot] No current scene")
		get_tree().quit(1)
		return

	var player := scene.get_node_or_null("Player") as Node3D
	if player == null:
		push_error("[Screenshot] Player not found")
		get_tree().quit(1)
		return

	_apply_scenario(player, _scenario)

	for frame in WARMUP_FRAMES:
		await get_tree().process_frame

	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var output := OS.get_user_data_dir().path_join("nightfall_screenshot_%s.png" % _scenario)
	var error := image.save_png(output)
	if error != OK:
		push_error("[Screenshot] Save failed: %s" % error)
		get_tree().quit(1)
		return

	print("[Screenshot] Saved to %s" % output)
	get_tree().quit()


func _apply_scenario(player: Node3D, scenario: String) -> void:
	var camera_rig := player.get_node_or_null("CameraRig") as Node3D

	match scenario:
		"spawn":
			pass
		"pickup":
			# Stand just south of the pickup marker, angled so marker and player
			# do not overlap in the capture.
			player.global_position = Vector3(18.0, 0.2, 20.5)
			if camera_rig:
				camera_rig.rotation.y = -0.25
		"sidewalk":
			# Stand on the raised slab looking out over the curb and road.
			player.global_position = Vector3(18.6, 0.32, -16.5)
			if camera_rig:
				camera_rig.rotation.y = -PI * 0.5
		"pause":
			var menu := player.get_parent().get_node_or_null("PauseMenu") as PauseMenu
			if menu != null:
				menu.open()
			else:
				push_warning("[Screenshot] PauseMenu not found")
		"map":
			var map := player.get_parent().get_node_or_null("MapScreen") as MapScreen
			if map != null:
				map.open()
			else:
				push_warning("[Screenshot] MapScreen not found")
		"failed":
			player.global_position = Vector3(18.0, 0.2, 20.5)
			if camera_rig:
				camera_rig.rotation.y = -0.25
			var mission := player.get_parent().get_node_or_null("Mission") as MissionManager
			if mission != null:
				mission.fail_mission("You were knocked out")
			else:
				push_warning("[Screenshot] MissionManager not found")
		"traffic":
			# Stand on the north-east sidewalk looking at the nearby intersection
			# with the lane/light debug overlay enabled.
			player.global_position = Vector3(36.0, 0.2, 44.0)
			if camera_rig:
				camera_rig.rotation.y = 0.5
			var debug := get_tree().get_first_node_in_group("traffic_debug") as TrafficDebug
			if debug != null:
				debug.set_enabled(true)
			else:
				push_warning("[Screenshot] TrafficDebug not found")
		"car":
			var cars := get_tree().get_nodes_in_group("cars")
			if cars.is_empty():
				push_warning("[Screenshot] No cars in scene")
				return
			var car := cars[0] as Node3D
			player.call("enter_vehicle", car)
			if camera_rig:
				camera_rig.rotation.y = car.rotation.y
		_:
			push_warning("[Screenshot] Unknown scenario '%s'" % scenario)
