class_name FirearmController
extends Node
## First firearm: a semi-automatic pistol with aim, fire, and reload.
##
## The controller is a sibling of `MeleeController` under the player. It owns
## the weapon state, ammo, hitscan, and the greybox gun visual, and emits
## signals so the HUD and audio stay outside the state machine. Targets expose
## `take_firearm_hit(damage, impulse, hit_point)` and `firearm_head_height()`;
## targets without that contract fall back to `take_melee_hit`.
##
## Input:
##   attack (LMB / RB)        fire one round
##   block held (RMB / LB)    aim; tighter spread and slower movement
##   weapon_fists (1 / D-pad L), weapon_pistol (2 / D-pad R)
##   reload (R / D-pad Up)    reload; a failed mission still consumes R first

signal armed_changed(armed: bool)
signal ammo_changed(magazine: int, reserve: int)
signal aim_changed(aiming: bool)
signal reload_state_changed(reloading: bool)
signal shot_fired(hit: bool, headshot: bool)
signal hit_landed(target: Node3D, damage: float, hit_point: Vector3, headshot: bool)
signal dry_fired

const MAGAZINE_SIZE := 12
const STARTING_RESERVE := 48
const FIRE_INTERVAL := 0.16
const RELOAD_TIME := 1.35
const BODY_DAMAGE := 26.0
const HEADSHOT_MULTIPLIER := 2.0
const RANGE := 120.0
const HIP_SPREAD := 0.045
const AIM_SPREAD := 0.0025
const AIM_MOVE_SCALE := 0.45
const ARMED_MOVE_SCALE := 0.92
const HIT_MASK := 1 | 4 | 8 | 16 | 32 | 128
const IMPULSE := 4.5
const HEADSHOT_IMPULSE := 7.0
const DEFAULT_HEAD_HEIGHT := 1.35
const MUZZLE_TIME := 0.06
const TRACER_TIME := 0.08
const SLIDE_TIME := 0.055
const SHELL_TIME := 0.7
const VIEW_ENTER := 0.65
const VIEW_EXIT := 0.35
const VIEWMODEL_SCALE := 0.50
const VIEW_BASE := Vector3(0.20, -0.21, -0.50)
const VIEW_AIM := Vector3(0.045, -0.135, -0.42)
const VIEW_FLASH_SCALE := 0.35
const VIEW_MUZZLE_ENERGY := 0.5
const VIEW_MUZZLE_RANGE := 3.0

var player: Node3D = null
var camera_rig: CameraRig = null
var melee: MeleeController = null

var armed := false
var aiming := false
var reloading := false
var magazine := MAGAZINE_SIZE
var reserve := STARTING_RESERVE
var shots_fired := 0
var hits_landed := 0
var headshots := 0
var reloads := 0
var last_shot_usec := 0

var _cooldown := 0.0
var _reload_time := 0.0
var _recoil := 0.0
var _muzzle_time := 0.0
var _slide_time := 0.0
var _spread_rng := RandomNumberGenerator.new()
var _gun: Node3D = null
var _gun_parent: Node3D = null
var _gun_rest_transform := Transform3D.IDENTITY
var _slide: MeshInstance3D = null
var _slide_rest := Vector3.ZERO
var _muzzle: Node3D = null
var _muzzle_flash: MeshInstance3D = null
var _muzzle_light: OmniLight3D = null
var _view_root: Node3D = null
var _view_pivot: Node3D = null
var _view_active := false
var _visual_hidden := false
var _bob_phase := 0.0
var _view_aim := 0.0
var _buffered_shot := false

## Test seam: when set, shots trace toward this world point instead of the
## camera centre. Production input never touches it.
var debug_aim_point := Vector3.ZERO
var debug_use_aim_point := false


func _ready() -> void:
	player = get_parent() as Node3D
	if player == null:
		return
	camera_rig = player.get_node_or_null("CameraRig") as CameraRig
	melee = player.get_node_or_null("Melee") as MeleeController
	_spread_rng.seed = 0x5EED
	if camera_rig != null:
		camera_rig.set_aiming(false)
		camera_rig.set_first_person(false)
	_build_gun()
	_build_viewmodel()
	_set_gun_visible(false)


