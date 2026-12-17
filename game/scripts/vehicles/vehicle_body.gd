class_name VehicleBody
extends RefCounted
## Procedural low-poly body kits for the non-sedan vehicle classes.
##
## The sedan keeps its imported CC0 model. The coupe, muscle car, van, and
## motorbike are built from boxes and cylinders so the fleet does not need a
## second asset download, and every kit uses the same node names as the sedan
## rig (`steer_FL`, `wheel_RL`, and so on) so [Car] can build its suspension
## and steering without a per-class code path. Bodies are welded by material
## into a handful of meshes; parked and traffic bodies can weld their wheels
## into the shell because those wheels never spin.

const _WHEEL_SEGMENTS := 14

## Dimensions shared by the physics shape, the visual kit, the plate mount, and
## the damage patches. Sedan values mirror the imported model; the other kits
## are authored around the same ground plane so the chase camera and the door
## transition need no special case.
const LAYOUTS := {
	"sedan": {
		"collision": Vector3(2.0, 1.35, 4.7),
		"collision_y": 0.675,
		"wheel_radius": 0.334,
		"wheelbase": 2.7,
		"track_width": 1.76,
		"wheels": [
			{"label": "FL", "x": -0.88, "z": -1.35, "front": true, "left": true},
			{"label": "FR", "x": 0.88, "z": -1.35, "front": true, "left": false},
			{"label": "RL", "x": -0.88, "z": 1.35, "front": false, "left": true},
			{"label": "RR", "x": 0.88, "z": 1.35, "front": false, "left": false},
		],
		"two_wheeler": false,
		"seat": Vector3(-0.34, 1.02, 0.12),
		"ride_height": 0.90,
		"door_width": 1.05,
		"headlights": [Vector3(-0.63, 0.735, -2.285), Vector3(0.63, 0.735, -2.285)],
		"taillights": [Vector3(-0.67, 0.955, 2.365), Vector3(0.67, 0.955, 2.365)],
		"beam": [Vector3(-0.55, 0.72, -2.1), Vector3(0.55, 0.72, -2.1)],
		"plate_y": 0.55,
		"plate_front_z": 2.50,
		"plate_rear_z": -2.50,
		"plate_front_yaw": 0.0,
		"plate_rear_yaw": PI,
		"damage": {
			"clamp_x": 0.72, "side_x": 0.925,
			"face_front": -2.53, "face_rear": 2.50,
			"clamp_z": 1.62, "min_y": 0.34, "max_y": 0.92,
		},
		"roll_limit": 0.12,
		"pitch_limit": 0.12,
		"lean_gain": 1.0,
	},
	"coupe": {
		"collision": Vector3(1.92, 1.22, 4.45),
		"collision_y": 0.61,
		"wheel_radius": 0.335,
		"wheelbase": 2.76,
		"track_width": 1.66,
		"wheels": [
			{"label": "FL", "x": -0.83, "z": -1.38, "front": true, "left": true},
			{"label": "FR", "x": 0.83, "z": -1.38, "front": true, "left": false},
			{"label": "RL", "x": -0.83, "z": 1.38, "front": false, "left": true},
			{"label": "RR", "x": 0.83, "z": 1.38, "front": false, "left": false},
		],
		"two_wheeler": false,
		"seat": Vector3(-0.33, 0.96, 0.16),
		"ride_height": 0.88,
		"door_width": 1.00,
		"headlights": [Vector3(-0.60, 0.72, -2.10), Vector3(0.60, 0.72, -2.10)],
		"taillights": [Vector3(-0.62, 0.78, 2.10), Vector3(0.62, 0.78, 2.10)],
		"beam": [Vector3(-0.56, 0.72, -2.05), Vector3(0.56, 0.72, -2.05)],
		"plate_y": 0.50,
		"plate_front_z": -2.20,
		"plate_rear_z": 2.20,
		"plate_front_yaw": PI,
		"plate_rear_yaw": 0.0,
		"damage": {
			"clamp_x": 0.66, "side_x": 0.90,
			"face_front": -2.22, "face_rear": 2.20,
			"clamp_z": 1.48, "min_y": 0.34, "max_y": 0.82,
		},
		"roll_limit": 0.14,
		"pitch_limit": 0.11,
		"lean_gain": 1.15,
	},
	"muscle": {
		"collision": Vector3(2.08, 1.38, 4.95),
		"collision_y": 0.69,
		"wheel_radius": 0.36,
		"wheelbase": 2.95,
		"track_width": 1.82,
		"wheels": [
			{"label": "FL", "x": -0.91, "z": -1.45, "front": true, "left": true},
			{"label": "FR", "x": 0.91, "z": -1.45, "front": true, "left": false},
			{"label": "RL", "x": -0.93, "z": 1.50, "front": false, "left": true},
			{"label": "RR", "x": 0.93, "z": 1.50, "front": false, "left": false},
		],
		"two_wheeler": false,
		"seat": Vector3(-0.34, 1.06, 0.18),
		"ride_height": 0.94,
		"door_width": 1.08,
		"headlights": [Vector3(-0.66, 0.80, -2.30), Vector3(0.66, 0.80, -2.30)],
		"taillights": [Vector3(-0.70, 0.88, 2.32), Vector3(0.70, 0.88, 2.32)],
		"beam": [Vector3(-0.60, 0.80, -2.24), Vector3(0.60, 0.80, -2.24)],
		"plate_y": 0.54,
		"plate_front_z": -2.44,
		"plate_rear_z": 2.44,
		"plate_front_yaw": PI,
		"plate_rear_yaw": 0.0,
		"damage": {
			"clamp_x": 0.74, "side_x": 0.98,
			"face_front": -2.46, "face_rear": 2.44,
			"clamp_z": 1.70, "min_y": 0.36, "max_y": 0.94,
		},
		"roll_limit": 0.14,
		"pitch_limit": 0.13,
		"lean_gain": 1.2,
	},
	"van": {
		"collision": Vector3(2.2, 1.95, 5.45),
		"collision_y": 0.975,
		"wheel_radius": 0.38,
		"wheelbase": 3.25,
		"track_width": 1.84,
		"wheels": [
			{"label": "FL", "x": -0.92, "z": -1.60, "front": true, "left": true},
			{"label": "FR", "x": 0.92, "z": -1.60, "front": true, "left": false},
			{"label": "RL", "x": -0.92, "z": 1.65, "front": false, "left": true},
			{"label": "RR", "x": 0.92, "z": 1.65, "front": false, "left": false},
		],
		"two_wheeler": false,
		"seat": Vector3(-0.38, 1.30, -1.45),
		"ride_height": 1.04,
		"door_width": 1.16,
		"headlights": [Vector3(-0.70, 0.78, -2.66), Vector3(0.70, 0.78, -2.66)],
		"taillights": [Vector3(-0.72, 1.02, 2.64), Vector3(0.72, 1.02, 2.64)],
		"beam": [Vector3(-0.64, 0.80, -2.60), Vector3(0.64, 0.80, -2.60)],
		"plate_y": 0.55,
		"plate_front_z": -2.76,
		"plate_rear_z": 2.74,
		"plate_front_yaw": PI,
		"plate_rear_yaw": 0.0,
		"damage": {
			"clamp_x": 0.80, "side_x": 1.03,
			"face_front": -2.78, "face_rear": 2.76,
			"clamp_z": 1.85, "min_y": 0.42, "max_y": 1.42,
		},
		"roll_limit": 0.09,
		"pitch_limit": 0.09,
		"lean_gain": 0.9,
	},
	"bike": {
		"collision": Vector3(0.68, 1.15, 2.25),
		"collision_y": 0.575,
		"wheel_radius": 0.31,
		"wheelbase": 1.56,
		"track_width": 0.0,
		"wheels": [
			{"label": "FL", "x": 0.0, "z": -0.78, "front": true, "left": true},
			{"label": "RL", "x": 0.0, "z": 0.78, "front": false, "left": true},
		],
		"two_wheeler": true,
		"seat": Vector3(0.0, 1.10, 0.10),
		"ride_height": 0.92,
		"door_width": 0.48,
		"headlights": [Vector3(0.0, 0.95, -0.80)],
		"taillights": [Vector3(0.0, 0.80, 0.80)],
		"beam": [Vector3(0.0, 0.92, -0.78), Vector3(0.0, 0.92, -0.78)],
		"plate_y": 0.58,
		"plate_front_z": -0.98,
		"plate_rear_z": 0.98,
		"plate_front_yaw": PI,
		"plate_rear_yaw": 0.0,
		"damage": {
			"clamp_x": 0.22, "side_x": 0.22,
			"face_front": -1.00, "face_rear": 0.98,
			"clamp_z": 0.58, "min_y": 0.40, "max_y": 0.92,
		},
		"roll_limit": 0.42,
		"pitch_limit": 0.06,
		"lean_gain": 3.6,
	},
}


