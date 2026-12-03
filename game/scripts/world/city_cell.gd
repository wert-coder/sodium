class_name CityCell
extends Node3D
## Static geometry for one 128 m city cell.
##
## A cell is built from a [CityCellPlan] while detached from the scene tree,
## then attached as a whole by [CityStreamer]. That keeps a partially built
## cell from ever being visible. Gameplay actors, ground, signals, and the
## sidewalk graph are global and never owned by a cell.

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
	_create_paint(plan.paint_center, "paint_center", "centerline")
	_create_paint(plan.paint_edge, "paint_edge", "lane")
	_create_paint(plan.paint_crosswalk, "paint_crosswalk", "lane")

	for slab in plan.slabs:
		_create_slab(slab)
	for grass in plan.grass_rects:
		_create_surface(grass, "grass", 0.125, 0.02)
	for plaza in plan.plaza_rects:
		_create_surface(plaza, "plaza", 0.125, 0.02)
	for path in plan.path_rects:
		_create_surface(path, "path", 0.14, 0.02)

	for building in plan.buildings:
		_create_building(building)
	_create_windows(plan.windows_warm, "WindowsWarm", "window_warm")
	_create_windows(plan.windows_cool, "WindowsCool", "window_cool")
	_create_windows(plan.windows_dark, "WindowsDark", "window_dark")
	_create_windows(plan.windows_shop, "WindowsShop", "window_shop")

	if not plan.curbs.is_empty():
		_create_curbs(plan.curbs)
	for streetlight in plan.streetlights:
		_create_streetlight(streetlight)
	for band in plan.neon:
		_create_neon(band)
	_create_trees(plan.trees)
	_create_benches(plan.benches)
	_create_planters(plan.planters)
	for fountain in plan.fountains:
		_create_fountain(fountain)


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


## Visual-only raised surface: grass, plaza paving, or a park path. The
## sidewalk body underneath already owns collision.
func _create_surface(surface: Rect2, material_key: String, y: float, height: float) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(surface.size.x, height, surface.size.y)
	mesh.mesh = box
	mesh.material_override = _materials[material_key]
	mesh.position = Vector3(surface.get_center().x, y, surface.get_center().y)
	add_child(mesh)


func _create_building(spec: Dictionary) -> void:
	var base_center: Vector3 = spec["center"]
	var size: Vector3 = spec["size"]
	var color: Color = spec["color"]

	var body := StaticBody3D.new()
	body.name = "Building"
	body.position = base_center + Vector3(0, size.y * 0.5, 0)
	# Bit 1 keeps existing actors solid against buildings; bit 64 is the
	# pedestrian-only building mask so walkers do not catch on curb lips.
	body.collision_layer = 1 | 64
	body.collision_mask = 0

	var material := _building_material(color)
	var tiers: Array = spec.get("tiers", [])
	if tiers.is_empty():
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = size
		mesh.mesh = box
		mesh.material_override = material
		body.add_child(mesh)
	else:
		for tier in tiers:
			var tier_center: Vector3 = tier["center"]
			var tier_size: Vector3 = tier["size"]
			var mesh := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = tier_size
			mesh.mesh = box
			mesh.material_override = material
			mesh.position = tier_center - body.position
			body.add_child(mesh)

	var storefront: Dictionary = spec.get("storefront", {})
	if not storefront.is_empty():
		var band_height: float = storefront["height"]
		var band := MeshInstance3D.new()
		var band_box := BoxMesh.new()
		band_box.size = Vector3(size.x + 0.5, band_height, size.z + 0.5)
		band.mesh = band_box
		band.material_override = _building_material(storefront["color"])
		band.position = Vector3(0.0, -size.y * 0.5 + band_height * 0.5, 0.0)
		body.add_child(band)

	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)

	add_child(body)
	_create_roof(spec)


