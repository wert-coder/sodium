class_name Safehouse
extends Area3D
## A full brick safehouse on the plaza edge. Entering the porch autosaves and
## clears police heat; leaving resets the trigger so the next entry saves again.
##
## The house is a closed exterior: porch, door, two storeys, gable roof, and
## windows. The Area3D trigger and the respawn point east of it are unchanged.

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


## A two-storey brick house rather than a floating doorway: stone foundation,
## belt course, quoins, sash windows with shutters, a gable roof, and a covered
## porch. The sidewalk line stays clear because the porch columns sit south of
## the walking line, and the sign hangs above head height.
func _build_visuals() -> void:
	var brick := _material(Color("#6B4030"), 0.92, 0.0)
	var brick_dark := _material(Color("#563125"), 0.94, 0.0)
	var stone := _material(Color("#8A8172"), 0.86, 0.0)
	var trim := _material(Color("#C8BEA9"), 0.72, 0.0)
	var door := _material(Color("#1E3B38"), 0.42, 0.5)
	var shutter := _material(Color("#243B32"), 0.78, 0.0)
	var roof := _material(Color("#2C3033"), 0.68, 0.35)
	var metal := _material(Color("#343B3E"), 0.42, 0.68)
	var wood := _material(Color("#5B412C"), 0.78, 0.0)
	var brass := _material(Color("#B08D4F"), 0.34, 0.8)
	var sign_panel := _material(Color("#1A211F"), 0.52, 0.35)
	var glass := _emissive(Color("#FFD3A0"), 0.85)
	var teal := _emissive(Color("#45E0D0"), 0.9)
	var warm := _emissive(Color("#FFD3A0"), 2.4)

	# Foundation and body. The lower floor is full width; the upper floor steps
	# in slightly so the belt course reads as a real storey line.
	_add_box("Foundation", Vector3(4.9, 0.5, 5.9), Vector3(0, 0.25, 3.75), stone)
	_add_box("LowerBody", Vector3(4.6, 3.3, 5.6), Vector3(0, 1.65, 3.75), brick)
	_add_box("UpperBody", Vector3(4.4, 2.9, 5.4), Vector3(0, 4.75, 3.8), brick)
	_add_box("BeltCourse", Vector3(4.75, 0.16, 5.75), Vector3(0, 3.3, 3.75), stone)
	_add_box("BeltCap", Vector3(4.65, 0.06, 5.65), Vector3(0, 3.4, 3.75), trim)

	# Stone quoins break up the brick corners on both street and rear corners.
	for side: float in [-1.0, 1.0]:
		for z in [0.95, 6.55]:
			for y in [0.7, 1.5, 2.3, 3.7, 4.5, 5.3]:
				_add_box(
					"Quoin%.0f_%.0f_%.0f" % [side, z * 10.0, y * 10.0],
					Vector3(0.36, 0.28, 0.36),
					Vector3(side * 2.3, y, z),
					stone
				)

	# Gable roof: a solid triangular prism with a ridge along the house depth.
	var roof_mesh := MeshInstance3D.new()
	roof_mesh.name = "GableRoof"
	var prism := PrismMesh.new()
	prism.size = Vector3(5.2, 2.4, 6.4)
	roof_mesh.mesh = prism
	roof_mesh.position = Vector3(0, 7.4, 3.75)
	roof_mesh.material_override = roof
	add_child(roof_mesh)
	_add_box("EaveFront", Vector3(5.25, 0.18, 0.2), Vector3(0, 6.2, 0.6), trim)
	_add_box("EaveBack", Vector3(5.25, 0.18, 0.2), Vector3(0, 6.2, 6.9), trim)
	for side: float in [-1.0, 1.0]:
		_add_box(
			"EaveSide%.0f" % side,
			Vector3(0.2, 0.18, 6.4),
			Vector3(side * 2.6, 6.2, 3.75),
			trim
		)
	_add_box("RidgeCap", Vector3(0.16, 0.1, 6.5), Vector3(0, 8.6, 3.75), metal)
	_add_box("GableVent", Vector3(0.62, 0.5, 0.08), Vector3(0, 7.0, 0.53), brick_dark)

	# Chimney and pots.
	_add_box("Chimney", Vector3(0.6, 2.0, 0.6), Vector3(1.4, 7.4, 5.2), brick)
	_add_box("ChimneyCap", Vector3(0.76, 0.12, 0.76), Vector3(1.4, 8.46, 5.2), stone)
	_add_cylinder("ChimneyPot", 0.18, 0.42, Vector3(1.4, 8.73, 5.2), brick_dark, 10)

	# Front porch. The roof overhangs the walk a little, but the columns stand
	# clear of the walking line and the sign hangs above pedestrian height.
	_add_box("PorchFloor", Vector3(4.7, 0.08, 1.1), Vector3(0, 0.04, 0.4), stone)
	_add_box("PorchFloorInset", Vector3(4.3, 0.012, 0.92), Vector3(0, 0.086, 0.4), brick_dark)
	_add_box("PorchRoof", Vector3(4.9, 0.16, 1.3), Vector3(0, 3.02, 0.4), roof)
	_add_box("PorchFascia", Vector3(4.9, 0.24, 0.1), Vector3(0, 2.92, -0.22), trim)
	for side: float in [-1.0, 1.0]:
		_add_box(
			"PorchBase%.0f" % side,
			Vector3(0.36, 0.3, 0.36),
			Vector3(side * 1.9, 0.15, 0.25),
			stone
		)
		_add_box(
			"PorchColumn%.0f" % side,
			Vector3(0.24, 2.55, 0.24),
			Vector3(side * 1.9, 1.58, 0.25),
			trim
		)
		_add_box(
			"PorchCapital%.0f" % side,
			Vector3(0.34, 0.16, 0.34),
			Vector3(side * 1.9, 2.9, 0.25),
			stone
		)

	# Door, frame, transom, and hardware.
	_add_box("Door", Vector3(1.3, 2.3, 0.08), Vector3(0, 1.15, 0.9), door)
	for side: float in [-1.0, 1.0]:
		_add_box(
			"DoorFrame%.0f" % side,
			Vector3(0.12, 2.5, 0.14),
			Vector3(side * 0.71, 1.25, 0.88),
			stone
		)
	_add_box("DoorHead", Vector3(1.65, 0.14, 0.14), Vector3(0, 2.5, 0.88), stone)
	_add_box("Transom", Vector3(1.1, 0.34, 0.04), Vector3(0, 2.7, 0.91), warm, false)
	_add_box("TransomBar", Vector3(1.16, 0.05, 0.06), Vector3(0, 2.7, 0.89), stone)
	for panel in 3:
		_add_box(
			"DoorPanel%d" % panel,
			Vector3(0.92, 0.54, 0.02),
			Vector3(0, 0.5 + panel * 0.6, 0.945),
			door
		)
	_add_box("Handle", Vector3(0.07, 0.24, 0.1), Vector3(0.42, 1.05, 0.93), brass)
	_add_box("KickPlate", Vector3(1.12, 0.18, 0.03), Vector3(0, 0.16, 0.945), brass)
	_add_box("MailSlot", Vector3(0.42, 0.06, 0.04), Vector3(0, 1.72, 0.945), brass)
	_add_box("Threshold", Vector3(1.7, 0.06, 0.5), Vector3(0, 0.03, 0.72), stone)
	_add_box("Doormat", Vector3(1.2, 0.02, 0.7), Vector3(0, 0.1, 0.3), wood)
	_add_box("MatAccent", Vector3(1.1, 0.012, 0.05), Vector3(0, 0.112, 0.56), teal, false)

	# Front windows: two per floor, with shutters, sills, and muntins.
	_add_window_z(
		"LowerFrontL", -1.55, 1.8, 0.85, 1.25, 0.95, -1.0,
		trim, glass, shutter, stone, true
	)
	_add_window_z(
		"LowerFrontR", 1.55, 1.8, 0.85, 1.25, 0.95, -1.0,
		trim, glass, shutter, stone, true
	)
	_add_window_z(
		"UpperFrontL", -1.15, 4.75, 1.0, 1.35, 1.1, -1.0,
		trim, glass, shutter, stone, true
	)
	_add_window_z(
		"UpperFrontR", 1.15, 4.75, 1.0, 1.35, 1.1, -1.0,
		trim, glass, shutter, stone, true
	)

	# Side windows keep the house readable from the plaza.
	for side: float in [-1.0, 1.0]:
		for z in [2.55, 4.9]:
			_add_window_x(
				"LowerSide%.0f_%.0f" % [side, z * 10.0],
				side, z, 1.8, 0.85, 1.25, 2.3,
				trim, glass, shutter, stone
			)
			_add_window_x(
				"UpperSide%.0f_%.0f" % [side, z * 10.0],
				side, z, 4.75, 0.9, 1.3, 2.2,
				trim, glass, shutter, stone
			)

	# Rear elevation.
	_add_window_z(
		"LowerBack", 0.0, 1.8, 1.0, 1.2, 6.55, 1.0,
		trim, glass, shutter, stone, false
	)
	for side: float in [-1.0, 1.0]:
		_add_window_z(
			"UpperBack%.0f" % side, side * 1.1, 4.75, 0.9, 1.3, 6.55, 1.0,
			trim, glass, shutter, stone, false
		)

	# Downspouts at the front corners.
	for side: float in [-1.0, 1.0]:
		_add_box(
			"Downspout%.0f" % side,
			Vector3(0.1, 5.7, 0.1),
			Vector3(side * 2.38, 3.15, 0.9),
			metal
		)

	# Lit sign above the porch. The plaque is authored first so the economy
	# contract's "rest" check reads the service line even as the sign art
	# changes; the larger SAFEHOUSE label sits above it.
	_add_box("SignBoard", Vector3(2.65, 0.5, 0.1), Vector3(0, 2.77, -0.22), sign_panel)
	_add_box("Plaque", Vector3(1.9, 0.26, 0.05), Vector3(0, 2.34, -0.24), sign_panel)
	_add_label(
		"rest  ·  clear heat  ·  save",
		Color("#BFD8CE"),
		Vector3(0, 2.34, -0.3),
		PI,
		22
	)
	_add_label("SAFEHOUSE", Color("#F2DFB4"), Vector3(0, 2.78, -0.3), PI, 46)

	# Warm sconces flank the door and a practical lights the porch.
	for side: float in [-1.0, 1.0]:
		_add_box(
			"SconceBracket%.0f" % side,
			Vector3(0.1, 0.22, 0.16),
			Vector3(side * 1.55, 2.15, 0.9),
			metal
		)
		_add_sphere(
			"SconceBulb%.0f" % side,
			0.085,
			Vector3(side * 1.55, 2.28, 0.84),
			warm,
			10,
			5,
			false
		)
	_add_light(Color("#FFD3A0"), 1.15, 5.2, Vector3(0, 2.55, 0.15))

	# Potted shrubs flank the porch, clear of the sidewalk line.
	var shrub := _material(Color("#2E4427"), 0.95, 0.0)
	for side: float in [-1.0, 1.0]:
		_add_cylinder(
			"Pot%.0f" % side,
			0.24,
			0.42,
			Vector3(side * 1.45, 0.3, 0.55),
			stone,
			10
		)
		_add_sphere(
			"Shrub%.0f" % side,
			0.36,
			Vector3(side * 1.45, 0.74, 0.55),
			shrub,
			8,
			5
		)

	# The house is hand-built from many small plates and a dozen materials.
	# One vertex-coloured mesh keeps the palette and emissive sconces for two
	# draws (lit pass plus shadow) instead of one per plate.
	MeshBatch.merge_vertex_colored(self, "SafehouseBatch")

	# One closed body for the house, plus the two porch columns. The trigger
	# sits in front of this wall, so the player never needs to pass through it.
	_add_collision(Vector3(4.6, 6.2, 5.6), Vector3(0, 3.1, 3.75))
	for side: float in [-1.0, 1.0]:
		_add_collision(
			Vector3(0.3, 3.0, 0.3),
			Vector3(side * 1.9, 1.5, 0.25)
		)