## The camera and viewmodel work on frames, while aim and weapon state change
## in physics. The pistol goes first person whenever it is drawn on foot.
func _process(delta: float) -> void:
	if player == null or _gun == null:
		return
	var dead := bool(player.get("dead"))
	var driving := _player_driving()
	if camera_rig != null:
		camera_rig.set_first_person(armed and not dead)
	var want_view := armed and not dead and not driving
	if want_view:
		if not _view_active and (
			camera_rig == null or camera_rig.view_blend() >= VIEW_ENTER
		):
			_enter_viewmodel()
		if _view_active:
			_animate_viewmodel(delta)
	elif _view_active:
		_leave_viewmodel()
	if _visual_hidden and not want_view and (
		driving or camera_rig == null or camera_rig.view_blend() <= VIEW_EXIT
	):
		_restore_visual()


func _unhandled_input(event: InputEvent) -> void:
	if player == null or player.dead:
		return
	if event.is_action_pressed("weapon_pistol"):
		set_armed(true)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("weapon_fists"):
		set_armed(false)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("reload") and _mission_failed() == false:
		if try_reload():
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("attack") and armed:
		if try_fire():
			get_viewport().set_input_as_handled()
		elif not reloading:
			# A click just before the interval ends still fires when it opens,
			# so fast taps are not silently dropped by a 0.16 s gate.
			_buffered_shot = true


func _physics_process(delta: float) -> void:
	if player == null or player.dead:
		return
	_cooldown = maxf(0.0, _cooldown - delta)
	_recoil = maxf(0.0, _recoil - delta * 6.0)
	_muzzle_time = maxf(0.0, _muzzle_time - delta)
	_slide_time = maxf(0.0, _slide_time - delta)
	if _slide != null:
		_slide.position.y = _slide_rest.y + 0.035 * (_slide_time / SLIDE_TIME)
	if _muzzle_flash != null:
		_muzzle_flash.visible = _muzzle_time > 0.0
	if _muzzle_light != null:
		_muzzle_light.visible = _muzzle_time > 0.0

	if _player_driving():
		_set_aiming(false)
		_buffered_shot = false
		return

	var wants_aim := armed and not reloading and Input.is_action_pressed("block")
	_set_aiming(wants_aim)

	if reloading:
		_reload_time = maxf(0.0, _reload_time - delta)
		if _reload_time <= 0.0:
			_finish_reload()

	if _buffered_shot:
		_buffered_shot = false
		if armed and not reloading and _cooldown <= 0.0:
			try_fire()


## True when a pistol is drawn. Melee attack, grab, and block defer to it.
func is_armed() -> bool:
	return armed


func is_aiming() -> bool:
	return aiming


func is_reloading() -> bool:
	return reloading


## 0–1 recoil envelope read by the arm animator.
func recoil_amount() -> float:
	return _recoil


func movement_scale() -> float:
	if not armed:
		return 1.0
	return AIM_MOVE_SCALE if aiming else ARMED_MOVE_SCALE


func locks_facing() -> bool:
	return armed and aiming


func blocks_jump() -> bool:
	return armed and reloading


## True while the pistol is rendered under the first-person camera.
func is_viewmodel_active() -> bool:
	return _view_active


## Central aim transition. Aiming only tightens the view and spread; the
## first-person blend is tied to the weapon being drawn.
func _set_aiming(value: bool) -> void:
	if aiming == value:
		return
	aiming = value
	if camera_rig != null:
		camera_rig.set_aiming(value)
	aim_changed.emit(value)


## Draws or holsters the pistol. Switching cancels a reload without spending
## or duplicating ammo, and drops any melee hold so the poses cannot conflict.
func set_armed(value: bool) -> void:
	if armed == value:
		return
	armed = value
	_buffered_shot = false
	if camera_rig != null:
		camera_rig.set_first_person(value)
	if not armed:
		_set_aiming(false)
		if reloading:
			reloading = false
			_reload_time = 0.0
			reload_state_changed.emit(false)
	if armed and melee != null:
		melee.cancel_action()
	_set_gun_visible(armed)
	armed_changed.emit(armed)
	ammo_changed.emit(magazine, reserve)
	aim_changed.emit(aiming)
	Sfx.play("ui_click", -14.0, 1.12 if armed else 0.9)