func _create_roof(spec: Dictionary) -> void:
	for prop in spec.get("roof", []):
		var kind: String = prop.get("kind", "box")
		var position: Vector3 = prop["position"]
		var color: Color = prop.get("color", Color(0.42, 0.44, 0.47))
		var mesh := MeshInstance3D.new()
		if kind == "antenna":
			var cylinder := CylinderMesh.new()
			cylinder.top_radius = 0.12
			cylinder.bottom_radius = 0.2
			cylinder.height = float(prop.get("height", 8.0))
			cylinder.radial_segments = 6
			mesh.mesh = cylinder
			mesh.position = position + Vector3(0, cylinder.height * 0.5, 0)
		elif kind == "tank":
			var cylinder := CylinderMesh.new()
			var size: Vector3 = prop.get("size", Vector3(2.2, 2.6, 2.2))
			cylinder.top_radius = size.x * 0.5
			cylinder.bottom_radius = size.z * 0.5
			cylinder.height = size.y
			cylinder.radial_segments = 10
			mesh.mesh = cylinder
			mesh.position = position + Vector3(0, size.y * 0.5, 0)
		else:
			var box := BoxMesh.new()
			box.size = prop.get("size", Vector3(2.4, 1.2, 2.4))
			mesh.mesh = box
			mesh.position = position + Vector3(0, box.size.y * 0.5, 0)
		mesh.material_override = _roof_material(color)
		add_child(mesh)


func _create_windows(
	transforms: Array[Transform3D],
	node_name: String,
	material_key: String
) -> void:
	if transforms.is_empty():
		return
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = BoxMesh.new()
	multimesh.instance_count = transforms.size()
	for index in transforms.size():
		multimesh.set_instance_transform(index, transforms[index])

	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multimesh
	instance.material_override = _materials[material_key]
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


func _create_paint(transforms: Array[Transform3D], node_name: String, material_key: String) -> void:
	if transforms.is_empty():
		return
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = BoxMesh.new()
	multimesh.instance_count = transforms.size()
	for index in transforms.size():
		multimesh.set_instance_transform(index, transforms[index])

	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multimesh
	instance.material_override = _materials[material_key]
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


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
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


func _create_streetlight(spec: Dictionary) -> void:
	var position: Vector3 = spec["position"]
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
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lamp)

	if not bool(spec.get("lit", false)):
		return
	var light := OmniLight3D.new()
	light.position = position + Vector3(0, 5.3, 0)
	light.light_color = Color("#FFB25E")
	light.light_energy = 2.6
	light.omni_range = 18.0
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
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)


