class_name TrafficSignals
extends Node3D
## Emissive signal masts at every city intersection.
##
## Each intersection gets two masts on opposite corners. The top lamp shows the
## north-south state and the bottom lamp the east-west state, read from
## TrafficDirector at 10 Hz. Poles, heads, and lamps are batched through
## MultiMesh, so a 31×31 city adds five draw calls instead of thousands of
## nodes. Masts are decorative and have no collision.

const REFRESH_INTERVAL := 0.1
## Legacy offset for a 14 m carriageway: 7 m half-width + 1.2 m kerb clearance.
const CORNER_OFFSET := 8.2
const POLE_HEIGHT := 4.4
const LAMP_HEIGHT := 4.25
const LAMP_SPACING := 0.52

var director: TrafficDirector = null

var _intersections: Array[Dictionary] = []
var _lamp_multimesh: MultiMesh = null
var _refresh := 0.0
var _pole_material: StandardMaterial3D = null
var _head_material: StandardMaterial3D = null
var _pole_mesh: CylinderMesh = null
var _head_mesh: BoxMesh = null
var _lamp_mesh: BoxMesh = null


## Legacy uniform setup for synthetic probes: both axes share one road list.
func setup(director_ref: TrafficDirector, road_centers: Array[float]) -> void:
	setup_axes(director_ref, road_centers, road_centers, [], [])


## Builds one mast pair per real intersection. The corner clearance follows
## each road's own half-width so a mast never stands in a wide arterial.
func setup_axes(
	director_ref: TrafficDirector,
	x_centers: Array[float],
	z_centers: Array[float],
	x_widths: Array[float],
	z_widths: Array[float]
) -> void:
	director = director_ref
	_build_materials()
	_intersections.clear()

	var pole_transforms: Array[Transform3D] = []
	var head_transforms: Array[Transform3D] = []
	var lamp_transforms: Array[Transform3D] = []

	for x in x_centers.size():
		var x_half := 7.0
		if x < x_widths.size():
			x_half = x_widths[x] * 0.5
		for z in z_centers.size():
			var z_half := 7.0
			if z < z_widths.size():
				z_half = z_widths[z] * 0.5
			var center := Vector3(x_centers[x], 0.0, z_centers[z])
			var key := Vector2i(x, z)
			var ns_indices: Array[int] = []
			var ew_indices: Array[int] = []
			for corner in [
				Vector3(x_half + 1.2, 0.12, -(z_half + 1.2)),
				Vector3(-(x_half + 1.2), 0.12, z_half + 1.2),
			]:
				var mast_transform := Transform3D(Basis.IDENTITY, center + corner).looking_at(
					center + Vector3(0, corner.y, 0),
					Vector3.UP
				)
				pole_transforms.append(
					mast_transform * Transform3D(Basis.IDENTITY, Vector3(0, POLE_HEIGHT * 0.5, 0))
				)
				head_transforms.append(
					mast_transform * Transform3D(Basis.IDENTITY, Vector3(0, LAMP_HEIGHT, 0))
				)
				ns_indices.append(lamp_transforms.size())
				lamp_transforms.append(
					mast_transform * Transform3D(
						Basis.IDENTITY,
						Vector3(0, LAMP_HEIGHT + LAMP_SPACING * 0.5, -0.18)
					)
				)
				ew_indices.append(lamp_transforms.size())
				lamp_transforms.append(
					mast_transform * Transform3D(
						Basis.IDENTITY,
						Vector3(0, LAMP_HEIGHT - LAMP_SPACING * 0.5, -0.18)
					)
				)
			_intersections.append({
				"key": key,
				"ns": ns_indices,
				"ew": ew_indices,
			})

	_add_multimesh(_pole_mesh, _pole_material, pole_transforms, "Poles")
	_add_multimesh(_head_mesh, _head_material, head_transforms, "Heads")
	_add_multimesh(_lamp_mesh, _lamp_material(), lamp_transforms, "Lamps", true)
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


func intersection_count() -> int:
	return _intersections.size()


func lamp_count() -> int:
	if _lamp_multimesh == null:
		return 0
	return _lamp_multimesh.instance_count


func _lamp_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.albedo_color = Color.WHITE
	return material


func _add_multimesh(
	mesh: Mesh,
	material: Material,
	transforms: Array[Transform3D],
	node_name: String,
	use_colors := false
) -> void:
	if transforms.is_empty():
		return
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.use_colors = use_colors
	multimesh.instance_count = transforms.size()
	for index in transforms.size():
		multimesh.set_instance_transform(index, transforms[index])
		if use_colors:
			multimesh.set_instance_color(index, Color(0.1, 0.1, 0.1))

	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multimesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	if use_colors:
		_lamp_multimesh = multimesh


func _process(delta: float) -> void:
	if director == null or _intersections.is_empty():
		return
	_refresh -= delta
	if _refresh > 0.0:
		return
	_refresh = REFRESH_INTERVAL
	_refresh_now()


func _refresh_now() -> void:
	if director == null or _lamp_multimesh == null:
		return
	for intersection in _intersections:
		var key: Vector2i = intersection["key"]
		var ns_color := _color_for(director.light_state(key, Vector3.FORWARD))
		var ew_color := _color_for(director.light_state(key, Vector3.RIGHT))
		for index in intersection["ns"]:
			_lamp_multimesh.set_instance_color(index, ns_color)
		for index in intersection["ew"]:
			_lamp_multimesh.set_instance_color(index, ew_color)


func _color_for(state: int) -> Color:
	match state:
		TrafficDirector.LIGHT_GREEN:
			return Color(0.10, 1.0, 0.35)
		TrafficDirector.LIGHT_YELLOW:
			return Color(1.0, 0.72, 0.08)
		_:
			return Color(1.0, 0.08, 0.06)
