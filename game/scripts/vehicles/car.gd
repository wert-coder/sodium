class_name Car
extends Vehicle
## Parked and player-driven sedan.
##
## Driving behaviour lives in [Vehicle]. This script owns the visual layer: a
## detailed CC0 sedan while the car is in use, a cheap LOD2 copy while it is
## parked or ambient traffic, paint and light overrides, and wheel motion.

const SEDAN_PARKED := preload(
	"res://assets/third_party/tevy/family_sedan/parked_lod2.glb"
)
const SEDAN_DETAIL := preload(
	"res://assets/third_party/tevy/family_sedan/lod1.glb"
)
const WHEEL_RADIUS := 0.334
const SUSPENSION_REST_DISTANCE := 0.66
const SUSPENSION_SMOOTH := 16.0
const BODY_SMOOTH := 7.0
const BODY_PITCH_LIMIT := 0.12
const BODY_ROLL_LIMIT := 0.12
const PAINT_MATERIALS := ["paint", "paint_body"]
const GLASS_MATERIALS := ["glass", "backlight"]
const HEADLIGHT_MATERIALS := ["light_front"]
const TAILLIGHT_MATERIALS := ["light_rear"]

@export var body_color := Color(0.62, 0.14, 0.16)

var _parked_model: Node3D = null
var _detail_model: Node3D = null
var _paint_material: StandardMaterial3D = null
var _glass_material: StandardMaterial3D = null
var _headlight_material: StandardMaterial3D = null
var _taillight_material: StandardMaterial3D = null
var _driven_rig: Node3D = null
var _body_pivot: Node3D = null
var _wheel_rigs: Array[Dictionary] = []
var _detail_rig_ready := false
var _wheel_spin := 0.0
var _body_heave := 0.0
var _body_pitch := 0.0
var _body_roll := 0.0
var _contact_count := 0


func _ready() -> void:
	add_to_group("cars")
	collision_layer = 4
	collision_mask = 15
	_build_light_materials()
	_apply_paint()
	_clear_proxy_visuals()
	_parked_model = _instantiate_model(SEDAN_PARKED, "ParkedSedan")
	_parked_model.visible = true


## The base class owns throttle, steering, and crash checks. The override adds
## purely visual wheel spin and brake-light response.
func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if not driver:
		return
	_update_wheels(delta)
	_update_brake_lights()


func set_driver(value: bool) -> void:
	super.set_driver(value)
	if value:
		_ensure_detail_model()
		_setup_detail_rig()
		_set_detail_visible(true)
	else:
		_set_detail_visible(false)
		_update_brake_lights()


func _apply_paint() -> void:
	if _paint_material == null:
		_paint_material = StandardMaterial3D.new()
		_paint_material.metallic = 0.55
		_paint_material.roughness = 0.27
		_paint_material.clearcoat_enabled = true
		_paint_material.clearcoat = 0.45
		_paint_material.clearcoat_roughness = 0.12
	_paint_material.albedo_color = body_color
	if _parked_model != null:
		_apply_paint_to_model(_parked_model)
	if _detail_model != null:
		_apply_paint_to_model(_detail_model)


func _build_light_materials() -> void:
	_glass_material = StandardMaterial3D.new()
	_glass_material.albedo_color = Color(0.035, 0.048, 0.062)
	_glass_material.metallic = 0.62
	_glass_material.roughness = 0.06
	_glass_material.clearcoat_enabled = true
	_glass_material.clearcoat = 0.6
	_glass_material.clearcoat_roughness = 0.05

	_headlight_material = StandardMaterial3D.new()
	_headlight_material.albedo_color = Color(1.0, 0.94, 0.78)
	_headlight_material.emission_enabled = true
	_headlight_material.emission = Color(1.0, 0.91, 0.68)
	_headlight_material.emission_energy_multiplier = 3.4
	_headlight_material.roughness = 0.22

	_taillight_material = StandardMaterial3D.new()
	_taillight_material.albedo_color = Color(0.38, 0.015, 0.012)
	_taillight_material.emission_enabled = true
	_taillight_material.emission = Color(1.0, 0.035, 0.02)
	_taillight_material.emission_energy_multiplier = 1.35
	_taillight_material.roughness = 0.3


func _clear_proxy_visuals() -> void:
	var visual := get_node_or_null("Visual") as Node3D
	if visual == null:
		return
	for child in visual.get_children():
		if child is MeshInstance3D:
			visual.remove_child(child)
			child.queue_free()


func _instantiate_model(scene: PackedScene, node_name: String) -> Node3D:
	var visual := get_node_or_null("Visual") as Node3D
	if visual == null:
		return null
	var model := scene.instantiate() as Node3D
	if model == null:
		return null
	model.name = node_name
	# The source model faces +Z; the vehicle controller treats -Z as forward.
	model.rotation.y = PI
	visual.add_child(model)
	_apply_paint_to_model(model)
	_apply_light_materials(model)
	return model


