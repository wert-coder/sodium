extends Node
## Headless integration smoke test for the vertical slice.
## Run: Godot --headless --path game res://tests/smoke_test.tscn
## Exits non-zero on failure so CI can gate on it.

var failures := 0
var check_count := 0
var scene: Node = null
var player: PlayerController = null
var mission: MissionManager = null
var save_manager: Node = null


class PoliceMarkerProbe extends Node3D:
	var roadblock_mode := false


func _ready() -> void:
	# Redirect persistence before the main scene can autosave. Tests must never
	# touch a developer's real slots, and autosave stays off until tested.
	SaveManager.use_test_storage()
	await _run()
	if failures == 0:
		print("[SMOKE] %d checks passed." % check_count)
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
	var hud := scene.get_node_or_null("HUD") as HUD

	_check(player != null, "player exists")
	_check(mission != null, "mission exists")
	_check(save_manager != null, "save manager autoload exists")
	_check(hud != null, "HUD exists")
	if player == null or mission == null or save_manager == null:
		return

	_check(GameState.money == 250, "starting money is $250")
	_check(GameState.STARTING_MONEY == 250, "starting money constant resolves")
	_check(mission.state == "pickup", "mission starts at pickup")
	_check(mission.definition != null, "mission definition loads")
	if mission.definition != null:
		_check(mission.definition.id == "first_job", "First Job is a data-driven definition")
		_check(mission.definition.step_count() == 2, "First Job has two data steps")
	_check(hud != null and hud.objective_label.text.contains("First Job"), "HUD uses the definition title")
	_check(
		MissionDefinition.validate({}).size() >= 2,
		"invalid mission definitions are rejected"
	)
	_check(
		MissionDefinition.validate({
			"id": "broken",
			"title": "Broken",
			"steps": [{"id": "only", "objective": "x", "prompt": "y", "position": [0.0, 0.0]}],
		}).size() > 0,
		"bad step data is rejected"
	)
	_check(
		MissionDefinition.validate({
			"id": "broken_failure",
			"title": "Broken Failure",
			"steps": [{
				"id": "only",
				"objective": "x",
				"prompt": "y",
				"position": [0.0, 0.0, 0.0],
				"time_limit": -1.0,
				"vehicle_required": "yes",
			}],
		}).size() >= 2,
		"invalid failure fields are rejected"
	)

	_check_player_rig()
	# Capture the opening street before any test moves the player or the
	# streamed crowd follows them.
	var spawn_crowd := 0
	for node in get_tree().get_nodes_in_group("pedestrians"):
		if (node as Node3D).global_position.distance_to(PlayerController.SPAWN_POSITION) <= 55.0:
			spawn_crowd += 1
	_check(spawn_crowd >= 8, "pedestrians start in view of the spawn")
	if hud != null:
		await _check_map(hud, mission, scene)
		await _check_input(hud, scene)
	await _check_streaming(scene)
	await _check_melee_smoke(scene)
	await _check_firearm_smoke(scene)
	await _check_police_smoke(scene)

	# Mission: pick up.
	player.global_position = mission.current_target_position() + Vector3(0, 0.2, 0)
	await _wait_frames(2)
	_interact(mission)
	_check(mission.state == "deliver", "pickup advances mission to deliver")
	var active_marker := mission.get_active_marker()
	_check(
		not active_marker.is_empty()
		and (active_marker["position"] as Vector3).distance_to(mission.current_target_position()) < 0.01,
		"map markers follow the mission state"
	)

	# Mission: deliver.
	player.global_position = mission.current_target_position() + Vector3(0, 0.2, 0)
	await _wait_frames(2)
	_interact(mission)
	_check(mission.state == "done", "delivery completes the mission")
	_check(GameState.money == 750, "delivery pays exactly $500")

	# Save, mutate, load.
	var saved: bool = save_manager.save_game(1)
	_check(saved, "save writes slot 1")
	_check(
		FileAccess.file_exists(save_manager.get_slot_path(1)),
		"slot 1 file exists after save"
	)
	var slot_one := save_manager.get_slot_metadata(1) as Dictionary
	_check(bool(slot_one.get("exists", false)), "slot 1 reports as existing")
	_check(int(slot_one.get("money", -1)) == 750, "slot metadata includes cash")
	_check(str(slot_one.get("mission_title", "")) == "First Job", "slot metadata includes mission title")
	_check(str(slot_one.get("mission_state", "")) == "done", "slot metadata includes mission state")
	_check(int(slot_one.get("saved_at_unix", 0)) > 0, "slot metadata includes a timestamp")
	GameState.set_money(0)
	mission.load_save_data({"state": "pickup"})
	player.global_position = Vector3.ZERO
	save_manager.load_game()
	await _wait_frames(2)
	_check(GameState.money == 750, "load restores cash")
	_check(mission.state == "done", "load restores mission state")
	_check(player.global_position.distance_to(mission.get_step_position("deliver")) < 3.0, "load restores player position")

	# Vehicle enter/exit.
	var cars := get_tree().get_nodes_in_group("cars")
	_check(not cars.is_empty(), "drivable cars exist")
	if not cars.is_empty():
		var car := cars[0] as Vehicle
		player.enter_vehicle(car)
		await _wait_frames(3)
		_check(player.in_vehicle, "player enters a vehicle")
		_check(car.driver, "vehicle receives the driver")
		_check(not player.get_node("Visual").visible, "player visual hides while driving")
		var speed_before := car.speed
		Input.action_press("accelerate", 1.0)
		await _wait_physics(20)
		Input.action_release("accelerate")
		_check(car.speed > speed_before + 1.0, "accelerate action drives the car")
		player.exit_vehicle()
		await _wait_frames(2)
		_check(not player.in_vehicle, "player exits the vehicle")
		_check(not car.driver, "vehicle clears the driver")
		_check(player.get_node("Visual").visible, "player visual returns on exit")

	# Saving while driving should not trap the player on load.
	if not cars.is_empty():
		var saved_car := cars[0] as Vehicle
		player.enter_vehicle(saved_car)
		await _wait_frames(2)
		var driving_save := player.get_save_data()
		var driving_position: Array = driving_save["position"]
		var expected_stand := Vector3(
			driving_position[0], driving_position[1], driving_position[2]
		)
		save_manager.save_game()
		save_manager.load_game()
		await _wait_physics(30)
		_check(not player.in_vehicle, "loading a driving save restores on foot")
		_check(
			not player.is_vehicle_transition_active(),
			"loading a driving save cancels the door glide"
		)
		_check(
			player.get_node("Visual").visible,
			"loading a driving save restores the body"
		)
		_check(
			player.global_position.distance_to(expected_stand) < 0.5,
			"loading a driving save keeps the saved stand point"
		)
		if is_instance_valid(saved_car):
			_check(
				player.global_position.distance_to(saved_car.global_position) > 1.5,
				"loading a driving save stands the player clear of the car"
			)

	# Saving while seated should store the stand point, not the seat.
	var bench_stand := player.global_position
	var bench_seat := bench_stand + Vector3(0.45, 0.0, 0.0)
	_check(
		player.sit_at(bench_seat, 0.0, bench_stand),
		"the player can sit on a bench"
	)
	var seated_save := player.get_save_data()
	var seated_position: Array = seated_save["position"]
	_check(
		Vector3(
			seated_position[0], seated_position[1], seated_position[2]
		).distance_to(bench_stand) < 0.05,
		"a seated save records the stand point, not the seat"
	)
	player.global_position = bench_seat
	player.load_save_data(seated_save)
	await _wait_frames(2)
	_check(not player.is_seated(), "loading a seated save stands the player up")
	_check(
		player.global_position.distance_to(bench_stand) < 0.3,
		"loading a seated save restores the stand point"
	)

	# Traffic must be solid and must brake for what is in front of it.
	var traffic := get_tree().get_nodes_in_group("traffic")
	_check(not traffic.is_empty(), "ambient traffic exists")
	if not traffic.is_empty():
		var ambient := traffic[0] as TrafficCar
		_check(ambient.collision_layer == 8, "traffic occupies the traffic layer")
		_check((ambient.collision_mask & 2) != 0, "traffic collides with the player")
		_check((ambient.collision_mask & 4) != 0, "traffic collides with drivable cars")
		_check((ambient.collision_mask & 8) != 0, "traffic collides with traffic")
		_check((player.collision_mask & 8) != 0, "player collides with traffic")
		_check(ambient.get_node_or_null("ForwardSensor") != null, "traffic has a forward sensor")
		var sensor := ambient.get_node_or_null("ForwardSensor") as RayCast3D
		_check(sensor != null and (sensor.collision_mask & 2) == 0, "traffic sensor ignores the player on foot")
		_check(not ambient.road_centers.is_empty(), "traffic knows the road graph")
		_check(ambient.director != null, "traffic has an intersection director")
		_check_director()
		_check_signal_visuals(scene)
		await _check_traffic_braking()
		await _check_traffic_detour()
		await _check_signal_stop()
		await _check_player_impact()
		await _check_stopped_car_harmless()
		await _check_traffic_pedestrian_awareness()
		await _check_traffic_pedestrian_impact()

		# With mutual collision, cross traffic must still make progress.
		var start_positions: Array[Vector3] = []
		for node in traffic:
			start_positions.append((node as Node3D).global_position)
		await _wait_physics(120)
		var moving := 0
		for index in traffic.size():
			if (traffic[index] as Node3D).global_position.distance_to(start_positions[index]) > 1.0:
				moving += 1
		_check(moving >= 3, "traffic keeps moving with mutual collision")

	_check_sidewalk_graph(scene)
	await _check_pedestrians(scene)
	await _check_crowd_ai()
	await _check_crowd_lod(scene)
	_check_world_targets()
	await _check_world_reactions()

	# Curbs and sidewalks must be physical, with a step the player can climb.
	var sidewalks := get_tree().get_nodes_in_group("sidewalks")
	_check(not sidewalks.is_empty(), "sidewalks are physics bodies")
	if not sidewalks.is_empty():
		var sidewalk := sidewalks[0] as StaticBody3D
		_check(sidewalk != null, "sidewalk uses StaticBody3D")
		var has_collision := false
		if sidewalk != null:
			for child in sidewalk.get_children():
				if child is CollisionShape3D:
					has_collision = true
		_check(has_collision, "sidewalk has a collision shape")
		_check(PlayerController.STEP_HEIGHT >= 0.12, "player step height clears the curb")
	await _check_curb_step()

	# Audio foundation: buses, live volume changes, persistence, pause menu.
	var audio := get_node_or_null("/root/AudioManager")
	_check(audio != null, "audio manager autoload exists")
	if audio != null:
		for bus_name in AudioManager.BUS_NAMES:
			_check(AudioServer.get_bus_index(bus_name) >= 0, "audio bus '%s' exists" % bus_name)
		_check_audio_settings()

	# Camera settings: sensitivity, invert Y, FOV, persistence, and live apply.
	var camera_settings := get_node_or_null("/root/CameraSettings")
	_check(camera_settings != null, "camera settings autoload exists")
	if camera_settings != null:
		_check_camera_settings()

	var pause_menu := scene.get_node_or_null("PauseMenu") as PauseMenu
	_check(pause_menu != null, "pause menu exists")
	if pause_menu != null:
		_check_pause_menu(pause_menu)

	var safehouse := scene.get_node_or_null("Safehouse") as Safehouse
	_check(safehouse != null, "safehouse exists in the city")
	if safehouse != null:
		_check(safehouse.collision_mask == 2, "safehouse detects the player layer")
	await _check_save_v2(mission, safehouse)

	var ammo_shop := scene.get_node_or_null("AmmoShop") as ServicePoint
	var garage := scene.get_node_or_null("Garage") as ServicePoint
	var service_driveway := scene.get_node_or_null("ServiceDriveway") as ServiceDriveway
	var car_lot := scene.get_node_or_null("CarLot") as ServicePoint
	var vehicle_garage := scene.get_node_or_null("VehicleGarage") as VehicleGarage
	var delivery_job := scene.get_node_or_null("CourierBoard") as DeliveryJob
	var theft_job := scene.get_node_or_null("ChopShop") as TheftJob
	var intimidation_job := scene.get_node_or_null("ShakedownBoard") as IntimidationJob
	_check(ammo_shop != null, "ammo shop exists in the city")
	_check(garage != null, "garage exists in the city")
	_check(service_driveway != null, "service driveway exists in the city")
	_check(car_lot != null, "used-car lot exists in the city")
	_check(vehicle_garage != null, "vehicle garage manager exists in the city")
	_check(delivery_job != null, "courier board exists in the city")
	_check(theft_job != null, "chop shop exists in the city")
	_check(intimidation_job != null, "shakedown board exists in the city")
	await _check_economy_wiring(
		ammo_shop,
		garage,
		car_lot,
		vehicle_garage,
		delivery_job,
		theft_job,
		intimidation_job,
		hud
	)

	# Sound prototypes and their integrations.
	var sfx := get_node_or_null("/root/Sfx")
	_check(sfx != null, "sound player autoload exists")
	if sfx != null:
		_check_sound_library()
	await _check_footsteps()
	await _check_second_mission(mission)
	await _check_mission_failures(mission)
	await _check_checkpoint_save(mission)
	await _check_mission_death(mission)
	await _check_gamepad_mission()

	# Cleanup so the test does not leave progress behind.
	_clean_save()
	Sfx.stop_all()
	# Let the audio thread release stopped playbacks before quitting; frame-only
	# waits can be too short in headless runs and leave a WAV playback alive.
	await get_tree().create_timer(0.25).timeout
	await _wait_frames(2)


