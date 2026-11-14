class_name TrafficCar
extends CharacterBody3D
## Ambient traffic: drives straight along a lane and wraps at the city edge.
## Intentionally non-colliding with the player and other traffic in the slice.

const BOUNDS := 140.0

var direction := Vector3.RIGHT
var speed := 10.0
var body_color := Color(0.55, 0.55, 0.58)
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)


func setup(move_direction: Vector3, start_position: Vector3, move_speed: float, color: Color) -> void:
	direction = move_direction.normalized()
	position = start_position
	speed = move_speed
	body_color = color


func _ready() -> void:
	collision_layer = 8
	collision_mask = 1
	add_to_group("traffic")
	look_at(global_position + direction, Vector3.UP)
	_build_visual()


func _build_visual() -> void:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = body_color
	paint.metallic = 0.3
	paint.roughness = 0.45

	var body := MeshInstance3D.new()
	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(1.7, 0.5, 3.6)
	body.mesh = body_mesh
	body.material_override = paint
	body.position.y = 0.55
	add_child(body)

	var cabin := MeshInstance3D.new()
	var cabin_mesh := BoxMesh.new()
	cabin_mesh.size = Vector3(1.45, 0.42, 1.6)
	cabin.mesh = cabin_mesh
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.06, 0.09, 0.12)
	glass.metallic = 0.6
	glass.roughness = 0.15
	cabin.material_override = glass
	cabin.position = Vector3(0, 1.0, 0.1)
	add_child(cabin)

	var tyre := StandardMaterial3D.new()
	tyre.albedo_color = Color(0.03, 0.03, 0.035)
	tyre.roughness = 0.95
	for x in [-0.82, 0.82]:
		for z in [-1.2, 1.2]:
			var wheel := MeshInstance3D.new()
			var wheel_mesh := CylinderMesh.new()
			wheel_mesh.top_radius = 0.3
			wheel_mesh.bottom_radius = 0.3
			wheel_mesh.height = 0.22
			wheel_mesh.radial_segments = 8
			wheel.mesh = wheel_mesh
			wheel.material_override = tyre
			wheel.position = Vector3(x, 0.3, z)
			wheel.rotation.z = PI * 0.5
			add_child(wheel)

	var headlight := StandardMaterial3D.new()
	headlight.albedo_color = Color(1, 0.95, 0.8)
	headlight.emission_enabled = true
	headlight.emission = Color(1, 0.92, 0.7)
	headlight.emission_energy_multiplier = 2.5
	for x in [-0.55, 0.55]:
		var light := MeshInstance3D.new()
		var light_mesh := BoxMesh.new()
		light_mesh.size = Vector3(0.28, 0.12, 0.06)
		light.mesh = light_mesh
		light.material_override = headlight
		light.position = Vector3(x, 0.62, -1.82)
		add_child(light)

	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.7, 1.1, 3.6)
	collision.shape = shape
	collision.position.y = 0.55
	add_child(collision)


func _physics_process(delta: float) -> void:
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	velocity.y -= gravity * delta
	move_and_slide()
	_wrap_at_bounds()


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