func _create_trees(transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
	var trunks: Array[Transform3D] = []
	var canopies: Array[Transform3D] = []
	for transform in transforms:
		var scale := transform.basis.get_scale().x
		var origin := transform.origin
		trunks.append(Transform3D(
			Basis.IDENTITY.scaled(Vector3(scale, scale, scale)),
			origin + Vector3(0, 1.2 * scale, 0)
		))
		canopies.append(Transform3D(
			Basis.IDENTITY.scaled(Vector3(scale, scale * 0.9, scale)),
			origin + Vector3(0, 3.5 * scale, 0)
		))

	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.18
	trunk_mesh.bottom_radius = 0.24
	trunk_mesh.height = 2.4
	trunk_mesh.radial_segments = 6
	_add_multimesh(trunks, trunk_mesh, _materials["trunk"], "TreeTrunks")

	var canopy_mesh := SphereMesh.new()
	canopy_mesh.radius = 1.6
	canopy_mesh.height = 3.2
	canopy_mesh.radial_segments = 8
	canopy_mesh.rings = 5
	_add_multimesh(canopies, canopy_mesh, _materials["canopy"], "TreeCanopies")


func _create_benches(transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
	var seats: Array[Transform3D] = []
	var backs: Array[Transform3D] = []
	var legs: Array[Transform3D] = []
	for transform in transforms:
		seats.append(transform * _scaled_offset(Vector3(1.8, 0.12, 0.5), Vector3(0, 0.45, 0)))
		backs.append(transform * _scaled_offset(Vector3(1.8, 0.5, 0.1), Vector3(0, 0.76, -0.2)))
		legs.append(transform * _scaled_offset(Vector3(0.1, 0.45, 0.45), Vector3(-0.7, 0.22, 0)))
		legs.append(transform * _scaled_offset(Vector3(0.1, 0.45, 0.45), Vector3(0.7, 0.22, 0)))
	_add_multimesh(seats, BoxMesh.new(), _materials["bench_wood"], "BenchSeats")
	_add_multimesh(backs, BoxMesh.new(), _materials["bench_wood"], "BenchBacks")
	_add_multimesh(legs, BoxMesh.new(), _materials["metal"], "BenchLegs")


func _create_planters(transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
	var boxes: Array[Transform3D] = []
	var foliage: Array[Transform3D] = []
	for transform in transforms:
		boxes.append(transform * _scaled_offset(Vector3(1.4, 0.5, 1.4), Vector3(0, 0.25, 0)))
		foliage.append(transform * _scaled_offset(Vector3(1.1, 0.5, 1.1), Vector3(0, 0.75, 0)))
	_add_multimesh(boxes, BoxMesh.new(), _materials["planter"], "Planters")
	_add_multimesh(foliage, BoxMesh.new(), _materials["foliage"], "PlanterFoliage")


func _create_fountain(fountain: Dictionary) -> void:
	var center: Vector3 = fountain["center"]
	var radius: float = fountain["radius"]

	var basin := MeshInstance3D.new()
	var basin_mesh := CylinderMesh.new()
	basin_mesh.top_radius = radius
	basin_mesh.bottom_radius = radius
	basin_mesh.height = 0.6
	basin_mesh.radial_segments = 20
	basin.mesh = basin_mesh
	basin.material_override = _materials["plaza"]
	basin.position = center + Vector3(0, 0.3, 0)
	add_child(basin)

	var water := MeshInstance3D.new()
	var water_mesh := CylinderMesh.new()
	water_mesh.top_radius = maxf(0.4, radius - 0.25)
	water_mesh.bottom_radius = maxf(0.4, radius - 0.25)
	water_mesh.height = 0.08
	water_mesh.radial_segments = 20
	water.mesh = water_mesh
	water.material_override = _materials["water"]
	water.position = center + Vector3(0, 0.58, 0)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)

	var column := MeshInstance3D.new()
	var column_mesh := CylinderMesh.new()
	column_mesh.top_radius = 0.24
	column_mesh.bottom_radius = 0.36
	column_mesh.height = 1.8
	column_mesh.radial_segments = 10
	column.mesh = column_mesh
	column.material_override = _materials["metal"]
	column.position = center + Vector3(0, 1.5, 0)
	add_child(column)

	var crown := MeshInstance3D.new()
	var crown_mesh := SphereMesh.new()
	crown_mesh.radius = 0.55
	crown_mesh.height = 1.1
	crown_mesh.radial_segments = 10
	crown_mesh.rings = 6
	crown.mesh = crown_mesh
	crown.material_override = _materials["water"]
	crown.position = center + Vector3(0, 2.55, 0)
	crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(crown)


func _add_multimesh(
	transforms: Array[Transform3D],
	mesh: Mesh,
	material: Material,
	node_name: String
) -> void:
	if transforms.is_empty():
		return
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for index in transforms.size():
		multimesh.set_instance_transform(index, transforms[index])

	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multimesh
	instance.material_override = material
	add_child(instance)


func _scaled_offset(size: Vector3, offset: Vector3) -> Transform3D:
	return Transform3D(Basis.IDENTITY.scaled(size), offset)


func _building_material(color: Color) -> StandardMaterial3D:
	var key := color.to_html()
	if _building_materials.has(key):
		return _building_materials[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.85
	_building_materials[key] = material
	return material


func _roof_material(color: Color) -> StandardMaterial3D:
	var key := "roof_%s" % color.to_html()
	if _building_materials.has(key):
		return _building_materials[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.7
	material.metallic = 0.25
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