## Front or rear sash window. `outward` is -1 for the street face and +1 for
## the rear wall, so glass sits behind the frame and the sill projects outside.
func _add_window_z(
	prefix: String,
	x: float,
	y: float,
	width: float,
	height: float,
	wall_z: float,
	outward: float,
	frame: Material,
	glass: Material,
	shutter: Material,
	stone: Material,
	with_shutters: bool
) -> void:
	var face := wall_z + outward * 0.04
	var half_w := width * 0.5
	var half_h := height * 0.5
	_add_box(prefix + "FrameL", Vector3(0.08, height + 0.16, 0.08),
		Vector3(x - half_w - 0.04, y, face), frame)
	_add_box(prefix + "FrameR", Vector3(0.08, height + 0.16, 0.08),
		Vector3(x + half_w + 0.04, y, face), frame)
	_add_box(prefix + "FrameT", Vector3(width + 0.16, 0.08, 0.08),
		Vector3(x, y + half_h + 0.04, face), frame)
	_add_box(prefix + "FrameB", Vector3(width + 0.16, 0.08, 0.08),
		Vector3(x, y - half_h - 0.04, face), frame)
	_add_box(prefix + "Glass", Vector3(width, height, 0.03),
		Vector3(x, y, wall_z + outward * 0.02), glass, false)
	_add_box(prefix + "MuntinV", Vector3(0.035, height, 0.035),
		Vector3(x, y, wall_z + outward * 0.05), frame, false)
	_add_box(prefix + "MuntinH", Vector3(width, 0.035, 0.035),
		Vector3(x, y, wall_z + outward * 0.05), frame, false)
	_add_box(prefix + "Sill", Vector3(width + 0.32, 0.1, 0.16),
		Vector3(x, y - half_h - 0.09, wall_z + outward * 0.06), stone)
	_add_box(prefix + "Lintel", Vector3(width + 0.32, 0.12, 0.12),
		Vector3(x, y + half_h + 0.12, wall_z + outward * 0.04), stone)
	if not with_shutters:
		return
	for side: float in [-1.0, 1.0]:
		_add_box(
			prefix + "Shutter%.0f" % side,
			Vector3(0.3, height, 0.06),
			Vector3(x + side * (half_w + 0.2), y, wall_z + outward * 0.06),
			shutter
		)