func _ensure_detail_model() -> void:
	if _detail_model != null:
		return
	_detail_model = _instantiate_model(SEDAN_DETAIL, "DrivenSedan")
	if _detail_model != null:
		_detail_model.visible = false


func _set_detail_visible(detail: bool) -> void:
	if detail and _detail_model != null:
		if _driven_rig != null:
			_driven_rig.visible = true
		_detail_model.visible = true
		if _parked_model != null:
			_parked_model.visible = false
	else:
		if _driven_rig != null:
			_driven_rig.visible = false
		if _detail_model != null:
			_detail_model.visible = false
		if _parked_model != null:
			_parked_model.visible = true


func _apply_paint_to_model(model: Node3D) -> void:
	if model == null or _paint_material == null:
		return
	_override_named_surfaces(model, PAINT_MATERIALS, _paint_material)


func _apply_light_materials(model: Node3D) -> void:
	if model == null:
		return
	_override_named_surfaces(model, GLASS_MATERIALS, _glass_material)
	_override_named_surfaces(model, HEADLIGHT_MATERIALS, _headlight_material)
	_override_named_surfaces(model, TAILLIGHT_MATERIALS, _taillight_material)


func _override_named_surfaces(
	model: Node3D,
	material_names: Array,
	material: Material
) -> void:
	if material == null:
		return
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for surface in mesh_instance.mesh.get_surface_count():
			var current := mesh_instance.get_active_material(surface)
			if current != null and material_names.has(String(current.resource_name)):
				mesh_instance.set_surface_override_material(surface, material)


## Splits the imported sedan into a body pivot and four live wheel pivots.
## Wheels keep their authored transforms while gaining a suspension ray each;
## the body meshes move under BodyPivot so heave, dive, and roll never move the
## contact patches off the road.
func _setup_detail_rig() -> void:
	if _detail_rig_ready or _detail_model == null:
		return
	var visual := get_node_or_null("Visual") as Node3D
	if visual == null:
		return
	var steer_fl := _detail_model.find_child("steer_FL", true, false) as Node3D
	var steer_fr := _detail_model.find_child("steer_FR", true, false) as Node3D
	var wheel_rl := _detail_model.find_child("wheel_RL", true, false) as Node3D
	var wheel_rr := _detail_model.find_child("wheel_RR", true, false) as Node3D
	if steer_fl == null or steer_fr == null or wheel_rl == null or wheel_rr == null:
		return
	var spin_fl := steer_fl.find_child("wheel_FL", true, false) as Node3D
	var spin_fr := steer_fr.find_child("wheel_FR", true, false) as Node3D
	if spin_fl == null or spin_fr == null:
		return

	_driven_rig = Node3D.new()
	_driven_rig.name = "DrivenRig"
	visual.add_child(_driven_rig)
	for node in [steer_fl, steer_fr, wheel_rl, wheel_rr]:
		node.reparent(_driven_rig, true)

	_body_pivot = Node3D.new()
	_body_pivot.name = "BodyPivot"
	_driven_rig.add_child(_body_pivot)
	_detail_model.reparent(_body_pivot, true)

	_add_wheel_rig(steer_fl, spin_fl, true, true, "FL")
	_add_wheel_rig(steer_fr, spin_fr, true, false, "FR")
	_add_wheel_rig(null, wheel_rl, false, true, "RL")
	_add_wheel_rig(null, wheel_rr, false, false, "RR")
	_detail_rig_ready = true


func _add_wheel_rig(
	steer: Node3D,
	spin: Node3D,
	front: bool,
	left: bool,
	label: String
) -> void:
	var node := steer if steer != null else spin
	var rig := {
		"node": node,
		"steer": steer,
		"spin": spin,
		"base_position": node.position,
		"base_steer_y": steer.rotation.y if steer != null else 0.0,
		"base_spin_x": spin.rotation.x,
		"spin_sign": -signf(spin.global_basis.x.normalized().dot(global_basis.x)),
		"front": front,
		"left": left,
		"compression": 0.0,
		"ray": null,
	}
	var ray := RayCast3D.new()
	ray.name = "Suspension" + label
	ray.position = Vector3(node.position.x, node.position.y + 0.26, node.position.z)
	ray.target_position = Vector3(0.0, -0.95, 0.0)
	ray.collision_mask = 1
	ray.add_exception(self)
	ray.enabled = true
	add_child(ray)
	rig["ray"] = ray
	_wheel_rigs.append(rig)