func _check_traffic_braking() -> void:
	var probe := TrafficCar.new()
	probe.setup(Vector3.RIGHT, Vector3(0, 0.05, 300), 10.0, Color.WHITE)
	add_child(probe)

	var wall := StaticBody3D.new()
	wall.position = Vector3(6, 1.5, 300)
	wall.collision_layer = 1
	wall.collision_mask = 0
	var wall_collision := CollisionShape3D.new()
	var wall_shape := BoxShape3D.new()
	wall_shape.size = Vector3(1.0, 3.0, 4.0)
	wall_collision.shape = wall_shape
	wall.add_child(wall_collision)
	add_child(wall)

	await _wait_physics(90)
	_check(probe.speed < 2.0, "traffic brakes for an obstacle ahead")
	probe.queue_free()
	wall.queue_free()
	await _wait_physics(2)


## A stopped car-sized obstruction mid-block must trigger a lane shift and be
## passed. The lane sits far outside the city so ambient traffic cannot change
## the result, and no director is attached so no signal phase is involved.
func _check_traffic_detour() -> void:
	var probe := TrafficCar.new()
	probe.road_centers = [900.0, 954.0, 1008.0]
	probe.setup(Vector3.RIGHT, Vector3(846, 0.05, 903), 10.0, Color.WHITE, 2000.0)
	add_child(probe)

	var blocker := StaticBody3D.new()
	blocker.position = Vector3(860, 0.6, 903)
	blocker.collision_layer = 1
	blocker.collision_mask = 0
	var blocker_collision := CollisionShape3D.new()
	var blocker_shape := BoxShape3D.new()
	blocker_shape.size = Vector3(4.3, 1.2, 1.8)
	blocker_collision.shape = blocker_shape
	blocker.add_child(blocker_collision)
	add_child(blocker)

	var passed := false
	var min_z := INF
	for step in 300:
		await _wait_physics(1)
		min_z = minf(min_z, probe.global_position.z)
		if probe.global_position.x > 866.0:
			passed = true
			break

	_check(probe.detours_taken >= 1, "traffic detours around a stopped obstruction")
	_check(passed, "traffic clears the obstruction instead of waiting")
	_check(probe.stuck_recoveries == 0, "a clear approach detours without reversing")
	_check(min_z < 902.0, "the detour shifts the car toward the centre line")
	_check(min_z > 898.5, "the detour does not cross into the oncoming lane")

	probe.queue_free()
	blocker.queue_free()
	await _wait_physics(2)


func _check_director() -> void:
	var director := TrafficDirector.new()
	add_child(director)
	var first := Node3D.new()
	var second := Node3D.new()
	add_child(first)
	add_child(second)
	var key := Vector2i(1, 2)
	_check(director.request(key, first), "intersection grant is first come first served")
	_check(not director.request(key, second), "intersection denies a second car")
	director.release(key, first)
	_check(director.request(key, second), "intersection releases for the next car")
	director.release(key, second)
	_check(director.reserved_count() == 0, "released reservations are cleared")

	var signal_key := Vector2i.ZERO
	_check(
		director.light_state_at(signal_key, Vector3.FORWARD, 0.0) == TrafficDirector.LIGHT_GREEN,
		"north-south starts green"
	)
	_check(
		director.light_state_at(signal_key, Vector3.RIGHT, 0.0) == TrafficDirector.LIGHT_RED,
		"east-west starts red"
	)
	_check(
		director.light_state_at(signal_key, Vector3.FORWARD, 9.5) == TrafficDirector.LIGHT_YELLOW,
		"north-south turns yellow"
	)
	_check(
		director.light_state_at(signal_key, Vector3.FORWARD, 11.5) == TrafficDirector.LIGHT_RED,
		"north-south holds through the all-red"
	)
	_check(
		director.light_state_at(signal_key, Vector3.RIGHT, 12.5) == TrafficDirector.LIGHT_GREEN,
		"east-west gets its green"
	)
	_check(
		director.light_state_at(signal_key, Vector3.RIGHT, 21.5) == TrafficDirector.LIGHT_YELLOW,
		"east-west turns yellow"
	)
	_check(
		director.light_state_at(signal_key, Vector3.FORWARD, 24.5) == TrafficDirector.LIGHT_GREEN,
		"the signal cycle repeats"
	)
	_check(
		director.light_state_at(Vector2i(1, 2), Vector3.RIGHT, 0.0)
			!= director.light_state_at(signal_key, Vector3.RIGHT, 0.0),
		"intersections are phase-offset"
	)

	var probe := TrafficCar.new()
	_check(
		probe._must_stop_for_signal(20.0, TrafficDirector.LIGHT_RED),
		"traffic stops well before a red light"
	)
	_check(
		not probe._must_stop_for_signal(6.0, TrafficDirector.LIGHT_RED),
		"traffic clears a red once inside the box"
	)
	_check(
		probe._must_stop_for_signal(16.0, TrafficDirector.LIGHT_YELLOW),
		"traffic stops for yellow when it has room"
	)
	_check(
		not probe._must_stop_for_signal(11.0, TrafficDirector.LIGHT_YELLOW),
		"traffic commits to yellow at the line"
	)
	probe.free()

	director.queue_free()
	first.queue_free()
	second.queue_free()


func _check_signal_visuals(scene_ref: Node) -> void:
	var signals := scene_ref.get_node_or_null("City/TrafficSignals") as TrafficSignals
	_check(signals != null, "intersections have signal masts")
	if signals != null:
		_check(signals.intersection_count() > 1, "signal masts exist at more than one corner")
		_check(
			signals.lamp_count() == signals.intersection_count() * 4,
			"signal lamps are batched four per intersection"
		)
	var traffic_debug := scene_ref.get_node_or_null("City/TrafficDebug") as TrafficDebug
	_check(traffic_debug != null, "traffic debug overlay exists")
	if traffic_debug != null:
		traffic_debug.set_enabled(true)
		_check(traffic_debug.is_enabled(), "the traffic debug overlay turns on")
		traffic_debug.set_enabled(false)
		_check(not traffic_debug.is_enabled(), "the traffic debug overlay turns off")


func _check_signal_stop() -> void:
	var director := TrafficDirector.new()
	add_child(director)
	director.elapsed = 12.0  # east-west green, north-south red

	# A fake road at x = 138 keeps the probe outside city geometry and away
	# from ambient traffic while still inside the 140 m wrap bounds.
	var probe := TrafficCar.new()
	probe.director = director
	probe.road_centers = [138.0]
	probe.setup(Vector3.BACK, Vector3(135, 0.05, 100), 10.0, Color.WHITE)
	add_child(probe)

	await _wait_physics(300)
	_check(probe.signal_stops >= 1, "traffic records a signal stop")
	_check(probe.speed < 0.5, "traffic waits at a red light")
	_check(probe.global_position.z < 127.5, "traffic stops before the stop line")
	_check(
		probe.current_signal_state == TrafficDirector.LIGHT_RED,
		"traffic sees the red phase"
	)

	director.elapsed = 0.0
	await _wait_physics(90)
	_check(probe.global_position.z > 130.0, "traffic proceeds on green")
	_check(probe.signal_stops == 1, "a green does not count as a new stop")

	probe.queue_free()
	director.queue_free()
	await _wait_physics(2)


func _check_player_impact() -> void:
	# A traffic car aimed at a stationary player must hit and knock them back.
	# The forward sensor excludes the player layer, so the car cannot pre-brake.
	var probe := TrafficCar.new()
	probe.setup(Vector3.RIGHT, Vector3(0, 0.05, 320), 12.0, Color.WHITE)
	add_child(probe)

	var victim := preload("res://scenes/player/player.tscn").instantiate() as PlayerController
	victim.position = Vector3(10, 0.2, 320)
	add_child(victim)
	await _wait_physics(10)

	var start := victim.global_position
	await _wait_physics(100)
	_check(victim.health < PlayerController.MAX_HEALTH, "traffic hits the player instead of braking")
	_check(victim.global_position.distance_to(start) > 0.5, "traffic impact knocks the player back")

	probe.queue_free()
	victim.queue_free()
	await _wait_physics(2)


## The impact probes run beyond the streamed city, so give them a flat patch
## of world collision instead of letting gravity pull them off the test line.
func _add_traffic_test_ground() -> StaticBody3D:
	var ground := StaticBody3D.new()
	ground.position = Vector3(10.0, -0.15, 360.0)
	ground.collision_layer = 1
	ground.collision_mask = 0
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(60.0, 0.2, 100.0)
	collision.shape = shape
	ground.add_child(collision)
	add_child(ground)
	return ground


## A car that is already stopped must never hurt a player who walks into it.
## The old impact path treated every contact as a 6 m/s hit, even at rest.
func _check_stopped_car_harmless() -> void:
	var ground := _add_traffic_test_ground()
	var probe := TrafficCar.new()
	probe.setup(Vector3.RIGHT, Vector3(0, 0.05, 340), 0.0, Color.WHITE)
	add_child(probe)

	var victim := preload("res://scenes/player/player.tscn").instantiate() as PlayerController
	victim.position = Vector3(2.55, 0.2, 340)
	add_child(victim)
	await _wait_physics(6)
	var health_before := victim.health
	var start := victim.global_position
	await _wait_physics(90)
	_check(victim.health == health_before, "a stopped traffic car cannot hurt the player")
	_check(
		victim.global_position.distance_to(start) < 3.0,
		"a stopped car only nudges the player aside"
	)

	probe.queue_free()
	victim.queue_free()
	ground.queue_free()
	await _wait_physics(2)


## Aware traffic brakes for a walker it can stop for instead of driving through.
func _check_traffic_pedestrian_awareness() -> void:
	var ground := _add_traffic_test_ground()
	var probe := TrafficCar.new()
	probe.setup(Vector3.RIGHT, Vector3(0, 0.05, 360), 10.0, Color.WHITE)
	add_child(probe)

	var walker := Pedestrian.new()
	add_child(walker)
	walker.global_position = Vector3(12.0, 0.2, 360)
	walker.set_physics_process(false)
	await _wait_physics(150)
	_check(probe.speed < 2.0, "traffic brakes for a walker in its lane")
	_check(probe.pedestrians_hit == 0, "traffic avoids a walker it saw in time")
	_check(walker.health == Pedestrian.MAX_HEALTH, "an avoided walker takes no damage")

	probe.queue_free()
	walker.queue_free()
	ground.queue_free()
	await _wait_physics(2)


## When there is no room to stop, the bumper must still knock the walker down.
func _check_traffic_pedestrian_impact() -> void:
	var ground := _add_traffic_test_ground()
	var probe := TrafficCar.new()
	probe.setup(Vector3.RIGHT, Vector3(0, 0.05, 380), 14.0, Color.WHITE)
	add_child(probe)

	var walker := Pedestrian.new()
	add_child(walker)
	walker.global_position = Vector3(4.2, 0.2, 380)
	walker.set_physics_process(false)
	var health_before := walker.health
	await _wait_physics(12)
	_check(probe.pedestrians_hit >= 1, "a fast car hits a walker it cannot avoid")
	_check(walker.health < health_before, "a car impact injures a pedestrian")
	_check(
		walker.state == Pedestrian.State.DOWN or walker.state == Pedestrian.State.DEFEATED,
		"a car impact knocks the pedestrian down"
	)
	_check(probe.speed < 10.0, "hitting a pedestrian scrubs the car's speed")

	probe.queue_free()
	walker.queue_free()
	ground.queue_free()
	await _wait_physics(2)


func _check_sidewalk_graph(scene_ref: Node) -> void:
	var city := scene_ref.get_node_or_null("City") as CityGenerator
	_check(city != null and city.sidewalk_graph != null, "city builds a sidewalk graph")
	if city == null or city.sidewalk_graph == null:
		return
	var graph := city.sidewalk_graph
	var expected_nodes := CityGenerator.GRID_SIZE * CityGenerator.GRID_SIZE * 4
	var expected_crossings := 4 * (CityGenerator.GRID_SIZE - 1) * (CityGenerator.GRID_SIZE - 1)
	_check(graph.node_count() == expected_nodes, "the sidewalk graph has four corners per block")
	_check(
		graph.edge_count == expected_nodes + expected_crossings,
		"sidewalk rings and crosswalks are connected"
	)
	_check(
		graph.crossing_edges.size() == expected_crossings,
		"crossings exist only at painted crosswalks"
	)
	_check(graph.is_connected_graph(), "every sidewalk node is reachable")
	_check(not city.building_bounds.is_empty(), "city records building footprints")

	var on_sidewalk := true
	var clear_of_buildings := true
	for node in graph.points:
		if not is_equal_approx(graph.sidewalk_height(node), SidewalkGraph.SIDEWALK_Y):
			on_sidewalk = false
		for bounds in city.building_bounds:
			if (node.x >= bounds.position.x - 0.3
				and node.x <= bounds.position.x + bounds.size.x + 0.3
				and node.z >= bounds.position.z - 0.3
				and node.z <= bounds.position.z + bounds.size.z + 0.3):
				clear_of_buildings = false
	_check(on_sidewalk, "sidewalk nodes sit on the raised slabs")
	_check(clear_of_buildings, "sidewalk nodes stay clear of buildings")

	var from := graph.block_node(0, 0, 0)
	var to := graph.block_node(CityGenerator.GRID_SIZE - 1, CityGenerator.GRID_SIZE - 1, 2)
	var route := graph.find_path(from, to)
	_check(
		route.size() >= 2 and route[0] == from and route.back() == to,
		"pedestrian paths connect distant blocks"
	)
	var linked := true
	var uses_crossing := false
	for index in range(1, route.size()):
		if not graph.astar.are_points_connected(route[index - 1], route[index]):
			linked = false
		if graph.is_crossing(route[index - 1], route[index]):
			uses_crossing = true
	_check(linked, "every step in a pedestrian path is a graph edge")
	_check(uses_crossing, "routes between blocks use crosswalks")

	var crossings := graph.crossing_edges.keys()
	if crossings.is_empty():
		_check(false, "crossing edges are directly walkable")
	else:
		var pair: Vector2i = crossings[0]
		var direct := graph.find_path(pair.x, pair.y)
		_check(
			direct.size() == 2 and direct[0] == pair.x and direct[1] == pair.y,
			"crossing edges are directly walkable"
		)

	var second := SidewalkGraph.new()
	second.build(
		city.road_centers,
		CityGenerator.GRID_SIZE,
		CityGenerator.BLOCK_SIZE,
		CityGenerator.PITCH
	)
	var same_points := second.node_count() == graph.node_count()
	if same_points:
		for id in graph.node_count():
			if graph.points[id] != second.points[id]:
				same_points = false
				break
	_check(same_points, "the sidewalk graph is deterministic")
	_check(second.find_path(from, to) == route, "sidewalk pathfinding is deterministic")


