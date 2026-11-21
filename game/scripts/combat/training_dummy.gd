class_name TrainingDummy
extends CharacterBody3D
## Stationary melee target on the south sidewalk near the safehouse.
##
## The dummy owns its own health, hit flash, stagger, grab and throw state. It
## exposes the small duck-typed contract `MeleeController` expects so future
## light targets (civilians, props) can share the same code path.

signal defeated
signal reset

const MAX_HEALTH := 60.0
const RESET_SECONDS := 6.0
const THROW_DAMAGE := 8.0
const STAGGER_LIGHT := 0.3
const STAGGER_HEAVY := 0.55
const HEAVY_DAMAGE := 18.0
const FLASH_DECAY := 5.5
const FRICTION := 9.0
const TARGET_LAYER := 32
const SOLID_MASK := 5
const DUMMY_COLOR := Color("#7A2F38")
const TRIM_COLOR := Color("#161A20")
const RING_COLOR := Color("#F5C451")

var health := MAX_HEALTH
var hit_count := 0
var defeats := 0

var _grabbed := false
var _thrown := false
var _throw_airborne := false
var _defeated := false
var _defeat_timer := 0.0
var _stagger_time := 0.0
var _flash := 0.0
var _land_damage_pending := false
var _home_position := Vector3.ZERO
var _home_yaw := 0.0
var _visual: Node3D = null
var _padded_material: StandardMaterial3D = null


func _ready() -> void:
	add_to_group("melee_targets")
	collision_layer = TARGET_LAYER
	collision_mask = SOLID_MASK
	floor_snap_length = 0.5
	_home_position = global_position
	_home_yaw = rotation.y
	_build_collision()
	_build_visual()


func _build_collision() -> void:
	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	collision.position.y = 0.86
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.7
	collision.shape = capsule
	add_child(collision)


func _build_visual() -> void:
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)

	var trim := StandardMaterial3D.new()
	trim.albedo_color = TRIM_COLOR
	trim.roughness = 0.8

	_padded_material = StandardMaterial3D.new()
	_padded_material.albedo_color = DUMMY_COLOR
	_padded_material.roughness = 0.92
	_padded_material.emission_enabled = true
	_padded_material.emission = RING_COLOR
	_padded_material.emission_energy_multiplier = 0.0

	var ring_material := StandardMaterial3D.new()
	ring_material.albedo_color = RING_COLOR
	ring_material.emission_enabled = true
	ring_material.emission = RING_COLOR
	ring_material.emission_energy_multiplier = 2.2

	_add_cylinder("Base", 0.42, 0.1, Vector3(0, 0.05, 0), trim)
	_add_cylinder("Post", 0.1, 0.36, Vector3(0, 0.28, 0), trim)

	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.3
	capsule.height = 1.05
	body.mesh = capsule
	body.material_override = _padded_material
	body.position.y = 1.0
	_visual.add_child(body)

	var chest := MeshInstance3D.new()
	var chest_mesh := BoxMesh.new()
	chest_mesh.size = Vector3(0.5, 0.44, 0.24)
	chest.mesh = chest_mesh
	chest.material_override = _padded_material
	chest.position.y = 1.1
	_visual.add_child(chest)

	var head := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.21
	sphere.height = 0.42
	head.mesh = sphere
	head.material_override = _padded_material
	head.position.y = 1.74
	_visual.add_child(head)

	var visor := MeshInstance3D.new()
	var visor_mesh := BoxMesh.new()
	visor_mesh.size = Vector3(0.28, 0.08, 0.05)
	visor.mesh = visor_mesh
	visor.material_override = trim
	visor.position = Vector3(0, 1.77, -0.19)
	_visual.add_child(visor)

	for side in [-1.0, 1.0]:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.15
		torus.outer_radius = 0.23
		torus.rings = 20
		torus.ring_segments = 8
		ring.mesh = torus
		ring.material_override = ring_material
		ring.rotation.x = PI * 0.5
		ring.position = Vector3(0, 1.1, side * 0.27)
		_visual.add_child(ring)

	var label := Label3D.new()
	label.text = "TRAINING DUMMY\nlight target"
	label.font_size = 32
	label.pixel_size = 0.005
	label.outline_size = 7
	label.modulate = RING_COLOR
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 2.3
	_visual.add_child(label)


func _add_cylinder(
	node_name: String,
	radius: float,
	height: float,
	offset: Vector3,
	material: Material
) -> void:
	var mesh := MeshInstance3D.new()
	mesh.name = node_name
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = height
	cylinder.radial_segments = 12
	mesh.mesh = cylinder
	mesh.material_override = material
	mesh.position = offset
	_visual.add_child(mesh)


