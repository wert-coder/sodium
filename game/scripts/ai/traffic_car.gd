class_name TrafficCar
extends Vehicle
## Ambient traffic that can also be carjacked.
##
## While unoccupied it follows lane waypoints through a small road graph, turns
## at intersections, stops at signals, reserves intersections to avoid gridlock,
## and wraps at the city edge. Once the player enters, the AI path and sensor are
## released, the driver is ejected as a fleeing pedestrian, and the same shared
## [Vehicle] driving loop used by parked cars takes over.

const PedestrianScript := preload("res://scripts/ai/pedestrian.gd")

const LANE_OFFSET := 3.0
const SENSOR_LENGTH := 9.0
const CRUISE_ACCELERATION := 7.0
const BRAKE_DECELERATION := 26.0
const STEER_ACCELERATION := 24.0
const STEER_RATE := 8.0
const TURN_LIMIT := 6.5
const APPROACH_DISTANCE := 10.0
const EXIT_DISTANCE := 10.0
const RESERVE_DISTANCE := 20.0
const TURN_SPEED_DISTANCE := 17.0
const STOP_DISTANCE := APPROACH_DISTANCE
const SIGNAL_COMMIT_DISTANCE := 13.0

var direction := Vector3.RIGHT
var body_color := Color(0.55, 0.55, 0.58)
var driver_color := Color(0.2, 0.24, 0.32)
var cruise_speed := 10.0
var bounds := 140.0
var road_centers: Array[float] = []
var sidewalk_graph: SidewalkGraph = null
var director: TrafficDirector = null
var turns_taken := 0
var signal_stops := 0
var current_signal_state := TrafficDirector.LIGHT_GREEN
var carjacked := false
var carjack_announced := false
var _abandoned := false
var _sensor: RayCast3D
var _taillight_material: StandardMaterial3D
var _driver_visual: Node3D = null
var _braking := false
var _rng := RandomNumberGenerator.new()

var _path: Array[Vector3] = []
var _next_direction := Vector3.ZERO
var _intersection_center := Vector3.ZERO
var _intersection_key := Vector2i(-1, -1)
var _has_reservation := false
var _waiting := false
var _was_signal_stopped := false


func setup(
	move_direction: Vector3,
	start_position: Vector3,
	move_speed: float,
	color: Color,
	bounds_value := 140.0
) -> void:
	direction = move_direction.normalized()
	position = start_position
	cruise_speed = move_speed
	body_color = color
	bounds = bounds_value


func _ready() -> void:
	collision_layer = 8
	# 1 world + 2 player + 4 drivable cars + 8 other traffic. The body hits the
	# player; only the forward sensor ignores them.
	collision_mask = 15
	add_to_group("traffic")
	_rng.seed = hash(Vector2i(int(position.x * 10.0), int(position.z * 10.0))) ^ int(cruise_speed * 1000.0)
	look_at(global_position + direction, Vector3.UP)
	_build_visual()
	_build_sensor()
	speed = cruise_speed
	_plan_next_leg()