func _check_pedestrians(scene_ref: Node) -> void:
	var city := scene_ref.get_node_or_null("City") as CityGenerator
	var pedestrians := get_tree().get_nodes_in_group("pedestrians")
	_check(
		pedestrians.size() >= int(CityGenerator.PEDESTRIAN_COUNT * 0.9),
		"a crowd of pedestrians is active"
	)
	var near_player := 0
	for pedestrian in pedestrians:
		if (pedestrian as Node3D).global_position.distance_to(player.global_position) \
			<= CityGenerator.PEDESTRIAN_SIM_RADIUS + 15.0:
			near_player += 1
	_check(near_player >= 24, "the local crowd streams around the player")
	if city == null or city.sidewalk_graph == null or pedestrians.is_empty():
		return
	var stats := city.crowd_stats()
	_check(
		int(stats["active"]) >= 24 and int(stats["active"]) < pedestrians.size(),
		"only the local working set of pedestrians simulates"
	)

	var first := pedestrians[0] as Pedestrian
	_check(first != null and first.graph == city.sidewalk_graph, "pedestrians share the sidewalk graph")
	if first != null:
		_check(
			(first.collision_mask & 4) != 0 and (first.collision_mask & 8) != 0,
			"parked and moving cars are solid to pedestrians"
		)

	var routed := true
	for node in pedestrians:
		var pedestrian := node as Pedestrian
		if pedestrian == null:
			routed = false
			break
		# Cart vendors hold a permanent post instead of walking a route, an
		# ambient scene can post a mugging victim or driver for a few seconds,
		# and a walker that already reached an idle spot has spent its path.
		if pedestrian.is_street_vendor() or pedestrian.is_on_post():
			continue
		if pedestrian.state != Pedestrian.State.WALK:
			continue
		if pedestrian.graph == null or pedestrian.path.size() < 2:
			routed = false
			break
	_check(routed, "every walking pedestrian has a graph route")

	var starts: Array[Vector3] = []
	for node in pedestrians:
		starts.append((node as Node3D).global_position)

	await _wait_physics(240)

	var moved := 0
	var outside := false
	var inside := false
	var intruder := ""
	var rigged := true
	var max_leg_swing := 0.0
	for index in pedestrians.size():
		var pedestrian := pedestrians[index] as Pedestrian
		var position := pedestrian.global_position
		if (pedestrian.get_node_or_null("Visual/LegPivotL/KneeL") == null
			or pedestrian.get_node_or_null("Visual/LegPivotR/KneeR") == null
			or pedestrian.get_node_or_null("Visual/ArmPivotL") == null
			or pedestrian.get_node_or_null("Visual/HeadPivot") == null):
			rigged = false
		var swing_leg := pedestrian.get_node_or_null("Visual/LegPivotL") as Node3D
		if swing_leg != null:
			max_leg_swing = maxf(max_leg_swing, absf(swing_leg.rotation.x))
		if absf(position.x) > CityGenerator.CITY_EXTENT + 2.0 \
			or absf(position.z) > CityGenerator.CITY_EXTENT + 2.0:
			outside = true
		var cell_loaded := city.streamer == null or city.streamer.is_loaded(
			city.cell_coord_at(position)
		)
		if cell_loaded and city.is_inside_building(position, 0.2):
			inside = true
			if intruder == "":
				intruder = "%s at %s state %d start %s" % [
					pedestrian.name, position, pedestrian.state, starts[index]
				]
		if position.distance_to(starts[index]) > 0.5:
			moved += 1
	if inside:
		print("[SMOKE] building intruder: %s" % intruder)
	_check(moved >= 8, "pedestrians walk between nodes")
	_check(not outside, "pedestrians stay inside the city")
	_check(not inside, "pedestrians never enter a building")
	_check(rigged, "every pedestrian has an articulated rig")
	_check(max_leg_swing > 0.05, "pedestrian walk cycles animate")

	# Idle variation: force a short route and a guaranteed pause at its end.
	var idle_ped := pedestrians[0] as Pedestrian
	var old_chance := idle_ped.idle_chance
	var old_speed := idle_ped.walk_speed
	idle_ped.idle_chance = 1.0
	idle_ped.walk_speed = 20.0
	idle_ped.debug_place(
		city.sidewalk_graph.block_node(2, 2, 0),
		city.sidewalk_graph.block_node(2, 2, 1)
	)
	await _wait_physics(130)
	_check(idle_ped.is_idle(), "pedestrians idle at graph nodes")
	idle_ped.idle_chance = old_chance

	# A car parked across the sidewalk must be solid, not decorative.
	var start_node := city.sidewalk_graph.block_node(1, 1, 0)
	idle_ped.debug_place(start_node, city.sidewalk_graph.block_node(1, 1, 1))
	await _wait_physics(10)
	var blocker := preload("res://scenes/vehicles/car.tscn").instantiate() as Car
	add_child(blocker)
	blocker.global_position = city.sidewalk_graph.point(start_node) + Vector3(10.0, 0.2, 0.0)
	blocker.rotation.y = 0.0
	await _wait_physics(2)

	var penetrated := false
	for frame in 150:
		await get_tree().physics_frame
		if not is_instance_valid(blocker) or not is_instance_valid(idle_ped):
			break
		var local := blocker.to_local(idle_ped.global_position)
		if absf(local.x) < 1.15 and absf(local.z) < 2.35:
			penetrated = true
			break
	_check(not penetrated, "pedestrians do not walk through a parked car")
	idle_ped.walk_speed = old_speed
	if is_instance_valid(blocker):
		blocker.queue_free()
	await _wait_physics(2)

	var push := Pedestrian.obstacle_push(
		Vector3.ZERO,
		Vector3.RIGHT,
		Vector3(1, 0, 0),
		2.2,
		1.6
	)
	_check(push.length() > 0.1 and absf(push.z) > 0.1, "pedestrians steer around an obstacle ahead")
	_check(
		Pedestrian.obstacle_push(Vector3.ZERO, Vector3.RIGHT, Vector3(20, 0, 0), 2.2, 1.6)
			== Vector3.ZERO,
		"pedestrians ignore distant obstacles"
	)

	# An unloaded cell has no building collision, so a walker can drift into a
	# footprint. Loading the cell must put it back on the graph before the
	# geometry is visible.
	var rescued := pedestrians[2] as Pedestrian
	if rescued != null and not city.building_bounds.is_empty():
		var bounds: AABB = city.building_bounds[0]
		rescued.global_position = bounds.position + Vector3(
			bounds.size.x * 0.5, 0.12, bounds.size.z * 0.5
		)
		_check(
			city.is_inside_building(rescued.global_position, 0.2),
			"walker starts inside a building footprint"
		)
		city._on_cell_loaded(city.cell_coord_at(rescued.global_position))
		_check(
			not city.is_inside_building(rescued.global_position, 0.2),
			"a loaded cell rescues walkers from buildings"
		)
		_check(
			rescued.state == Pedestrian.State.WALK,
			"a rescued walker returns to its route"
		)


## Crowd reaction probe: a nearby threat sends a walker running, an aimed
## pistol scares them before the trigger is pulled, and distant panic calls are
## ignored.
func _check_crowd_ai() -> void:
	var pedestrians := get_tree().get_nodes_in_group("pedestrians")
	if pedestrians.size() < 2:
		_check(false, "crowd reaction probe has enough pedestrians")
		return
	var subject := pedestrians[0] as Pedestrian
	var graph := subject.graph
	if graph == null:
		_check(false, "crowd reaction probe has a sidewalk graph")
		return
	var spot := graph.point(graph.nearest_node(subject.global_position))
	subject.debug_reset_at(spot)
	subject.set_physics_process(false)
	_check(
		not subject.panic_near(spot + Vector3(500.0, 0.0, 0.0), 5.0),
		"panic ignores distant pedestrians"
	)
	_check(
		subject.panic_near(spot + Vector3(1.0, 0.0, 0.0), 5.0),
		"a nearby threat panics a pedestrian"
	)
	_check(subject.state == Pedestrian.State.FLEE, "panicked pedestrians enter the flee state")
	subject.set_physics_process(true)
	await _wait_physics(10)
	_check(
		Vector2(subject.velocity.x, subject.velocity.z).length() > 0.5,
		"panicked pedestrians sprint away"
	)
	subject.set_physics_process(false)
	subject.debug_reset_at(spot)

	var watcher := pedestrians[1] as Pedestrian
	var watcher_spot := graph.point(graph.nearest_node(watcher.global_position))
	watcher.debug_reset_at(watcher_spot)
	watcher.set_physics_process(true)
	player.teleport_to(watcher_spot + Vector3(0.0, 0.2, 0.0))
	await _wait_physics(2)
	player.firearm.set_armed(true)
	player.firearm.debug_set_ammo(12, 48)
	Input.action_press("block")
	await _wait_physics(40)
	_check(
		watcher.state == Pedestrian.State.FLEE,
		"pedestrians panic when a pistol is aimed at them"
	)
	Input.action_release("block")
	player.firearm.set_armed(false)
	watcher.debug_reset_at(watcher_spot)
	player.teleport_to(PlayerController.SPAWN_POSITION)
	await _wait_physics(3)


## The crowd pool keeps a bounded number of walkers alive and recycles hidden
## ones across the map, so a long move refills the local street instead of
## leaving the player in an empty district.
func _check_crowd_lod(scene_ref: Node) -> void:
	var city := scene_ref.get_node_or_null("City") as CityGenerator
	if city == null or city.pedestrians.is_empty():
		_check(false, "crowd LOD probe has a city")
		return
	var stats := city.crowd_stats()
	_check(
		int(stats["active"]) < int(stats["total"]),
		"distant pedestrians sleep outside the simulation ring"
	)
	var hidden_dormant := false
	for pedestrian in city.pedestrians:
		if not pedestrian.is_population_active() and not pedestrian.is_population_visible():
			hidden_dormant = true
			break
	_check(hidden_dormant, "hidden pedestrians skip simulation and drawing")

	var relocations_before := int(stats["relocations"])
	var home := player.global_position
	player.teleport_to(Vector3(500.0, 0.2, 500.0))
	await _wait_physics(90)
	var far_stats := city.crowd_stats()
	_check(
		int(far_stats["relocations"]) > relocations_before,
		"hidden pedestrians recycle toward a distant player"
	)
	_check(
		int(far_stats["active"]) >= 12,
		"the local crowd refills after a long move"
	)
	player.teleport_to(home)
	await _wait_physics(90)


## Contract-level smoke check: every walker on the street is a melee target,
## not just the training dummy.
func _check_world_targets() -> void:
	var pedestrians := get_tree().get_nodes_in_group("pedestrians")
	_check(not pedestrians.is_empty(), "world target check has pedestrians")
	var all_targets := true
	var all_contract := true
	for node in pedestrians:
		if not node.is_in_group("melee_targets"):
			all_targets = false
		for method in [
			"take_melee_hit", "melee_health", "melee_max_health",
			"melee_display_name", "melee_target_radius", "is_grabbable",
			"begin_grab", "release_from_grab",
		]:
			if not node.has_method(method):
				all_contract = false
	_check(all_targets, "every pedestrian is in the melee target group")
	_check(all_contract, "every pedestrian implements the melee target contract")


## Smoke-level carjacking integration. The exhaustive theft, ejection, and
## re-entry checks live in `melee_test.tscn`.
func _check_world_reactions() -> void:
	var traffic := get_tree().get_nodes_in_group("traffic")
	_check(not traffic.is_empty(), "world reaction check has ambient traffic")
	if traffic.is_empty():
		return
	var car := traffic[0] as TrafficCar
	if car == null:
		_check(false, "ambient traffic is a TrafficCar")
		return
	var pedestrians_before := get_tree().get_nodes_in_group("pedestrians").size()
	player.enter_vehicle(car)
	await _wait_frames(2)
	_check(car.driver and car.carjacked, "ambient traffic can be carjacked")
	_check(car.is_in_group("cars") and not car.is_in_group("traffic"), "carjacked traffic becomes a drivable car")
	_check(
		get_tree().get_nodes_in_group("pedestrians").size() == pedestrians_before + 1,
		"carjacking ejects the driver onto the street"
	)
	player.exit_vehicle()
	await _wait_frames(2)
	_check(not car.driver and car.is_in_group("cars"), "carjacked car stays parked and enterable")
	player.teleport_to(PlayerController.SPAWN_POSITION)
	var city := player.get_parent().get_node_or_null("City") as CityGenerator
	if city != null and city.streamer != null:
		city.streamer.refresh_now()
		await city.streamer.wait_until_idle()
	await _wait_frames(3)