## Fires one round if the weapon is ready. Returns true when a shot was fired.
func try_fire() -> bool:
	if not armed or player == null or _player_driving():
		return false
	if reloading or _cooldown > 0.0:
		return false
	if magazine <= 0:
		Sfx.play("pistol_empty", -8.0)
		dry_fired.emit()
		try_reload()
		return false

	magazine -= 1
	shots_fired += 1
	_cooldown = FIRE_INTERVAL
	_recoil = 1.0
	_slide_time = SLIDE_TIME
	_show_muzzle_flash()
	if camera_rig != null:
		camera_rig.add_recoil(
			_spread_rng.randf_range(0.014, 0.022),
			_spread_rng.randf_range(-0.008, 0.008)
		)
	_eject_shell()
	Sfx.play("pistol_shot", -3.0, _spread_rng.randf_range(0.95, 1.05))
	ammo_changed.emit(magazine, reserve)

	var result := _trace_shot()
	shot_fired.emit(result["hit"], result["headshot"])
	return true


## Starts a reload when the magazine is not full and reserve ammo exists.
func try_reload() -> bool:
	if not armed or player == null or _player_driving():
		return false
	if reloading or magazine >= MAGAZINE_SIZE or reserve <= 0:
		return false
	reloading = true
	_set_aiming(false)
	_reload_time = RELOAD_TIME
	reload_state_changed.emit(true)
	Sfx.play("pistol_reload", -7.0)
	return true


## Reload progress 0–1 for HUD or tests.
func reload_progress() -> float:
	if not reloading:
		return 1.0
	return clampf(1.0 - _reload_time / RELOAD_TIME, 0.0, 1.0)


func _finish_reload() -> void:
	reloading = false
	var needed := MAGAZINE_SIZE - magazine
	var moved := mini(needed, reserve)
	magazine += moved
	reserve -= moved
	reloads += 1
	_reload_time = 0.0
	reload_state_changed.emit(false)
	ammo_changed.emit(magazine, reserve)
	Sfx.play("ui_click", -10.0, 0.82)


## Stops aiming and any reload. Ammo is never lost; a partial reload simply
## restarts from the same magazine/reserve split.
func cancel_action() -> void:
	_buffered_shot = false
	_set_aiming(false)
	if reloading:
		reloading = false
		_reload_time = 0.0
		reload_state_changed.emit(false)


## Adds loose rounds to the reserve. Downed police drop these as pickups; the
## return value is the amount actually stored so a pickup can tell whether the
## player was eligible.
func add_reserve(rounds: int) -> int:
	if rounds <= 0:
		return 0
	reserve += rounds
	ammo_changed.emit(magazine, reserve)
	return rounds


## Re-emits every HUD-relevant value after the player wires the HUD.
func emit_ui_state() -> void:
	armed_changed.emit(armed)
	ammo_changed.emit(magazine, reserve)
	aim_changed.emit(aiming)
	reload_state_changed.emit(reloading)


func _trace_shot() -> Dictionary:
	var origin := Vector3.ZERO
	var direction := Vector3.FORWARD
	if debug_use_aim_point:
		origin = _camera_position()
		direction = (debug_aim_point - origin).normalized()
	else:
		var camera := _camera()
		if camera == null:
			return {"hit": false, "headshot": false}
		var screen_center := get_viewport().get_visible_rect().size * 0.5
		origin = camera.project_ray_origin(screen_center)
		direction = camera.project_ray_normal(screen_center)
		direction = _apply_spread(direction, camera)

	var endpoint := origin + direction * RANGE
	var exclude: Array[RID] = []
	var body := player as CollisionObject3D
	if body != null:
		exclude.append(body.get_rid())
	var query := PhysicsRayQueryParameters3D.create(
		origin,
		endpoint,
		HIT_MASK,
		exclude
	)
	query.collide_with_areas = false
	var start := Time.get_ticks_usec()
	var result := player.get_world_3d().direct_space_state.intersect_ray(query)
	last_shot_usec = Time.get_ticks_usec() - start
	if result.is_empty():
		_spawn_tracer(_tracer_origin(origin), endpoint)
		return {"hit": false, "headshot": false}

	var point: Vector3 = result["position"]
	_spawn_tracer(_tracer_origin(origin), point)
	_spawn_impact(point)
	var collider := result.get("collider") as Node3D
	if collider == null:
		return {"hit": false, "headshot": false}

	var headshot := _is_headshot(collider, point)
	var damage := BODY_DAMAGE * (HEADSHOT_MULTIPLIER if headshot else 1.0)
	var impulse := Vector3(direction.x, 0.0, direction.z).normalized()
	impulse *= HEADSHOT_IMPULSE if headshot else IMPULSE
	var applied := false
	if collider.has_method("take_firearm_hit"):
		applied = bool(collider.call("take_firearm_hit", damage, impulse, point))
	elif collider.has_method("take_melee_hit"):
		applied = bool(collider.call("take_melee_hit", damage, impulse, point))
	if not applied:
		return {"hit": false, "headshot": false}

	hits_landed += 1
	if headshot:
		headshots += 1
	hit_landed.emit(collider, damage, point, headshot)
	return {"hit": true, "headshot": headshot}