func _build_visual() -> void:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = body_color
	paint.metallic = 0.35
	paint.roughness = 0.38

	var trim := StandardMaterial3D.new()
	trim.albedo_color = Color(0.10, 0.11, 0.13)
	trim.metallic = 0.2
	trim.roughness = 0.7

	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.06, 0.09, 0.12)
	glass.metallic = 0.6
	glass.roughness = 0.12

	_add_box("Chassis", Vector3(1.8, 0.42, 4.3), Vector3(0, 0.56, 0), paint)
	_add_box("Hood", Vector3(1.72, 0.12, 1.35), Vector3(0, 0.8, -1.35), paint)
	_add_box("Trunk", Vector3(1.72, 0.1, 1.05), Vector3(0, 0.79, 1.55), paint)
	_add_box("Cabin", Vector3(1.5, 0.5, 1.8), Vector3(0, 1.02, 0.05), glass)
	_add_box("Roof", Vector3(1.44, 0.09, 1.52), Vector3(0, 1.3, 0.05), paint)
	_add_driver_visual()
	_add_box("BumperFront", Vector3(1.86, 0.22, 0.3), Vector3(0, 0.42, -2.13), trim)
	_add_box("BumperRear", Vector3(1.86, 0.22, 0.3), Vector3(0, 0.42, 2.13), trim)
	_add_box("SkirtLeft", Vector3(0.12, 0.16, 2.6), Vector3(-0.9, 0.36, 0), trim)
	_add_box("SkirtRight", Vector3(0.12, 0.16, 2.6), Vector3(0.9, 0.36, 0), trim)

	var tyre := StandardMaterial3D.new()
	tyre.albedo_color = Color(0.025, 0.025, 0.03)
	tyre.roughness = 0.95
	for x in [-0.84, 0.84]:
		for z in [-1.3, 1.3]:
			var wheel := MeshInstance3D.new()
			var wheel_mesh := CylinderMesh.new()
			wheel_mesh.top_radius = 0.31
			wheel_mesh.bottom_radius = 0.31
			wheel_mesh.height = 0.24
			wheel_mesh.radial_segments = 12
			wheel.mesh = wheel_mesh
			wheel.material_override = tyre
			wheel.position = Vector3(x, 0.31, z)
			wheel.rotation.z = PI * 0.5
			add_child(wheel)

	var headlight := StandardMaterial3D.new()
	headlight.albedo_color = Color(1, 0.95, 0.8)
	headlight.emission_enabled = true
	headlight.emission = Color(1, 0.92, 0.7)
	headlight.emission_energy_multiplier = 4.0
	for x in [-0.55, 0.55]:
		_add_box("Headlight", Vector3(0.3, 0.13, 0.06), Vector3(x, 0.68, -2.16), headlight)

	_taillight_material = StandardMaterial3D.new()
	_taillight_material.albedo_color = Color(0.55, 0.03, 0.03)
	_taillight_material.emission_enabled = true
	_taillight_material.emission = Color(1, 0.04, 0.02)
	_taillight_material.emission_energy_multiplier = 2.0
	for x in [-0.58, 0.58]:
		_add_box("Taillight", Vector3(0.32, 0.12, 0.06), Vector3(x, 0.68, 2.16), _taillight_material)

	var beam := SpotLight3D.new()
	beam.position = Vector3(0, 0.7, -2.05)
	beam.rotation.x = -0.06
	beam.light_color = Color(1, 0.92, 0.76)
	beam.light_energy = 5.0
	beam.spot_range = 26.0
	beam.spot_angle = 32.0
	beam.shadow_enabled = false
	add_child(beam)

	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.8, 1.2, 4.3)
	collision.shape = shape
	collision.position.y = 0.6
	add_child(collision)


func _add_box(node_name: String, size: Vector3, box_position: Vector3, material: Material) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.name = node_name
	mesh.mesh = box
	mesh.material_override = material
	mesh.position = box_position
	add_child(mesh)
	return mesh


## A small driver silhouette inside the glass so an occupied traffic car reads
## as occupied. It disappears when the player pulls the driver out.
func _add_driver_visual() -> void:
	var coat := StandardMaterial3D.new()
	coat.albedo_color = driver_color
	coat.roughness = 0.9

	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.68, 0.52, 0.42)
	skin.roughness = 0.8

	_driver_visual = Node3D.new()
	_driver_visual.name = "DriverVisual"
	_driver_visual.position = Vector3(-0.34, 1.0, 0.12)
	add_child(_driver_visual)

	var torso := MeshInstance3D.new()
	var torso_mesh := CapsuleMesh.new()
	torso_mesh.radius = 0.17
	torso_mesh.height = 0.42
	torso.mesh = torso_mesh
	torso.material_override = coat
	_driver_visual.add_child(torso)

	var head := MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.14
	head_mesh.height = 0.28
	head.mesh = head_mesh
	head.material_override = skin
	head.position.y = 0.31
	_driver_visual.add_child(head)


