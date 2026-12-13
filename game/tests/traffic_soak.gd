extends Node
## Manual city soak: ambient traffic (lane turns, signals, intersection
## reservations, mutual collision) and pedestrians (sidewalk graph, crosswalks,
## idle variation, parked-car clearance). Fails if fewer than three cars or six
## pedestrians move in any 0.5 s window, if traffic takes fewer than three turns,
## if a car escapes the city bounds, or if a pedestrian enters a building.
## Runs of a minute or longer must also record a traffic signal stop and a
## pedestrian crossing.
##
## Run the default 30 s gate with:
##   Godot --headless --path game res://tests/traffic_soak.tscn
##
## Run the 10-minute unattended acceptance check with:
##   Godot --headless --path game res://tests/traffic_soak.tscn -- --soak-seconds=600
## Add --fixed-fps 60 to simulate the same number of physics ticks without
## waiting in real time.

const DEFAULT_SECONDS := 30
const MIN_MOVING_CARS := 3
const MIN_MOVING_PEDESTRIANS := 6

var _traffic: Array[Node] = []
var _traffic_last: Array[Vector3] = []
var _pedestrians: Array[Node] = []
var _pedestrian_last: Array[Vector3] = []
var _duration := DEFAULT_SECONDS
var _city: CityGenerator = null


func _ready() -> void:
	# The soak measures the base traffic and crowd, not ambient incidents. A
	# redirected save root also keeps the street-event scheduler idle so a race
	# cannot queue cars in a lane during a measurement window.
	SaveManager.use_test_storage()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--soak-seconds="):
			_duration = maxi(30, int(argument.get_slice("=", 1)))

	var packed := load("res://scenes/main.tscn") as PackedScene
	add_child(packed.instantiate())
	await _wait_physics(90)

	_city = find_child("City", true, false) as CityGenerator
	_traffic = get_tree().get_nodes_in_group("traffic")
	for node in _traffic:
		_traffic_last.append((node as Node3D).global_position)
	_pedestrians = get_tree().get_nodes_in_group("pedestrians")
	for node in _pedestrians:
		_pedestrian_last.append((node as Node3D).global_position)

	var windows := _duration * 2
	var stalled_windows := 0
	var ped_stalled_windows := 0
	var ped_outside := false
	var ped_inside_building := false

	# Deterministic obstruction check before the ambient soak windows. It uses
	# an empty lane outside the city so signal phases and passing traffic cannot
	# mask a car that fails to detour.
	if not (await _check_forced_detour()):
		stalled_windows += 1

	for window in windows:
		await _wait_physics(30)

		var moving := 0
		for index in _traffic.size():
			var node := _traffic[index] as Node3D
			if node.global_position.distance_to(_traffic_last[index]) > 1.0:
				moving += 1
			_traffic_last[index] = node.global_position
		if moving < MIN_MOVING_CARS:
			stalled_windows += 1
			print("[SOAK] window %d: only %d of %d cars moving" % [window, moving, _traffic.size()])

		var ped_moving := 0
		for index in _pedestrians.size():
			var node := _pedestrians[index] as Node3D
			if node.global_position.distance_to(_pedestrian_last[index]) > 0.3:
				ped_moving += 1
			_pedestrian_last[index] = node.global_position
			if absf(node.global_position.x) > CityGenerator.CITY_EXTENT + 1.0 \
				or absf(node.global_position.z) > CityGenerator.CITY_EXTENT + 1.0:
				ped_outside = true
			if _inside_building(node.global_position) and _cell_loaded(node.global_position):
				ped_inside_building = true
		if ped_moving < MIN_MOVING_PEDESTRIANS:
			ped_stalled_windows += 1
			print(
				"[SOAK] window %d: only %d of %d pedestrians moving"
				% [window, ped_moving, _pedestrians.size()]
			)

	var turns := 0
	var signal_stops := 0
	var detours := 0
	var recoveries := 0
	var inside_bounds := true
	for node in _traffic:
		var car := node as TrafficCar
		turns += car.turns_taken
		signal_stops += car.signal_stops
		detours += car.detours_taken
		recoveries += car.stuck_recoveries
		if absf(car.global_position.x) > car.bounds + 1.0 \
			or absf(car.global_position.z) > car.bounds + 1.0:
			inside_bounds = false

	var crossings := 0
	for node in _pedestrians:
		var pedestrian := node as Pedestrian
		crossings += pedestrian.crossings_made

	if turns < 3:
		stalled_windows += 1
		print("[SOAK] only %d turns taken; traffic is not navigating the grid" % turns)
	if _duration >= 60 and signal_stops < 1:
		stalled_windows += 1
		print("[SOAK] no signal stops in %d s; lights are not affecting traffic" % _duration)
	if not inside_bounds:
		stalled_windows += 1
		print("[SOAK] a car escaped the city bounds")
	if _duration >= 60 and crossings < 1:
		ped_stalled_windows += 1
		print("[SOAK] no pedestrian crossings in %d s; routes are not leaving blocks" % _duration)
	if ped_outside:
		ped_stalled_windows += 1
		print("[SOAK] a pedestrian escaped the city bounds")
	if ped_inside_building:
		ped_stalled_windows += 1
		print("[SOAK] a pedestrian entered a building footprint")

	print(
		"[SOAK] %d s complete; stalled windows=%d, turns=%d, signal stops=%d, detours=%d, recoveries=%d"
		% [_duration, stalled_windows, turns, signal_stops, detours, recoveries]
	)
	print(
		"[SOAK] pedestrians=%d; ped stalled windows=%d, crossings=%d"
		% [_pedestrians.size(), ped_stalled_windows, crossings]
	)
	get_tree().quit(0 if stalled_windows == 0 and ped_stalled_windows == 0 else 1)


## Put one car-sized obstruction in a car's lane and require it to shift out,
## pass, and rejoin rather than queueing behind the block forever.
func _check_forced_detour() -> bool:
	var probe := TrafficCar.new()
	probe.road_centers = [900.0, 954.0, 1008.0]
	probe.setup(Vector3.RIGHT, Vector3(846, 0.05, 903), 10.0, Color.WHITE, 2000.0)
	add_child(probe)

	var blocker := StaticBody3D.new()
	blocker.position = Vector3(860, 0.6, 903)
	blocker.collision_layer = 1
	blocker.collision_mask = 0
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(4.3, 1.2, 1.8)
	collision.shape = shape
	blocker.add_child(collision)
	add_child(blocker)

	var passed := false
	for step in 300:
		await _wait_physics(1)
		if probe.global_position.x > 866.0:
			passed = true
			break

	var detoured := probe.detours_taken >= 1
	print(
		"[SOAK] forced detour: detours=%d, passed=%s, recoveries=%d"
		% [probe.detours_taken, passed, probe.stuck_recoveries]
	)
	probe.queue_free()
	blocker.queue_free()
	await _wait_physics(2)
	return detoured and passed


func _inside_building(position: Vector3) -> bool:
	return _city != null and _city.is_inside_building(position, 0.2)


## Cells without resident geometry have no building collision. A walker there
## is invisible; the city rescues it when the cell loads.
func _cell_loaded(position: Vector3) -> bool:
	if _city == null or _city.streamer == null:
		return true
	return _city.streamer.is_loaded(_city.cell_coord_at(position))


func _wait_physics(count: int) -> void:
	for index in count:
		await get_tree().physics_frame