## Cell format, async load/unload, hysteresis, and entity survival.
func _check_streaming(scene_ref: Node) -> void:
	var city := scene_ref.get_node_or_null("City") as CityGenerator
	_check(city != null, "city exists for streaming")
	if city == null:
		return
	var streamer := city.streamer
	_check(streamer != null, "city owns a streamer")
	if streamer == null:
		return

	# Settle at spawn first: earlier checks may have moved the player.
	player.teleport_to(PlayerController.SPAWN_POSITION)
	streamer.refresh_now()
	await streamer.wait_until_idle()
	await _wait_frames(3)
	# The initial cold load pays first-touch geometry and material costs. The
	# dedicated streaming suite owns steady-state p95; smoke only guards the
	# teleport sweep that follows.
	streamer.reset_frame_samples()

	_check(CityStreamer.CELL_SIZE == 128.0, "streaming cells are 128 m")
	var footprint := city.city_cell_coords().size()
	var cells_per_side := 2 * ceili(CityGenerator.CITY_EXTENT / CityStreamer.CELL_SIZE)
	_check(
		footprint == cells_per_side * cells_per_side,
		"the city footprint covers the whole grid in cells"
	)
	var spawn_expected := _expected_resident(city, player.global_position)
	var spawn_complete := spawn_expected.size() >= 4
	for coord in spawn_expected.keys():
		if not streamer.is_loaded(coord):
			spawn_complete = false
	_check(spawn_complete, "spawn cold-loads every cell in the load ring")
	_check(
		streamer.loaded.size() <= spawn_expected.size() + 3,
		"unload hysteresis keeps at most three extra cells"
	)
	_check(
		streamer.is_loaded(city.cell_coord_at(player.global_position)),
		"the player's cell is resident"
	)
	var spawn_coords := streamer.loaded.keys()

	# Plans partition the block data: every building and every slab is in
	# exactly one cell.
	var planned_buildings := 0
	var planned_area := 0.0
	for coord in city.city_cell_coords():
		var plan := city.plan_cell(coord)
		planned_buildings += plan.buildings.size()
		for slab in plan.slabs:
			planned_area += slab.get_area()
	_check(planned_buildings == city.building_bounds.size(), "cells partition every building")
	var expected_area := CityGenerator.GRID_SIZE * CityGenerator.GRID_SIZE \
		* CityGenerator.BLOCK_SIZE * CityGenerator.BLOCK_SIZE
	_check(
		is_equal_approx(planned_area, expected_area),
		"cells partition every sidewalk slab exactly once"
	)

	var cell_nodes := get_tree().get_nodes_in_group("city_cells")
	_check(
		cell_nodes.size() == streamer.loaded.size(),
		"every resident cell has one node in the tree"
	)
	var shaped := true
	for node in cell_nodes:
		var cell := node as CityCell
		if cell == null or cell.rect.size != Vector2(128, 128) or cell.get_child_count() == 0:
			shaped = false
	_check(shaped, "each cell covers 128 m and has static geometry")

	# Record entities that must survive streaming.
	var cars := get_tree().get_nodes_in_group("cars")
	var car_ids: Array[int] = []
	for node in cars:
		car_ids.append(node.get_instance_id())
	var marker: Node3D = mission.markers[0] if not mission.markers.is_empty() else null
	var marker_id := marker.get_instance_id() if marker != null else 0
	var traffic_count := get_tree().get_nodes_in_group("traffic").size()
	var pedestrian_count := get_tree().get_nodes_in_group("pedestrians").size()
	var baseline_nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))

	# A car parked near the centre lives in a cell that the far corner evicts.
	var far_road: float = city.road_centers[city.road_centers.size() - 1]
	var far_corner := Vector3(far_road, 0.2, far_road)
	var far_expected := _expected_resident(city, far_corner)
	var evicted: Array[Vector2i] = []
	for coord in spawn_coords:
		if not far_expected.has(coord):
			evicted.append(coord)
	_check(not evicted.is_empty(), "the far corner evicts central cells")
	var evicted_car: Car = null
	for node in cars:
		var car := node as Car
		if car != null and evicted.has(city.cell_coord_at(car.global_position)):
			evicted_car = car
			break
	_check(evicted_car != null, "an evicted cell contains a drivable car")

	player.teleport_to(far_corner)
	streamer.refresh_now()
	await streamer.wait_until_idle()
	await _wait_frames(3)
	var far_loaded := _loaded_set(streamer)
	_check(
		far_loaded.size() == far_expected.size(),
		"the far corner keeps only cells inside the load ring"
	)
	_check(far_loaded.size() < spawn_coords.size(), "distant cells unload at the far corner")
	_check(
		get_tree().get_nodes_in_group("city_cells").size() == far_loaded.size(),
		"the evicted cells leave the tree"
	)
	if evicted_car != null:
		_check(
			is_instance_valid(evicted_car) and evicted_car.is_in_group("cars"),
			"drivable cars survive a cell unload"
		)
		_check(
			evicted_car.get_instance_id() == car_ids[cars.find(evicted_car)],
			"car identity is stable across a cell unload"
		)
	_check(marker != null and is_instance_valid(marker), "mission markers survive a cell unload")
	_check(
		get_tree().get_nodes_in_group("traffic").size() == traffic_count,
		"traffic survives a cell unload"
	)
	_check(
		get_tree().get_nodes_in_group("pedestrians").size() == pedestrian_count,
		"pedestrians survive a cell unload"
	)
	var corner_nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	_check(corner_nodes < baseline_nodes, "unloading frees nodes")

	# Opposite corner: the remaining central cells unload and identities hold.
	player.teleport_to(Vector3(-far_road, 0.2, -far_road))
	streamer.refresh_now()
	await streamer.wait_until_idle()
	await _wait_frames(3)
	_check(
		streamer.is_loaded(city.cell_coord_at(Vector3(-far_road, 0.2, -far_road))),
		"the opposite corner loads its own cell"
	)
	_check(
		marker != null and is_instance_valid(marker) and marker.get_instance_id() == marker_id,
		"a marker inside an evicted cell keeps its identity"
	)

	# Return to spawn: the evicted cells are resident again.
	player.teleport_to(PlayerController.SPAWN_POSITION)
	streamer.refresh_now()
	await streamer.wait_until_idle()
	await _wait_frames(3)
	var restored := _loaded_set(streamer)
	_check(
		restored.size() >= spawn_expected.size(),
		"the round trip restores the resident set"
	)
	var restored_all := true
	for coord in spawn_expected.keys():
		if not restored.has(coord):
			restored_all = false
	_check(restored_all, "every cold-loaded cell reloads after the round trip")
	cars = get_tree().get_nodes_in_group("cars")
	var cars_restored := cars.size() == car_ids.size()
	if cars_restored:
		for index in cars.size():
			if cars[index].get_instance_id() != car_ids[index]:
				cars_restored = false
	_check(cars_restored, "cars are unchanged after a reload")
	_check(
		marker != null and is_instance_valid(marker) and marker.get_instance_id() == marker_id,
		"mission marker identity survives unload and reload"
	)
	var final_nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	_check(final_nodes <= baseline_nodes + 2, "node count returns to baseline after reload")

	var stats := streamer.get_stats()
	_check(int(stats["loads"]) >= 6, "streamer records cold loads and reloads")
	_check(int(stats["unloads"]) >= 2, "streamer records unloads")
	_check(float(stats["max_load_ms"]) < 150.0, "cell build time stays under 150 ms")
	var frame_samples: Array = stats["frame_samples"]
	var frame_p95 := _percentile_95(frame_samples)
	print(
		"[Stream] frame p95 %.2f ms max %.2f ms"
		% [frame_p95, float(stats["max_frame_ms"])]
	)
	# The dedicated streaming suite owns the 7 ms p95 gate. Smoke teleports
	# force cold loads, so it only guards against a frame that visibly stalls.
	# Shared CI runners are slower and noisier than the development host; the
	# dedicated suite still enforces the product budget there.
	var frame_ceiling := (
		25.0 if OS.get_environment("GITHUB_ACTIONS") == "true" else 16.7
	)
	_check(
		float(stats["max_frame_ms"]) < frame_ceiling,
		"streaming never stalls a frame (%.1f ms ceiling)" % frame_ceiling
	)


func _percentile_95(samples: Array) -> float:
	if samples.is_empty():
		return 0.0
	var sorted := samples.duplicate()
	sorted.sort()
	var index := mini(sorted.size() - 1, int(ceil(sorted.size() * 0.95)) - 1)
	return float(sorted[index])


func _expected_resident(city: CityGenerator, point: Vector3) -> Dictionary:
	var expected := {}
	var xz := Vector2(point.x, point.z)
	for coord in city.city_cell_coords():
		if city.cell_distance(coord, xz) <= CityStreamer.LOAD_DISTANCE:
			expected[coord] = true
	return expected


func _loaded_set(streamer: CityStreamer) -> Dictionary:
	var result := {}
	for coord in streamer.loaded.keys():
		result[coord] = true
	return result


## Smoke-level combat integration. The exhaustive melee rules live in
## `melee_test.tscn`; this proves the main scene wires the controller, target,
## HUD, and input actions together.
func _check_melee_smoke(scene: Node) -> void:
	var melee := player.melee
	_check(melee != null, "melee controller is attached to the player")
	var hud := scene.get_node_or_null("HUD") as HUD
	_check(hud != null and hud.health_bar != null, "HUD has a health bar")
	_check(hud == null or not ("stamina_bar" in hud), "the HUD no longer carries a stamina bar")
	var setup := get_node_or_null("/root/InputSetup")
	_check(setup != null, "input setup exposes melee bindings")
	if setup != null:
		_check(setup.has_mouse_binding("attack"), "punch is bound to a mouse button")
		_check(setup.has_gamepad_binding("attack"), "punch has a gamepad binding")
		_check(setup.has_gamepad_binding("block"), "block has a gamepad binding")
		_check(setup.has_keyboard_binding("grab"), "grab has a keyboard binding")

	var dummy: TrainingDummy = null
	for node in get_tree().get_nodes_in_group("melee_targets"):
		if node is TrainingDummy:
			dummy = node
			break
	_check(dummy != null, "training dummy is in the melee target group")
	if melee == null or dummy == null:
		return

	dummy.reset_dummy()
	melee.reset_state()
	player.teleport_to(dummy.global_position + Vector3(0.0, 0.25, 1.7))
	player.camera_rig.rotation.y = 0.0
	player.visual.rotation.y = 0.0
	await _wait_physics(3)
	_check(melee.try_attack(), "smoke punch starts")
	await _wait_physics(26)
	_check(dummy.health == 48.0, "smoke punch damages the training dummy")
	_check(dummy.hit_count == 1, "smoke punch registers exactly once")
	_check(hud != null and hud.target_panel.visible, "smoke punch shows the target strip")
	_check(melee.try_attack(), "a second smoke punch is never stamina-refused")

	dummy.reset_dummy()
	melee.reset_state()
	player.teleport_to(PlayerController.SPAWN_POSITION)
	await _wait_physics(2)


## Smoke-level firearm wiring. The exhaustive rules live in
## `firearm_test.tscn`; this proves the main scene attaches the controller,
## HUD, melee lockout, aim, one damaging shot, and reload state.
func _check_firearm_smoke(scene: Node) -> void:
	var firearm := player.firearm
	var hud := scene.get_node_or_null("HUD") as HUD
	_check(firearm != null, "firearm controller is attached to the player")
	_check(hud != null and hud.weapon_panel != null, "HUD has an ammo panel")
	var dummy: TrainingDummy = null
	for node in get_tree().get_nodes_in_group("melee_targets"):
		if node is TrainingDummy:
			dummy = node
			break
	if firearm == null or hud == null or dummy == null:
		push_error("[FAIL] firearm smoke check is missing its scene pieces")
		failures += 1
		return

	dummy.reset_dummy()
	firearm.debug_set_ammo(12, 48)
	firearm.set_armed(true)
	player.teleport_to(dummy.global_position + Vector3(0.0, 0.25, 1.7))
	player.camera_rig.rotation.y = 0.0
	player.visual.rotation.y = 0.0
	await _wait_physics(3)
	_check(firearm.is_armed(), "smoke check draws the pistol")
	_check(hud.weapon_panel.visible, "smoke check shows the ammo panel")
	_check(hud.ammo_label.text == "12 / 48", "smoke check shows the starting ammo")
	_check(not player.melee.try_attack(), "drawn pistol locks out the melee punch")
	await _wait_physics(10)
	_check(player.camera_rig.is_first_person(), "smoke check draws into first person")
	_check(firearm.is_viewmodel_active(), "smoke check shows the pistol viewmodel")
	_check(not player.visual.visible, "smoke check hides the third-person body")

	Input.action_press("block")
	await _wait_physics(5)
	_check(firearm.is_aiming(), "smoke check enters the aim state")
	_check(hud.crosshair.offset_right <= 2.6, "smoke check tightens the crosshair")
	Input.action_release("block")

	firearm.debug_aim_at(dummy.global_position + Vector3(0.0, 1.0, 0.0))
	var health_before := dummy.health
	_check(firearm.try_fire(), "smoke check fires the pistol")
	_check(firearm.magazine == 11, "smoke check spends one round")
	_check(dummy.health == health_before - FirearmController.BODY_DAMAGE, "smoke shot damages the dummy")
	_check(hud.target_panel.visible, "smoke shot shows the target strip")
	_check(firearm.try_reload(), "smoke check starts a reload")
	_check(hud.ammo_label.text == "RELOADING", "smoke check shows the reload state")
	firearm.debug_set_ammo(12, 48)
	firearm.debug_clear_aim()
	firearm.set_armed(false)
	await _wait_physics(12)
	_check(not player.camera_rig.is_first_person(), "smoke check returns to third person")
	_check(player.visual.visible, "smoke check restores the player body")
	dummy.reset_dummy()
	player.teleport_to(PlayerController.SPAWN_POSITION)
	await _wait_physics(3)