func _build_sensor() -> void:
	_sensor = RayCast3D.new()
	_sensor.name = "ForwardSensor"
	_sensor.position = Vector3(0, 0.7, 0)
	_sensor.target_position = Vector3(0, 0, -SENSOR_LENGTH)
	# World + drivable cars + traffic. Layer 2 (player on foot) is deliberately
	# excluded so cars do not pre-brake for someone standing in the lane.
	_sensor.collision_mask = 13
	_sensor.exclude_parent = true
	_sensor.enabled = true
	add_child(_sensor)


func _physics_process(delta: float) -> void:
	if driver:
		_drive(delta)
		return
	if _abandoned:
		return
	if _path.is_empty():
		_plan_next_leg()
	if _path.is_empty():
		return

	var along := (_intersection_center - global_position).dot(direction)
	current_signal_state = _signal_state_for_approach()
	var hold_for_light := _must_stop_for_signal(along, current_signal_state)
	_update_reservation(along, hold_for_light)

	var target_speed := cruise_speed
	if _waiting:
		# Creep to the stop line, then hold until the intersection is granted.
		var gap := global_position.distance_to(_path[0])
		target_speed = clampf(gap * 0.8, 0.0, cruise_speed)
		if gap < 1.6:
			target_speed = 0.0
	elif not _inside_reserved_turn():
		if _sensor != null and _sensor.is_colliding():
			var gap := global_position.distance_to(_sensor.get_collision_point())
			target_speed = 0.0 if gap < 4.5 else cruise_speed * 0.3
	if _is_turning() and global_position.distance_to(_intersection_center) < TURN_SPEED_DISTANCE:
		target_speed = minf(target_speed, TURN_LIMIT)

	_braking = target_speed < speed - 0.1
	var rate := BRAKE_DECELERATION if target_speed < speed else CRUISE_ACCELERATION
	speed = move_toward(speed, target_speed, rate * delta)
	_set_brake_lights(_braking)

	var to_waypoint := _path[0] - global_position
	to_waypoint.y = 0.0
	if to_waypoint.length() < 1.2:
		_path.pop_front()
		if _path.is_empty():
			_complete_leg()
	else:
		var desired := to_waypoint.normalized() * speed
		velocity.x = move_toward(velocity.x, desired.x, STEER_ACCELERATION * delta)
		velocity.z = move_toward(velocity.z, desired.z, STEER_ACCELERATION * delta)
		if velocity.length_squared() > 0.25:
			rotation.y = lerp_angle(rotation.y, atan2(-velocity.x, -velocity.z), STEER_RATE * delta)

	velocity.y -= gravity * delta
	move_and_slide()
	_handle_player_impact()
	if _wrap_at_bounds():
		_plan_next_leg()


## Hands the car to the player: stop AI, release the intersection, hide the
## driver, and put a fleeing pedestrian on the pavement. The base class then
## starts the shared driving loop.
func set_driver(value: bool) -> void:
	if value and not driver:
		_become_player_car()
	super.set_driver(value)


func _become_player_car() -> void:
	if _abandoned:
		return
	_abandoned = true
	carjacked = true
	_release_reservation()
	_path.clear()
	_waiting = false
	_has_reservation = false
	remove_from_group("traffic")
	add_to_group("cars")
	collision_layer = 4
	if _sensor != null:
		_sensor.enabled = false
	if _driver_visual != null:
		_driver_visual.visible = false
	# Keep a little momentum, but make the first seconds controllable.
	speed = clampf(speed, 0.0, 6.0)
	_eject_driver()


## True once, on the first entry, so the HUD can announce the carjacking without
## repeating the toast every time the player re-enters the stolen car.
func consume_carjack_notice() -> bool:
	if not carjacked or carjack_announced:
		return false
	carjack_announced = true
	return true


