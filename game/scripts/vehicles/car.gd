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
const WHEEL_RADIUS := 0.34
const STEER_LIMIT := 0.48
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
var _steer_nodes: Array[Node3D] = []
var _spin_nodes: Array[Node3D] = []
var _turn_amount := 0.0
var _distance_travelled := 0.0


func _ready() -> void:
	add_to_group("cars")
	collision_layer = 4
	collision_mask = 15
	_build_light_materials()
	_apply_paint()
	_clear_proxy_visuals()
	_parked_model = _instantiate_model(SEDAN_PARKED, "ParkedSedan")
	_build_model_references(_parked_model)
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
		_detail_model.visible = true
		if _parked_model != null:
			_parked_model.visible = false
		_build_model_references(_detail_model)
	else:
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


func _build_model_references(model: Node3D) -> void:
	_steer_nodes.clear()
	_spin_nodes.clear()
	if model == null:
		return
	for node_name in ["steer_FL", "steer_FR"]:
		var steer := model.find_child(node_name, true, false) as Node3D
		if steer != null:
			_steer_nodes.append(steer)
	for node_name in ["wheel_FL", "wheel_FR", "wheel_RL", "wheel_RR"]:
		var wheel := model.find_child(node_name, true, false) as Node3D
		if wheel != null:
			_spin_nodes.append(wheel)


func _update_wheels(delta: float) -> void:
	var steer_input := Input.get_action_strength("move_left") - Input.get_action_strength("move_right")
	var target_turn := steer_input * STEER_LIMIT
	_turn_amount = move_toward(_turn_amount, target_turn, delta * 3.6)
	for steer in _steer_nodes:
		steer.rotation.y = _turn_amount
	_distance_travelled += speed * delta
	var spin := _distance_travelled / WHEEL_RADIUS
	for wheel in _spin_nodes:
		wheel.rotation.x = spin


func _update_brake_lights() -> void:
	if _taillight_material == null:
		return
	var braking := false
	if driver:
		braking = (
			Input.get_action_strength("brake_reverse") > 0.05
			and speed > 0.2
		)
	_taillight_material.emission_energy_multiplier = 5.2 if braking else 1.35
