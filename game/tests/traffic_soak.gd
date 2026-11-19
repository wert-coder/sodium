extends Node
## Manual soak check: ambient traffic with lane turns, signals, intersection
## reservations, and mutual collision. Fails if fewer than three cars move in
## any 0.5 s window, if fewer than three turns happen, if no car ever stops for
## a light on runs of a minute or longer, or if a car escapes the city bounds.
##
## Run the default 30 s gate with:
##   Godot --headless --path game res://tests/traffic_soak.tscn
##
## Run the 10-minute unattended acceptance check with:
##   Godot --headless --path game res://tests/traffic_soak.tscn -- --soak-seconds=600
## Add --fixed-fps 60 to simulate the same number of physics ticks without
## waiting in real time.

const DEFAULT_SECONDS := 30

var _traffic: Array[Node] = []
var _last: Array[Vector3] = []
var _duration := DEFAULT_SECONDS


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--soak-seconds="):
			_duration = maxi(30, int(argument.get_slice("=", 1)))

	var packed := load("res://scenes/main.tscn") as PackedScene
	add_child(packed.instantiate())
	await _wait_physics(90)

	_traffic = get_tree().get_nodes_in_group("traffic")
	for node in _traffic:
		_last.append((node as Node3D).global_position)

	var windows := _duration * 2
	var stalled_windows := 0
	for window in windows:
		await _wait_physics(30)
		var moving := 0
		for index in _traffic.size():
			var node := _traffic[index] as Node3D
			if node.global_position.distance_to(_last[index]) > 1.0:
				moving += 1
			_last[index] = node.global_position
		if moving < 3:
			stalled_windows += 1
			print("[SOAK] window %d: only %d of %d cars moving" % [window, moving, _traffic.size()])

	var turns := 0
	var signal_stops := 0
	var inside_bounds := true
	for node in _traffic:
		var car := node as TrafficCar
		turns += car.turns_taken
		signal_stops += car.signal_stops
		if absf(car.global_position.x) > TrafficCar.BOUNDS + 1.0 \
			or absf(car.global_position.z) > TrafficCar.BOUNDS + 1.0:
			inside_bounds = false

	if turns < 3:
		stalled_windows += 1
		print("[SOAK] only %d turns taken; traffic is not navigating the grid" % turns)
	if _duration >= 60 and signal_stops < 1:
		stalled_windows += 1
		print("[SOAK] no signal stops in %d s; lights are not affecting traffic" % _duration)
	if not inside_bounds:
		stalled_windows += 1
		print("[SOAK] a car escaped the city bounds")

	print(
		"[SOAK] %d s complete; stalled windows=%d, turns=%d, signal stops=%d"
		% [_duration, stalled_windows, turns, signal_stops]
	)
	get_tree().quit(0 if stalled_windows == 0 else 1)


func _wait_physics(count: int) -> void:
	for index in count:
		await get_tree().physics_frame