## Smoke-level police wiring. The full heat/patrol rules live in
## `police_test.tscn`; this proves the main scene spawns patrols, feeds crimes
## into the director, and keeps the HUD readout in sync.
func _check_police_smoke(scene: Node) -> void:
	var police := scene.get_node_or_null("Police") as PoliceDirector
	var hud := scene.get_node_or_null("HUD") as HUD
	_check(police != null, "police director exists in the city")
	if police == null or hud == null:
		return
	_check(police.officers.size() == 6, "six police officers patrol the city")
	var on_graph := true
	var armed := true
	for officer in police.officers:
		if officer.graph == null:
			on_graph = false
		if officer.health <= 0.0:
			armed = false
	_check(on_graph, "police officers share the sidewalk graph")
	_check(armed, "police officers spawn with combat health")
	_check(police.officers[0].is_in_group("melee_targets"), "police officers are melee targets")
	_check(
		FirearmController.HIT_MASK & PoliceOfficer.BODY_LAYER != 0,
		"the pistol hitscan includes the police layer"
	)
	_check(hud.police_panel != null, "HUD has a police panel")
	_check(police.player == player, "police director tracks the player")

	police.clear_heat()
	player.firearm.shot_fired.emit(false, false)
	await _wait_physics(2)
	_check(
		police.get_heat(police.current_district) == PoliceDirector.GUNSHOT_HEAT,
		"smoke shot reports gunshot heat"
	)
	_check(hud.police_label.text.contains("INVESTIGATING"), "smoke shot raises the HUD police tier")
	police.clear_heat()
	await _wait_physics(2)
	_check(hud.police_label.text.contains("CALM"), "clearing heat returns the HUD to calm")


func _check_curb_step() -> void:
	player.set_physics_process(false)

	var sidewalk := StaticBody3D.new()
	sidewalk.position = Vector3(0, 0.06, 300)
	sidewalk.collision_layer = 1
	sidewalk.collision_mask = 0
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(20, 0.12, 10)
	collision.shape = shape
	sidewalk.add_child(collision)
	add_child(sidewalk)

	var climber := preload("res://scenes/player/player.tscn").instantiate() as PlayerController
	climber.position = Vector3(0, 0.2, 308)
	add_child(climber)
	await _wait_physics(20)
	var start_y := climber.global_position.y
	Input.action_press("move_forward")
	await _wait_physics(70)
	Input.action_release("move_forward")
	_check(climber.global_position.y > start_y + 0.08, "player steps up onto a 12 cm curb")
	_check(climber.global_position.z < 306.0, "player advances onto the sidewalk")
	climber.queue_free()
	sidewalk.queue_free()
	player.set_physics_process(true)
	await _wait_physics(2)


func _check_audio_settings() -> void:
	var original := AudioManager.get_volumes()
	var original_muted := AudioManager.is_muted()

	AudioManager.set_volume("Music", 0.25)
	var music_index := AudioServer.get_bus_index("Music")
	_check(is_equal_approx(AudioManager.get_volume("Music"), 0.25), "audio manager stores a volume change")
	_check(
		absf(AudioServer.get_bus_volume_db(music_index) - linear_to_db(0.25)) < 0.01,
		"audio volume reaches the bus"
	)

	AudioManager.save_settings()
	_check(FileAccess.file_exists("user://settings.json"), "audio settings save to disk")
	AudioManager.set_volume("Music", 0.95)
	AudioManager.load_settings()
	_check(is_equal_approx(AudioManager.get_volume("Music"), 0.25), "audio settings reload from disk")

	AudioManager.set_muted(true)
	var master_index := AudioServer.get_bus_index("Master")
	_check(AudioServer.is_bus_mute(master_index), "master mute reaches silence")
	AudioManager.set_muted(false)

	# Leave the player's previous mix untouched.
	for bus_name in original:
		AudioManager.set_volume(bus_name, float(original[bus_name]))
	AudioManager.set_muted(original_muted)
	AudioManager.save_settings()


func _check_camera_settings() -> void:
	var original := CameraSettings.get_values()

	_check(
		is_equal_approx(float(CameraSettings.DEFAULTS["mouse_sensitivity"]), 1.0),
		"camera sensitivity defaults to 100%"
	)
	_check(not bool(CameraSettings.DEFAULTS["invert_y"]), "invert Y defaults to off")
	_check(is_equal_approx(float(CameraSettings.DEFAULTS["fov"]), 70.0), "camera FOV defaults to 70")

	CameraSettings.set_mouse_sensitivity(1.75)
	CameraSettings.set_invert_y(true)
	CameraSettings.set_fov(88.0)
	CameraSettings.save_settings()
	_check(FileAccess.file_exists("user://camera_settings.json"), "camera settings save to disk")

	CameraSettings.set_mouse_sensitivity(0.5)
	CameraSettings.set_invert_y(false)
	CameraSettings.set_fov(60.0)
	CameraSettings.load_settings()
	_check(is_equal_approx(CameraSettings.get_mouse_sensitivity(), 1.75), "camera sensitivity reloads from disk")
	_check(CameraSettings.is_inverted_y(), "invert Y reloads from disk")
	_check(is_equal_approx(CameraSettings.get_fov(), 88.0), "camera FOV reloads from disk")
	_check(
		is_equal_approx(player.camera_rig.camera.fov, 88.0),
		"camera applies the saved FOV immediately"
	)

	CameraSettings.set_mouse_sensitivity(0.0)
	_check(
		is_equal_approx(CameraSettings.get_mouse_sensitivity(), CameraSettings.MIN_SENSITIVITY),
		"camera sensitivity clamps low"
	)
	CameraSettings.set_fov(500.0)
	_check(
		is_equal_approx(CameraSettings.get_fov(), CameraSettings.MAX_FOV),
		"camera FOV clamps high"
	)

	var rig := player.camera_rig
	CameraSettings.set_mouse_sensitivity(2.0)
	CameraSettings.set_invert_y(false)
	rig.pitch = -0.2
	rig.spring_arm.rotation.x = rig.pitch
	var yaw_before := rig.rotation.y
	rig.apply_look(Vector2(100.0, 0.0))
	var yaw_delta := wrapf(rig.rotation.y - yaw_before, -PI, PI)
	_check(absf(yaw_delta + 0.5) < 0.001, "sensitivity scales mouse look")
	var pitch_before := rig.pitch
	rig.apply_look(Vector2(0.0, 100.0))
	_check(rig.pitch < pitch_before, "normal mouse look pitches down")
	CameraSettings.set_invert_y(true)
	pitch_before = rig.pitch
	rig.apply_look(Vector2(0.0, 100.0))
	_check(rig.pitch > pitch_before, "invert Y reverses pitch")

	# Third person must be able to frame the sky and the upper storeys.
	CameraSettings.set_invert_y(false)
	rig.pitch = 0.0
	rig.apply_look(Vector2(0.0, -10000.0))
	_check(
		absf(rig.pitch - CameraRig.MAX_PITCH) < 0.01 and CameraRig.MAX_PITCH >= 1.0,
		"third-person look reaches a skyward angle and clamps there"
	)

	rig.rotation.y = 0.0
	rig.pitch = -0.22
	rig.spring_arm.rotation.x = rig.pitch
	CameraSettings.set_mouse_sensitivity(float(original["mouse_sensitivity"]))
	CameraSettings.set_invert_y(bool(original["invert_y"]))
	CameraSettings.set_fov(float(original["fov"]))
	CameraSettings.save_settings()


func _check_pause_menu(menu: PauseMenu) -> void:
	var camera_original := CameraSettings.get_values()
	_check(not menu.visible, "pause menu starts closed")
	menu.open()
	_check(menu.visible and get_tree().paused, "pause menu opens and pauses the tree")
	menu.close()
	_check(not menu.visible and not get_tree().paused, "pause menu closes and resumes the tree")

	var music_slider := menu.sliders.get("Music") as HSlider
	_check(music_slider != null, "pause menu has a music slider")
	if music_slider != null:
		var before := AudioManager.get_volume("Music")
		music_slider.value = 37.0
		_check(is_equal_approx(AudioManager.get_volume("Music"), 0.37), "music slider changes volume live")
		AudioManager.set_volume("Music", before)

	menu.mute_button.button_pressed = true
	_check(AudioManager.is_muted(), "mute toggle mutes the master bus")
	menu.mute_button.button_pressed = false

	_check(menu.sensitivity_slider != null, "pause menu has a sensitivity slider")
	_check(menu.invert_check != null, "pause menu has an invert Y toggle")
	_check(menu.fov_slider != null, "pause menu has an FOV slider")
	_check(menu.save_button != null, "pause menu has a save button")
	_check(menu.load_button != null, "pause menu has a load button")
	_check(menu.slot_option != null, "pause menu has a slot selector")
	_check(menu.slot_meta_label != null, "pause menu has a slot metadata label")
	_check(menu.slot_thumbnail != null, "pause menu has a thumbnail preview")
	_check(menu.autosave_load_button != null, "pause menu has a load-autosave button")
	_check(menu.version_label != null, "pause menu has a version label")
	if menu.version_label != null:
		_check(
			menu.version_label.text.contains(
				str(ProjectSettings.get_setting("application/config/version", "dev"))
			),
			"pause menu names the build version"
		)
	_check(menu.resume_button != null, "pause menu has a resume button")
	_check(menu.quit_button != null, "pause menu has a quit button")
	_check(menu.status_label != null, "pause menu has a status label")

	if menu.sensitivity_slider != null:
		menu.sensitivity_slider.value = 180.0
		_check(
			is_equal_approx(CameraSettings.get_mouse_sensitivity(), 1.8),
			"sensitivity slider changes the camera live"
		)
	if menu.fov_slider != null:
		menu.fov_slider.value = 82.0
		_check(
			is_equal_approx(player.camera_rig.camera.fov, 82.0),
			"FOV slider changes the camera live"
		)
	if menu.invert_check != null:
		menu.invert_check.button_pressed = true
		_check(CameraSettings.is_inverted_y(), "invert toggle changes the camera setting")

	if menu.save_button != null and menu.load_button != null and menu.status_label != null:
		menu.open()
		_check(menu.slot_option.item_count == 3, "slot selector lists three manual slots")
		menu._on_save_pressed()
		_check(
			FileAccess.file_exists(save_manager.get_slot_path(save_manager.current_slot)),
			"pause save button writes the selected slot"
		)
		menu._on_load_pressed()
		_check(
			menu.status_label.text == "Loaded slot %d" % save_manager.current_slot,
			"pause load button reports the slot"
		)
		_check(
			menu.slot_meta_label.text.contains("First Job"),
			"pause slot metadata shows the mission"
		)
		var previous_slot := SaveManager.current_slot
		menu.slot_option.select(1)
		menu._on_slot_selected(1)
		_check(SaveManager.current_slot == 2, "pause slot selector changes the active slot")
		SaveManager.set_current_slot(previous_slot)
		menu._sync_slots()
		menu.close()

	CameraSettings.set_mouse_sensitivity(float(camera_original["mouse_sensitivity"]))
	CameraSettings.set_invert_y(bool(camera_original["invert_y"]))
	CameraSettings.set_fov(float(camera_original["fov"]))
	CameraSettings.save_settings()


func _check_sound_library() -> void:
	var missing: Array[String] = []
	for sound_name in Sfx.sound_names():
		if not Sfx.has_sound(sound_name):
			missing.append(sound_name)
	_check(missing.is_empty(), "all sound prototypes load")
	_check(Sfx.sound_names().size() >= 10, "sound library includes footsteps, engine, and UI")
	var silent: Array[String] = []
	for sound_name in Sfx.sound_names():
		if not Sfx.is_sound_audible(sound_name):
			silent.append(sound_name)
	_check(silent.is_empty(), "all sound prototypes contain audible samples")

	_check(Sfx.play("ui_click", -12.0), "a one-shot sound starts")
	_check(Sfx.active_voice_count() > 0, "a sound voice is active")
	for sound_name in [
		"siren_loop",
		"bullet_impact",
		"flesh_hit",
		"hitmarker",
		"tyre_screech",
		"skid_loop",
		"tyre_roll_loop",
		"car_crash",
	]:
		_check(Sfx.has_sound(sound_name), "%s is registered" % sound_name)
		_check(Sfx.is_sound_audible(sound_name), "%s has samples" % sound_name)
	_check(
		Sfx.play_at("bullet_impact", Vector3(2.0, 1.0, 3.0), -40.0),
		"a positional one-shot starts"
	)
	_check(Sfx.active_positional_count() > 0, "a positional voice is active")
	var siren_source := Node3D.new()
	siren_source.name = "SirenSource"
	add_child(siren_source)
	_check(Sfx.start_siren(siren_source), "a cruiser siren starts")
	_check(Sfx.siren_active(siren_source), "the siren loop is running")
	_check(Sfx.active_siren_count() >= 1, "an active siren is tracked")
	Sfx.stop_siren(siren_source)
	_check(not Sfx.siren_active(siren_source), "the siren loop stops")
	siren_source.queue_free()
	Sfx.start_engine()
	_check(Sfx.engine_playing(), "the engine loop starts")
	_check(Sfx.tyre_roll_playing(), "the tyre roll loop starts with the engine")
	_check(Sfx.skid_playing(), "the skid loop starts with the engine")
	Sfx.update_engine(0.8, 1.0)
	Sfx.update_tyres(0.6, 0.75, 0.8)
	_check(
		is_equal_approx(Sfx.tyre_roll_level(), 0.6)
		and is_equal_approx(Sfx.skid_level(), 0.75),
		"tyre loop levels follow speed and slip"
	)
	Sfx.stop_engine()
	_check(not Sfx.engine_playing(), "the engine loop stops")
	_check(
		not Sfx.tyre_roll_playing() and not Sfx.skid_playing(),
		"the tyre loops stop with the engine"
	)


func _check_footsteps() -> void:
	if player.in_vehicle:
		player.exit_vehicle()
	player.global_position = PlayerController.SPAWN_POSITION
	player.velocity = Vector3.ZERO
	player.camera_rig.rotation.y = -PI * 0.5
	await _wait_physics(3)
	var before := player.footsteps_played
	var motion := player.get_node_or_null("CharacterMotion") as CharacterMotion
	var leg := player.get_node_or_null("Visual/LegPivotL") as Node3D
	var phase_before := motion.walk_phase if motion != null else 0.0
	var max_swing := 0.0
	Input.action_press("move_forward")
	for frame in 60:
		await get_tree().physics_frame
		if leg != null:
			max_swing = maxf(max_swing, absf(leg.rotation.x))
	Input.action_release("move_forward")
	_check(player.footsteps_played > before, "walking triggers footsteps")
	_check(
		motion != null and motion.walk_phase > phase_before + 0.5,
		"walking advances the locomotion cycle"
	)
	_check(max_swing > 0.1, "the player's legs swing while walking")
	player.global_position = PlayerController.SPAWN_POSITION
	player.velocity = Vector3.ZERO
	await _wait_physics(2)


