class_name Pedestrian
extends Node3D
## Ambient pedestrian walking a square loop around a block.
## No physics or navigation in the slice; pure visual population.

const LOOP_RADIUS := 18.5
const FLOOR_Y := 0.12

var block_center := Vector3.ZERO
var walk_speed := 1.4
var jacket_color := Color(0.2, 0.24, 0.32)
var corners: Array[Vector3] = []
var corner_index := 0


func setup(center: Vector3, speed: float, color: Color) -> void:
	block_center = center
	walk_speed = speed
	jacket_color = color


func _ready() -> void:
	add_to_group("pedestrians")
	corners = [
		block_center + Vector3(LOOP_RADIUS, FLOOR_Y, -LOOP_RADIUS),
		block_center + Vector3(LOOP_RADIUS, FLOOR_Y, LOOP_RADIUS),
		block_center + Vector3(-LOOP_RADIUS, FLOOR_Y, LOOP_RADIUS),
		block_center + Vector3(-LOOP_RADIUS, FLOOR_Y, -LOOP_RADIUS),
	]
	position = corners[0]
	corner_index = 1
	_build_visual()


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
	body.position.y = 0.75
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
	head.position.y = 1.48
	add_child(head)

	var face := MeshInstance3D.new()
	var face_mesh := BoxMesh.new()
	face_mesh.size = Vector3(0.12, 0.04, 0.04)
	face.mesh = face_mesh
	face.material_override = skin
	face.position = Vector3(0, 1.48, -0.19)
	add_child(face)


func _physics_process(delta: float) -> void:
	if corners.is_empty():
		return

	var target := corners[corner_index]
	var direction := target - global_position
	direction.y = 0.0

	if direction.length() < 0.3:
		corner_index = (corner_index + 1) % corners.size()
		return

	if direction.length_squared() > 0.001:
		look_at(global_position + direction, Vector3.UP)

	global_position = global_position.move_toward(target, walk_speed * delta)