func _physics_process(delta: float) -> void:
	_tick_flash(delta)
	if _defeated:
		_defeat_timer -= delta
		_visual.rotation.z = lerp_angle(_visual.rotation.z, PI * 0.5, 7.0 * delta)
		if _defeat_timer <= 0.0:
			reset_dummy()
		return

	if _grabbed:
		velocity = Vector3.ZERO
		return

	if not is_on_floor():
		velocity.y -= _gravity() * delta
	else:
		velocity.y = maxf(velocity.y, -0.1)

	_tick_stagger(delta)
	move_and_slide()

	if _thrown:
		if not is_on_floor():
			_throw_airborne = true
		elif _throw_airborne:
			_thrown = false
			_throw_airborne = false
			velocity.x *= 0.2
			velocity.z *= 0.2
			if _land_damage_pending:
				_land_damage_pending = false
				_apply_damage(THROW_DAMAGE, Vector3.ZERO, global_position)
			return

	if not _thrown:
		velocity.x = move_toward(velocity.x, 0.0, FRICTION * delta)
		velocity.z = move_toward(velocity.z, 0.0, FRICTION * delta)


func _tick_flash(delta: float) -> void:
	if _flash <= 0.0:
		return
	_flash = maxf(0.0, _flash - FLASH_DECAY * delta)
	if _padded_material != null:
		_padded_material.emission_energy_multiplier = _flash * 2.4


func _tick_stagger(delta: float) -> void:
	if _stagger_time <= 0.0:
		_visual.rotation.x = lerp_angle(_visual.rotation.x, 0.0, 10.0 * delta)
		return
	_stagger_time = maxf(0.0, _stagger_time - delta)
	var progress := 1.0 - _stagger_time / STAGGER_HEAVY
	var lean := sin(clampf(progress, 0.0, 1.0) * PI) * 0.3
	_visual.rotation.x = lerp_angle(_visual.rotation.x, lean, 14.0 * delta)


func _gravity() -> float:
	return ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)


func take_melee_hit(damage: float, impulse: Vector3, hit_point: Vector3) -> bool:
	if _defeated or _grabbed:
		return false
	_apply_damage(damage, impulse, hit_point)
	return true


## Firearm contract. Bullets rock the weighted base harder than a punch but
## still only slide it a fraction of the impulse, so follow-up shots stay on
## target. Headshots are resolved by the shooter from `firearm_head_height`.
func take_firearm_hit(damage: float, impulse: Vector3, hit_point: Vector3) -> bool:
	if _defeated or _grabbed:
		return false
	_apply_damage(damage, impulse * 0.2, hit_point)
	_stagger_time = maxf(_stagger_time, STAGGER_HEAVY)
	return true


func firearm_head_height() -> float:
	return 1.55


func _apply_damage(damage: float, impulse: Vector3, _hit_point: Vector3) -> void:
	health = maxf(0.0, health - damage)
	hit_count += 1
	_flash = 1.0
	_stagger_time = STAGGER_HEAVY if damage >= HEAVY_DAMAGE else STAGGER_LIGHT
	# The dummy is a weighted bag on a base: it rocks and flashes but barely
	# slides, so repeated swings stay in range without the player chasing it.
	velocity = impulse * 0.12
	if health <= 0.0:
		_defeat()


func _defeat() -> void:
	if _defeated:
		return
	_defeated = true
	_thrown = false
	_throw_airborne = false
	_land_damage_pending = false
	_grabbed = false
	health = 0.0
	_defeat_timer = RESET_SECONDS
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	defeats += 1
	GameState.show_toast("Training dummy down — it resets in %d s" % int(RESET_SECONDS))
	defeated.emit()


func is_grabbable() -> bool:
	return not _defeated and not _grabbed


func begin_grab(_holder: Node3D) -> void:
	if _defeated:
		return
	_grabbed = true
	_thrown = false
	_throw_airborne = false
	_land_damage_pending = false
	velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0


func release_from_grab(launch_velocity: Vector3) -> void:
	if _defeated:
		return
	_grabbed = false
	collision_layer = TARGET_LAYER
	collision_mask = SOLID_MASK
	velocity = launch_velocity
	_thrown = launch_velocity.length_squared() > 0.1
	_throw_airborne = false
	_land_damage_pending = _thrown


func is_grabbed() -> bool:
	return _grabbed


func is_thrown() -> bool:
	return _thrown


func is_defeated() -> bool:
	return _defeated


func melee_health() -> float:
	return health


func melee_max_health() -> float:
	return MAX_HEALTH


func melee_display_name() -> String:
	return "Training Dummy"


func melee_target_radius() -> float:
	return 0.38


## Puts the dummy back on its mark with full health. Tests and the reset timer
## both use this; it deliberately does not consume a random number.
func reset_dummy() -> void:
	_defeated = false
	_grabbed = false
	_thrown = false
	_throw_airborne = false
	_land_damage_pending = false
	_defeat_timer = 0.0
	_stagger_time = 0.0
	_flash = 0.0
	health = MAX_HEALTH
	hit_count = 0
	velocity = Vector3.ZERO
	collision_layer = TARGET_LAYER
	collision_mask = SOLID_MASK
	global_position = _home_position
	rotation.y = _home_yaw
	_visual.rotation = Vector3.ZERO
	if _padded_material != null:
		_padded_material.emission_energy_multiplier = 0.0
	reset.emit()
