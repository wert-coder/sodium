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
const HEADLIGHT_ENERGY := 3.4
const TAILLIGHT_ENERGY := 1.35
const BRAKE_ENERGY := 5.2
const PLATE_SIZE := Vector2(0.46, 0.13)
const PLATE_FONT_SIZE := 48
const PLATE_PIXEL_SIZE := 0.0024

@export var body_color := Color(0.62, 0.14, 0.16)
## Empty on civilian cars. The owned sedan sets this before entering the tree,
## so only one car in the city pays for the extra plate quads and text.
var plate_text := ""

# The parked LOD2 sedan is plain-coloured with no palette textures, so it bakes
# once into a paint shell, glass, taillights, and one vertex-coloured body.
# Every parked car then costs four draws instead of sixteen while still taking
# per-car paint and brake-light updates through the shared body materials.
static var _parked_parts := {}
static var _parked_shell_material: ShaderMaterial = null
const PARKED_SHELL_SHADER := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

void fragment() {
	ALBEDO = COLOR.rgb;
	METALLIC = COLOR.a;
	ROUGHNESS = mix(0.88, 0.16, COLOR.a);
}
"""

var _parked_model: Node3D = null
var _detail_model: Node3D = null
var _paint_material: StandardMaterial3D = null
var _glass_material: StandardMaterial3D = null
var _trim_material: StandardMaterial3D = null
var _headlight_material: StandardMaterial3D = null
var _taillight_material: StandardMaterial3D = null
var _layout: Dictionary = VehicleBody.LAYOUTS["sedan"]
var _driven_rig: Node3D = null
var _body_pivot: Node3D = null
var _wheel_rigs: Array[Dictionary] = []
var _detail_rig_ready := false
var _wheel_spin := 0.0
var _body_heave := 0.0
var _body_pitch := 0.0
var _body_roll := 0.0
var _contact_count := 0
var _damage_root: Node3D = null
var _damage_patches: Dictionary = {}
var _damage_material: StandardMaterial3D = null
var _skid_fx: SkidFx = null
var _rear_contacts: Array[Vector3] = []


func _ready() -> void:
	add_to_group("cars")
	collision_layer = 4
	collision_mask = 15
	vehicle_class = VehicleClass.resolve(vehicle_class)
	_layout = VehicleBody.layout(VehicleClass.style_for(vehicle_class))
	_apply_class_collision()
	_build_light_materials()
	_apply_paint()
	_clear_proxy_visuals()
	_adjust_headlight_beams()
	if VehicleClass.style_for(vehicle_class) == "sedan":
		_parked_model = _instantiate_model(SEDAN_PARKED, "ParkedSedan")
	else:
		_parked_model = _build_procedural_model(
			"Parked" + style_name().capitalize(),
			false,
			false
		)
	if _parked_model != null:
		_parked_model.visible = true
		_prune_parked_shadows(_parked_model)


func style_name() -> String:
	return VehicleClass.style_for(vehicle_class)


## The imported sedan keeps its original box. Procedural kits carry their own
## full collision size and centre height so a van blocks a lane and a bike
## slips through the same gaps a pedestrian can use.
func _apply_class_collision() -> void:
	var collision := get_node_or_null("Collision") as CollisionShape3D
	if collision == null:
		return
	var shape := collision.shape as BoxShape3D
	if shape == null:
		return
	# Scene sub-resources can be shared across instances; duplicate before
	# resizing so one van does not widen every parked sedan.
	shape = shape.duplicate() as BoxShape3D
	shape.size = _layout["collision"] as Vector3
	collision.shape = shape
	collision.position = Vector3(0.0, float(_layout["collision_y"]), 0.0)


## The sedan scene carries two headlight spotlights. Move them onto the kit's
## lamps; a motorbike only uses one beam, so the second is parked inside it.
func _adjust_headlight_beams() -> void:
	var beams := _layout.get("beam", []) as Array
	for index in 2:
		var beam := get_node_or_null("Visual/HeadlightBeam" + ("L" if index == 0 else "R")) as Node3D
		if beam == null:
			continue
		if index < beams.size():
			beam.position = beams[index] as Vector3
		else:
			# A motorbike has one lamp, so its second sedan beam parks dark.
			beam.visible = false


## The base class owns throttle, steering, and crash checks. The override adds
## purely visual wheel spin and brake-light response.
func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if not driver:
		return
	_update_wheels(delta)
	_update_brake_lights()
	if _skid_fx != null:
		_skid_fx.update_skid(skid_intensity, _rear_contacts, rotation.y, delta)


func set_driver(value: bool) -> void:
	super.set_driver(value)
	if value:
		_ensure_detail_model()
		_setup_detail_rig()
		_set_detail_visible(true)
		_ensure_skid_fx()
	else:
		_set_detail_visible(false)
		_update_brake_lights()


## A burnt shell keeps its geometry but loses every lamp and skid emitter.
func _on_wrecked() -> void:
	super._on_wrecked()
	if _headlight_material != null:
		_headlight_material.emission_energy_multiplier = 0.0
	if _taillight_material != null:
		_taillight_material.emission_energy_multiplier = 0.0
	if _skid_fx != null:
		_skid_fx.visible = false


## Skid FX is built on first drive and then kept: parked cars stay one node
## lean, while a car that has been driven keeps its marks after exit.
func _ensure_skid_fx() -> void:
	if _skid_fx != null:
		return
	_skid_fx = SkidFx.new()
	_skid_fx.name = "SkidFx"
	add_child(_skid_fx)


func _apply_paint() -> void:
	if _paint_material == null:
		_paint_material = StandardMaterial3D.new()
		_paint_material.resource_name = "paint"
		_paint_material.metallic = 0.55
		_paint_material.roughness = 0.27
		_paint_material.clearcoat_enabled = true
		_paint_material.clearcoat = 0.45
		_paint_material.clearcoat_roughness = 0.12
	# A battered car keeps its colour but loses gloss and picks up road grime.
	# Condition is restored on load, so the wear reads across save sessions too.
	var wear := clampf(1.0 - condition_ratio(), 0.0, 1.0)
	_paint_material.metallic = lerpf(0.55, 0.34, wear)
	_paint_material.roughness = lerpf(0.27, 0.58, wear)
	_paint_material.clearcoat = lerpf(0.45, 0.10, wear)
	_paint_material.albedo_color = body_color.darkened(wear * 0.22)
	if _damage_material != null:
		_damage_material.albedo_color = body_color.darkened(0.55)
	if _parked_model != null:
		_apply_paint_to_model(_parked_model)
	if _detail_model != null:
		_apply_paint_to_model(_detail_model)


func set_body_color(value: Color) -> void:
	body_color = value
	_apply_paint()


func _build_light_materials() -> void:
	_glass_material = StandardMaterial3D.new()
	_glass_material.resource_name = "glass"
	_glass_material.albedo_color = Color(0.035, 0.048, 0.062)
	_glass_material.metallic = 0.62
	_glass_material.roughness = 0.06
	_glass_material.clearcoat_enabled = true
	_glass_material.clearcoat = 0.6
	_glass_material.clearcoat_roughness = 0.05

	_trim_material = StandardMaterial3D.new()
	_trim_material.resource_name = "trim"
	_trim_material.albedo_color = Color(0.085, 0.095, 0.11)
	_trim_material.metallic = 0.35
	_trim_material.roughness = 0.58

	_headlight_material = StandardMaterial3D.new()
	_headlight_material.resource_name = "light_front"
	_headlight_material.albedo_color = Color(1.0, 0.94, 0.78)
	_headlight_material.emission_enabled = true
	_headlight_material.emission = Color(1.0, 0.91, 0.68)
	_headlight_material.emission_energy_multiplier = HEADLIGHT_ENERGY
	_headlight_material.roughness = 0.22

	_taillight_material = StandardMaterial3D.new()
	_taillight_material.resource_name = "light_rear"
	_taillight_material.albedo_color = Color(0.38, 0.015, 0.012)
	_taillight_material.emission_enabled = true
	_taillight_material.emission = Color(1.0, 0.035, 0.02)
	_taillight_material.emission_energy_multiplier = TAILLIGHT_ENERGY
	_taillight_material.roughness = 0.3


## A parked sedan is mostly trim, glass, interior, and wheels. Only the body
## needs to cast; the rest adds dozens of shadow-pass surfaces per car for
## shadows no one can see beside a kerb.
func _prune_parked_shadows(model: Node3D) -> void:
	if model == null:
		return
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := child as MeshInstance3D
		if mesh_instance.name == "body" or mesh_instance.name == "Paint":
			continue
		mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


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
	if scene == SEDAN_PARKED:
		return _instantiate_baked_parked(visual, node_name)
	var model := scene.instantiate() as Node3D
	if model == null:
		return null
	model.name = node_name
	# The source model faces +Z; the vehicle controller treats -Z as forward.
	model.rotation.y = PI
	visual.add_child(model)
	_apply_paint_to_model(model)
	_apply_light_materials(model)
	_install_plate(model)
	return model


## Replaces the sixteen-surface parked sedan with four meshes: paint, glass,
## taillights, and one vertex-coloured shell. The source has no palette
## textures, so baking the static surfaces keeps their colours and metallic
## response without losing the per-car paint or brake-light materials.
func _instantiate_baked_parked(visual: Node3D, node_name: String) -> Node3D:
	var parts := _baked_parked_parts()
	if parts.is_empty():
		return null
	var model := Node3D.new()
	model.name = node_name
	model.rotation.y = PI
	var node_names := {
		"paint": "Paint",
		"glass": "Glass",
		"headlight": "Headlight",
		"taillight": "Taillight",
		"static": "Shell",
	}
	for key in parts:
		var mesh_instance := MeshInstance3D.new()
		mesh_instance.name = node_names.get(key, String(key).capitalize())
		mesh_instance.mesh = parts[key]
		match key:
			"paint":
				mesh_instance.material_override = _paint_material
				mesh_instance.cast_shadow = (
					GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				)
			"glass":
				mesh_instance.material_override = _glass_material
				mesh_instance.cast_shadow = (
					GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				)
			"headlight":
				mesh_instance.material_override = _headlight_material
				mesh_instance.cast_shadow = (
					GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				)
			"taillight":
				mesh_instance.material_override = _taillight_material
				mesh_instance.cast_shadow = (
					GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				)
			_:
				if _parked_shell_material == null:
					var shader := Shader.new()
					shader.code = PARKED_SHELL_SHADER
					_parked_shell_material = ShaderMaterial.new()
					_parked_shell_material.shader = shader
				mesh_instance.material_override = _parked_shell_material
				mesh_instance.cast_shadow = (
					GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				)
		model.add_child(mesh_instance)
	visual.add_child(model)
	_install_plate(model)
	return model


static func _baked_parked_parts() -> Dictionary:
	if not _parked_parts.is_empty():
		return _parked_parts
	var scene := SEDAN_PARKED.instantiate() as Node3D
	if scene == null:
		return {}
	var buckets := {
		"paint": [], "glass": [], "headlight": [], "taillight": [], "static": []
	}
	for raw in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := raw as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		var transform := _relative_model_transform(mesh_instance, scene)
		for surface in mesh_instance.mesh.get_surface_count():
			var material := mesh_instance.get_active_material(surface)
			var material_name := (
				String(material.resource_name) if material != null else ""
			)
			var bucket := "static"
			if PAINT_MATERIALS.has(material_name):
				bucket = "paint"
			elif GLASS_MATERIALS.has(material_name):
				bucket = "glass"
			elif HEADLIGHT_MATERIALS.has(material_name):
				bucket = "headlight"
			elif TAILLIGHT_MATERIALS.has(material_name):
				bucket = "taillight"
			var color := Color.WHITE
			if bucket == "static" and material is StandardMaterial3D:
				var standard := material as StandardMaterial3D
				# Alpha carries metallic into the shell shader.
				color = Color(
					standard.albedo_color.r,
					standard.albedo_color.g,
					standard.albedo_color.b,
					clampf(standard.metallic, 0.0, 1.0)
				)
			(buckets[bucket] as Array).append({
				"mesh": mesh_instance.mesh,
				"surface": surface,
				"transform": transform,
				"color": color,
			})
	var parts := {}
	for key in buckets:
		var entries: Array = buckets[key]
		if entries.is_empty():
			continue
		var mesh := MeshBatch.build_surfaces(entries, key == "static")
		if mesh.get_surface_count() > 0:
			parts[key] = mesh
	scene.free()
	_parked_parts = parts
	return _parked_parts


static func _relative_model_transform(node: Node3D, root: Node) -> Transform3D:
	var transform := Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != root:
		if current is Node3D:
			transform = (current as Node3D).transform * transform
		current = current.get_parent()
	return transform


func _ensure_detail_model() -> void:
	if _detail_model != null:
		return
	if style_name() == "sedan":
		_detail_model = _instantiate_model(SEDAN_DETAIL, "DrivenSedan")
	else:
		var two_wheeler := style_name() == "bike"
		_detail_model = _build_procedural_model(
			"Driven" + style_name().capitalize(),
			true,
			two_wheeler
		)
	if _detail_model != null:
		_detail_model.visible = false


## Procedural kits arrive already facing -Z, so unlike the imported sedan they
## need no half-turn. The same node names (`steer_FL`, `wheel_RL`, ...) let the
## shared detail rig build suspension and steering for every kit.
func _build_procedural_model(
	node_name: String,
	animate_wheels: bool,
	with_rider: bool
) -> Node3D:
	var visual := get_node_or_null("Visual") as Node3D
	if visual == null:
		return null
	var model := VehicleBody.build(
		style_name(),
		{
			"paint": _paint_material,
			"glass": _glass_material,
			"trim": _trim_material,
			"headlight": _headlight_material,
			"taillight": _taillight_material,
		},
		animate_wheels,
		with_rider
	)
	if model == null:
		return null
	model.name = node_name
	visual.add_child(model)
	_install_plate(model)
	return model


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


## The owned car carries a readable registration plate front and rear. Civilian
## cars leave [member plate_text] empty, so the quad and label cost stays at one
## car instead of every parked sedan in the city.
func _install_plate(model: Node3D) -> void:
	if model == null or plate_text.is_empty():
		return
	var plate_material := StandardMaterial3D.new()
	plate_material.albedo_color = Color(0.90, 0.89, 0.83)
	plate_material.roughness = 0.58
	plate_material.metallic = 0.0
	for front in [true, false]:
		var root := Node3D.new()
		root.name = "PlateFront" if front else "PlateRear"
		root.position = Vector3(
			0.0,
			float(_layout.get("plate_y", 0.55)),
			float(_layout.get("plate_front_z", 2.50))
			if front
			else float(_layout.get("plate_rear_z", -2.50))
		)
		root.rotation.y = (
			float(_layout.get("plate_front_yaw", 0.0))
			if front
			else float(_layout.get("plate_rear_yaw", PI))
		)
		model.add_child(root)

		var quad := QuadMesh.new()
		quad.size = PLATE_SIZE
		var backing := MeshInstance3D.new()
		backing.name = "PlateBacking"
		backing.mesh = quad
		backing.material_override = plate_material
		backing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(backing)

		var label := Label3D.new()
		label.name = "PlateText"
		label.text = plate_text
		label.font_size = PLATE_FONT_SIZE
		label.pixel_size = PLATE_PIXEL_SIZE
		label.modulate = Color(0.055, 0.065, 0.075)
		label.outline_size = 0
		label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		label.double_sided = false
		label.position = Vector3(0.0, 0.0, 0.006)
		label.render_priority = 1
		root.add_child(label)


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
	if steer_fl == null or wheel_rl == null:
		return
	var spin_fl := steer_fl.find_child("wheel_FL", true, false) as Node3D
	if spin_fl == null:
		return
	var spin_fr: Node3D = null
	if steer_fr != null:
		spin_fr = steer_fr.find_child("wheel_FR", true, false) as Node3D
		if spin_fr == null:
			return

	_driven_rig = Node3D.new()
	_driven_rig.name = "DrivenRig"
	visual.add_child(_driven_rig)
	var wheel_nodes: Array = [steer_fl, wheel_rl]
	if steer_fr != null and wheel_rr != null:
		wheel_nodes = [steer_fl, steer_fr, wheel_rl, wheel_rr]
	for node in wheel_nodes:
		node.reparent(_driven_rig, true)

	_body_pivot = Node3D.new()
	_body_pivot.name = "BodyPivot"
	_driven_rig.add_child(_body_pivot)
	_detail_model.reparent(_body_pivot, true)
	# Panel dents authored while the car was parked follow the body once the
	# driven rig exists, so suspension heave and roll move the crumple with it.
	if _damage_root != null:
		_damage_root.reparent(_body_pivot, true)

	_add_wheel_rig(steer_fl, spin_fl, true, true, "FL")
	if steer_fr != null:
		_add_wheel_rig(steer_fr, spin_fr, true, false, "FR")
	_add_wheel_rig(null, wheel_rl, false, true, "RL")
	if wheel_rr != null:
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
	_wheel_spin += speed * delta / float(_layout.get("wheel_radius", WHEEL_RADIUS))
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
	_rear_contacts.clear()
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
		if not bool(rig["front"]):
			_rear_contacts.append(point)
		var local_point := to_local(point)
		var target_y := local_point.y + float(_layout.get("wheel_radius", WHEEL_RADIUS))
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
			float(_layout.get("wheelbase", VehicleDynamics.WHEELBASE))
		)
	var terrain_roll := 0.0
	if left_count > 0 and right_count > 0:
		terrain_roll = atan2(
			right_offset / right_count - left_offset / left_count,
			maxf(float(_layout.get("track_width", VehicleDynamics.TRACK_WIDTH)), 0.5)
		)
	_apply_body(heave, terrain_pitch, terrain_roll, delta)


func _apply_body(heave: float, terrain_pitch: float, terrain_roll: float, delta: float) -> void:
	var dynamic_pitch := clampf(
		dynamics.longitudinal_accel * 0.008, -0.035, 0.035
	)
	var lean_gain := float(_layout.get("lean_gain", 1.0))
	var roll_limit := float(_layout.get("roll_limit", BODY_ROLL_LIMIT))
	var pitch_limit := float(_layout.get("pitch_limit", BODY_PITCH_LIMIT))
	var dynamic_roll := clampf(
		-dynamics.lateral_accel * 0.010 * lean_gain, -roll_limit, roll_limit
	)
	var blend := clampf(BODY_SMOOTH * delta, 0.0, 1.0)
	_body_heave = lerpf(_body_heave, clampf(heave, -0.12, 0.12), blend)
	_body_pitch = lerpf(
		_body_pitch,
		clampf(terrain_pitch + dynamic_pitch, -pitch_limit, pitch_limit),
		blend
	)
	_body_roll = lerpf(
		_body_roll,
		clampf(terrain_roll + dynamic_roll, -roll_limit, roll_limit),
		blend
	)
	_body_pivot.position.y = _body_heave
	_body_pivot.rotation.x = _body_pitch
	_body_pivot.rotation.z = _body_roll


## One crumpled patch per damaged zone. A shared paint-tinted material keeps the
## cost flat, and the patch sits slightly proud of the panel so it never
## z-fights with the imported body.
func _on_impact_damage(zone: String, _damage: float, local_point: Vector3) -> void:
	_ensure_damage_root()
	if _damage_material == null:
		_damage_material = StandardMaterial3D.new()
		_damage_material.albedo_color = body_color.darkened(0.72)
		_damage_material.metallic = 0.2
		_damage_material.roughness = 0.92
	var patch := _damage_patches.get(zone) as MeshInstance3D
	if patch == null:
		patch = MeshInstance3D.new()
		patch.name = "Dent" + VehicleDamage.zone_label(zone)
		var mesh := SphereMesh.new()
		mesh.radius = 0.5
		mesh.height = 1.0
		mesh.radial_segments = 6
		mesh.rings = 3
		mesh.material = _damage_material
		patch.mesh = mesh
		_damage_root.add_child(patch)
		_damage_patches[zone] = patch
	_update_damage_patch(patch, zone, local_point)
	_update_damage_lighting()
	_apply_paint()


func _ensure_damage_root() -> void:
	if _damage_root != null and is_instance_valid(_damage_root):
		return
	_damage_root = Node3D.new()
	_damage_root.name = "PanelDamage"
	var parent: Node3D = _body_pivot
	if parent == null:
		parent = get_node_or_null("Visual") as Node3D
	if parent == null:
		parent = self
	parent.add_child(_damage_root)


func _update_damage_patch(
	patch: MeshInstance3D,
	zone: String,
	local_point: Vector3
) -> void:
	var extent := VehicleDamage.patch_scale(zone_damage_for(zone))
	var damage: Dictionary = _layout.get("damage", {})
	var min_y := float(damage.get("min_y", 0.34))
	var max_y := float(damage.get("max_y", 0.92))
	var y := clampf(local_point.y, min_y, max_y)
	var clamp_x := float(damage.get("clamp_x", 0.72))
	if zone == "front" or zone == "rear":
		var z := (
			float(damage.get("face_front", -2.53))
			if zone == "front"
			else float(damage.get("face_rear", 2.50))
		)
		patch.position = Vector3(clampf(local_point.x, -clamp_x, clamp_x), y, z)
		patch.scale = Vector3(0.68 * extent, 0.42 * extent, 0.10)
		patch.rotation = Vector3(0.0, 0.0, clampf(local_point.x * 0.22, -0.2, 0.2))
	else:
		var x := (
			float(damage.get("side_x", -0.925))
			if zone == "left"
			else float(damage.get("side_x", 0.925))
		)
		var clamp_z := float(damage.get("clamp_z", 1.62))
		patch.position = Vector3(x, y, clampf(local_point.z, -clamp_z, clamp_z))
		patch.scale = Vector3(0.10, 0.42 * extent, 0.78 * extent)
		patch.rotation = Vector3(clampf(local_point.z * 0.1, -0.18, 0.18), 0.0, 0.0)


func _update_damage_lighting() -> void:
	if _headlight_material != null:
		_headlight_material.emission_energy_multiplier = lerpf(
			HEADLIGHT_ENERGY, 0.42, zone_damage_ratio("front")
		)
	_update_brake_lights()


func _on_repair_damage() -> void:
	for patch in _damage_patches.values():
		if is_instance_valid(patch):
			(patch as Node).queue_free()
	_damage_patches.clear()
	_update_damage_lighting()
	_apply_paint()


## Loaded cars rebuild one dent per saved zone from a representative panel
## point. The exact impact point is not persisted; the panel and severity are
## what the next session needs.
func _on_damage_restored() -> void:
	for zone in VehicleDamage.ZONES:
		if zone_damage_for(zone) > 0.5:
			_on_impact_damage(zone, 0.0, _damage_point_for(zone))
	_update_damage_lighting()
	_apply_paint()


func _damage_point_for(zone: String) -> Vector3:
	match zone:
		"rear":
			return Vector3(0.0, 0.6, 2.3)
		"left":
			return Vector3(-0.9, 0.6, 0.0)
		"right":
			return Vector3(0.9, 0.6, 0.0)
		_:
			return Vector3(0.0, 0.6, -2.3)


func damage_patch_count() -> int:
	return _damage_patches.size()


func has_damage_patch(zone: String) -> bool:
	return _damage_patches.has(zone)


func damage_patch_scale(zone: String) -> float:
	var patch := _damage_patches.get(zone) as MeshInstance3D
	return patch.scale.x if patch != null else 0.0


func skid_fx() -> SkidFx:
	return _skid_fx


func rear_contact_points() -> Array[Vector3]:
	return _rear_contacts.duplicate()


func skid_mark_count() -> int:
	return _skid_fx.mark_count() if _skid_fx != null else 0


func headlight_energy() -> float:
	return _headlight_material.emission_energy_multiplier if _headlight_material != null else 0.0


func taillight_energy() -> float:
	return _taillight_material.emission_energy_multiplier if _taillight_material != null else 0.0


func detail_rig_ready() -> bool:
	return _detail_rig_ready


## Node name of the driven visual, so the acceptance suite can prove each class
## builds its own detailed model instead of a shared sedan fallback.
func detail_model_name() -> String:
	return _detail_model.name if _detail_model != null else ""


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
	var rear_severity := zone_damage_ratio("rear")
	if braking:
		_taillight_material.emission_energy_multiplier = lerpf(
			BRAKE_ENERGY, BRAKE_ENERGY * 0.45, rear_severity
		)
	else:
		_taillight_material.emission_energy_multiplier = lerpf(
			TAILLIGHT_ENERGY, 0.22, rear_severity
		)
