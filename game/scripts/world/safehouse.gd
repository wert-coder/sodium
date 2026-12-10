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


## A recessed brick entry rather than a neon ring: the safehouse now reads as
## a real address on the plaza edge, with a lit door, sconces, and a sign. The
## Area3D trigger and radius are unchanged.
func _build_visuals() -> void:
	var brick := _material(Color("#4B3B31"), 0.9, 0.0)
	var stone := _material(Color("#766D5E"), 0.82, 0.0)
	var door := _material(Color("#1E3B38"), 0.42, 0.5)
	var metal := _material(Color("#343B3E"), 0.42, 0.68)
	var wood := _material(Color("#5B412C"), 0.78, 0.0)
	var brass := _material(Color("#B08D4F"), 0.34, 0.8)
	var sign_panel := _material(Color("#1A211F"), 0.52, 0.35)
	var teal := _emissive(Color("#45E0D0"), 0.9)
	var warm := _emissive(Color("#FFD3A0"), 2.4)

	# Recessed porch: side walls and a back wall with the door at the rear.
	_add_box("BackWall", Vector3(4.4, 3.2, 0.24), Vector3(0, 1.6, 1.05), brick)
	_add_box("SideWallWest", Vector3(0.24, 3.2, 1.2), Vector3(-2.1, 1.6, 0.45), brick)
	_add_box("SideWallEast", Vector3(0.24, 3.2, 1.2), Vector3(2.1, 1.6, 0.45), brick)
	_add_box("PorchCeiling", Vector3(4.44, 0.14, 1.2), Vector3(0, 3.14, 0.45), stone)
	_add_box("Roof", Vector3(4.85, 0.2, 1.65), Vector3(0, 3.31, 0.42), metal)
	_add_box("RoofFascia", Vector3(4.85, 0.34, 0.1), Vector3(0, 3.14, -0.39), stone)

	# Stone corner piers and lintel frame the opening.
	for side: float in [-1.0, 1.0]:
		_add_box(
			"Pier%.0f" % side,
			Vector3(0.34, 3.2, 0.34),
			Vector3(side * 1.98, 1.6, -0.04),
			stone
		)
	_add_box("Lintel", Vector3(4.3, 0.24, 0.36), Vector3(0, 3.02, -0.1), stone)

	# Door, frame, transom, and hardware.
	_add_box("Door", Vector3(1.25, 2.35, 0.09), Vector3(0, 1.18, 0.9), door)
	for side: float in [-1.0, 1.0]:
		_add_box(
			"DoorFrame%.0f" % side,
			Vector3(0.12, 2.5, 0.14),
			Vector3(side * 0.72, 1.25, 0.88),
			stone
		)
	_add_box("DoorHead", Vector3(1.7, 0.12, 0.14), Vector3(0, 2.44, 0.88), stone)
	_add_box("Transom", Vector3(1.12, 0.36, 0.04), Vector3(0, 2.66, 0.91), warm, false)
	for panel in 3:
		_add_box(
			"DoorPanel%d" % panel,
			Vector3(0.92, 0.54, 0.02),
			Vector3(0, 0.52 + panel * 0.6, 0.845),
			door
		)
	_add_box("Handle", Vector3(0.07, 0.24, 0.09), Vector3(0.42, 1.05, 0.82), brass)
	_add_box("KickPlate", Vector3(1.12, 0.18, 0.03), Vector3(0, 0.16, 0.84), brass)
	_add_box("Threshold", Vector3(3.4, 0.09, 0.62), Vector3(0, 0.045, -0.38), stone)
	_add_box("Doormat", Vector3(1.45, 0.02, 0.7), Vector3(0, 0.085, 0.18), wood)
	_add_box("MatAccent", Vector3(1.35, 0.012, 0.05), Vector3(0, 0.1, 0.44), teal, false)

	# Lit sign above the opening. The text faces the avenue; the plaque below
	# keeps the service explanation readable without a floating billboard.
	_add_box("SignBoard", Vector3(2.65, 0.52, 0.1), Vector3(0, 2.84, -0.3), sign_panel)
	# The plaque is authored first so the economy contract's "rest" check reads
	# the service line even as the sign art changes.
	_add_box("Plaque", Vector3(1.9, 0.26, 0.05), Vector3(0, 2.41, -0.33), sign_panel)
	_add_label(
		"rest  ·  clear heat  ·  save",
		Color("#BFD8CE"),
		Vector3(0, 2.415, -0.37),
		PI,
		22
	)
	_add_label("SAFEHOUSE", Color("#F2DFB4"), Vector3(0, 2.86, -0.36), PI, 48)

	# Warm sconces on the piers and a practical over the threshold.
	for side: float in [-1.0, 1.0]:
		_add_box(
			"SconceBracket%.0f" % side,
			Vector3(0.1, 0.22, 0.16),
			Vector3(side * 1.7, 2.18, -0.12),
			metal
		)
		_add_sphere(
			"SconceBulb%.0f" % side,
			0.085,
			Vector3(side * 1.7, 2.31, -0.12),
			warm,
			10,
			5,
			false
		)
	_add_light(Color("#FFD3A0"), 1.15, 4.8, Vector3(0, 2.25, 0.05))

	# Potted shrubs flank the door.
	var shrub := _material(Color("#2E4427"), 0.95, 0.0)
	for side: float in [-1.0, 1.0]:
		_add_cylinder(
			"Pot%.0f" % side,
			0.24,
			0.42,
			Vector3(side * 1.35, 0.3, 0.62),
			stone,
			10
		)
		_add_sphere(
			"Shrub%.0f" % side,
			0.34,
			Vector3(side * 1.35, 0.72, 0.62),
			shrub,
			8,
			5
		)

	# The frontage is hand-built from ~40 tiny plates with a dozen materials.
	# One vertex-coloured mesh keeps its palette and emissive sconces for two
	# draws (lit pass plus shadow) instead of nineteen.
	MeshBatch.merge_vertex_colored(self, "SafehouseBatch")

	_add_collision(Vector3(4.4, 3.2, 0.24), Vector3(0, 1.6, 1.05))
	_add_collision(Vector3(0.24, 3.2, 1.2), Vector3(-2.1, 1.6, 0.45))
	_add_collision(Vector3(0.24, 3.2, 1.2), Vector3(2.1, 1.6, 0.45))
	_add_collision(Vector3(0.34, 3.2, 0.34), Vector3(-1.98, 1.6, -0.04))
	_add_collision(Vector3(0.34, 3.2, 0.34), Vector3(1.98, 1.6, -0.04))
	_add_collision(Vector3(1.25, 2.35, 0.09), Vector3(0, 1.18, 0.9))