## Side sash window. `side` is -1 for the west wall and +1 for the east wall.
func _add_window_x(
	prefix: String,
	side: float,
	z: float,
	y: float,
	width: float,
	height: float,
	wall_x: float,
	frame: Material,
	glass: Material,
	shutter: Material,
	stone: Material
) -> void:
	var face := wall_x + side * 0.04
	var half_w := width * 0.5
	var half_h := height * 0.5
	_add_box(prefix + "FrameL", Vector3(0.08, height + 0.16, 0.08),
		Vector3(face, y, z - half_w - 0.04), frame)
	_add_box(prefix + "FrameR", Vector3(0.08, height + 0.16, 0.08),
		Vector3(face, y, z + half_w + 0.04), frame)
	_add_box(prefix + "FrameT", Vector3(0.08, 0.08, width + 0.16),
		Vector3(face, y + half_h + 0.04, z), frame)
	_add_box(prefix + "FrameB", Vector3(0.08, 0.08, width + 0.16),
		Vector3(face, y - half_h - 0.04, z), frame)
	_add_box(prefix + "Glass", Vector3(0.03, height, width),
		Vector3(wall_x + side * 0.02, y, z), glass, false)
	_add_box(prefix + "MuntinV", Vector3(0.035, height, 0.035),
		Vector3(wall_x + side * 0.05, y, z), frame, false)
	_add_box(prefix + "MuntinH", Vector3(0.035, 0.035, width),
		Vector3(wall_x + side * 0.05, y, z), frame, false)
	_add_box(prefix + "Sill", Vector3(0.16, 0.1, width + 0.32),
		Vector3(wall_x + side * 0.06, y - half_h - 0.09, z), stone)
	_add_box(prefix + "Lintel", Vector3(0.12, 0.12, width + 0.32),
		Vector3(wall_x + side * 0.04, y + half_h + 0.12, z), stone)
	for shutter_side: float in [-1.0, 1.0]:
		_add_box(
			prefix + "Shutter%.0f" % shutter_side,
			Vector3(0.06, height, 0.3),
			Vector3(wall_x + side * 0.06, y, z + shutter_side * (half_w + 0.2)),
			shutter
		)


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