func _apply_spread(direction: Vector3, camera: Camera3D) -> Vector3:
	var spread := AIM_SPREAD if aiming else HIP_SPREAD
	var right := camera.global_transform.basis.x
	var up := camera.global_transform.basis.y
	var angle := _spread_rng.randf_range(0.0, TAU)
	var radius := sqrt(_spread_rng.randf()) * spread
	return (direction + right * cos(angle) * radius + up * sin(angle) * radius).normalized()


func _is_headshot(target: Node3D, point: Vector3) -> bool:
	var height := DEFAULT_HEAD_HEIGHT
	if target.has_method("firearm_head_height"):
		height = float(target.call("firearm_head_height"))
	return point.y - target.global_position.y >= height


func _camera() -> Camera3D:
	if camera_rig == null:
		return null
	return camera_rig.get_node_or_null("SpringArm3D/Camera3D") as Camera3D


func _camera_position() -> Vector3:
	var camera := _camera()
	return camera.global_position if camera != null else player.global_position + Vector3.UP * 1.6


func _player_driving() -> bool:
	return bool(player.get("in_vehicle"))


func _mission_failed() -> bool:
	var mission := get_tree().get_first_node_in_group("mission")
	if mission != null and mission.has_method("is_failed"):
		return bool(mission.call("is_failed"))
	return false


func _show_muzzle_flash() -> void:
	_muzzle_time = MUZZLE_TIME
	if _muzzle_flash != null:
		_muzzle_flash.visible = true
		_muzzle_flash.rotation.z = _spread_rng.randf_range(0.0, TAU)
		var flash_scale := VIEW_FLASH_SCALE if _view_active else 1.0
		_muzzle_flash.scale = Vector3.ONE * _spread_rng.randf_range(0.8, 1.3) * flash_scale
	if _muzzle_light != null:
		_muzzle_light.visible = true
		_muzzle_light.light_energy = VIEW_MUZZLE_ENERGY if _view_active else 5.0


## Tracers start at the visible muzzle when the pistol is drawn. The hit scan
## still starts at the camera, so cover and aim remain honest.
func _tracer_origin(camera_origin: Vector3) -> Vector3:
	if _gun != null and _gun.is_visible_in_tree() and _muzzle != null:
		return _muzzle.global_position
	return camera_origin


## A thin emissive line from the muzzle to the impact point. It lives in the
## world, not under the moving player, and frees itself after a few frames.
func _spawn_tracer(from: Vector3, to: Vector3) -> void:
	var root: Node = player.get_parent() if player != null else null
	if root == null:
		return
	var length := from.distance_to(to)
	if length < 0.05:
		return
	var tracer := MeshInstance3D.new()
	tracer.name = "Tracer"
	tracer.add_to_group("gun_fx")
	var box := BoxMesh.new()
	box.size = Vector3(0.018, 0.018, length)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(1.0, 0.82, 0.45, 1.0)
	material.emission_enabled = true
	material.emission = Color(1.0, 0.74, 0.28, 1.0)
	material.emission_energy_multiplier = 5.0
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	box.material = material
	tracer.mesh = box
	root.add_child(tracer)
	tracer.global_position = (from + to) * 0.5
	var direction := (to - from).normalized()
	if absf(direction.dot(Vector3.UP)) < 0.999:
		tracer.look_at(to, Vector3.UP)
	get_tree().create_timer(TRACER_TIME).timeout.connect(tracer.queue_free)