func _eject_driver() -> void:
	if sidewalk_graph == null:
		return
	var door := global_position - global_transform.basis.x * 1.25 + Vector3.UP * 0.15
	var node := sidewalk_graph.nearest_node(door)
	if node < 0:
		return
	var walker := PedestrianScript.new()
	walker.setup(
		sidewalk_graph,
		node,
		_rng.randf_range(1.3, 1.7),
		driver_color,
		hash(Vector2i(int(global_position.x * 10.0), int(global_position.z * 10.0))) ^ 0x5F3759DF
	)
	var host := get_parent()
	if host == null:
		host = get_tree().current_scene
	if host != null:
		host.add_child(walker)
		walker.global_position = door
		walker.panic_from(global_position, 6.0)


###### Road graph ######

func _plan_next_leg() -> void:
	_path.clear()
	_release_reservation()
	_waiting = false
	_was_signal_stopped = false
	_intersection_key = Vector2i(-1, -1)

	if road_centers.is_empty():
		# Test probes and fallback mode: drive straight forever.
		_next_direction = direction
		_path.append(global_position + direction * 20.0)
		return

	var horizontal := absf(direction.x) > 0.1
	var sign_axis := signf(direction.x) if horizontal else signf(direction.z)
	var origin := global_position.x if horizontal else global_position.z
	var current_road := _nearest_road(
		global_position.z - LANE_OFFSET * signf(direction.x)
		if horizontal
		else global_position.x + LANE_OFFSET * signf(direction.z)
	)

	var candidates: Array[float] = []
	for road in road_centers:
		if (road - origin) * sign_axis > 12.0:
			candidates.append(road)
	if candidates.is_empty():
		# Beyond the last road line: teleport to the opposite edge, then plan
		# the first intersection from there.
		if horizontal:
			global_position.x = -bounds * sign_axis
		else:
			global_position.z = -bounds * sign_axis
		_plan_next_leg()
		return

	candidates.sort()
	var next_road: float = candidates[0] if sign_axis > 0.0 else candidates[-1]
	var center := (
		Vector3(next_road, 0.0, current_road)
		if horizontal
		else Vector3(current_road, 0.0, next_road)
	)
	_intersection_center = center
	_intersection_key = (
		Vector2i(_index_of(next_road), _index_of(current_road))
		if horizontal
		else Vector2i(_index_of(current_road), _index_of(next_road))
	)

	_next_direction = _choose_turn()
	var entry := center - direction * APPROACH_DISTANCE + _lane_offset(direction)
	var exit := center + _next_direction * EXIT_DISTANCE + _lane_offset(_next_direction)

	_path.append(entry)
	if _next_direction == direction:
		_path.append(exit)
	else:
		# Quadratic Bezier through the corner where the two lane lines meet.
		# This keeps turns on the road instead of cutting across the sidewalk.
		var control := (
			Vector3(exit.x, 0.0, entry.z)
			if horizontal
			else Vector3(entry.x, 0.0, exit.z)
		)
		_path.append(_bezier(entry, control, exit, 0.35))
		_path.append(_bezier(entry, control, exit, 0.7))
		_path.append(exit)


func _choose_turn() -> Vector3:
	var roll := _rng.randf()
	var result := direction
	if roll >= 0.55 and roll < 0.8:
		result = direction.rotated(Vector3.UP, -PI * 0.5)
	elif roll >= 0.8:
		result = direction.rotated(Vector3.UP, PI * 0.5)
	result = _snap_axis(result)
	if result != direction:
		turns_taken += 1
	return result


func _lane_offset(travel_direction: Vector3) -> Vector3:
	if absf(travel_direction.x) > 0.1:
		return Vector3(0, 0, LANE_OFFSET * signf(travel_direction.x))
	return Vector3(-LANE_OFFSET * signf(travel_direction.z), 0, 0)


func _bezier(a: Vector3, control: Vector3, b: Vector3, t: float) -> Vector3:
	var inverse := 1.0 - t
	return a * inverse * inverse + control * 2.0 * inverse * t + b * t * t


func _snap_axis(value: Vector3) -> Vector3:
	if absf(value.x) > absf(value.z):
		return Vector3(signf(value.x), 0, 0)
	return Vector3(0, 0, signf(value.z))


