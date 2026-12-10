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

	var rubber := StandardMaterial3D.new()
	rubber.albedo_color = Color("#191A1B")
	rubber.roughness = 0.96

	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color("#394146")
	steel.roughness = 0.4
	steel.metallic = 0.72

	var tape := StandardMaterial3D.new()
	tape.albedo_color = Color("#8B795D")
	tape.roughness = 0.9

	_padded_material = StandardMaterial3D.new()
	_padded_material.albedo_color = Color("#564434")
	_padded_material.roughness = 0.93
	_padded_material.emission_enabled = true
	_padded_material.emission = Color("#FFB066")
	_padded_material.emission_energy_multiplier = 0.0

	# Weighted rubber base and steel spine make the bag read as street-level
	# gym equipment instead of a glowing arcade target.
	_add_cylinder("Base", 0.46, 0.14, Vector3(0, 0.07, 0), rubber)
	_add_cylinder("BaseRing", 0.34, 0.055, Vector3(0, 0.17, 0), steel)
	_add_cylinder("Spine", 0.075, 0.34, Vector3(0, 0.32, 0), steel)

	var bag := MeshInstance3D.new()
	bag.name = "Bag"
	var bag_mesh := CylinderMesh.new()
	bag_mesh.top_radius = 0.25
	bag_mesh.bottom_radius = 0.31
	bag_mesh.height = 1.0
	bag_mesh.radial_segments = 14
	bag.mesh = bag_mesh
	bag.material_override = _padded_material
	bag.position.y = 1.02
	_visual.add_child(bag)

	_add_cylinder("Neck", 0.115, 0.16, Vector3(0, 1.57, 0), _padded_material)

	var head := MeshInstance3D.new()
	head.name = "Head"
	var sphere := SphereMesh.new()
	sphere.radius = 0.205
	sphere.height = 0.41
	sphere.radial_segments = 12
	sphere.rings = 6
	head.mesh = sphere
	head.material_override = _padded_material
	head.position.y = 1.78
	_visual.add_child(head)

	_add_cylinder("TopCap", 0.105, 0.07, Vector3(0, 1.985, 0), steel)

	# Worn tape bands around the bag. Radii follow the taper so they sit on the
	# surface rather than floating.
	for band in [
		[0.72, 0.297],
		[1.02, 0.281],
		[1.32, 0.264],
	]:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = float(band[1]) - 0.012
		torus.outer_radius = float(band[1]) + 0.018
		torus.rings = 20
		torus.ring_segments = 6
		ring.mesh = torus
		ring.material_override = tape
		ring.position.y = float(band[0])
		_visual.add_child(ring)

	# A taped repair patch and steel shackle finish the silhouette.
	var patch := MeshInstance3D.new()
	patch.name = "Patch"
	var patch_mesh := BoxMesh.new()
	patch_mesh.size = Vector3(0.26, 0.18, 0.018)
	patch.mesh = patch_mesh
	patch.material_override = tape
	patch.position = Vector3(0, 1.16, -0.288)
	_visual.add_child(patch)

	var shackle := MeshInstance3D.new()
	shackle.name = "Shackle"
	var shackle_mesh := TorusMesh.new()
	shackle_mesh.inner_radius = 0.05
	shackle_mesh.outer_radius = 0.085
	shackle_mesh.rings = 14
	shackle_mesh.ring_segments = 6
	shackle.mesh = shackle_mesh
	shackle.material_override = steel
	shackle.rotation.x = PI * 0.5
	shackle.position = Vector3(0, 0.21, 0)
	_visual.add_child(shackle)

	# Rubber, steel, and tape each collapse to one surface. The padded bag
	# material stays shared so the hit flash still lights every padded part.
	MeshBatch.batch_by_material(_visual, "DummyBatch")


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
