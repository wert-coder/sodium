class_name Pedestrian
extends CharacterBody3D
## Ambient pedestrian that walks the shared sidewalk graph.
##
## Routes are A* searches over [SidewalkGraph], so leaving a block always uses a
## painted crosswalk. Local steering walks around the player and nearby cars;
## cars are also solid to pedestrians, so a parked car can never be phased
## through. Each pedestrian owns a seeded RNG so a fixed city seed produces the
## same destinations and pauses every run.

enum State { WALK, IDLE }

const PLAYER_AVOID_RADIUS := 2.2
const CAR_AVOID_RADIUS := 3.0
const MAX_AVOID_OFFSET := 0.8
const IDLE_CHANCE := 0.16
const ARRIVE_RADIUS := 0.45
const AVOID_REFRESH := 0.25
const CAR_COLLISION_MASK := 4 | 8
const FLOOR_HEIGHT_RATE := 1.2

var graph: SidewalkGraph = null
var walk_speed := 1.4
var idle_chance := IDLE_CHANCE
var jacket_color := Color(0.2, 0.24, 0.32)
var current_node := -1
var path: Array[int] = []
var path_index := 0
var state := State.WALK
var crossings_made := 0
var avoidance_offset := Vector3.ZERO

var _rng := RandomNumberGenerator.new()
var _idle_time := 0.0
var _idle_yaw := 0.0
var _avoid_timer := 0.0
var _avoid_phase := 0.0
var _nearby_cars: Array[Node3D] = []
var _player: Node3D = null


func setup(
	graph_ref: SidewalkGraph,
	start_node: int,
	speed: float,
	color: Color,
	seed_value: int
) -> void:
	graph = graph_ref
	current_node = start_node
	walk_speed = speed
	jacket_color = color
	_rng.seed = seed_value
	_avoid_phase = float(abs(seed_value) % 7) * 0.01
	if graph != null:
		position = graph.point(start_node)


func _ready() -> void:
	add_to_group("pedestrians")
	collision_layer = 16
	# Cars are solid to pedestrians. Pedestrians are not in the traffic or
	# player masks, so they never block a car or the player; they only steer
	# around both.
	collision_mask = CAR_COLLISION_MASK
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	_build_visual()
	_build_collision()
	if graph != null and current_node >= 0:
		_choose_destination()


func _build_visual() -> void:
	var coat := StandardMaterial3D.new()
	coat.albedo_color = jacket_color
	coat.roughness = 0.9

	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.3
	capsule.height = 1.1
	body.mesh = capsule
	body.material_override = coat
	body.position.y = 0.55
	add_child(body)

	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.68, 0.52, 0.42)
	skin.roughness = 0.8

	var head := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.2
	sphere.height = 0.4
	head.mesh = sphere
	head.material_override = skin
	head.position.y = 1.28
	add_child(head)

	var face := MeshInstance3D.new()
	var face_mesh := BoxMesh.new()
	face_mesh.size = Vector3(0.12, 0.04, 0.04)
	face.mesh = face_mesh
	face.material_override = skin
	face.position = Vector3(0, 1.28, -0.19)
	add_child(face)


func _build_collision() -> void:
	var collision := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.3
	shape.height = 1.2
	collision.shape = shape
	collision.position.y = 0.6
	add_child(collision)


func _physics_process(delta: float) -> void:
	if graph == null:
		return

	if state == State.IDLE:
		_tick_idle(delta)
		return

	if path.is_empty() or path_index >= path.size():
		_choose_destination()
		if path.is_empty():
			return

	var target := graph.point(path[path_index])
	var to_target := target - global_position
	to_target.y = 0.0
	if to_target.length() <= ARRIVE_RADIUS:
		_arrive_at_node()
		return

	var desired := to_target.normalized()
	avoidance_offset = _compute_avoidance(desired, delta)
	var direction := desired
	if avoidance_offset.length_squared() > 0.0001:
		direction = (desired + avoidance_offset).normalized()

	var speed := walk_speed
	if avoidance_offset.length() > 0.05:
		speed *= 0.85
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	velocity.y = 0.0
	move_and_slide()
	global_position.y = move_toward(
		global_position.y,
		graph.sidewalk_height(global_position),
		FLOOR_HEIGHT_RATE * delta
	)
	if direction.length_squared() > 0.001:
		rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), 8.0 * delta)


func _tick_idle(delta: float) -> void:
	velocity = Vector3.ZERO
	_idle_time -= delta
	rotation.y = lerp_angle(rotation.y, _idle_yaw, 2.0 * delta)
	if _idle_time > 0.0:
		return
	state = State.WALK
	if path_index >= path.size():
		_choose_destination()