static func layout(style: String) -> Dictionary:
	return LAYOUTS.get(style, LAYOUTS["sedan"]) as Dictionary


## Builds a body kit. `materials` must carry paint, glass, trim, headlight, and
## taillight. With `animate_wheels` false the wheels are welded into a static
## mesh for parked cars and ambient traffic.
static func build(
	style: String,
	materials: Dictionary,
	animate_wheels := true,
	with_rider := false
) -> Node3D:
	var model := Node3D.new()
	model.name = "Body"
	var spec := layout(style)
	var parts := {
		"paint": [], "glass": [], "trim": [],
		"head": [], "tail": [], "wheel": [],
	}
	match style:
		"coupe":
			_build_coupe(parts)
		"muscle":
			_build_muscle(parts)
		"van":
			_build_van(parts)
		"bike":
			_build_bike(parts, animate_wheels)
		_:
			_build_coupe(parts)
	_flush(model, "Paint", parts["paint"], materials.get("paint"), true)
	_flush(model, "Glass", parts["glass"], materials.get("glass"))
	_flush(model, "Trim", parts["trim"], materials.get("trim"))
	_flush(model, "Headlight", parts["head"], materials.get("headlight"))
	_flush(model, "Taillight", parts["tail"], materials.get("taillight"))
	for wheel in spec["wheels"]:
		_build_wheel(model, wheel, spec, materials, animate_wheels, parts["wheel"])
	if not animate_wheels:
		_flush_colored(model, "Wheels", parts["wheel"])
	if with_rider:
		_build_rider(model, materials)
	return model