func _update_wheels(delta: float) -> void:
	var steer := dynamics.steer_angle
	for rig in _wheel_rigs:
		var steer_node := rig["steer"] as Node3D
		if steer_node != null:
			steer_node.rotation.y = float(rig["base_steer_y"]) + steer
	_wheel_spin += speed * delta / WHEEL_RADIUS
	for rig in _wheel_rigs:
		var spin_node := rig["spin"] as Node3D
		if spin_node != null:
			spin_node.rotation.x = (
				float(rig["base_spin_x"])
				+ _wheel_spin * float(rig["spin_sign"])
			)
	_update_suspension(delta)


## Four downward rays find the road under each wheel. The wheel pivots follow
## the contact height, while the body pivot takes the average heave plus a
## slope and weight-transfer tilt. That gives visible spring travel over curbs
## and speed bumps without letting the cosmetic body move the collision shape.
func _update_suspension(delta: float) -> void:
	if _body_pivot == null:
		return
	var contacts := 0
	var sum_offset := 0.0
	var front_offset := 0.0
	var front_count := 0
	var rear_offset := 0.0
	var rear_count := 0
	var left_offset := 0.0
	var left_count := 0
	var right_offset := 0.0
	var right_count := 0
	for rig in _wheel_rigs:
		var ray := rig["ray"] as RayCast3D
		var node := rig["node"] as Node3D
		if ray == null or node == null:
			continue
		ray.force_raycast_update()
		rig["compression"] = 0.0
		if not ray.is_colliding():
			continue
		var point := ray.get_collision_point()
		var local_point := to_local(point)
		var target_y := local_point.y + WHEEL_RADIUS
		node.position.y = lerpf(
			node.position.y,
			target_y,
			clampf(SUSPENSION_SMOOTH * delta, 0.0, 1.0)
		)
		var offset := target_y - float(rig["base_position"].y)
		rig["compression"] = VehicleDynamics.compression_for(
			ray.global_position.distance_to(point),
			SUSPENSION_REST_DISTANCE
		)
		contacts += 1
		sum_offset += offset
		if bool(rig["front"]):
			front_offset += offset
			front_count += 1
		else:
			rear_offset += offset
			rear_count += 1
		if bool(rig["left"]):
			left_offset += offset
			left_count += 1
		else:
			right_offset += offset
			right_count += 1
	_contact_count = contacts
	if contacts == 0:
		_apply_body(0.0, 0.0, 0.0, delta)
		return
	var heave := sum_offset / float(contacts)
	var terrain_pitch := 0.0
	if front_count > 0 and rear_count > 0:
		terrain_pitch = atan2(
			front_offset / front_count - rear_offset / rear_count,
			VehicleDynamics.WHEELBASE
		)
	var terrain_roll := 0.0
	if left_count > 0 and right_count > 0:
		terrain_roll = atan2(
			right_offset / right_count - left_offset / left_count,
			VehicleDynamics.TRACK_WIDTH
		)
	_apply_body(heave, terrain_pitch, terrain_roll, delta)


func _apply_body(heave: float, terrain_pitch: float, terrain_roll: float, delta: float) -> void:
	var dynamic_pitch := clampf(
		dynamics.longitudinal_accel * 0.008, -0.035, 0.035
	)
	var dynamic_roll := clampf(
		-dynamics.lateral_accel * 0.010, -0.035, 0.035
	)
	var blend := clampf(BODY_SMOOTH * delta, 0.0, 1.0)
	_body_heave = lerpf(_body_heave, clampf(heave, -0.12, 0.12), blend)
	_body_pitch = lerpf(
		_body_pitch,
		clampf(terrain_pitch + dynamic_pitch, -BODY_PITCH_LIMIT, BODY_PITCH_LIMIT),
		blend
	)
	_body_roll = lerpf(
		_body_roll,
		clampf(terrain_roll + dynamic_roll, -BODY_ROLL_LIMIT, BODY_ROLL_LIMIT),
		blend
	)
	_body_pivot.position.y = _body_heave
	_body_pivot.rotation.x = _body_pitch
	_body_pivot.rotation.z = _body_roll


func detail_rig_ready() -> bool:
	return _detail_rig_ready


func wheel_rig_count() -> int:
	return _wheel_rigs.size()


func suspension_contact_count() -> int:
	return _contact_count


func body_pitch() -> float:
	return _body_pitch


func body_roll() -> float:
	return _body_roll


func body_heave() -> float:
	return _body_heave


func wheel_compressions() -> Array[float]:
	var values: Array[float] = []
	for rig in _wheel_rigs:
		values.append(float(rig["compression"]))
	return values


func _update_brake_lights() -> void:
	if _taillight_material == null:
		return
	var braking := false
	if driver:
		braking = (
			Input.get_action_strength("brake_reverse") > 0.05
			and speed > 0.2
		) or Input.is_action_pressed("handbrake")
	_taillight_material.emission_energy_multiplier = 5.2 if braking else 1.35