func _material(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material


func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color.darkened(0.7)
	material.roughness = 0.55
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	return material


func _add_box(
	box_name: String,
	size: Vector3,
	position: Vector3,
	material: Material,
	cast_shadow := true
) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.name = box_name
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.position = position
	mesh.material_override = material
	mesh.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if cast_shadow
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	add_child(mesh)
	return mesh


func _add_sphere(
	mesh_name: String,
	radius: float,
	position: Vector3,
	material: Material,
	segments := 10,
	rings := 5,
	cast_shadow := true
) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.name = mesh_name
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = segments
	sphere.rings = rings
	mesh.mesh = sphere
	mesh.position = position
	mesh.material_override = material
	mesh.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if cast_shadow
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	add_child(mesh)
	return mesh


func _add_cylinder(
	mesh_name: String,
	radius: float,
	height: float,
	position: Vector3,
	material: Material,
	segments := 12
) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.name = mesh_name
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = height
	cylinder.radial_segments = segments
	mesh.mesh = cylinder
	mesh.position = position
	mesh.material_override = material
	add_child(mesh)
	return mesh


func _add_label(
	text: String,
	color: Color,
	position: Vector3,
	yaw := 0.0,
	font_size := 40
) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = font_size
	label.pixel_size = 0.005
	label.outline_size = 12
	label.outline_modulate = Color(0.03, 0.03, 0.03, 0.9)
	label.modulate = color
	label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	label.double_sided = false
	label.rotation.y = yaw
	label.position = position
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(label)


func _add_light(color: Color, energy: float, range_value: float, position: Vector3) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = range_value
	light.omni_attenuation = 1.15
	light.shadow_enabled = false
	light.position = position
	add_child(light)


func _add_collision(size: Vector3, position: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = position
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	add_child(body)


func _on_body_entered(body: Node3D) -> void:
	if _inside or not body is PlayerController:
		return
	_inside = true
	player_entered.emit()
	SaveManager.autosave("safehouse")


func _on_body_exited(body: Node3D) -> void:
	if body is PlayerController:
		_inside = false