static func _flush(
	parent: Node3D,
	node_name: String,
	entries: Array,
	material: Material,
	cast_shadow := false
) -> MeshInstance3D:
	if entries.is_empty() or material == null:
		return null
	var mesh := MeshBatch.build(entries, false)
	if mesh.get_surface_count() == 0:
		return null
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if cast_shadow
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	parent.add_child(instance)
	return instance


static func _flush_colored(
	parent: Node3D,
	node_name: String,
	entries: Array
) -> MeshInstance3D:
	if entries.is_empty():
		return null
	var mesh := MeshBatch.build(entries, true)
	if mesh.get_surface_count() == 0:
		return null
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = MeshBatch.vertex_color_material()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance


static func _box(
	size: Vector3,
	position: Vector3,
	rotation := Vector3.ZERO
) -> Dictionary:
	var mesh := BoxMesh.new()
	mesh.size = size
	return {
		"mesh": mesh,
		"transform": Transform3D(Basis.from_euler(rotation), position),
	}


static func _cyl(
	radius: float,
	height: float,
	position: Vector3,
	rotation := Vector3.ZERO,
	segments := 12
) -> Dictionary:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	return {
		"mesh": mesh,
		"transform": Transform3D(Basis.from_euler(rotation), position),
	}


static func _colored(entry: Dictionary, color: Color) -> Dictionary:
	var copy := entry.duplicate()
	copy["color"] = color
	return copy


static func _build_wheel(
	parent: Node3D,
	wheel: Dictionary,
	spec: Dictionary,
	materials: Dictionary,
	animate: bool,
	static_entries: Array
) -> void:
	var radius := float(spec["wheel_radius"])
	var x := float(wheel["x"])
	var z := float(wheel["z"])
	var label := String(wheel["label"])
	var front := bool(wheel["front"])
	var width := 0.24 if not bool(spec["two_wheeler"]) else 0.14
	var wheel_parts := [
		_colored(
			_cyl(radius, width, Vector3.ZERO, Vector3(0.0, 0.0, PI * 0.5), _WHEEL_SEGMENTS),
			Color(0.045, 0.045, 0.05, 0.0)
		),
		_colored(
			_cyl(radius * 0.56, width + 0.012, Vector3.ZERO, Vector3(0.0, 0.0, PI * 0.5), 10),
			Color(0.52, 0.53, 0.56, 0.0)
		),
	]
	var world_parts: Array = []
	for part in wheel_parts:
		var copy := (part as Dictionary).duplicate()
		copy["transform"] = Transform3D(Basis.IDENTITY, Vector3(x, radius, z)) * (
			copy["transform"] as Transform3D
		)
		world_parts.append(copy)
	if not animate:
		static_entries.append_array(world_parts)
		return
	var spin := Node3D.new()
	spin.name = "wheel_" + label
	spin.position = Vector3(x, radius, z)
	parent.add_child(spin)
	if front:
		var steer := Node3D.new()
		steer.name = "steer_" + label
		steer.position = Vector3(x, radius, z)
		parent.add_child(steer)
		spin.reparent(steer)
		_build_fork(steer, spec, materials, label)
	var instance := MeshInstance3D.new()
	instance.name = "wheel_" + label + "_mesh"
	instance.mesh = MeshBatch.build(wheel_parts, true)
	instance.material_override = MeshBatch.vertex_color_material()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spin.add_child(instance)