func _spawn_impact(point: Vector3) -> void:
	var root: Node = player.get_parent() if player != null else null
	if root == null:
		return
	for index in 4:
		var spark := MeshInstance3D.new()
		spark.name = "Impact"
		spark.add_to_group("gun_fx")
		var mesh := SphereMesh.new()
		mesh.radius = 0.045
		mesh.height = 0.09
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(1.0, 0.72, 0.3, 1.0)
		material.emission_enabled = true
		material.emission = Color(1.0, 0.55, 0.18, 1.0)
		material.emission_energy_multiplier = 3.5
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mesh.material = material
		spark.mesh = mesh
		root.add_child(spark)
		spark.global_position = point
		var scatter := Vector3(
			_spread_rng.randf_range(-0.35, 0.35),
			_spread_rng.randf_range(0.05, 0.4),
			_spread_rng.randf_range(-0.35, 0.35)
		)
		var tween := spark.create_tween()
		tween.set_parallel(true)
		tween.tween_property(spark, "global_position", point + scatter, 0.11 + index * 0.015)
		tween.tween_property(spark, "scale", Vector3.ONE * 0.1, 0.12 + index * 0.015)
		tween.chain().tween_callback(spark.queue_free)


func _eject_shell() -> void:
	var root: Node = player.get_parent() if player != null else null
	if root == null or _muzzle == null:
		return
	var shell := MeshInstance3D.new()
	shell.name = "Shell"
	shell.add_to_group("gun_fx")
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.012
	mesh.bottom_radius = 0.012
	mesh.height = 0.045
	shell.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.82, 0.62, 0.22)
	material.metallic = 0.7
	material.roughness = 0.35
	shell.material_override = material
	root.add_child(shell)
	shell.global_position = _muzzle.global_position + Vector3.UP * 0.05
	var right := camera_rig.global_transform.basis.x if camera_rig != null else Vector3.RIGHT
	var target := shell.global_position + right * _spread_rng.randf_range(0.5, 0.9)
	target += Vector3.UP * _spread_rng.randf_range(0.2, 0.45)
	target += Vector3.FORWARD * _spread_rng.randf_range(-0.15, 0.15)
	var tween := shell.create_tween()
	tween.set_parallel(true)
	tween.tween_property(shell, "global_position", target, SHELL_TIME)
	tween.tween_property(shell, "rotation", Vector3(TAU * 2.0, TAU, TAU * 0.5), SHELL_TIME)
	tween.chain().tween_callback(shell.queue_free)