func _arrive_at_node() -> void:
	var arrived: int = path[path_index]
	if graph.is_crossing(current_node, arrived):
		crossings_made += 1
	current_node = arrived
	path_index += 1
	velocity = Vector3.ZERO

	if path_index < path.size():
		if _rng.randf() < idle_chance:
			_begin_idle(_rng.randf_range(1.0, 3.2), _rng.randf_range(-0.9, 0.9))
		return

	# Destination reached: always pause briefly before choosing a new route.
	_begin_idle(_rng.randf_range(0.6, 2.2), _rng.randf_range(-0.6, 0.6))


func _begin_idle(duration: float, yaw_offset: float) -> void:
	state = State.IDLE
	_idle_time = duration
	_idle_yaw = rotation.y + yaw_offset


func _choose_destination() -> void:
	if graph == null or graph.node_count() < 2:
		return
	if current_node < 0:
		current_node = graph.nearest_node(global_position)
	if current_node < 0:
		return

	var origin := graph.point(current_node)
	for attempt in 10:
		var destination := _rng.randi_range(0, graph.node_count() - 1)
		if destination == current_node:
			continue
		if graph.point(destination).distance_to(origin) < 25.0:
			continue
		var found := graph.find_path(current_node, destination)
		if found.size() >= 2:
			path = found
			path_index = 1
			return

	# Fallback: walk to any neighbour so a pedestrian never stands route-less.
	for neighbor in graph.astar.get_point_connections(current_node):
		var fallback: Array[int] = [current_node, int(neighbor)]
		path = fallback
		path_index = 1
		return


func _compute_avoidance(desired: Vector3, delta: float) -> Vector3:
	_avoid_timer -= delta
	if _avoid_timer <= 0.0:
		_avoid_timer = AVOID_REFRESH + _avoid_phase
		_nearby_cars.clear()
		for group in ["cars", "traffic"]:
			for node in get_tree().get_nodes_in_group(group):
				var car := node as Node3D
				if car == null or car == self:
					continue
				var dx := car.global_position.x - global_position.x
				var dz := car.global_position.z - global_position.z
				if dx * dx + dz * dz < CAR_AVOID_RADIUS * CAR_AVOID_RADIUS:
					_nearby_cars.append(car)

	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D

	var push := Vector3.ZERO
	if _player != null:
		push += obstacle_push(
			global_position,
			desired,
			_player.global_position,
			PLAYER_AVOID_RADIUS,
			1.2
		)
	for car in _nearby_cars:
		if not is_instance_valid(car):
			continue
		push += obstacle_push(
			global_position,
			desired,
			car.global_position,
			CAR_AVOID_RADIUS,
			1.6
		)
	return push.limit_length(MAX_AVOID_OFFSET)


## Steers sideways around an obstacle ahead, with a small radial shove so a
## pedestrian blocked on all sides still backs away. Pure so tests can exercise
## the rule without standing up a scene.
static func obstacle_push(
	origin: Vector3,
	desired: Vector3,
	obstacle: Vector3,
	radius: float,
	weight: float
) -> Vector3:
	var offset := origin - obstacle
	offset.y = 0.0
	var distance := offset.length()
	if distance >= radius or distance < 0.001:
		return Vector3.ZERO

	var strength := (radius - distance) / radius
	var lateral := desired.cross(Vector3.UP)
	if lateral.length_squared() < 0.0001:
		lateral = Vector3.RIGHT
	lateral = lateral.normalized()
	var side := signf(lateral.dot(-offset))
	if is_zero_approx(side):
		side = 1.0

	var push := -lateral * side * strength * weight
	push += offset.normalized() * strength * 0.35
	return push.limit_length(MAX_AVOID_OFFSET)


## Debug-facing snapshot of the remaining route. The F3 overlay reads this at
## 10 Hz while enabled; normal play never calls it.
func debug_path() -> Array[Vector3]:
	var result: Array[Vector3] = []
	if graph == null:
		return result
	for index in range(path_index, path.size()):
		result.append(graph.point(path[index]))
	return result


## Screenshot and test helper: put this pedestrian on a known edge.
func debug_place(start_node: int, destination_node: int) -> void:
	if graph == null:
		return
	current_node = start_node
	path = graph.find_path(start_node, destination_node)
	path_index = 1 if path.size() >= 2 else path.size()
	state = State.WALK
	velocity = Vector3.ZERO
	avoidance_offset = Vector3.ZERO
	global_position = graph.point(start_node)


func is_idle() -> bool:
	return state == State.IDLE