## A fork and handlebar turn with the front wheel on the motorbike. Cars skip
## this; their front wheels sit under the body with no visible suspension.
static func _build_fork(
	steer: Node3D,
	spec: Dictionary,
	materials: Dictionary,
	label: String
) -> void:
	if not bool(spec.get("two_wheeler", false)) or label != "FL":
		return
	var fork := [
		_cyl(0.035, 0.62, Vector3(-0.10, 0.34, 0.10), Vector3(0.32, 0.0, 0.0), 8),
		_cyl(0.035, 0.62, Vector3(0.10, 0.34, 0.10), Vector3(0.32, 0.0, 0.0), 8),
		_box(Vector3(0.62, 0.055, 0.055), Vector3(0.0, 0.68, 0.0)),
		_box(Vector3(0.09, 0.05, 0.05), Vector3(-0.31, 0.68, 0.0)),
		_box(Vector3(0.09, 0.05, 0.05), Vector3(0.31, 0.68, 0.0)),
	]
	_flush(steer, "Fork", fork, materials.get("trim"))


static func _build_coupe(parts: Dictionary) -> void:
	(parts["paint"] as Array).append_array([
		_box(Vector3(1.82, 0.46, 4.20), Vector3(0.0, 0.62, 0.0)),
		_box(Vector3(1.72, 0.12, 1.35), Vector3(0.0, 0.90, -1.32)),
		_box(Vector3(1.72, 0.10, 0.92), Vector3(0.0, 0.88, 1.48)),
		_box(Vector3(1.42, 0.07, 1.25), Vector3(0.0, 1.25, 0.20)),
		_box(Vector3(1.80, 0.18, 0.26), Vector3(0.0, 0.52, -2.02)),
		_box(Vector3(1.80, 0.18, 0.26), Vector3(0.0, 0.52, 2.02)),
		_box(Vector3(0.14, 0.10, 0.26), Vector3(-0.94, 0.92, -0.62)),
		_box(Vector3(0.14, 0.10, 0.26), Vector3(0.94, 0.92, -0.62)),
	])
	(parts["glass"] as Array).append_array([
		_box(Vector3(1.48, 0.38, 1.55), Vector3(0.0, 1.03, 0.22)),
		_box(Vector3(1.40, 0.44, 0.06), Vector3(0.0, 1.02, -0.68), Vector3(-0.52, 0.0, 0.0)),
		_box(Vector3(1.38, 0.38, 0.06), Vector3(0.0, 1.00, 1.04), Vector3(0.58, 0.0, 0.0)),
	])
	(parts["trim"] as Array).append_array([
		_box(Vector3(0.10, 0.16, 2.60), Vector3(-0.90, 0.38, 0.0)),
		_box(Vector3(0.10, 0.16, 2.60), Vector3(0.90, 0.38, 0.0)),
		_box(Vector3(0.86, 0.16, 0.06), Vector3(0.0, 0.58, -2.14)),
		_box(Vector3(0.62, 0.10, 0.05), Vector3(0.0, 0.40, 2.16)),
	])
	(parts["head"] as Array).append_array([
		_box(Vector3(0.34, 0.11, 0.06), Vector3(-0.58, 0.72, -2.10)),
		_box(Vector3(0.34, 0.11, 0.06), Vector3(0.58, 0.72, -2.10)),
	])
	(parts["tail"] as Array).append_array([
		_box(Vector3(0.36, 0.10, 0.06), Vector3(-0.58, 0.78, 2.08)),
		_box(Vector3(0.36, 0.10, 0.06), Vector3(0.58, 0.78, 2.08)),
	])