func _build_gun() -> void:
	var hand := player.get_node_or_null("Visual/ArmPivotR/FistR") as Node3D
	if hand == null:
		hand = player.get_node_or_null("Visual") as Node3D
	if hand == null:
		return

	_gun_parent = hand
	_gun = Node3D.new()
	_gun.name = "Gun"
	_gun.scale = Vector3.ONE * 1.35
	hand.add_child(_gun)
	_gun_rest_transform = _gun.transform

	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.24, 0.26, 0.30, 1.0)
	metal.metallic = 0.15
	metal.roughness = 0.65

	var grip_material := StandardMaterial3D.new()
	grip_material.albedo_color = Color(0.11, 0.09, 0.08, 1.0)
	grip_material.roughness = 0.85

	var slide := MeshInstance3D.new()
	slide.name = "Slide"
	var slide_mesh := BoxMesh.new()
	slide_mesh.size = Vector3(0.08, 0.26, 0.10)
	slide.mesh = slide_mesh
	slide.material_override = metal
	slide.position = Vector3(0.0, -0.11, 0.0)
	_gun.add_child(slide)
	_slide = slide
	_slide_rest = slide.position

	var grip := MeshInstance3D.new()
	grip.name = "Grip"
	var grip_mesh := BoxMesh.new()
	grip_mesh.size = Vector3(0.065, 0.11, 0.075)
	grip.mesh = grip_mesh
	grip.material_override = grip_material
	grip.position = Vector3(0.0, 0.02, 0.055)
	grip.rotation.x = 0.25
	_gun.add_child(grip)

	var sight := MeshInstance3D.new()
	sight.name = "Sight"
	var sight_mesh := BoxMesh.new()
	sight_mesh.size = Vector3(0.018, 0.018, 0.028)
	sight.mesh = sight_mesh
	var sight_material := StandardMaterial3D.new()
	sight_material.albedo_color = Color(0.9, 0.65, 0.2, 1.0)
	sight_material.emission_enabled = true
	sight_material.emission = Color(1.0, 0.72, 0.25, 1.0)
	sight_material.emission_energy_multiplier = 1.2
	sight.material_override = sight_material
	sight.position = Vector3(0.0, -0.205, -0.055)
	_gun.add_child(sight)

	_muzzle = Node3D.new()
	_muzzle.name = "Muzzle"
	_muzzle.position = Vector3(0.0, -0.27, 0.0)
	_gun.add_child(_muzzle)

	_muzzle_flash = MeshInstance3D.new()
	_muzzle_flash.name = "MuzzleFlash"
	var flash_mesh := SphereMesh.new()
	flash_mesh.radius = 0.14
	flash_mesh.height = 0.30
	_muzzle_flash.mesh = flash_mesh
	var flash_material := StandardMaterial3D.new()
	flash_material.albedo_color = Color(1.0, 0.82, 0.35, 1.0)
	flash_material.emission_enabled = true
	flash_material.emission = Color(1.0, 0.62, 0.18, 1.0)
	flash_material.emission_energy_multiplier = 7.0
	flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_muzzle_flash.material_override = flash_material
	_muzzle_flash.position = Vector3(0.0, -0.32, 0.0)
	_muzzle_flash.visible = false
	_gun.add_child(_muzzle_flash)

	_muzzle_light = OmniLight3D.new()
	_muzzle_light.name = "MuzzleLight"
	_muzzle_light.light_color = Color(1.0, 0.72, 0.32, 1.0)
	_muzzle_light.light_energy = 5.0
	_muzzle_light.omni_range = 6.0
	_muzzle_light.shadow_enabled = false
	_muzzle_light.position = Vector3(0.0, -0.34, 0.0)
	_muzzle_light.visible = false
	_gun.add_child(_muzzle_light)


## Builds the first-person rig: a camera-mounted pivot that lets the pistol
## point at the crosshair aim point, plus a simple hand and forearm.
func _build_viewmodel() -> void:
	var camera := _camera()
	if camera == null:
		return
	_view_root = Node3D.new()
	_view_root.name = "Viewmodel"
	_view_root.position = VIEW_BASE
	_view_root.visible = false
	camera.add_child(_view_root)
	_view_pivot = Node3D.new()
	_view_pivot.name = "AimPivot"
	_view_root.add_child(_view_pivot)

	var fill := OmniLight3D.new()
	fill.name = "ViewFill"
	fill.position = Vector3(0.3, 0.45, 0.1)
	fill.light_color = Color(0.86, 0.9, 1.0)
	fill.light_energy = 0.25
	fill.omni_range = 1.2
	fill.shadow_enabled = false
	_view_root.add_child(fill)

	var hand_material := StandardMaterial3D.new()
	hand_material.albedo_color = Color(0.72, 0.56, 0.45)
	hand_material.roughness = 0.8
	var hand := MeshInstance3D.new()
	hand.name = "ViewHand"
	var hand_mesh := SphereMesh.new()
	hand_mesh.radius = 0.032
	hand_mesh.height = 0.064
	hand_mesh.material = hand_material
	hand.mesh = hand_mesh
	hand.position = Vector3(0.012, -0.065, 0.035)
	_view_pivot.add_child(hand)

	var sleeve_material := StandardMaterial3D.new()
	sleeve_material.albedo_color = Color(0.18, 0.34, 0.38)
	sleeve_material.roughness = 0.8
	var arm := MeshInstance3D.new()
	arm.name = "ViewArm"
	var arm_mesh := CapsuleMesh.new()
	arm_mesh.radius = 0.028
	arm_mesh.height = 0.16
	arm_mesh.material = sleeve_material
	arm.mesh = arm_mesh
	arm.rotation.x = PI * 0.5
	arm.position = Vector3(0.05, -0.12, 0.02)
	_view_pivot.add_child(arm)


