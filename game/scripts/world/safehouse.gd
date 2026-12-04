class_name Safehouse
extends Area3D
## A small safehouse marker on the south sidewalk. Entering it autosaves and
## clears police heat; leaving resets the trigger so the next entry saves again.

signal player_entered

const RADIUS := 2.2
const COLOR := Color("#45E0D0")

var _inside := false


func _ready() -> void:
	add_to_group("safehouse")
	collision_layer = 0
	collision_mask = 2
	monitoring = true
	_build_visuals()
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = RADIUS
	cylinder.height = 2.0
	shape.shape = cylinder
	shape.position.y = 1.0
	add_child(shape)
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _build_visuals() -> void:
	var disk := MeshInstance3D.new()
	var disk_mesh := CylinderMesh.new()
	disk_mesh.top_radius = RADIUS - 0.28
	disk_mesh.bottom_radius = RADIUS - 0.28
	disk_mesh.height = 0.02
	disk_mesh.radial_segments = 32
	disk.mesh = disk_mesh
	disk.position.y = 0.025
	var disk_material := StandardMaterial3D.new()
	disk_material.albedo_color = Color(0.03, 0.08, 0.09, 1.0)
	disk_material.emission_enabled = true
	disk_material.emission = COLOR
	disk_material.emission_energy_multiplier = 0.25
	disk.material_override = disk_material
	add_child(disk)

	var ring := MeshInstance3D.new()
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = RADIUS - 0.22
	ring_mesh.outer_radius = RADIUS
	ring_mesh.rings = 32
	ring_mesh.ring_segments = 12
	ring.mesh = ring_mesh
	ring.position.y = 0.05
	var ring_material := StandardMaterial3D.new()
	ring_material.albedo_color = COLOR
	ring_material.emission_enabled = true
	ring_material.emission = COLOR
	ring_material.emission_energy_multiplier = 2.4
	ring.material_override = ring_material
	add_child(ring)

	var beacon := MeshInstance3D.new()
	var beacon_mesh := BoxMesh.new()
	beacon_mesh.size = Vector3(0.08, 2.2, 0.08)
	beacon.mesh = beacon_mesh
	beacon.position.y = 1.1
	beacon.material_override = ring_material
	add_child(beacon)

	var label := Label3D.new()
	label.text = "SAFEHOUSE\nrest · clear heat · autosave"
	label.font_size = 40
	label.pixel_size = 0.005
	label.outline_size = 8
	label.modulate = COLOR
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 2.55
	add_child(label)

	var light := OmniLight3D.new()
	light.light_color = COLOR
	light.light_energy = 0.7
	light.omni_range = 6.0
	light.position.y = 1.8
	add_child(light)


func _on_body_entered(body: Node3D) -> void:
	if _inside or not body is PlayerController:
		return
	_inside = true
	player_entered.emit()
	SaveManager.autosave("safehouse")


func _on_body_exited(body: Node3D) -> void:
	if body is PlayerController:
		_inside = false