func _check_second_mission(target: MissionManager) -> void:
	var money_before := GameState.money
	var started := target.start_mission("res://data/missions/test_run.json")
	_check(started, "a second mission definition starts")
	_check(
		target.definition != null and target.definition.id == "test_run",
		"second mission loads its own definition"
	)
	_check(target.state == "finish", "second mission starts at its own first step")
	if target.definition != null:
		_check(target.definition.reward == 25, "second mission carries its own reward")

	player.global_position = target.current_target_position() + Vector3(0, 0.2, 0)
	await _wait_frames(2)
	_interact(target)
	_check(target.state == "done", "second mission completes through the same runner")
	_check(GameState.money == money_before + 25, "second mission pays its own reward")


func _check_map(hud: HUD, mission_ref: MissionManager, scene_ref: Node) -> void:
	var minimap := hud.get_node_or_null("Minimap") as Minimap
	_check(minimap != null, "minimap exists")
	var map_screen := scene_ref.get_node_or_null("MapScreen") as MapScreen
	_check(map_screen != null, "map screen exists")
	if minimap == null or map_screen == null:
		return

	var center := minimap.world_to_local(player.global_position)
	var expected_center := Vector2(Minimap.MAP_SIZE, Minimap.MAP_SIZE) * 0.5
	_check(center.distance_to(expected_center) < 0.01, "minimap centres on the player")

	var target := mission_ref.current_target_position()
	var projected := minimap.world_to_local(target)
	var offset := Vector2(target.x, target.z) - Vector2(player.global_position.x, player.global_position.z)
	var expected := center + offset * minimap.pixels_per_meter()
	_check(projected.distance_to(expected) < 0.01, "minimap projects mission markers")

	var shops := minimap.service_points()
	_check(shops.size() == 3, "minimap marks the three walk-up shops")
	var shop_kinds: Array[String] = []
	for shop in shops:
		shop_kinds.append(String(shop["kind"]))
	_check(
		shop_kinds.has("ammo") and shop_kinds.has("garage") and shop_kinds.has("lot"),
		"minimap keeps the three shop glyphs distinct"
	)
	var shop_markers := map_screen.service_markers()
	_check(shop_markers.size() == 3, "the full map exposes the three shop markers")
	for shop_marker in shop_markers:
		var shop_world: Vector3 = shop_marker["position"]
		var shop_point := minimap.world_to_local(shop_world)
		var matched := false
		for shop in shops:
			var entry_point: Vector2 = shop["point"]
			if (
				String(shop["kind"]) == String(shop_marker["kind"])
				and entry_point.distance_to(shop_point) < 0.01
			):
				matched = true
		_check(matched, "the %s shop projects onto the minimap" % shop_marker["kind"])

	var marker := mission_ref.get_active_marker()
	_check(not marker.is_empty(), "mission exposes an active map marker")
	if not marker.is_empty():
		_check(
			(marker["position"] as Vector3).distance_to(target) < 0.01,
			"active map marker matches the target"
		)
		_check(
			(marker["color"] as Color).is_equal_approx(Color("#FFC857")),
			"active map marker keeps its step colour"
		)

	var probe := PoliceMarkerProbe.new()
	probe.name = "PoliceMarkerProbe"
	probe.roadblock_mode = true
	probe.add_to_group("police_cruisers")
	scene_ref.add_child(probe)
	probe.global_position = player.global_position + Vector3(40, 0, 0)
	var police_points := minimap.police_points()
	var probe_point := {}
	for entry in police_points:
		var expected_police := minimap.world_to_local(probe.global_position)
		if (entry["point"] as Vector2).distance_to(expected_police) < 0.01:
			probe_point = entry
			break
	_check(not probe_point.is_empty(), "minimap projects police cruisers")
	_check(
		not probe_point.is_empty() and bool(probe_point.get("roadblock", false)),
		"minimap marks a roadblock cruiser"
	)
	_check(
		not probe_point.is_empty() and not bool(probe_point.get("offscreen", true)),
		"an on-screen cruiser keeps its true position"
	)

	probe.global_position = player.global_position + Vector3(400, 0, 0)
	police_points = minimap.police_points()
	var clamped_point := {}
	for entry in police_points:
		if bool(entry.get("roadblock", false)):
			clamped_point = entry
			break
	_check(not clamped_point.is_empty(), "off-screen police cruisers stay on the minimap")
	if not clamped_point.is_empty():
		_check(bool(clamped_point.get("offscreen", false)), "off-screen cruisers are flagged")
		var point: Vector2 = clamped_point["point"]
		var inset := float(Minimap.EDGE_MARGIN)
		var far := float(Minimap.MAP_SIZE) - inset
		_check(
			point.x >= inset - 0.01 and point.x <= far + 0.01
			and point.y >= inset - 0.01 and point.y <= far + 0.01,
			"off-screen cruisers clamp inside the minimap edge"
		)

	probe.global_position = player.global_position + Vector3(40, 0, 0)

	_check(not map_screen.is_open(), "map starts closed")
	map_screen.open()
	await _wait_frames(2)
	_check(map_screen.is_open(), "map opens")
	_check(get_tree().paused, "map pauses the world")
	_check(
		map_screen.center_world.distance_to(
			Vector2(player.global_position.x, player.global_position.z)
		) < 0.01,
		"map centres on the player"
	)

	var full_police := map_screen.police_points()
	var full_probe := {}
	var expected_full := map_screen.world_to_screen(probe.global_position)
	for entry in full_police:
		if (entry["point"] as Vector2).distance_to(expected_full) < 0.01:
			full_probe = entry
			break
	_check(not full_probe.is_empty(), "full map projects police cruisers")
	_check(
		not full_probe.is_empty() and bool(full_probe.get("roadblock", false)),
		"full map marks a roadblock cruiser"
	)
	probe.remove_from_group("police_cruisers")
	probe.queue_free()

	var player_screen := map_screen.world_to_screen(player.global_position)
	_check(
		player_screen.distance_to(map_screen.view_size() * 0.5) < 0.01,
		"full map puts the player at the centre"
	)
	var target_screen := map_screen.world_to_screen(target)
	var target_expected := player_screen + offset * map_screen.pixels_per_meter
	_check(target_screen.distance_to(target_expected) < 0.01, "full map projects mission markers")

	var before_zoom := map_screen.pixels_per_meter
	map_screen.zoom_in()
	_check(map_screen.pixels_per_meter > before_zoom, "map zooms in")
	for index in 30:
		map_screen.zoom_out()
	_check(map_screen.pixels_per_meter >= MapScreen.MIN_ZOOM - 0.001, "map zoom clamps")
	for index in 40:
		map_screen.zoom_in()
	_check(map_screen.pixels_per_meter <= MapScreen.MAX_ZOOM + 0.001, "map zoom clamps at maximum")
	map_screen.center_world = Vector2(9999.0, -9999.0)
	map_screen._clamp_center()
	_check(
		absf(map_screen.center_world.x) <= CityMap.EXTENT + 0.001
		and absf(map_screen.center_world.y) <= CityMap.EXTENT + 0.001,
		"map pan clamps to the city"
	)

	# Controller map navigation: left stick pans, triggers zoom.
	map_screen.center_world = Vector2.ZERO
	map_screen.pixels_per_meter = 2.0
	var pad_center := map_screen.center_world
	Input.action_press("ui_left", 1.0)
	map_screen._process(0.5)
	Input.action_release("ui_left")
	_check(
		map_screen.center_world.distance_to(pad_center) > 1.0,
		"left stick pans the map"
	)
	var pad_zoom := map_screen.pixels_per_meter
	Input.action_press("map_zoom_in", 1.0)
	map_screen._process(0.5)
	Input.action_release("map_zoom_in")
	_check(map_screen.pixels_per_meter > pad_zoom, "right trigger zooms the map")

	map_screen.close()
	await _wait_frames(1)
	_check(not map_screen.is_open() and not get_tree().paused, "map closes and resumes")

	map_screen.open()
	await _wait_frames(1)
	var cancel := InputEventAction.new()
	cancel.action = "cancel"
	cancel.pressed = true
	_send_input(cancel)
	_check(not map_screen.is_open(), "cancel action closes the map")
	await _wait_frames(1)

	var pause := scene_ref.get_node_or_null("PauseMenu") as PauseMenu
	if pause != null:
		# The two paused screens must not stack, in either order.
		pause.open()
		_check(pause.visible, "pause menu opens")
		var toggle := InputEventAction.new()
		toggle.action = "toggle_map"
		toggle.pressed = true
		_send_input(toggle)
		_check(not map_screen.is_open(), "M does not open the map over the pause menu")
		pause.close()

		map_screen.open()
		await _wait_frames(1)
		pause.open()
		_check(not pause.visible, "pause menu stays closed over the map")

		var escape := InputEventAction.new()
		escape.action = "release_mouse"
		escape.pressed = true
		_send_input(escape)
		await _wait_frames(1)
		_check(not map_screen.is_open(), "Esc closes the map")
		_check(not pause.visible, "Esc does not open the pause menu under the map")
		_check(not get_tree().paused, "closing the map resumes the world")


## The player model is assembled from articulated greybox parts; the locomotion
## node owns the walk cycle so punches and gun poses can still override the arms.
func _check_player_rig() -> void:
	var visual := player.get_node_or_null("Visual")
	_check(visual != null, "player has a visual rig")
	if visual == null:
		return
	_check(visual.get_node_or_null("Torso") != null, "player rig has a torso")
	_check(visual.get_node_or_null("Head") != null, "player rig has a head")
	_check(visual.get_node_or_null("LegPivotL/KneeL") != null, "player rig has a left knee")
	_check(visual.get_node_or_null("LegPivotR/KneeR") != null, "player rig has a right knee")
	_check(visual.get_node_or_null("ArmPivotL/FistL") != null, "player rig keeps the left fist")
	_check(visual.get_node_or_null("ArmPivotR/FistR") != null, "player rig keeps the right fist")
	var motion := player.get_node_or_null("CharacterMotion") as CharacterMotion
	_check(motion != null, "player has a locomotion controller")


func _check_input(hud: HUD, scene_ref: Node) -> void:
	var actions := [
		"move_forward", "move_back", "move_left", "move_right",
		"look_left", "look_right", "look_up", "look_down",
		"sprint", "jump", "interact", "enter_vehicle", "retry_mission",
		"toggle_map", "cancel", "release_mouse", "accelerate", "brake_reverse",
		"handbrake", "map_zoom_in", "map_zoom_out",
	]
	# The camera stick is the only core input with no keyboard twin; the mouse
	# is the keyboard/mouse look device.
	var gamepad_only := ["look_left", "look_right", "look_up", "look_down"]
	var missing_keyboard: Array[String] = []
	var missing_gamepad: Array[String] = []
	for action in actions:
		if not InputMap.has_action(action):
			missing_keyboard.append(action)
			missing_gamepad.append(action)
			continue
		if not gamepad_only.has(action) and not InputSetup.has_keyboard_binding(action):
			missing_keyboard.append(action)
		if not InputSetup.has_gamepad_binding(action):
			missing_gamepad.append(action)
	_check(
		missing_keyboard.is_empty(),
		"every core action has a keyboard binding (missing: %s)" % str(missing_keyboard)
	)
	_check(
		missing_gamepad.is_empty(),
		"every core action has a gamepad binding (missing: %s)" % str(missing_gamepad)
	)
	_check(
		InputSetup.has_axis_binding("move_left", JOY_AXIS_LEFT_X, -1.0),
		"left stick drives movement"
	)
	_check(
		InputSetup.has_axis_binding("look_right", JOY_AXIS_RIGHT_X, 1.0),
		"right stick drives the camera"
	)
	_check(
		InputSetup.has_axis_binding("accelerate", JOY_AXIS_TRIGGER_RIGHT, 1.0),
		"right trigger accelerates"
	)
	_check(
		InputSetup.has_axis_binding("brake_reverse", JOY_AXIS_TRIGGER_LEFT, 1.0),
		"left trigger brakes and reverses"
	)
	_check(InputMap.action_get_deadzone("move_left") >= 0.19, "stick movement has a deadzone")
	_check(InputMap.action_get_deadzone("look_left") >= 0.24, "camera stick has a deadzone")

	# Glyphs follow the last device used, including live HUD text.
	InputGlyphs.set_device(InputGlyphs.KEYBOARD)
	_check(InputGlyphs.glyph("interact") == "E", "keyboard glyphs name the action key")
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_A
	pad.pressed = true
	InputGlyphs._input(pad)
	_check(InputGlyphs.is_gamepad(), "a gamepad press switches the active device")
	_check(
		InputGlyphs.glyph("interact") in ["X", "Square"],
		"gamepad glyphs use the controller face button"
	)
	_check(
		hud.hint_label.text.contains(InputGlyphs.glyph("sprint")),
		"the HUD hint follows the active device"
	)
	_check(
		InputGlyphs.hud_hint(true).contains("handbrake"),
		"the driving hint names the handbrake"
	)
	_check(
		InputGlyphs.hud_hint(true).contains(InputGlyphs.glyph("enter_vehicle")),
		"the driving hint names the exit control"
	)
	hud.set_prompt("{interact} — Test prompt")
	_check(
		hud.prompt_label.text.ends_with("— Test prompt")
		and not hud.prompt_label.text.contains("{"),
		"mission prompt tokens resolve to the active glyph"
	)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_W
	key.pressed = true
	InputGlyphs._input(key)
	_check(not InputGlyphs.is_gamepad(), "a key press switches glyphs back to keyboard")
	_check(
		hud.prompt_label.text.begins_with("E —"),
		"visible prompts re-render when the device changes"
	)
	hud.set_prompt("")

	# Right-stick look uses the same sensitivity setting as the mouse.
	var rig := player.camera_rig
	var original_sensitivity := CameraSettings.get_mouse_sensitivity()
	var original_invert := CameraSettings.is_inverted_y()
	CameraSettings.set_mouse_sensitivity(1.0)
	CameraSettings.set_invert_y(false)
	rig.rotation.y = 0.0
	rig.apply_stick_look(Vector2(1.0, 0.0), 0.5)
	_check(
		absf(rig.rotation.y + CameraRig.STICK_YAW_SPEED * 0.5) < 0.001,
		"right stick yaw uses stick speed and delta"
	)
	rig.pitch = -0.4
	rig.apply_stick_look(Vector2(0.0, 1.0), 0.1)
	_check(
		absf(rig.pitch - (-0.4 - CameraRig.STICK_PITCH_SPEED * 0.1)) < 0.001,
		"right stick pitches down"
	)
	CameraSettings.set_invert_y(true)
	rig.pitch = -0.4
	rig.apply_stick_look(Vector2(0.0, 1.0), 0.1)
	_check(rig.pitch > -0.4, "invert Y reverses stick pitch")
	rig.pitch = -0.22
	rig.rotation.y = 0.0
	rig.spring_arm.rotation.x = rig.pitch
	CameraSettings.set_mouse_sensitivity(original_sensitivity)
	CameraSettings.set_invert_y(original_invert)

	# An action-only movement path stands in for the gamepad stick.
	var before := player.global_position
	Input.action_press("move_forward", 1.0)
	await _wait_physics(12)
	Input.action_release("move_forward")
	_check(
		player.global_position.distance_to(before) > 0.2,
		"movement actions drive the player without a mouse"
	)
	player.global_position = before

	# B/Circle closes the pause menu as well as Start/Menu opening it.
	var menu := scene_ref.get_node_or_null("PauseMenu") as PauseMenu
	if menu != null:
		menu.open()
		var cancel := InputEventAction.new()
		cancel.action = "cancel"
		cancel.pressed = true
		_send_input(cancel)
		_check(not menu.visible and not get_tree().paused, "cancel action closes the pause menu")