## Moves the pistol out of the hand and under the camera. The world gun keeps
## its normal animation path; only the active view is reparented.
func _enter_viewmodel() -> void:
	if _view_active or _gun == null or _view_pivot == null:
		return
	_view_active = true
	_gun.reparent(_view_pivot, false)
	_gun.position = Vector3.ZERO
	# A slight yaw exposes the slide profile instead of staring at the flat
	# back of the box; the barrel still tracks the reticle.
	_gun.rotation = Vector3(PI * 0.5, 0.18, 0.0)
	_gun.scale = Vector3.ONE * VIEWMODEL_SCALE
	_gun.visible = armed
	if _muzzle_light != null:
		_muzzle_light.omni_range = VIEW_MUZZLE_RANGE
	_view_root.position = VIEW_BASE
	_view_root.visible = true
	_bob_phase = 0.0
	_view_aim = 0.0
	var visual := _visual()
	if visual != null:
		visual.visible = false
		_visual_hidden = true
	_aim_viewmodel()


func _leave_viewmodel() -> void:
	if not _view_active:
		return
	_view_active = false
	_view_root.visible = false
	if _gun != null and _gun_parent != null:
		_gun.reparent(_gun_parent, false)
		_gun.transform = _gun_rest_transform
		_gun.visible = armed
	if _muzzle_light != null:
		_muzzle_light.omni_range = 6.0
	if _player_driving() or (
		camera_rig != null and camera_rig.view_blend() <= VIEW_EXIT
	):
		_restore_visual()


## The body appears only once the camera has pulled back out of the head, so
## holstering or dying never shows the inside of the player model.
func _restore_visual() -> void:
	if not _visual_hidden:
		return
	_visual_hidden = false
	var visual := _visual()
	if visual != null:
		visual.visible = not _player_driving()


func _visual() -> Node3D:
	if player == null:
		return null
	return player.get_node_or_null("Visual") as Node3D


## Light walk bob and recoil kick, then converge the barrel on the reticle.
func _animate_viewmodel(delta: float) -> void:
	var speed := 0.0
	if player is CharacterBody3D:
		speed = (player as CharacterBody3D).velocity.length()
	var move_amount := clampf(speed / 8.0, 0.0, 1.0)
	_bob_phase += delta * (3.0 + speed * 0.9)
	var bob_scale := 0.35 if aiming else 1.0
	var bob := Vector3(
		sin(_bob_phase) * 0.006,
		absf(cos(_bob_phase * 2.0)) * 0.004,
		0.0
	) * move_amount * bob_scale
	var kick := Vector3(0.0, 0.0, 0.05 * _recoil)
	_view_aim = move_toward(_view_aim, 1.0 if aiming else 0.0, delta * 10.0)
	_view_root.position = VIEW_BASE.lerp(VIEW_AIM, _view_aim) + bob + kick
	_aim_viewmodel()
	if _view_pivot != null:
		_view_pivot.rotate_object_local(Vector3.RIGHT, 0.10 * _recoil)


## Points the viewmodel barrel at the camera's centre ray. This keeps the
## muzzle, tracer, and crosshair visually converged in first person.
func _aim_viewmodel() -> void:
	if _view_pivot == null:
		return
	var camera := _camera()
	if camera == null:
		return
	var target := camera.global_position - camera.global_transform.basis.z * 30.0
	_view_pivot.look_at(target, camera.global_transform.basis.y)


func _set_gun_visible(value: bool) -> void:
	if _gun != null:
		_gun.visible = value


## Test/debug helpers.
func get_muzzle_position() -> Vector3:
	if _muzzle != null:
		return _muzzle.global_position
	return player.global_position if player != null else Vector3.ZERO


func debug_set_ammo(new_magazine: int, new_reserve: int) -> void:
	magazine = clampi(new_magazine, 0, MAGAZINE_SIZE)
	reserve = maxi(new_reserve, 0)
	reloading = false
	_reload_time = 0.0
	ammo_changed.emit(magazine, reserve)
	reload_state_changed.emit(false)


func debug_aim_at(point: Vector3) -> void:
	debug_aim_point = point
	debug_use_aim_point = true


func debug_clear_aim() -> void:
	debug_use_aim_point = false
