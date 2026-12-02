class_name CoverBarrier
extends StaticBody3D
## A simple waist- or chest-high concrete prop that cover queries can use.
##
## Static world layer only, so it stops sight lines, movement, and bullets but
## never blocks traffic sensors or interaction areas.

const DEFAULT_COLOR := Color("#4A4A48")
const STRIPE_COLOR := Color("#F5C451")

@export var size := Vector3(3.0, 1.0, 0.5)
@export var color := DEFAULT_COLOR


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	_build_collision()
	_build_visual()


func is_high() -> bool:
	return size.y >= 1.6


func _build_collision() -> void:
	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	collision.position.y = size.y * 0.5
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	add_child(collision)


func _build_visual() -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.92

	var mesh := MeshInstance3D.new()
	mesh.name = "Mesh"
	mesh.position.y = size.y * 0.5
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = material
	add_child(mesh)

	var stripe_material := StandardMaterial3D.new()
	stripe_material.albedo_color = STRIPE_COLOR
	stripe_material.emission_enabled = true
	stripe_material.emission = STRIPE_COLOR
	stripe_material.emission_energy_multiplier = 0.8

	var stripe := MeshInstance3D.new()
	stripe.name = "Stripe"
	stripe.position.y = size.y - 0.09
	var stripe_mesh := BoxMesh.new()
	stripe_mesh.size = Vector3(size.x * 0.92, 0.06, size.z + 0.02)
	stripe.mesh = stripe_mesh
	stripe.material_override = stripe_material
	add_child(stripe)