func _send_input(event: InputEvent) -> void:
	get_viewport().push_input(event)


func _interact(target: MissionManager) -> void:
	var event := InputEventAction.new()
	event.action = "interact"
	event.pressed = true
	target._unhandled_input(event)


func _check_mission_failures(target: MissionManager) -> void:
	if player.in_vehicle:
		player.exit_vehicle()
	player.global_position = Vector3(18.0, 0.2, 72.0)
	await _wait_frames(2)

	var started := target.start_mission("res://data/missions/checkpoint_run.json")
	_check(started, "checkpoint mission starts")
	_check(target.state == "drive", "checkpoint mission starts at its first step")
	_check(
		target.checkpoint_position.distance_to(Vector3(18.0, 0.2, 72.0)) < 0.5,
		"mission start records a checkpoint"
	)
	_check(target.markers.size() == 2, "one marker per step is created")

	var cars := get_tree().get_nodes_in_group("cars")
	if cars.is_empty():
		_check(false, "vehicle failure test needs a drivable car")
		return
	var car_count := cars.size()
	player.enter_vehicle(cars[0] as Vehicle)
	await _wait_frames(2)
	_check(player.in_vehicle, "vehicle step observes a driver")
	player.exit_vehicle()
	await _wait_frames(3)
	_check(target.failed, "leaving the vehicle fails the mission")
	_check(target.failure_reason.contains("vehicle"), "vehicle failure names the reason")
	_check(not target.markers[0].visible, "markers hide while failed")

	var start_money := GameState.money
	player.global_position = Vector3.ZERO
	_check(target.retry_mission(), "retry resumes a failed mission")
	_check(not target.failed and target.state == "drive", "retry restores the active step")
	_check(
		player.global_position.distance_to(Vector3(18.0, 0.2, 72.0)) < 0.3,
		"retry restores the checkpoint position"
	)
	_check(player.health == PlayerController.MAX_HEALTH, "retry restores full health")
	_check(target.markers.size() == 2, "retry does not duplicate markers")
	_check(get_tree().get_nodes_in_group("cars").size() == car_count, "retry does not duplicate cars")
	_check(GameState.money == start_money, "retry does not pay the reward")

	player.global_position = target.current_target_position() + Vector3(0, 0.2, 0)
	await _wait_frames(2)
	_interact(target)
	_check(target.state == "timed", "finishing an objective advances the checkpoint mission")
	_check(target.checkpoint_step == "timed", "the active step is recorded in the checkpoint")
	_check(
		target.checkpoint_position.distance_to(target.get_step_position("drive")) < 0.1,
		"the completed objective sets the checkpoint position"
	)

	await get_tree().create_timer(1.15).timeout
	await _wait_frames(2)
	_check(target.failed, "a step timeout fails the mission")
	_check(target.failure_reason.contains("time"), "timeout failure names the reason")

	_check(target.retry_mission(), "retry resumes after a timeout")
	_check(target.state == "timed", "timeout retry restores the timed step")
	_check(target.step_time_left > 0.5, "retry resets the step timer")
	_check(
		target.checkpoint_position.distance_to(target.get_step_position("drive")) < 0.1,
		"retry uses the objective checkpoint"
	)

	var money_before := GameState.money
	player.global_position = target.current_target_position() + Vector3(0, 0.2, 0)
	await _wait_frames(1)
	_interact(target)
	_check(target.state == "done", "checkpoint mission completes after retry")
	_check(GameState.money == money_before + 10, "checkpoint mission pays once")
	_check(not target.retry_mission(), "retry is ignored after completion")
	_check(GameState.money == money_before + 10, "post-completion retry pays nothing")


func _check_save_v2(target: MissionManager, safehouse: Safehouse) -> void:
	# v1 migration fixture.
	_clean_save()
	SaveManager.set_current_slot(1)
	var fixture_text := FileAccess.get_file_as_string(
		"res://tests/fixtures/saves/v1_savegame.json"
	)
	_check(not fixture_text.is_empty(), "v1 migration fixture exists")
	var legacy_file := FileAccess.open(SaveManager.get_legacy_path(), FileAccess.WRITE)
	if legacy_file == null:
		_check(false, "could not write the v1 migration fixture")
		return
	legacy_file.store_string(fixture_text)
	legacy_file.close()
	_check(SaveManager.migrate_legacy_save(), "v1 save migrates into slot 1")
	_check(
		FileAccess.file_exists(SaveManager.get_slot_path(1)),
		"migration writes slot 1"
	)
	_check(
		not FileAccess.file_exists(SaveManager.get_legacy_path()),
		"migration archives the legacy file"
	)
	_check(
		FileAccess.file_exists(SaveManager.get_legacy_path() + ".migrated"),
		"legacy archive is kept"
	)
	var migrated: Dictionary = SaveManager.get_slot_metadata(1)
	_check(int(migrated.get("money", 0)) == 999, "migrated metadata keeps cash")
	_check(str(migrated.get("mission_id", "")) == "first_job", "migrated metadata keeps the mission id")
	_check(str(migrated.get("mission_title", "")) == "first_job", "migrated metadata falls back to the mission id")
	_check(str(migrated.get("mission_state", "")) == "deliver", "migrated metadata keeps the step")
	_check(SaveManager.load_game(1), "migrated slot 1 loads")
	await _wait_frames(2)
	_check(GameState.money == 999, "migration preserves cash on load")
	_check(target.state == "deliver", "migration preserves mission state on load")
	_check(
		player.global_position.distance_to(Vector3(18.0, 0.2, 16.0)) < 0.5,
		"migration preserves player position"
	)
	_check(is_equal_approx(player.health, 87.0), "migration preserves health")

	var thumb_path := SaveManager.get_thumbnail_path(1)
	var thumb := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	thumb.fill(Color("#45E0D0"))
	_check(thumb.save_png(thumb_path) == OK, "test thumbnail writes")
	var with_thumb: Dictionary = SaveManager.get_slot_metadata(1)
	_check(
		str(with_thumb.get("thumbnail", "")) == thumb_path,
		"slot metadata includes the thumbnail path"
	)

	# Manual slots, metadata, backups, and recovery.
	GameState.set_money(1234)
	SaveManager.playtime_seconds = 123.5
	_check(target.start_mission("res://data/missions/first_job.json"), "First Job restarts for slot tests")
	_check(SaveManager.save_game(2), "save writes slot 2")
	var slot_two: Dictionary = SaveManager.get_slot_metadata(2)
	_check(int(slot_two.get("money", 0)) == 1234, "slot 2 metadata matches saved cash")
	_check(str(slot_two.get("mission_title", "")) == "First Job", "slot 2 metadata has the title")
	_check(str(slot_two.get("mission_state", "")) == "pickup", "slot 2 metadata has the step")
	_check(int(slot_two.get("slot", -1)) == 2, "slot metadata reports its slot")
	_check(
		float(slot_two.get("playtime_seconds", 0.0)) >= 123.5,
		"slot metadata includes playtime"
	)
	_check(
		int((SaveManager.get_slot_metadata(1) as Dictionary).get("money", 0)) == 999,
		"saving slot 2 leaves slot 1 untouched"
	)

	GameState.set_money(4321)
	_check(SaveManager.save_game(2), "slot 2 can be overwritten")
	_check(
		FileAccess.file_exists(SaveManager.get_backup_path(2)),
		"overwriting a slot keeps a backup"
	)
	var backup_data: Dictionary = SaveManager._read_json_file(SaveManager.get_backup_path(2))
	_check(int(backup_data.get("money", 0)) == 1234, "backup holds the previous save")
	var slot_two_new: Dictionary = SaveManager.get_slot_metadata(2)
	_check(int(slot_two_new.get("money", 0)) == 4321, "slot metadata follows the new save")

	var corrupt := FileAccess.open(SaveManager.get_slot_path(2), FileAccess.WRITE)
	corrupt.store_string("{ this is not json")
	corrupt.close()
	var recovered: Dictionary = SaveManager.get_slot_metadata(2)
	_check(bool(recovered.get("exists", false)), "corrupt slot recovers from backup")
	_check(bool(recovered.get("recovered", false)), "metadata reports backup recovery")
	_check(int(recovered.get("money", 0)) == 1234, "backup restores the previous cash")
	_check(SaveManager.load_game(2), "loading a corrupt slot falls back to backup")
	await _wait_frames(2)
	_check(GameState.money == 1234, "backup recovery restores the game")
	var repaired: Dictionary = SaveManager._read_json_file(SaveManager.get_slot_path(2))
	_check(int(repaired.get("money", 0)) == 1234, "loading repairs the corrupt slot")

	# Simulated kill after the temp write, before the slot replace.
	GameState.set_money(555)
	_check(SaveManager.save_game(3), "slot 3 saves before the interruption test")
	GameState.set_money(777)
	SaveManager.interrupt_before_replace = true
	_check(not SaveManager.save_game(3, true), "interrupted save reports failure")
	_check(
		FileAccess.file_exists(SaveManager.get_slot_path(3) + ".tmp"),
		"interrupted save leaves a temp file"
	)
	var slot_three: Dictionary = SaveManager._read_json_file(SaveManager.get_slot_path(3))
	_check(int(slot_three.get("money", 0)) == 555, "interrupted save leaves the old slot intact")
	_check(SaveManager.load_game(3), "the old slot still loads after an interruption")
	await _wait_frames(2)
	_check(GameState.money == 555, "interruption preserves the old game state")
	GameState.set_money(777)
	_check(SaveManager.save_game(3), "saving again after an interruption succeeds")
	_check(
		not FileAccess.file_exists(SaveManager.get_slot_path(3) + ".tmp"),
		"a completed save removes the temp file"
	)

	# Metadata must describe the file that will be loaded.
	var slot_three_data: Dictionary = SaveManager._read_json_file(SaveManager.get_slot_path(3))
	var slot_three_meta: Dictionary = SaveManager.get_slot_metadata(3)
	var slot_three_mission: Dictionary = slot_three_data.get("mission", {})
	_check(int(slot_three_meta.get("money", 0)) == int(slot_three_data.get("money", -1)), "metadata cash matches the file")
	_check(
		str(slot_three_meta.get("mission_title", "")) == str(slot_three_mission.get("mission_title", "")),
		"metadata title matches the file"
	)
	var slots := SaveManager.list_slots(true)
	_check(slots.size() == 4, "slot list includes autosave and three manual slots")
	var slot_ids: Array[int] = []
	for item in slots:
		slot_ids.append(int(item.get("slot", -1)))
	_check(slot_ids == [0, 1, 2, 3], "slot list is ordered autosave then manual")
	_check(not bool(slots[0].get("exists", true)), "autosave starts empty")
	var manual_before: Dictionary = SaveManager._read_json_file(SaveManager.get_slot_path(1))

	# Autosave on mission transitions.
	SaveManager.autosave_enabled = true
	var autosaves := SaveManager.autosave_count
	_check(target.start_mission("res://data/missions/first_job.json"), "mission restarts for autosave tests")
	_check(SaveManager.autosave_count == autosaves + 1, "mission start autosaves")
	var auto_meta: Dictionary = SaveManager.get_slot_metadata(0)
	_check(bool(auto_meta.get("exists", false)), "mission start writes the autosave slot")
	_check(str(auto_meta.get("mission_id", "")) == "first_job", "autosave stores the mission id")
	_check(str(auto_meta.get("mission_state", "")) == "pickup", "autosave stores the active step")
	var money_before_complete := GameState.money
	target._complete()
	_check(SaveManager.autosave_count == autosaves + 2, "mission completion autosaves")
	auto_meta = SaveManager.get_slot_metadata(0)
	_check(str(auto_meta.get("mission_state", "")) == "done", "completion autosave stores the finished state")
	GameState.set_money(money_before_complete)

	# Safehouse entry autosaves, and leaving re-arms the trigger.
	if safehouse == null:
		_check(false, "safehouse autosave test needs the safehouse node")
	else:
		var before_safehouse := SaveManager.autosave_count
		player.global_position = safehouse.global_position + Vector3(0.0, 0.2, 0.0)
		await _wait_physics(5)
		_check(
			SaveManager.autosave_count == before_safehouse + 1,
			"entering the safehouse autosaves"
		)
		_check(
			bool((SaveManager.get_slot_metadata(0) as Dictionary).get("exists", false)),
			"safehouse autosave writes the autosave slot"
		)
		player.global_position = PlayerController.SPAWN_POSITION + Vector3(0.0, 0.2, 0.0)
		await _wait_physics(5)
		player.global_position = safehouse.global_position + Vector3(0.0, 0.2, 0.0)
		await _wait_physics(5)
		_check(
			SaveManager.autosave_count == before_safehouse + 2,
			"re-entering the safehouse autosaves again"
		)

	var manual_after: Dictionary = SaveManager._read_json_file(SaveManager.get_slot_path(1))
	_check(
		int(manual_after.get("money", -1)) == int(manual_before.get("money", -2)),
		"autosave leaves manual slot contents untouched"
	)

	# Leave the session in a clean, ordinary state for later tests.
	SaveManager.autosave_enabled = false
	SaveManager.set_current_slot(1)
	GameState.set_money(750)
	player.restore_health()
	player.global_position = PlayerController.SPAWN_POSITION
	target.start_mission("res://data/missions/first_job.json")
	await _wait_frames(2)


