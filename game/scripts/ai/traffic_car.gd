class_name TrafficCar
extends CharacterBody3D
## Ambient traffic: drives straight along a lane, brakes for obstacles, yields to
## cross traffic on the priority road, and wraps at the city edge.
## Traffic bodies now collide with each other; the yield rule prevents gridlock
## until the lane graph arrives in 0.2.

const BOUNDS := 140.0
const SENSOR_LENGTH := 9.0
const CRUISE_ACCELERATION := 7.0
const BRAKE_DECELERATION := 26.0
const CROSSING_ZONE := 8.5
const CROSSING_APPROACH := 14.0
const PRIORITY_SCAN := 26.0

var direction := Vector3.RIGHT
var body_color := Color(0.55, 0.55, 0.58)
var cruise_speed := 10.0
var crossings: Array[Vector2] = []
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)

var _current_speed := 0.0
var _sensor: RayCast3D
var _taillight_material: StandardMaterial3D
var _braking := false


func setup(move_direction: Vector3, start_position: Vector3, move_speed: float, color: Color) -> void:
	direction = move_direction.normalized()
	position = start_position
	cruise_speed = move_speed
	body_color = color


func _ready() -> void:
	collision_layer = 8
	# 1 world + 2 player + 4 drivable cars + 8 other traffic. Cross traffic yields
	# to the priority (horizontal) road so mutual collision cannot deadlock an
	# intersection before the lane graph exists.
	collision_mask = 15
	add_to_group("traffic")
	look_at(global_position + direction, Vector3.UP)
	_build_visual()
	_build_sensor()
	_current_speed = cruise_speed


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

	# Lower chassis, hood, and trunk give the silhouette a car-like profile
	# instead of a floating box.
	_add_box("Chassis", Vector3(1.8, 0.42, 4.3), Vector3(0, 0.56, 0), paint)
	_add_box("Hood", Vector3(1.72, 0.12, 1.35), Vector3(0, 0.8, -1.35), paint)
	_add_box("Trunk", Vector3(1.72, 0.1, 1.05), Vector3(0, 0.79, 1.55), paint)
	_add_box("Cabin", Vector3(1.5, 0.5, 1.8), Vector3(0, 1.02, 0.05), glass)
	_add_box("Roof", Vector3(1.44, 0.09, 1.52), Vector3(0, 1.3, 0.05), paint)

	# Bumpers and side skirts.
	_add_box("BumperFront", Vector3(1.86, 0.22, 0.3), Vector3(0, 0.42, -2.13), trim)
	_add_box("BumperRear", Vector3(1.86, 0.22, 0.3), Vector3(0, 0.42, 2.13), trim)
	_add_box("SkirtLeft", Vector3(0.12, 0.16, 2.6), Vector3(-0.9, 0.36, 0), trim)
	_add_box("SkirtRight", Vector3(0.12, 0.16, 2.6), Vector3(0.9, 0.36, 0), trim)

	# Wheels sit with their bottom at y=0 so they visibly meet the asphalt.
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

	# Red rear lamps double as brake lights.
	_taillight_material = StandardMaterial3D.new()
	_taillight_material.albedo_color = Color(0.55, 0.03, 0.03)
	_taillight_material.emission_enabled = true
	_taillight_material.emission = Color(1, 0.04, 0.02)
	_taillight_material.emission_energy_multiplier = 2.0
	for x in [-0.58, 0.58]:
		_add_box("Taillight", Vector3(0.32, 0.12, 0.06), Vector3(x, 0.68, 2.16), _taillight_material)

	# One beam per car: readable at night without flooding the scene.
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


func _add_box(node_name: String, size: Vector3, position: Vector3, material: Material) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.name = node_name
	mesh.mesh = box
	mesh.material_override = material
	mesh.position = position
	add_child(mesh)
	return mesh


func _build_sensor() -> void:
	_sensor = RayCast3D.new()
	_sensor.name = "ForwardSensor"
	_sensor.position = Vector3(0, 0.7, 0)
	_sensor.target_position = Vector3(0, 0, -SENSOR_LENGTH)
	# The body collides with traffic too; the sensor is what keeps same-lane
	# follow distance sane before the lane graph exists.
	_sensor.collision_mask = 15
	_sensor.exclude_parent = true
	_sensor.enabled = true
	add_child(_sensor)


func _physics_process(delta: float) -> void:
	var target_speed := cruise_speed
	if _should_yield_at_crossing():
		target_speed = 0.0
	elif _sensor != null and _sensor.is_colliding():
		var gap := global_position.distance_to(_sensor.get_collision_point())
		target_speed = 0.0 if gap < 4.5 else cruise_speed * 0.3

	_braking = target_speed < cruise_speed - 0.1
	var rate := BRAKE_DECELERATION if target_speed < _current_speed else CRUISE_ACCELERATION
	_current_speed = move_toward(_current_speed, target_speed, rate * delta)
	_set_brake_lights(_braking)

	velocity.x = direction.x * _current_speed
	velocity.z = direction.z * _current_speed
	velocity.y -= gravity * delta
	move_and_slide()
	_wrap_at_bounds()


## Horizontal traffic has priority. Vertical traffic holds before the crosswalk
## while a horizontal car is inside or approaching the crossing, then commits
## when the gap is clear. This is intentionally asymmetric: both directions
## cannot wait on each other.
func _should_yield_at_crossing() -> bool:
	if crossings.is_empty() or absf(direction.x) > 0.1:
		return false

	var crossing := _next_crossing()
	if crossing == Vector2.INF:
		return false

	for node in get_tree().get_nodes_in_group("traffic"):
		if node == self:
			continue
		var other := node as TrafficCar
		if other == null or absf(other.direction.x) < 0.1:
			continue
		if (
			absf(other.global_position.z - crossing.y) < CROSSING_ZONE
			and absf(other.global_position.x - crossing.x) < PRIORITY_SCAN
		):
			return true
	return false


func _next_crossing() -> Vector2:
	var best := INF
	var result := Vector2.INF
	for crossing in crossings:
		if absf(global_position.x - crossing.x) > CROSSING_ZONE:
			continue
		var along: float = (crossing.y - global_position.z) * signf(direction.z)
		if along < -2.0 or along > CROSSING_APPROACH:
			continue
		if along < best:
			best = along
			result = crossing
	return result


func _set_brake_lights(active: bool) -> void:
	if _taillight_material == null:
		return
	_taillight_material.emission_energy_multiplier = 5.0 if active else 2.0


func _wrap_at_bounds() -> void:
	if absf(direction.x) > 0.1:
		if global_position.x > BOUNDS:
			global_position.x = -BOUNDS
		elif global_position.x < -BOUNDS:
			global_position.x = BOUNDS
	else:
		if global_position.z > BOUNDS:
			global_position.z = -BOUNDS
		elif global_position.z < -BOUNDS:
			global_position.z = BOUNDS
