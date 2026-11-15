extends Node
## Manual soak check: 30 simulated seconds of ambient traffic with lane turns,
## intersection reservations, and mutual collision. Fails if fewer than three
## cars move in any 0.5 s window, if fewer than three turns happen, or if a car
## escapes the city bounds. Run with:
##   Godot --headless --path game res://tests/traffic_soak.tscn

var _traffic: Array[Node] = []
var _last: Array[Vector3] = []


func _ready() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	add_child(packed.instantiate())
	await _wait_physics(90)

	_traffic = get_tree().get_nodes_in_group("traffic")
	for node in _traffic:
		_last.append((node as Node3D).global_position)

	var stalled_windows := 0
	for window in 60:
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
	var inside_bounds := true
	for node in _traffic:
		var car := node as TrafficCar
		turns += car.turns_taken
		if absf(car.global_position.x) > TrafficCar.BOUNDS + 1.0 \
			or absf(car.global_position.z) > TrafficCar.BOUNDS + 1.0:
			inside_bounds = false

	if turns < 3:
		stalled_windows += 1
		print("[SOAK] only %d turns taken; traffic is not navigating the grid" % turns)
	if not inside_bounds:
		stalled_windows += 1
		print("[SOAK] a car escaped the city bounds")

	print("[SOAK] 30 s complete; stalled windows=%d, turns=%d" % [stalled_windows, turns])
	get_tree().quit(0 if stalled_windows == 0 else 1)


func _wait_physics(count: int) -> void:
	for index in count:
		await get_tree().physics_frame