func _nearest_road(value: float) -> float:
	var best := road_centers[0]
	for road in road_centers:
		if absf(road - value) < absf(best - value):
			best = road
	return best


func _index_of(value: float) -> int:
	for index in road_centers.size():
		if is_equal_approx(road_centers[index], value):
			return index
	return 0


func _update_reservation(along: float, hold_for_light: bool) -> void:
	if _has_reservation:
		if hold_for_light:
			# Do not sit on the reservation while stopped at a red light: the
			# cross street needs it during its green.
			_release_reservation()
			_waiting = true
		else:
			_waiting = false
		_update_signal_stop(hold_for_light)
		return
	if hold_for_light:
		_waiting = true
		_update_signal_stop(true)
		return
	_update_signal_stop(false)
	if director == null:
		_waiting = false
		return
	if along > 0.0 and along < RESERVE_DISTANCE:
		if director.request(_intersection_key, self):
			_has_reservation = true
			_waiting = false
		else:
			_waiting = true
	else:
		_waiting = false


func _signal_state_for_approach() -> int:
	if director == null or _intersection_key.x < 0:
		return TrafficDirector.LIGHT_GREEN
	return director.light_state(_intersection_key, direction)


## Cars stop before the stop line on red, and on yellow unless they are close
## enough to clear the intersection safely.
func _must_stop_for_signal(along: float, state: int) -> bool:
	if along <= STOP_DISTANCE:
		return false
	if state == TrafficDirector.LIGHT_GREEN:
		return false
	if state == TrafficDirector.LIGHT_YELLOW:
		return along > SIGNAL_COMMIT_DISTANCE
	return true


func _update_signal_stop(active: bool) -> void:
	if active and not _was_signal_stopped:
		signal_stops += 1
	_was_signal_stopped = active


func _release_reservation() -> void:
	if _has_reservation and director != null:
		director.release(_intersection_key, self)
	_has_reservation = false


## Debug-facing snapshot of the leg in progress. The overlay reads this at
## 10 Hz while enabled; normal play never calls it.
func debug_leg() -> Dictionary:
	return {
		"path": _path.duplicate(),
		"waiting": _waiting,
		"braking": _braking,
		"signal": current_signal_state,
	}


func _inside_reserved_turn() -> bool:
	return _has_reservation and global_position.distance_to(_intersection_center) < 14.0


func _is_turning() -> bool:
	return _next_direction != direction


func _complete_leg() -> void:
	_release_reservation()
	_waiting = false
	direction = _next_direction
	_plan_next_leg()


func _exit_tree() -> void:
	_release_reservation()
	super._exit_tree()


###### Impacts and bounds ######

func _handle_player_impact() -> void:
	for index in get_slide_collision_count():
		var collider := get_slide_collision(index).get_collider()
		if collider is not PlayerController:
			continue
		var player := collider as PlayerController
		var push := player.global_position - global_position
		push.y = 0.0
		if push.length_squared() < 0.01:
			push = -global_transform.basis.z
		push = (push.normalized() + global_transform.basis.x * _rng.randf_range(-0.35, 0.35)).normalized()
		var impact := maxf(speed, 6.0)
		player.hit_by_vehicle(push * (5.0 + impact * 0.7) + Vector3.UP * 2.2, 8.0 + impact * 1.1)
		speed = minf(speed, 3.5)
		break


func _set_brake_lights(active: bool) -> void:
	if _taillight_material == null:
		return
	_taillight_material.emission_energy_multiplier = 5.0 if active else 2.0


func _wrap_at_bounds() -> bool:
	if absf(direction.x) > 0.1:
		if global_position.x > bounds:
			global_position.x = -bounds
			return true
		elif global_position.x < -bounds:
			global_position.x = bounds
			return true
	else:
		if global_position.z > bounds:
			global_position.z = -bounds
			return true
		elif global_position.z < -bounds:
			global_position.z = bounds
			return true
	return false