static func _build_muscle(parts: Dictionary) -> void:
	(parts["paint"] as Array).append_array([
		_box(Vector3(1.98, 0.52, 4.72), Vector3(0.0, 0.66, 0.0)),
		_box(Vector3(1.88, 0.16, 1.55), Vector3(0.0, 0.98, -1.55)),
		_box(Vector3(0.52, 0.12, 0.52), Vector3(0.0, 1.10, -1.48)),
		_box(Vector3(1.50, 0.08, 1.35), Vector3(0.0, 1.34, 0.25)),
		_box(Vector3(1.85, 0.12, 1.00), Vector3(0.0, 0.95, 1.60)),
		_box(Vector3(1.50, 0.05, 0.26), Vector3(0.0, 1.06, 2.02)),
		_box(Vector3(1.96, 0.20, 0.28), Vector3(0.0, 0.55, -2.30)),
		_box(Vector3(1.96, 0.20, 0.28), Vector3(0.0, 0.55, 2.30)),
		_box(Vector3(0.16, 0.10, 0.28), Vector3(-1.02, 1.00, -0.65)),
		_box(Vector3(0.16, 0.10, 0.28), Vector3(1.02, 1.00, -0.65)),
	])
	(parts["glass"] as Array).append_array([
		_box(Vector3(1.54, 0.42, 1.66), Vector3(0.0, 1.10, 0.26)),
		_box(Vector3(1.46, 0.46, 0.06), Vector3(0.0, 1.08, -0.72), Vector3(-0.50, 0.0, 0.0)),
		_box(Vector3(1.44, 0.38, 0.06), Vector3(0.0, 1.06, 1.12), Vector3(0.56, 0.0, 0.0)),
	])
	(parts["trim"] as Array).append_array([
		_box(Vector3(0.10, 0.18, 2.90), Vector3(-0.99, 0.40, 0.0)),
		_box(Vector3(0.10, 0.18, 2.90), Vector3(0.99, 0.40, 0.0)),
		_box(Vector3(0.96, 0.20, 0.06), Vector3(0.0, 0.62, -2.42)),
		_box(Vector3(0.70, 0.12, 0.05), Vector3(0.0, 0.44, 2.44)),
	])
	(parts["head"] as Array).append_array([
		_box(Vector3(0.36, 0.12, 0.06), Vector3(-0.64, 0.80, -2.38)),
		_box(Vector3(0.36, 0.12, 0.06), Vector3(0.64, 0.80, -2.38)),
	])
	(parts["tail"] as Array).append_array([
		_box(Vector3(0.42, 0.11, 0.06), Vector3(-0.64, 0.88, 2.34)),
		_box(Vector3(0.42, 0.11, 0.06), Vector3(0.64, 0.88, 2.34)),
	])


static func _build_van(parts: Dictionary) -> void:
	(parts["paint"] as Array).append_array([
		_box(Vector3(2.10, 1.20, 5.25), Vector3(0.0, 1.00, 0.0)),
		_box(Vector3(2.02, 0.08, 5.10), Vector3(0.0, 1.62, 0.0)),
		_box(Vector3(2.14, 0.22, 0.32), Vector3(0.0, 0.52, -2.66)),
		_box(Vector3(2.14, 0.22, 0.32), Vector3(0.0, 0.52, 2.64)),
		_box(Vector3(0.16, 0.16, 0.30), Vector3(-1.10, 1.28, -1.85)),
		_box(Vector3(0.16, 0.16, 0.30), Vector3(1.10, 1.28, -1.85)),
	])
	(parts["glass"] as Array).append_array([
		_box(Vector3(1.88, 0.58, 0.08), Vector3(0.0, 1.32, -2.60), Vector3(-0.12, 0.0, 0.0)),
		_box(Vector3(0.07, 0.46, 0.92), Vector3(-1.06, 1.28, -1.62)),
		_box(Vector3(0.07, 0.46, 0.92), Vector3(1.06, 1.28, -1.62)),
	])
	(parts["trim"] as Array).append_array([
		_box(Vector3(0.10, 0.20, 3.60), Vector3(-1.08, 0.44, 0.35)),
		_box(Vector3(0.10, 0.20, 3.60), Vector3(1.08, 0.44, 0.35)),
		_box(Vector3(1.00, 0.22, 0.06), Vector3(0.0, 0.64, -2.72)),
		_box(Vector3(0.72, 0.14, 0.05), Vector3(0.0, 0.46, 2.72)),
	])
	(parts["head"] as Array).append_array([
		_box(Vector3(0.38, 0.14, 0.06), Vector3(-0.68, 0.78, -2.72)),
		_box(Vector3(0.38, 0.14, 0.06), Vector3(0.68, 0.78, -2.72)),
	])
	(parts["tail"] as Array).append_array([
		_box(Vector3(0.30, 0.30, 0.06), Vector3(-0.74, 1.02, 2.68)),
		_box(Vector3(0.30, 0.30, 0.06), Vector3(0.74, 1.02, 2.68)),
	])


