class_name TrafficSignals
extends Node3D
## Emissive signal masts at every city intersection.
##
## Each intersection gets two masts on opposite corners. The top lamp shows the
## north-south state and the bottom lamp the east-west state, read from
## TrafficDirector at 10 Hz. Poles and heads are batched through MultiMesh to
## keep the extra draw calls small; masts are decorative and have no collision.

const REFRESH_INTERVAL := 0.1
const CORNER_OFFSET := 8.2
const POLE_HEIGHT := 4.4
const LAMP_HEIGHT := 4.25
const LAMP_SPACING := 0.52

var director: TrafficDirector = null

var _intersections: Array[Dictionary] = []
var _pole_transforms: Array[Transform3D] = []
var _head_transforms: Array[Transform3D] = []
var _refresh := 0.0
var _pole_material: StandardMaterial3D = null
var _head_material: StandardMaterial3D = null
var _pole_mesh: CylinderMesh = null
var _head_mesh: BoxMesh = null
var _lamp_mesh: BoxMesh = null


func setup(director_ref: TrafficDirector, road_centers: Array[float]) -> void:
	director = director_ref
	_build_materials()
	for x in road_centers.size():
		for z in road_centers.size():
			_build_intersection(
				Vector3(road_centers[x], 0.0, road_centers[z]),
				Vector2i(x, z)
			)
	_add_multimesh(_pole_mesh, _pole_material, _pole_transforms)
	_add_multimesh(_head_mesh, _head_material, _head_transforms)
	_refresh_now()


func _build_materials() -> void:
	_pole_material = StandardMaterial3D.new()
	_pole_material.albedo_color = Color(0.09, 0.10, 0.12)
	_pole_material.metallic = 0.5
	_pole_material.roughness = 0.5

	_head_material = StandardMaterial3D.new()
	_head_material.albedo_color = Color(0.035, 0.04, 0.05)
	_head_material.roughness = 0.7

	_pole_mesh = CylinderMesh.new()
	_pole_mesh.top_radius = 0.09
	_pole_mesh.bottom_radius = 0.12
	_pole_mesh.height = POLE_HEIGHT
	_pole_mesh.radial_segments = 8

	_head_mesh = BoxMesh.new()
	_head_mesh.size = Vector3(0.62, 1.05, 0.3)

	_lamp_mesh = BoxMesh.new()
	_lamp_mesh.size = Vector3(0.26, 0.26, 0.26)


func _build_intersection(center: Vector3, key: Vector2i) -> void:
	var ns_material := _lamp_material()
	var ew_material := _lamp_material()
	_intersections.append({
		"key": key,
		"ns": ns_material,
		"ew": ew_material,
	})

	for corner in [
		Vector3(CORNER_OFFSET, 0.12, -CORNER_OFFSET),
		Vector3(-CORNER_OFFSET, 0.12, CORNER_OFFSET),
	]:
		var mast_transform := Transform3D(Basis.IDENTITY, center + corner).looking_at(
			center + Vector3(0, corner.y, 0),
			Vector3.UP
		)
		var mast := Node3D.new()
		mast.name = "Signal_%d_%d" % [key.x, key.y]
		mast.transform = mast_transform
		add_child(mast)

		_pole_transforms.append(
			mast_transform * Transform3D(Basis.IDENTITY, Vector3(0, POLE_HEIGHT * 0.5, 0))
		)
		_head_transforms.append(
			mast_transform * Transform3D(Basis.IDENTITY, Vector3(0, LAMP_HEIGHT, 0))
		)
		_add_lamp(mast, Vector3(0, LAMP_HEIGHT + LAMP_SPACING * 0.5, -0.18), ns_material)
		_add_lamp(mast, Vector3(0, LAMP_HEIGHT - LAMP_SPACING * 0.5, -0.18), ew_material)


func _add_lamp(mast: Node3D, offset: Vector3, material: StandardMaterial3D) -> void:
	var lamp := MeshInstance3D.new()
	lamp.mesh = _lamp_mesh
	lamp.material_override = material
	lamp.position = offset
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mast.add_child(lamp)


func _add_multimesh(mesh: Mesh, material: Material, transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for index in transforms.size():
		multimesh.set_instance_transform(index, transforms[index])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multimesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


func _lamp_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(0.05, 0.05, 0.05)
	material.emission_enabled = true
	material.emission_energy_multiplier = 2.4
	return material


func _process(delta: float) -> void:
	if director == null or _intersections.is_empty():
		return
	_refresh -= delta
	if _refresh > 0.0:
		return
	_refresh = REFRESH_INTERVAL
	_refresh_now()


func _refresh_now() -> void:
	if director == null:
		return
	for entry in _intersections:
		var key: Vector2i = entry["key"]
		_apply((entry["ns"] as StandardMaterial3D), director.light_state(key, Vector3.FORWARD))
		_apply((entry["ew"] as StandardMaterial3D), director.light_state(key, Vector3.RIGHT))


func _apply(material: StandardMaterial3D, state: int) -> void:
	var color := signal_color(state)
	material.albedo_color = color
	material.emission = color


## Shared colour language for signal masts, debug markers, and tests.
static func signal_color(state: int) -> Color:
	match state:
		TrafficDirector.LIGHT_GREEN:
			return Color(0.20, 1.0, 0.38)
		TrafficDirector.LIGHT_YELLOW:
			return Color(1.0, 0.80, 0.10)
		_:
			return Color(1.0, 0.16, 0.12)