## Light economy wiring in the main scene. The dedicated economy suite covers
## prices, reserve caps, repair quotes, rest, and persistence.
func _check_economy_wiring(
	ammo_shop: ServicePoint,
	garage: ServicePoint,
	car_lot: ServicePoint,
	vehicle_garage: VehicleGarage,
	delivery_job: DeliveryJob,
	theft_job: TheftJob,
	intimidation_job: IntimidationJob,
	hud_ref: HUD
) -> void:
	var police := scene.get_node_or_null("Police") as PoliceDirector
	if (
		ammo_shop == null
		or garage == null
		or car_lot == null
		or vehicle_garage == null
		or delivery_job == null
		or theft_job == null
		or intimidation_job == null
		or police == null
		or hud_ref == null
	):
		_check(false, "economy wiring has its scene pieces")
		return
	_check(
		ammo_shop.kind == ServicePoint.Kind.AMMO
		and garage.kind == ServicePoint.Kind.GARAGE
		and car_lot.kind == ServicePoint.Kind.CAR_LOT,
		"economy services are wired to the right kinds"
	)
	_check(
		car_lot.vehicle_garage == vehicle_garage and vehicle_garage.is_in_group("vehicle_garage"),
		"the car lot sells through the registered vehicle garage"
	)
	_check(not vehicle_garage.owned, "the smoke scene starts without an owned car")
	player.restore_health()
	player.firearm.debug_set_ammo(12, 48)
	GameState.set_money(500)
	player.global_position = ammo_shop.global_position + Vector3(0.0, 0.2, 1.0)
	await _wait_frames(3)
	_check(hud_ref.prompt_label.text.contains("Buy 24 rounds"), "the ammo shop shows its prompt")
	var event := InputEventAction.new()
	event.action = "interact"
	event.pressed = true
	get_viewport().push_input(event)
	await _wait_frames(2)
	var shop_menu := get_tree().get_first_node_in_group("shop_menu") as ShopMenu
	_check(shop_menu != null and shop_menu.is_open(), "the ammo shop opens the shop panel")
	if shop_menu != null:
		shop_menu.activate_offer("ammo")
		shop_menu.close()
	await _wait_frames(2)
	_check(player.firearm.reserve == 72, "the ammo shop adds reserve rounds")
	_check(GameState.money == 420, "the ammo shop charges the pack price")
	GameState.set_money(750)
	player.firearm.debug_set_ammo(12, 48)

	# A courier run starts, pays exactly once at the drop, and leaves the board
	# ready for the next run.
	delivery_job.load_save_data({})
	player.global_position = delivery_job.global_position + Vector3(0.0, 0.2, 1.0)
	await _wait_frames(3)
	_check(
		hud_ref.prompt_label.text.contains("Start courier run"),
		"the courier board shows its prompt"
	)
	get_viewport().push_input(event)
	await _wait_frames(3)
	_check(delivery_job.active, "the courier board starts a run")
	_check(
		hud_ref.objective_label.text.contains("Courier run — $200"),
		"the courier objective overrides the mission panel"
	)
	var courier_money := GameState.money
	player.global_position = delivery_job.destination_position() + Vector3(0.0, 0.2, 0.0)
	await _wait_frames(3)
	get_viewport().push_input(event)
	await _wait_frames(2)
	_check(not delivery_job.active, "the courier delivery closes the run")
	_check(GameState.money == courier_money + DeliveryJob.PAYOUT, "the courier run pays its payout")
	_check(delivery_job.completed_runs == 1, "the courier board records the delivery")
	GameState.set_money(750)

	# A theft spawns a marked car, trips the alarm, and pays at the lock-up.
	theft_job.load_save_data({})
	player.global_position = theft_job.global_position + Vector3(-1.5, 0.2, 0.0)
	await _wait_frames(3)
	_check(
		hud_ref.prompt_label.text.contains("Start theft job"),
		"the chop shop shows its prompt"
	)
	get_viewport().push_input(event)
	await _wait_frames(3)
	_check(theft_job.active, "the chop shop starts a theft")
	_check(
		hud_ref.objective_label.text.contains("Theft — $350"),
		"the theft objective overrides the mission panel"
	)
	var theft_target := theft_job.target_car
	_check(theft_target != null, "the chop shop spawns a target car")
	if theft_target != null:
		player.enter_vehicle(theft_target)
		await _wait_frames(3)
		_check(theft_job.alarm, "entering the theft target trips the alarm")
		police.clear_heat()
		theft_target.global_position = theft_job.global_position + Vector3(4.0, 0.05, 0.0)
		theft_target.rotation = Vector3.ZERO
		theft_target.speed = 0.0
		await _wait_physics(4)
		await _wait_frames(3)
		var theft_money := GameState.money
		get_viewport().push_input(event)
		await _wait_frames(3)
		_check(not theft_job.active, "the lock-up closes the theft")
		_check(
			GameState.money == theft_money + TheftJob.PAYOUT,
			"the theft pays its payout"
		)
		_check(theft_job.completed_runs == 1, "the chop shop records the theft")
	theft_job.load_save_data({})

	# A shakedown spawns a debtor and pays once after sustained pressure.
	intimidation_job.load_save_data({})
	player.global_position = intimidation_job.global_position + Vector3(1.0, 0.2, 1.0)
	await _wait_frames(3)
	_check(
		hud_ref.prompt_label.text.contains("Start shakedown"),
		"the shakedown board shows its prompt"
	)
	get_viewport().push_input(event)
	await _wait_frames(3)
	_check(intimidation_job.active, "the shakedown board starts a run")
	_check(
		hud_ref.objective_label.text.contains("Shakedown — $300"),
		"the shakedown objective overrides the mission panel"
	)
	var shakedown_target := intimidation_job.target
	_check(shakedown_target != null, "the shakedown board spawns a debtor")
	if shakedown_target != null:
		player.global_position = shakedown_target.global_position + Vector3(0.0, 0.2, 2.0)
		await _wait_frames(3)
		player.firearm.set_armed(true)
		Input.action_press("block")
		await _wait_physics(5)
		var shakedown_money := GameState.money
		intimidation_job.pressure = IntimidationJob.PRESSURE_TIME - 0.05
		await _wait_physics(6)
		await _wait_frames(3)
		_check(not intimidation_job.active, "the completed hold closes the shakedown")
		_check(
			GameState.money == shakedown_money + IntimidationJob.PAYOUT,
			"the shakedown pays its payout"
		)
		_check(intimidation_job.completed_runs == 1, "the shakedown board records the collection")
		_check(
			police.total_heat() >= IntimidationJob.HEAT - 1.0,
			"the completed shakedown reports police heat"
		)
	Input.action_release("block")
	player.firearm.set_armed(false)
	intimidation_job.load_save_data({})
	GameState.set_money(750)
	police.clear_heat()
	player.global_position = PlayerController.SPAWN_POSITION
	await _wait_frames(3)


func _check_checkpoint_save(target: MissionManager) -> void:
	player.global_position = (
		target.get_step_position("pickup") + Vector3(0.0, 0.2, 0.0)
	)
	await _wait_frames(2)
	var started := target.start_mission("res://data/missions/first_job.json")
	_check(started, "First Job restarts for the checkpoint save")
	player.global_position = target.current_target_position() + Vector3(0, 0.2, 0)
	await _wait_frames(2)
	_interact(target)
	_check(target.state == "deliver", "checkpoint save starts after pickup")
	_check(target.checkpoint_step == "deliver", "checkpoint records the active step")
	_check(
		target.checkpoint_position.distance_to(target.get_step_position("pickup")) < 0.1,
		"checkpoint records the pickup position"
	)
	var saved_checkpoint := target.checkpoint_position

	save_manager.save_game()
	await _wait_frames(2)
	_check(
		not FileAccess.file_exists(save_manager.get_thumbnail_path(1)),
		"headless save clears a stale thumbnail"
	)
	target.start_mission("res://data/missions/first_job.json")
	_check(target.state == "pickup", "live mission reset before load")
	save_manager.load_game()
	await _wait_frames(2)
	_check(target.state == "deliver", "load restores the mid-mission step")
	_check(target.checkpoint_step == "deliver", "load restores the checkpoint step")
	_check(
		target.checkpoint_position.distance_to(saved_checkpoint) < 0.01,
		"load restores the checkpoint position"
	)


func _check_mission_death(target: MissionManager) -> void:
	if player.in_vehicle:
		player.exit_vehicle()
	player.global_position = Vector3(18.0, 0.2, 72.0)
	player.health = PlayerController.MAX_HEALTH
	await _wait_frames(2)
	var started := target.start_mission("res://data/missions/first_job.json")
	_check(started, "First Job starts for the death test")
	var checkpoint := target.checkpoint_position

	player.health = 10.0
	player.hit_by_vehicle(Vector3.ZERO, 25.0)
	await _wait_frames(3)
	_check(target.failed, "death fails the active mission")
	_check(target.failure_reason.contains("knocked out"), "death failure names the reason")
	var death_wait := int(ceil(PlayerController.DEATH_DELAY * Engine.physics_ticks_per_second)) + 5
	await _wait_physics(death_wait)
	_check(player.health == PlayerController.MAX_HEALTH, "respawn restores health before retry")
	_check(target.retry_mission(), "retry after death restores the mission")
	_check(target.state == "pickup", "death retry restores the active step")
	_check(
		player.global_position.distance_to(checkpoint) < 0.3,
		"death retry restores the checkpoint"
	)


## Simulated-controller acceptance pass: left-stick movement, gamepad-only
## interaction, and First Job completion with no keyboard or action shortcut.
func _check_gamepad_mission() -> void:
	GameState.set_money(GameState.STARTING_MONEY)
	player.teleport_to(PlayerController.SPAWN_POSITION)
	await _wait_physics(3)
	_check(mission.start_mission("res://data/missions/first_job.json"), "First Job starts for the gamepad pass")

	var start := player.global_position
	var stick := InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_LEFT_Y
	stick.axis_value = -1.0
	Input.parse_input_event(stick)
	await _wait_physics(20)
	var release := InputEventJoypadMotion.new()
	release.axis = JOY_AXIS_LEFT_Y
	release.axis_value = 0.0
	Input.parse_input_event(release)
	await _wait_physics(2)
	_check(player.global_position.distance_to(start) > 0.5, "left stick walks the player")
	_check(InputGlyphs.is_gamepad(), "gamepad motion switches glyphs to controller")

	player.teleport_to(mission.current_target_position() + Vector3(0, 0.2, 0))
	await _wait_frames(3)
	await _pad_press(JOY_BUTTON_X)
	await _wait_frames(3)
	_check(mission.state == "deliver", "gamepad X advances the pickup")

	player.teleport_to(mission.current_target_position() + Vector3(0, 0.2, 0))
	await _wait_frames(3)
	await _pad_press(JOY_BUTTON_X)
	await _wait_frames(3)
	_check(mission.state == "done", "gamepad X completes First Job")
	_check(GameState.money == 750, "gamepad completion pays the reward")


## Sends a real joypad button press/release through the input pipeline so the
## action map, glyph tracker, and unhandled-input handlers all see it.
func _pad_press(button: int) -> void:
	var down := InputEventJoypadButton.new()
	down.button_index = button
	down.pressed = true
	Input.parse_input_event(down)
	await get_tree().process_frame
	var up := InputEventJoypadButton.new()
	up.button_index = button
	up.pressed = false
	Input.parse_input_event(up)
	await get_tree().process_frame


func _wait_frames(count: int) -> void:
	for index in count:
		await get_tree().process_frame


func _wait_physics(count: int) -> void:
	for index in count:
		await get_tree().physics_frame


func _check(condition: bool, label: String) -> void:
	check_count += 1
	if condition:
		print("[PASS] %s" % label)
	else:
		failures += 1
		push_error("[FAIL] %s" % label)


func _clean_save() -> void:
	_remove_tree(ProjectSettings.globalize_path(SaveManager.get_save_dir()))
	for path in [
		SaveManager.get_legacy_path(),
		SaveManager.get_legacy_path() + ".migrated",
	]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for file in dir.get_files():
		dir.remove(file)
	for subdir in dir.get_directories():
		_remove_tree(path.path_join(subdir))
	DirAccess.remove_absolute(path)