static func _build_bike(parts: Dictionary, animate_wheels: bool) -> void:
	(parts["paint"] as Array).append_array([
		_box(Vector3(0.34, 0.26, 0.62), Vector3(0.0, 0.82, -0.10)),
		_box(Vector3(0.30, 0.10, 0.54), Vector3(0.0, 0.90, 0.34)),
		_box(Vector3(0.20, 0.22, 0.34), Vector3(0.0, 0.68, 0.20)),
	])
	var trim := [
		_box(Vector3(0.38, 0.32, 0.50), Vector3(0.0, 0.56, 0.0)),
		_box(Vector3(0.08, 0.30, 0.08), Vector3(-0.12, 0.42, 0.58), Vector3(0.35, 0.0, 0.0)),
		_box(Vector3(0.08, 0.30, 0.08), Vector3(0.12, 0.42, 0.58), Vector3(0.35, 0.0, 0.0)),
		_cyl(0.045, 0.78, Vector3(0.20, 0.38, 0.28), Vector3(PI * 0.5, 0.0, 0.0), 8),
		_box(Vector3(0.16, 0.30, 0.10), Vector3(0.0, 0.62, 0.60)),
	]
	if not animate_wheels:
		# Parked and ambient bikes weld their wheels, so the fork is static too.
		trim.append_array([
			_cyl(0.035, 0.64, Vector3(-0.10, 0.58, -0.68), Vector3(0.32, 0.0, 0.0), 8),
			_cyl(0.035, 0.64, Vector3(0.10, 0.58, -0.68), Vector3(0.32, 0.0, 0.0), 8),
			_box(Vector3(0.60, 0.055, 0.055), Vector3(0.0, 0.90, -0.78)),
			_box(Vector3(0.09, 0.05, 0.05), Vector3(-0.30, 0.90, -0.78)),
			_box(Vector3(0.09, 0.05, 0.05), Vector3(0.30, 0.90, -0.78)),
		])
	(parts["trim"] as Array).append_array(trim)
	(parts["glass"] as Array).append_array([
		_box(Vector3(0.26, 0.14, 0.10), Vector3(0.0, 0.98, -0.46), Vector3(-0.30, 0.0, 0.0)),
	])
	(parts["head"] as Array).append_array([
		_box(Vector3(0.22, 0.14, 0.10), Vector3(0.0, 0.94, -0.72)),
	])
	(parts["tail"] as Array).append_array([
		_box(Vector3(0.18, 0.08, 0.05), Vector3(0.0, 0.82, 0.64)),
	])


static func _build_rider(model: Node3D, materials: Dictionary) -> void:
	var rider := Node3D.new()
	rider.name = "Rider"
	model.add_child(rider)
	var jacket := [
		_box(Vector3(0.40, 0.56, 0.26), Vector3(0.0, 1.16, 0.10), Vector3(-0.24, 0.0, 0.0)),
		_box(Vector3(0.14, 0.46, 0.16), Vector3(-0.24, 1.02, -0.16), Vector3(-0.85, 0.0, 0.0)),
		_box(Vector3(0.14, 0.46, 0.16), Vector3(0.24, 1.02, -0.16), Vector3(-0.85, 0.0, 0.0)),
		_box(Vector3(0.16, 0.42, 0.18), Vector3(-0.17, 0.66, 0.20), Vector3(0.55, 0.0, 0.0)),
		_box(Vector3(0.16, 0.42, 0.18), Vector3(0.17, 0.66, 0.20), Vector3(0.55, 0.0, 0.0)),
	]
	_flush(rider, "Jacket", jacket, materials.get("trim"))
	var helmet := [
		_box(Vector3(0.28, 0.30, 0.30), Vector3(0.0, 1.52, -0.02), Vector3(-0.16, 0.0, 0.0)),
	]
	_flush(rider, "Helmet", helmet, materials.get("glass"))
