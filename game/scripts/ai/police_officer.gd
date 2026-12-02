class_name PoliceOfficer
extends CharacterBody3D
## A visible foot patrol for the E3-5 heat model.
##
## Officers follow the sidewalk graph around a home block. When the police
## director reports a crime in their district, an officer walks to the nearest
## graph node, searches the area for a few seconds, then returns to patrol.
## This first pass does not shoot, arrest, or pursue in vehicles.

signal investigation_started
signal investigation_finished
signal patrol_resumed

enum State { PATROL, INVESTIGATE, SEARCH, RETURN }

const PATROL_SPEED := 1.5
const RESPONSE_SPEED := 3.1
const ARRIVE_RADIUS := 0.35
const SEARCH_SECONDS := 7.0
const BODY_LAYER := 128
const SOLID_MASK := 1 | 4 | 8

var graph: SidewalkGraph = null
var state := State.PATROL
var home_node := -1
var home_district := 0
var patrol_nodes: Array[int] = []
var path: Array[int] = []
var path_index := 0
var current_node := -1
var investigations := 0

var _search_timer := 0.0
var _search_elapsed := 0.0
var _search_yaw := 0.0
var _patrol_pause := 0.0
var _rng := RandomNumberGenerator.new()
var _visual: Node3D = null
var _status_label: Label3D = null


func setup(
	graph_ref: SidewalkGraph,
	start_node: int,
	nodes: Array[int],
	district: int,
	seed_value: int
) -> void:
	graph = graph_ref
	current_node = start_node
	home_node = start_node
	patrol_nodes = nodes
	home_district = district
	_rng.seed = seed_value
	if graph != null:
		position = graph.point(start_node)


func _ready() -> void:
	add_to_group("police")
	collision_layer = BODY_LAYER
	collision_mask = SOLID_MASK
	floor_snap_length = 0.4
	_build_collision()
	_build_visual()
	_choose_patrol_path()


func _physics_process(delta: float) -> void:
	if state == State.SEARCH:
		_tick_search(delta)
		return
	if state == State.PATROL and _patrol_pause > 0.0:
		velocity = Vector3.ZERO
		_patrol_pause = maxf(0.0, _patrol_pause - delta)
		if _patrol_pause <= 0.0:
			_choose_patrol_path()
		return
	if graph == null:
		return

	if path.is_empty() or path_index >= path.size():
		if state == State.INVESTIGATE:
			_begin_search()
			return
		if state == State.RETURN:
			_arrive_home()
			return
		_choose_patrol_path()
		if path.is_empty():
			return

	var target := graph.point(path[path_index])
	var to_target := target - global_position
	to_target.y = 0.0
	if to_target.length() <= ARRIVE_RADIUS:
		_arrive_at_node()
		return

	var direction := to_target.normalized()
	var speed := PATROL_SPEED
	if state != State.PATROL:
		speed = RESPONSE_SPEED
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	velocity.y = 0.0
	move_and_slide()
	global_position.y = move_toward(
		global_position.y,
		graph.sidewalk_height(global_position),
		10.0 * delta
	)
	rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), 8.0 * delta)


func investigate(world_position: Vector3) -> void:
	if graph == null:
		return
	var target := graph.nearest_node(world_position)
	if target < 0:
		return
	current_node = graph.nearest_node(global_position)
	investigations += 1
	if target == current_node:
		_begin_search()
		return
	state = State.INVESTIGATE
	_patrol_pause = 0.0
	path = graph.find_path(current_node, target)
	if path.size() < 2:
		var fallback: Array[int] = [current_node, target]
		path = fallback
	path_index = 1
	velocity = Vector3.ZERO


## Drops an investigation and walks back to the home corner.
func recall() -> void:
	if graph == null:
		return
	path.clear()
	path_index = 0
	state = State.RETURN
	_patrol_pause = 0.0
	current_node = graph.nearest_node(global_position)
	if current_node == home_node:
		_arrive_home()
		return
	path = graph.find_path(current_node, home_node)
	if path.size() < 2:
		var fallback: Array[int] = [current_node, home_node]
		path = fallback
	path_index = 1
	velocity = Vector3.ZERO
	if _status_label != null:
		_status_label.visible = false


