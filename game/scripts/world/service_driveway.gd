class_name ServiceDriveway
extends StaticBody3D
## Marked curb cut from the west road onto the safehouse plaza.
##
## The plaza sidewalk is a raised slab with a vertical lip, so the garage and
## used-car lot need an explicit vehicle entrance. The ramp covers the lip and
## the flat apron overlaps the slab by two metres, keeping a car level before
## it reaches the service pads. Only this marked entrance should let a car onto
## the pedestrian plaza; the other curbs stay solid.

const RAMP_LENGTH := 2.0
const APRON_LENGTH := 2.0
const RISE := 0.13
const WIDTH := 9.0


func _ready() -> void:
	add_to_group("service_driveways")
	collision_layer = 1
	collision_mask = 0
	_build()


func _build() -> void:
	# A lighter concrete tone separates the curb cut from the road asphalt,
	# and the painted arrow makes the entrance readable from the west lane.
	var concrete := _make_material(Color("#4A4E54"), 0.86)
	var paint := _make_material(Color("#D8A63A"), 0.70)
	var angle := atan(RISE / RAMP_LENGTH)

	# The ramp starts at road level on the west and meets the apron at the top
	# of the sidewalk lip. Rotating the box gives a smooth drive surface that
	# still collides like the rest of the world.
	_add_surface(
		"Ramp",
		Vector3(RAMP_LENGTH, 0.12, WIDTH),
		Vector3(-RAMP_LENGTH * 0.5, 0.005, 0.0),
		angle,
		concrete
	)
	_add_surface(
		"Apron",
		Vector3(APRON_LENGTH, RISE, WIDTH),
		Vector3(APRON_LENGTH * 0.5, RISE * 0.5, 0.0),
		0.0,
		concrete
	)
	_add_arrow(paint)
	_add_entrance_sign(paint)
	_add_line(
		"RampLineL",
		Vector3(RAMP_LENGTH, 0.006, 0.12),
		Vector3(-RAMP_LENGTH * 0.5, 0.068, -(WIDTH * 0.5 - 0.4)),
		angle,
		paint
	)
	_add_line(
		"RampLineR",
		Vector3(RAMP_LENGTH, 0.006, 0.12),
		Vector3(-RAMP_LENGTH * 0.5, 0.068, WIDTH * 0.5 - 0.4),
		angle,
		paint
	)
	_add_line(
		"ApronLineL",
		Vector3(APRON_LENGTH, 0.006, 0.12),
		Vector3(APRON_LENGTH * 0.5, RISE + 0.003, -(WIDTH * 0.5 - 0.4)),
		0.0,
		paint
	)
	_add_line(
		"ApronLineR",
		Vector3(APRON_LENGTH, 0.006, 0.12),
		Vector3(APRON_LENGTH * 0.5, RISE + 0.003, WIDTH * 0.5 - 0.4),
		0.0,
		paint
	)


func _add_surface(
	surface_name: String,
	size: Vector3,
	position: Vector3,
	rotation_z: float,
	material: StandardMaterial3D
) -> void:
	var mesh := MeshInstance3D.new()
	mesh.name = surface_name
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = material
	mesh.position = position
	mesh.rotation.z = rotation_z
	add_child(mesh)

	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	collision.position = position
	collision.rotation.z = rotation_z
	add_child(collision)


func _add_line(
	line_name: String,
	size: Vector3,
	position: Vector3,
	rotation_z: float,
	material: StandardMaterial3D,
	rotation_y: float = 0.0
) -> void:
	var mesh := MeshInstance3D.new()
	mesh.name = line_name
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = material
	mesh.position = position
	mesh.rotation.z = rotation_z
	mesh.rotation.y = rotation_y
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)


## Low sign on the north edge of the curb cut. It faces the west road so the
## entrance is identifiable before a driver reaches the plaza.
func _add_entrance_sign(material: StandardMaterial3D) -> void:
	var board_material := _make_material(Color("#1B1E24"), 0.72)
	for z in [-6.4, -4.9]:
		_add_line(
			"SignPost",
			Vector3(0.08, 1.35, 0.08),
			Vector3(0.2, 0.75, z),
			0.0,
			board_material
		)
	_add_line(
		"SignBoard",
		Vector3(0.06, 0.75, 2.2),
		Vector3(0.2, 1.75, -5.7),
		0.0,
		board_material
	)
	var label := Label3D.new()
	label.name = "SignLabel"
	label.text = "SERVICE ENTRANCE\nGARAGE · USED CARS"
	label.font_size = 28
	label.pixel_size = 0.006
	label.outline_size = 10
	label.modulate = material.albedo_color.lightened(0.15)
	label.position = Vector3(0.15, 1.75, -5.7)
	label.rotation.y = -PI * 0.5
	add_child(label)
	var light := OmniLight3D.new()
	light.light_color = material.albedo_color
	light.light_energy = 0.6
	light.omni_range = 5.0
	light.position = Vector3(0.0, 1.8, -5.7)
	add_child(light)


## Flat painted arrow on the apron. The shaft and two chevron strips point east,
## into the plaza, so a driver on the west road can read the entrance at night.
func _add_arrow(material: StandardMaterial3D) -> void:
	var y := RISE + 0.004
	_add_line("ArrowShaft", Vector3(0.85, 0.006, 0.14), Vector3(0.55, y, 0.0), 0.0, material)
	_add_line(
		"ArrowHeadN",
		Vector3(0.42, 0.006, 0.13),
		Vector3(1.18, y, 0.11),
		0.0,
		material,
		PI * 0.25
	)
	_add_line(
		"ArrowHeadS",
		Vector3(0.42, 0.006, 0.13),
		Vector3(1.18, y, -0.11),
		0.0,
		material,
		-PI * 0.25
	)


func _make_material(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material
