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
##   Godot --path game -- --screenshot=pedestrians
##   Godot --path game -- --screenshot=gamepad
##   Godot --path game -- --screenshot=punch
##   Godot --path game -- --screenshot=shoot
##   Godot --path game -- --screenshot=police
##   Godot --path game -- --screenshot=downtown
##   Godot --path game -- --screenshot=skyline
##   Godot --path game -- --screenshot=park
##
## Output: user://nightfall_screenshot_<scenario>.png

const WARMUP_FRAMES := 150
const PUNCH_CAPTURE_FRAMES := 9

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

	# Combat poses are short, so trigger the punch only a few frames before the
	# capture instead of letting it finish during warm-up.
	if _scenario == "punch":
		var controller := player as PlayerController
		if controller != null and controller.melee != null:
			controller.melee.try_attack()
			for frame in PUNCH_CAPTURE_FRAMES:
				await get_tree().physics_frame
			await get_tree().process_frame
	elif _scenario == "shoot":
		var controller := player as PlayerController
		if controller != null and controller.firearm != null:
			var dummy: Node3D = null
			for node in get_tree().get_nodes_in_group("melee_targets"):
				if node is TrainingDummy:
					dummy = node as Node3D
					break
			if dummy != null:
				controller.firearm.debug_aim_at(
					dummy.global_position + Vector3(0.0, 1.0, 0.0)
				)
			controller.firearm.try_fire()
			for frame in 1:
				await get_tree().physics_frame
			await get_tree().process_frame
			if dummy != null:
				# Turn the body toward the dummy for a readable gun profile while
				# the camera keeps looking down the street. The shot still traces
				# to the dummy through the debug aim point.
				var to_target := dummy.global_position - controller.global_position
				controller.visual.rotation.y = atan2(-to_target.x, -to_target.z)
			controller.set_physics_process(false)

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
		"pedestrians":
			# Same viewpoint as the traffic capture, but with five walkers
			# spread along the foreground crosswalk and the AI overlay showing
			# the sidewalk graph and their routes.
			player.global_position = Vector3(31.5, 0.2, 40.0)
			if camera_rig:
				camera_rig.rotation.y = -0.30
			var city := player.get_parent().get_node_or_null("City") as CityGenerator
			var walkers := get_tree().get_nodes_in_group("pedestrians")
			if city != null and city.sidewalk_graph != null and walkers.size() >= 5:
				var graph := city.sidewalk_graph
				var north := graph.block_node(3, 2, 3)
				var south := graph.block_node(3, 3, 0)
				var start := graph.point(north)
				var finish := graph.point(south)
				var spread := [0.15, 0.32, 0.5, 0.68, 0.85]
				var weave := [-0.35, 0.35, -0.35, 0.35, 0.0]
				for index in spread.size():
					var walker := walkers[index] as Pedestrian
					if index % 2 == 0:
						walker.debug_place(north, south)
					else:
						walker.debug_place(south, north)
					walker.global_position = Vector3(
						start.x + weave[index],
						SidewalkGraph.ROAD_Y,
						lerpf(start.z, finish.z, spread[index])
					)
			else:
				push_warning("[Screenshot] Sidewalk graph or pedestrians not found")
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
		"punch":
			# Stand in front of the training dummy facing -Z, so the extended
			# fist and the dummy's hit flash are both visible.
			player.global_position = Vector3(7.0, 0.25, 37.9)
			if camera_rig:
				camera_rig.rotation.y = 0.0
			var visual := player.get_node_or_null("Visual") as Node3D
			if visual:
				visual.rotation.y = 0.0
		"shoot":
			# Stand to the side of the range, pistol drawn and aimed, so the
			# gun profile, tracer, HUD ammo, and reticle are all readable.
			player.global_position = Vector3(5.6, 0.25, 38.2)
			if camera_rig:
				camera_rig.rotation.y = 0.0
			var visual := player.get_node_or_null("Visual") as Node3D
			if visual:
				visual.rotation.y = -0.57
			var controller := player as PlayerController
			if controller != null and controller.firearm != null:
				controller.firearm.set_armed(true)
				controller.firearm.debug_set_ammo(12, 48)
				Input.action_press("block")
			else:
				push_warning("[Screenshot] Firearm controller not found")
		"police":
			# Face a wanted response: two officers hold the street with pistols
			# drawn, one already wounded, and the HUD reads WANTED.
			player.global_position = Vector3(0.0, 0.2, 27.0)
			if camera_rig:
				camera_rig.rotation.y = 0.0
			var visual := player.get_node_or_null("Visual") as Node3D
			if visual:
				visual.rotation.y = 0.0
			var controller := player as PlayerController
			var police := player.get_parent().get_node_or_null("Police") as PoliceDirector
			if controller != null and controller.firearm != null:
				controller.firearm.set_armed(true)
				controller.firearm.debug_set_ammo(12, 48)
				controller.firearm.debug_aim_at(Vector3(0.0, 1.2, 10.0))
				Input.action_press("block")
			if police != null and police.officers.size() >= 2:
				police.clear_heat()
				police.report_crime(player.global_position, 55.0)
				for index in 2:
					var officer := police.officers[index]
					officer.global_position = player.global_position + Vector3(
						-3.2 + index * 6.4,
						0.0,
						-8.0
					)
					officer.rotation.y = PI
					officer.pursue(controller, 2)
					officer.set_physics_process(false)
				# One officer has taken a body shot: the health bar and hit
				# flash make the damage model readable in a still.
				police.officers[0].take_firearm_hit(
					FirearmController.BODY_DAMAGE,
					Vector3.FORWARD,
					police.officers[0].global_position + Vector3.UP
				)
				police.officers[0].set_physics_process(false)
				police.set_process(false)
				for officer in police.officers:
					officer.set_physics_process(false)
			else:
				push_warning("[Screenshot] Police director not found")
		"downtown":
			# Stand west of the landmark tower and look east down the avenue.
			player.global_position = Vector3(-135.0, 0.2, 27.0)
			if camera_rig:
				camera_rig.rotation.y = -PI * 0.5
				camera_rig.set("pitch", 0.08)
		"skyline":
			# Stand on the western ring road and look east down the long avenue
			# toward the downtown towers.
			player.global_position = Vector3(-300.0, 0.2, 27.0)
			if camera_rig:
				camera_rig.rotation.y = -PI * 0.5
				camera_rig.set("pitch", 0.12)
		"park":
			# Find the park closest to the centre and look across it.
			var city := player.get_parent().get_node_or_null("City") as CityGenerator
			var best := Vector3.ZERO
			var best_distance := INF
			if city != null:
				for i in CityGenerator.GRID_SIZE:
					for j in CityGenerator.GRID_SIZE:
						if city.block_kind(i, j) != "park":
							continue
						var center := city.block_center(i, j)
						var distance := Vector2(center.x, center.z).length()
						if distance < best_distance:
							best_distance = distance
							best = center
			player.global_position = best + Vector3(0.0, 0.2, 15.0)
			if camera_rig:
				camera_rig.rotation.y = 0.0
		"gamepad":
			# Stand inside the pickup prompt with the gamepad glyph set active,
			# so the capture shows the controller hint, prompt, and HUD together.
			player.global_position = Vector3(18.0, 0.2, 20.5)
			if camera_rig:
				camera_rig.rotation.y = -0.25
			InputGlyphs.set_device(InputGlyphs.GAMEPAD)
		_:
			push_warning("[Screenshot] Unknown scenario '%s'" % scenario)