func is_investigating() -> bool:
	return state == State.INVESTIGATE or state == State.SEARCH


func _arrive_at_node() -> void:
	current_node = path[path_index]
	path_index += 1
	if path_index < path.size():
		return
	path.clear()
	path_index = 0
	match state:
		State.INVESTIGATE:
			_begin_search()
		State.RETURN:
			_arrive_home()
		State.PATROL:
			velocity = Vector3.ZERO
			_patrol_pause = _rng.randf_range(0.7, 1.9)


func _begin_search() -> void:
	state = State.SEARCH
	velocity = Vector3.ZERO
	_search_timer = SEARCH_SECONDS
	_search_elapsed = 0.0
	_search_yaw = rotation.y
	if _status_label != null:
		_status_label.visible = true
	investigation_started.emit()


func _tick_search(delta: float) -> void:
	velocity = Vector3.ZERO
	_search_timer = maxf(0.0, _search_timer - delta)
	_search_elapsed += delta
	rotation.y = _search_yaw + sin(_search_elapsed * 1.4) * 0.8
	if _search_timer <= 0.0:
		investigation_finished.emit()
		recall()


func _arrive_home() -> void:
	state = State.PATROL
	if _status_label != null:
		_status_label.visible = false
	patrol_resumed.emit()
	_patrol_pause = _rng.randf_range(0.6, 1.4)


func _choose_patrol_path() -> void:
	if graph == null or patrol_nodes.is_empty():
		return
	current_node = graph.nearest_node(global_position)
	if current_node < 0:
		return
	for _attempt in 8:
		var destination := patrol_nodes[_rng.randi_range(0, patrol_nodes.size() - 1)]
		if destination == current_node:
			continue
		var found := graph.find_path(current_node, destination)
		if found.size() >= 2:
			path = found
			path_index = 1
			return
	for neighbour in graph.astar.get_point_connections(current_node):
		var fallback: Array[int] = [current_node, int(neighbour)]
		path = fallback
		path_index = 1
		return


func _build_collision() -> void:
	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	collision.position.y = 0.85
	var shape := CapsuleShape3D.new()
	shape.radius = 0.3
	shape.height = 1.7
	collision.shape = shape
	add_child(collision)


func _build_visual() -> void:
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)

	var uniform := StandardMaterial3D.new()
	uniform.albedo_color = Color("#1E3352")
	uniform.roughness = 0.85

	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.3
	capsule.height = 1.1
	body.mesh = capsule
	body.material_override = uniform
	body.position.y = 0.55
	_visual.add_child(body)

	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color("#B78B6D")
	skin.roughness = 0.8

	var head := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.2
	sphere.height = 0.4
	head.mesh = sphere
	head.material_override = skin
	head.position.y = 1.28
	_visual.add_child(head)

	var cap_material := StandardMaterial3D.new()
	cap_material.albedo_color = Color("#101A2B")
	cap_material.roughness = 0.7

	var cap := MeshInstance3D.new()
	var cap_mesh := CylinderMesh.new()
	cap_mesh.top_radius = 0.24
	cap_mesh.bottom_radius = 0.24
	cap_mesh.height = 0.1
	cap.mesh = cap_mesh
	cap.material_override = cap_material
	cap.position.y = 1.48
	_visual.add_child(cap)

	var badge_material := StandardMaterial3D.new()
	badge_material.albedo_color = Color("#F5C451")
	badge_material.emission_enabled = true
	badge_material.emission = Color("#F5C451")
	badge_material.emission_energy_multiplier = 0.5

	var badge := MeshInstance3D.new()
	var badge_mesh := BoxMesh.new()
	badge_mesh.size = Vector3(0.1, 0.1, 0.03)
	badge.mesh = badge_mesh
	badge.material_override = badge_material
	badge.position = Vector3(0.12, 0.82, -0.27)
	_visual.add_child(badge)

	_status_label = Label3D.new()
	_status_label.text = "SEARCHING"
	_status_label.font_size = 24
	_status_label.pixel_size = 0.005
	_status_label.outline_size = 7
	_status_label.modulate = Color("#F5C451")
	_status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_status_label.position.y = 2.0
	_status_label.visible = false
	add_child(_status_label)
