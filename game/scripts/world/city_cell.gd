class_name CityCell
extends Node3D
## Static geometry for one 128 m city cell.
##
## A cell is built from a [CityCellPlan] while detached from the scene tree,
## then attached as a whole by [CityStreamer]. That keeps a partially built
## cell from ever being visible. Gameplay actors, ground, lane paint, signals,
## and the sidewalk graph are global and never owned by a cell.

var coord := Vector2i.ZERO
var rect := Rect2()

var _materials: Dictionary = {}
var _building_materials: Dictionary = {}
var _emissive_materials: Dictionary = {}


func setup(
	coord_ref: Vector2i,
	rect_ref: Rect2,
	materials: Dictionary,
	building_materials: Dictionary
) -> void:
	coord = coord_ref
	rect = rect_ref
	_materials = materials
	_building_materials = building_materials
	name = "Cell_%d_%d" % [coord.x, coord.y]
	add_to_group("city_cells")


func build(plan: CityCellPlan) -> void:
	for slab in plan.slabs:
		_create_slab(slab)
	for building in plan.buildings:
		_create_building(building)
	if not plan.curbs.is_empty():
		_create_curbs(plan.curbs)
	for position in plan.streetlights:
		_create_streetlight(position)
	for band in plan.neon:
		_create_neon(band)


func _create_slab(slab: Rect2) -> void:
	var body := StaticBody3D.new()
	body.name = "Sidewalk"
	body.position = Vector3(slab.get_center().x, 0.06, slab.get_center().y)
	body.collision_layer = 1
	body.collision_mask = 0

	var size := Vector3(slab.size.x, 0.12, slab.size.y)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = _materials["sidewalk"]
	body.add_child(mesh)

	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)

	add_child(body)
	body.add_to_group("sidewalks")


func _create_building(spec: Dictionary) -> void:
	var base_center: Vector3 = spec["center"]
	var size: Vector3 = spec["size"]
	var color: Color = spec["color"]

	var body := StaticBody3D.new()
	body.name = "Building"
	body.position = base_center + Vector3(0, size.y * 0.5, 0)
	body.collision_layer = 1
	body.collision_mask = 0

	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = _building_material(color)
	body.add_child(mesh)

	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)

	add_child(body)


func _create_curbs(transforms: Array[Transform3D]) -> void:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = BoxMesh.new()
	multimesh.instance_count = transforms.size()
	for index in transforms.size():
		multimesh.set_instance_transform(index, transforms[index])

	var instance := MultiMeshInstance3D.new()
	instance.name = "Curbs"
	instance.multimesh = multimesh
	instance.material_override = _materials["curb"]
	add_child(instance)


func _create_streetlight(position: Vector3) -> void:
	var pole := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.07
	cylinder.bottom_radius = 0.09
	cylinder.height = 5.5
	cylinder.radial_segments = 8
	pole.mesh = cylinder
	pole.material_override = _materials["metal"]
	pole.position = position + Vector3(0, 2.75, 0)
	add_child(pole)

	var lamp := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.2
	sphere.height = 0.4
	sphere.radial_segments = 8
	sphere.rings = 4
	lamp.mesh = sphere
	lamp.material_override = _neon_material(Color("#FFB25E"), 4.0)
	lamp.position = position + Vector3(0, 5.55, 0)
	add_child(lamp)

	var light := OmniLight3D.new()
	light.position = position + Vector3(0, 5.3, 0)
	light.light_color = Color("#FFB25E")
	light.light_energy = 2.8
	light.omni_range = 17.0
	light.shadow_enabled = false
	add_child(light)


func _create_neon(band: Dictionary) -> void:
	var size: Vector3 = band["size"]
	var center: Vector3 = band["center"]
	var color: Color = band["color"]

	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = _neon_material(color, 3.5)
	mesh.position = center
	add_child(mesh)


func _building_material(color: Color) -> StandardMaterial3D:
	var key := color.to_html()
	if _building_materials.has(key):
		return _building_materials[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.85
	_building_materials[key] = material
	return material


## Streetlight lamps and neon bands are small, unshaded emissive meshes. They
## are shared by colour so a cell does not multiply materials.
func _neon_material(color: Color, energy: float) -> StandardMaterial3D:
	var key := "%s_%.2f" % [color.to_html(), energy]
	if _emissive_materials.has(key):
		return _emissive_materials[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	_emissive_materials[key] = material
	return material
