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
signal spread_changed(spread: float)
signal dry_fired

const MAGAZINE_SIZE := 12
const STARTING_RESERVE := 48
const FIRE_INTERVAL := 0.16
const RELOAD_TIME := 1.35
const BODY_DAMAGE := 26.0
const HEADSHOT_MULTIPLIER := 2.0
const RANGE := 120.0
## Accuracy opens up with movement and closes when the player stops and aims.
## The numbers are radians of random cone offset at the muzzle.
const HIP_STILL_SPREAD := 0.028
const HIP_MOVE_SPREAD := 0.060
const AIM_STILL_SPREAD := 0.0015
const AIM_MOVE_SPREAD := 0.008
const AIM_MOVE_SCALE := 0.45
const ARMED_MOVE_SCALE := 0.92
## Each shot blooms the cone for a short moment. Paced fire stays accurate;
## mashing the trigger at the 0.16 s interval visibly opens the reticle.
const SHOT_BLOOM := 0.009
const MAX_BLOOM := 0.027
const BLOOM_HOLD := 0.10
const BLOOM_RECOVERY := 0.085
const HIT_MASK := 1 | 4 | 8 | 16 | 32 | 128
const IMPULSE := 4.5
const HEADSHOT_IMPULSE := 7.0
const DEFAULT_HEAD_HEIGHT := 1.35
const MUZZLE_TIME := 0.06
const TRACER_TIME := 0.05
const SLIDE_TIME := 0.055
const SHELL_TIME := 0.7
const VIEW_ENTER := 0.65
const VIEW_EXIT := 0.35
const VIEWMODEL_SCALE := 0.52
## Hip pose sits low-right; the aim pose centres the sights on the camera ray.
const VIEW_BASE := Vector3(0.155, -0.132, -0.395)
## The rear and front sight tops sit 0.073 m above the pistol origin;
## at 0.52 scale that is 0.038 m. Placing the aim root exactly that
## far below the eye puts the whole sight plane on the reticle.
const VIEW_AIM := Vector3(0.0, -0.038, -0.440)
const VIEWMODEL_YAW := 0.16
const VIEW_FLASH_SCALE := 0.12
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
var _muzzle_flash: Node3D = null
var _muzzle_light: OmniLight3D = null
var _view_root: Node3D = null
var _view_pivot: Node3D = null
var _grip: Node3D = null
var _view_forearm_r: MeshInstance3D = null
var _view_forearm_l: MeshInstance3D = null
var _view_active := false
var _visual_hidden := false
var _bob_phase := 0.0
var _view_aim := 0.0
var _buffered_shot := false
var _bloom := 0.0
var _bloom_hold := 0.0
var _last_spread_sent := -1.0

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
	var want_view := (
		armed
		and not dead
		and not driving
		and (camera_rig == null or camera_rig.is_first_person())
	)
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
	if player == null or player.dead or player.seated:
		return
	# Weapon switching belongs to the on-foot kit. In a car, D-pad Right is the
	# radio toggle, and the driving fire path refuses attacks anyway.
	if _player_driving():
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
	_bloom_hold = maxf(0.0, _bloom_hold - delta)
	if _bloom_hold <= 0.0:
		_bloom = maxf(0.0, _bloom - BLOOM_RECOVERY * delta)
	_emit_spread()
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


## Current random cone radius in radians. Read by tests and available to the
## HUD if it wants to draw a dynamic reticle later.
func current_spread() -> float:
	var speed := 0.0
	if player is CharacterBody3D:
		speed = (player as CharacterBody3D).velocity.length()
	var motion := clampf((speed - 1.0) / 7.0, 0.0, 1.0)
	var still := AIM_STILL_SPREAD if aiming else HIP_STILL_SPREAD
	var moving := AIM_MOVE_SPREAD if aiming else HIP_MOVE_SPREAD
	return lerpf(still, moving, motion) + _bloom


func _emit_spread() -> void:
	var spread := current_spread()
	if absf(spread - _last_spread_sent) < 0.0004:
		return
	_last_spread_sent = spread
	spread_changed.emit(spread)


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
	_bloom = minf(_bloom + SHOT_BLOOM, MAX_BLOOM)
	_bloom_hold = BLOOM_HOLD
	_emit_spread()
	_show_muzzle_flash()
	if camera_rig != null:
		# Aiming braces the pistol: the sight picture jumps less than from hip.
		var kick := 0.72 if aiming else 1.0
		camera_rig.add_recoil(
			_spread_rng.randf_range(0.014, 0.022) * kick,
			_spread_rng.randf_range(-0.008, 0.008) * kick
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


## Ammo is part of the player save so a shop purchase survives a reload.
func get_save_data() -> Dictionary:
	return {
		"magazine": magazine,
		"reserve": reserve,
	}


func load_save_data(data: Dictionary) -> void:
	magazine = clampi(int(data.get("magazine", MAGAZINE_SIZE)), 0, MAGAZINE_SIZE)
	reserve = maxi(int(data.get("reserve", STARTING_RESERVE)), 0)
	reloading = false
	_reload_time = 0.0
	_buffered_shot = false
	reload_state_changed.emit(false)
	ammo_changed.emit(magazine, reserve)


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
		Sfx.play_at(
			"bullet_impact",
			point,
			-2.5,
			_spread_rng.randf_range(0.92, 1.08),
			55.0
		)
		return {"hit": false, "headshot": false}

	Sfx.play_at(
		"flesh_hit",
		point,
		-2.0,
		_spread_rng.randf_range(0.94, 1.06),
		40.0
	)
	hits_landed += 1
	if headshot:
		headshots += 1
	hit_landed.emit(collider, damage, point, headshot)
	return {"hit": true, "headshot": headshot}


func _apply_spread(direction: Vector3, camera: Camera3D) -> Vector3:
	var spread := current_spread()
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
	return camera_rig.get_node_or_null(
		"SpringArm3D/CameraOffset/Camera3D"
	) as Camera3D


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
		_muzzle_flash.rotation.y = _spread_rng.randf_range(0.0, TAU)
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
	var total := from.distance_to(to)
	if total < 1.0:
		return
	var direction := (to - from) / total
	# Start the visible streak a little ahead of the muzzle so it does not
	# paint a bright line across the first-person viewmodel. A real tracer is
	# a distant round, not a laser attached to the gun.
	var start := from + direction * minf(1.4, total * 0.35)
	var length := start.distance_to(to)
	if length < 0.05:
		return
	var tracer := MeshInstance3D.new()
	tracer.name = "Tracer"
	tracer.add_to_group("gun_fx")
	var box := BoxMesh.new()
	box.size = Vector3(0.008, 0.008, length)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(1.0, 0.86, 0.58, 0.55)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.emission_enabled = true
	material.emission = Color(1.0, 0.78, 0.36, 1.0)
	material.emission_energy_multiplier = 2.2
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	box.material = material
	tracer.mesh = box
	root.add_child(tracer)
	tracer.global_position = (start + to) * 0.5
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
	_gun.add_to_group("player_visible_props")
	_gun.scale = Vector3.ONE * 1.35
	hand.add_child(_gun)
	_gun_rest_transform = _gun.transform

	var slide_metal := _gun_material(Color(0.27, 0.29, 0.33, 1.0), 0.62, 0.34)
	var slide_face := _gun_material(Color.WHITE, 0.62, 0.34)
	slide_face.albedo_texture = _slide_face_texture()
	var frame_poly := _gun_material(Color(0.14, 0.15, 0.16, 1.0), 0.18, 0.68)
	var steel := _gun_material(Color(0.62, 0.64, 0.68, 1.0), 0.86, 0.24)
	var dark := _gun_material(Color(0.03, 0.032, 0.038, 1.0), 0.35, 0.55)
	var accent := _gun_material(Color(0.20, 0.36, 0.38, 1.0), 0.35, 0.50)
	var dot := _gun_material(
		Color(1.0, 0.78, 0.32, 1.0),
		0.2,
		0.3,
		Color(1.0, 0.70, 0.22, 1.0),
		1.6
	)

	var slide := _add_gun_box(
		_gun,
		"Slide",
		Vector3(0.076, 0.27, 0.092),
		Vector3(0.0, -0.10, -0.004),
		slide_face
	)
	_slide = slide
	_slide_rest = slide.position
	_add_gun_box(
		_gun,
		"SlideCrown",
		Vector3(0.058, 0.255, 0.018),
		Vector3(0.0, -0.10, -0.057),
		slide_metal
	)
	_add_gun_box(
		_gun,
		"SlideRailLeft",
		Vector3(0.012, 0.245, 0.065),
		Vector3(-0.042, -0.10, -0.002),
		dark
	)
	_add_gun_box(
		_gun,
		"SlideRailRight",
		Vector3(0.012, 0.245, 0.065),
		Vector3(0.042, -0.10, -0.002),
		dark
	)

	# The rear face is what the player stares at down the sights, so give it a
	# separate plate and firing-pin hatch instead of one flat slab.
	_add_gun_box(
		_gun,
		"RearPlate",
		Vector3(0.050, 0.010, 0.064),
		Vector3(0.0, 0.040, -0.002),
		dark
	)
	_add_gun_box(
		_gun,
		"FiringPinPlate",
		Vector3(0.014, 0.008, 0.014),
		Vector3(0.0, 0.046, -0.004),
		steel
	)

	# Ejection port, rear serrations, and small controls break up the slab sides.
	_add_gun_box(
		_gun,
		"EjectionPort",
		Vector3(0.006, 0.082, 0.044),
		Vector3(0.040, -0.085, -0.006),
		dark
	)
	for side in [-1.0, 1.0]:
		for index in 3:
			_add_gun_box(
				_gun,
				"Serration",
				Vector3(0.006, 0.008, 0.062),
				Vector3(0.040 * side, 0.018 + index * 0.017, -0.002),
				dark
			)
	_add_gun_box(
		_gun,
		"SlideStop",
		Vector3(0.009, 0.048, 0.012),
		Vector3(0.040, -0.015, 0.026),
		steel
	)
	_add_gun_box(
		_gun,
		"TakedownPin",
		Vector3(0.008, 0.012, 0.012),
		Vector3(-0.040, -0.018, 0.012),
		steel
	)

	var barrel := _add_gun_cylinder(_gun, "Barrel", 0.017, 0.19, Vector3(0.0, -0.215, -0.002), steel)
	barrel.name = "Barrel"
	_add_gun_cylinder(_gun, "MuzzleRing", 0.023, 0.025, Vector3(0.0, -0.302, -0.002), dark)
	_add_gun_cylinder(_gun, "GuideRod", 0.009, 0.14, Vector3(0.0, -0.20, 0.030), steel)

	_add_gun_box(
		_gun,
		"Frame",
		Vector3(0.068, 0.205, 0.054),
		Vector3(0.0, -0.052, 0.058),
		frame_poly
	)
	_add_gun_box(
		_gun,
		"DustCover",
		Vector3(0.062, 0.13, 0.026),
		Vector3(0.0, -0.115, 0.078),
		frame_poly
	)
	_add_gun_box(
		_gun,
		"AccessoryRail",
		Vector3(0.046, 0.11, 0.014),
		Vector3(0.0, -0.12, 0.094),
		dark
	)
	for index in 3:
		_add_gun_box(
			_gun,
			"RailSlot",
			Vector3(0.05, 0.008, 0.006),
			Vector3(0.0, -0.155 + index * 0.026, 0.102),
			frame_poly
		)

	var grip_root := Node3D.new()
	grip_root.name = "GripRoot"
	grip_root.position = Vector3(0.0, 0.085, 0.078)
	grip_root.rotation.x = 0.24
	_gun.add_child(grip_root)
	_grip = grip_root
	_add_gun_box(
		grip_root,
		"Grip",
		Vector3(0.060, 0.12, 0.080),
		Vector3.ZERO,
		frame_poly
	)
	for side in [-1.0, 1.0]:
		_add_gun_box(
			grip_root,
			"GripPanel",
			Vector3(0.012, 0.094, 0.060),
			Vector3(0.031 * side, 0.0, 0.004),
			accent
		)
		for index in 3:
			_add_gun_box(
				grip_root,
				"GripRib",
				Vector3(0.004, 0.006, 0.056),
				Vector3(0.038 * side, -0.026 + index * 0.022, 0.006),
				dark
			)
	_add_gun_box(
		grip_root,
		"MagazineBase",
		Vector3(0.066, 0.018, 0.086),
		Vector3(0.0, 0.062, 0.0),
		dark
	)

	# Trigger guard: three thin bars make the open loop under the frame.
	_add_gun_box(
		_gun,
		"GuardFront",
		Vector3(0.024, 0.014, 0.060),
		Vector3(0.0, -0.095, 0.096),
		frame_poly
	)
	_add_gun_box(
		_gun,
		"GuardBottom",
		Vector3(0.024, 0.086, 0.014),
		Vector3(0.0, -0.050, 0.126),
		frame_poly
	)
	_add_gun_box(
		_gun,
		"GuardRear",
		Vector3(0.024, 0.014, 0.044),
		Vector3(0.0, -0.006, 0.112),
		frame_poly
	)
	_add_gun_box(
		_gun,
		"Trigger",
		Vector3(0.014, 0.016, 0.044),
		Vector3(0.0, -0.036, 0.094),
		steel,
		Vector3(0.18, 0.0, 0.0)
	)

	_add_gun_box(
		_gun,
		"Hammer",
		Vector3(0.020, 0.022, 0.034),
		Vector3(0.0, 0.052, -0.030),
		dark,
		Vector3(-0.42, 0.0, 0.0)
	)
	_add_gun_box(
		_gun,
		"Beavertail",
		Vector3(0.056, 0.035, 0.020),
		Vector3(0.0, 0.045, 0.050),
		frame_poly,
		Vector3(-0.20, 0.0, 0.0)
	)
	_add_gun_box(
		_gun,
		"MagRelease",
		Vector3(0.012, 0.014, 0.018),
		Vector3(0.040, 0.026, 0.078),
		dark
	)

	# Three-dot sights: a front post between two rear posts, with the amber
	# lamps on the faces the shooter actually sees.
	_add_gun_box(
		_gun,
		"FrontSight",
		Vector3(0.014, 0.014, 0.030),
		Vector3(0.0, -0.232, -0.073),
		dark
	)
	_add_gun_box(
		_gun,
		"FrontDot",
		Vector3(0.007, 0.006, 0.007),
		Vector3(0.0, -0.224, -0.073),
		dot
	)
	for side in [-1.0, 1.0]:
		var suffix := "L" if side < 0.0 else "R"
		_add_gun_box(
			_gun,
			"RearSight" + suffix,
			Vector3(0.018, 0.018, 0.018),
			Vector3(0.021 * side, 0.014, -0.073),
			dark
		)
		_add_gun_box(
			_gun,
			"RearDot" + suffix,
			Vector3(0.008, 0.006, 0.008),
			Vector3(0.021 * side, 0.024, -0.073),
			dot
		)

	_muzzle = Node3D.new()
	_muzzle.name = "Muzzle"
	_muzzle.position = Vector3(0.0, -0.315, -0.002)
	_gun.add_child(_muzzle)

	_muzzle_flash = Node3D.new()
	_muzzle_flash.name = "MuzzleFlash"
	var flash_material := StandardMaterial3D.new()
	flash_material.albedo_color = Color(1.0, 0.86, 0.44, 1.0)
	flash_material.emission_enabled = true
	flash_material.emission = Color(1.0, 0.55, 0.14, 1.0)
	flash_material.emission_energy_multiplier = 1.15
	flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var core := MeshInstance3D.new()
	core.name = "FlashCore"
	var core_mesh := SphereMesh.new()
	core_mesh.radius = 0.014
	core_mesh.height = 0.028
	core.mesh = core_mesh
	core.material_override = flash_material
	_muzzle_flash.add_child(core)

	# A short forward cone plus four radial spikes reads as a muzzle blast
	# instead of a glowing ball, especially from the first-person camera.
	var cone := MeshInstance3D.new()
	cone.name = "FlashCone"
	var cone_mesh := CylinderMesh.new()
	cone_mesh.top_radius = 0.002
	cone_mesh.bottom_radius = 0.018
	cone_mesh.height = 0.08
	cone_mesh.radial_segments = 8
	cone.mesh = cone_mesh
	cone.material_override = flash_material
	# CylinderMesh points along +Y; rotate it so the tip faces the muzzle's
	# forward axis (-Z) instead of hanging below the gun.
	cone.rotation.x = -PI * 0.5
	cone.position = Vector3(0.0, 0.0, -0.055)
	_muzzle_flash.add_child(cone)
	for index in 4:
		var angle := index * PI * 0.5 + PI * 0.25
		_add_gun_box(
			_muzzle_flash,
			"FlashSpike",
			Vector3(0.060, 0.006, 0.006),
			Vector3(cos(angle) * 0.030, -0.006, sin(angle) * 0.030),
			flash_material,
			Vector3(0.0, angle, 0.0)
		)
	_muzzle_flash.position = Vector3(0.0, -0.335, -0.002)
	_muzzle_flash.visible = false
	_gun.add_child(_muzzle_flash)

	_muzzle_light = OmniLight3D.new()
	_muzzle_light.name = "MuzzleLight"
	_muzzle_light.light_color = Color(1.0, 0.72, 0.32, 1.0)
	_muzzle_light.light_energy = 5.0
	_muzzle_light.omni_range = 6.0
	_muzzle_light.shadow_enabled = false
	_muzzle_light.position = Vector3(0.0, -0.36, -0.002)
	_muzzle_light.visible = false
	_gun.add_child(_muzzle_light)


## A small procedural slide plate: brushed steel, a dark breech panel, and
## rear serrations. BoxMesh maps the same 0-1 UVs onto each face, so this
## design shows on the rear plate the player aims down and the slide sides.
func _slide_face_texture() -> ImageTexture:
	var size := 128
	var image := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x5A17
	for y in size:
		var brushed := 1.0 + rng.randf_range(-0.045, 0.045)
		for x in size:
			var shade := brushed
			if x < 7 or x >= size - 7 or y < 7 or y >= size - 7:
				shade *= 1.04
			elif (x >= 10 and x < 24) or (x >= size - 24 and x < size - 10):
				# Vertical cocking serrations near each edge.
				shade *= 0.82 if (x % 5) < 2 else 1.08
			elif x >= 34 and x < size - 34 and y >= 28 and y < size - 22:
				# Recessed breech face in the centre.
				shade *= 0.88
			image.set_pixel(x, y, Color(0.52, 0.54, 0.58) * shade)
	return ImageTexture.create_from_image(image)


func _gun_material(
	color: Color,
	metallic: float,
	roughness: float,
	emission := Color(0, 0, 0, 0),
	emission_energy := 0.0
) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	if emission_energy > 0.0:
		material.emission_enabled = true
		material.emission = emission
		material.emission_energy_multiplier = emission_energy
	return material


func _add_gun_box(
	parent: Node3D,
	node_name: String,
	size: Vector3,
	box_position: Vector3,
	material: Material,
	box_rotation := Vector3.ZERO
) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.name = node_name
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = material
	mesh.position = box_position
	mesh.rotation = box_rotation
	parent.add_child(mesh)
	return mesh


func _add_gun_cylinder(
	parent: Node3D,
	node_name: String,
	radius: float,
	height: float,
	cylinder_position: Vector3,
	material: Material
) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.name = node_name
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = height
	cylinder.radial_segments = 16
	mesh.mesh = cylinder
	mesh.material_override = material
	mesh.position = cylinder_position
	parent.add_child(mesh)
	return mesh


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
	fill.position = Vector3(0.26, 0.32, 0.16)
	fill.light_color = Color(1.0, 0.92, 0.82)
	fill.light_energy = 0.75
	fill.omni_range = 1.6
	fill.shadow_enabled = false
	_view_root.add_child(fill)

	var rim := OmniLight3D.new()
	rim.name = "ViewRim"
	rim.position = Vector3(-0.38, 0.10, 0.04)
	rim.light_color = Color(0.52, 0.70, 1.0)
	rim.light_energy = 0.32
	rim.omni_range = 1.4
	rim.shadow_enabled = false
	_view_root.add_child(rim)

	# Hands are built directly on the pistol's grip, in grip-local space. They
	# inherit the gun's exact rotation, scale, recoil, and aim yaw, so fingers
	# cannot drift away from the weapon as the viewmodel moves.
	var hand_material := StandardMaterial3D.new()
	hand_material.albedo_color = Color(0.55, 0.40, 0.31)
	hand_material.roughness = 0.85
	var knuckle_material := StandardMaterial3D.new()
	knuckle_material.albedo_color = Color(0.44, 0.31, 0.24)
	knuckle_material.roughness = 0.9
	var sleeve_material := StandardMaterial3D.new()
	sleeve_material.albedo_color = Color(0.025, 0.045, 0.05)
	sleeve_material.roughness = 1.0

	# Kept as a named marker for debug captures and older tooling. The hand
	# meshes themselves live under GripRoot.
	var hands := Node3D.new()
	hands.name = "ViewHands"
	_view_pivot.add_child(hands)

	if _grip != null:
		# A real palm is wider than a pistol grip. Build the hand under a scaled
		# root so it wraps the 31 mm grip at a believable size without forcing
		# the whole weapon to giant proportions.
		var hand_root := Node3D.new()
		hand_root.name = "ViewHandRoot"
		hand_root.scale = Vector3.ONE * 1.35
		_grip.add_child(hand_root)

		# Palm covers the back strap and the right panel, which is the side the
		# camera sees through the viewmodel's slight yaw.
		var palm := MeshInstance3D.new()
		palm.name = "Palm"
		var palm_mesh := SphereMesh.new()
		palm_mesh.radius = 0.030
		palm_mesh.height = 0.074
		palm.mesh = palm_mesh
		palm.material_override = hand_material
		palm.position = Vector3(0.030, 0.004, 0.030)
		palm.scale = Vector3(0.88, 1.20, 0.80)
		hand_root.add_child(palm)

		# Knuckle mass on the right face, above the finger stack.
		var back := MeshInstance3D.new()
		back.name = "BackOfHand"
		var back_mesh := SphereMesh.new()
		back_mesh.radius = 0.023
		back_mesh.height = 0.050
		back.mesh = back_mesh
		back.material_override = knuckle_material
		back.position = Vector3(0.040, 0.016, 0.010)
		back.scale = Vector3(0.62, 1.02, 0.94)
		hand_root.add_child(back)

		# Fingers wrap around the right panel and curl onto the front strap.
		# Their long axis runs along the grip depth, so the camera reads three
		# stacked knuckles instead of flat sausages crossing the side.
		for index in 3:
			var finger := MeshInstance3D.new()
			finger.name = "Finger%d" % index
			var finger_mesh := CapsuleMesh.new()
			finger_mesh.radius = 0.0105
			finger_mesh.height = 0.060
			finger.mesh = finger_mesh
			finger.material_override = knuckle_material
			finger.position = Vector3(0.033, -0.031 + index * 0.028, -0.004)
			finger.rotation = Vector3(PI * 0.5, 0.0, 0.0)
			hand_root.add_child(finger)

			var fingertip := MeshInstance3D.new()
			fingertip.name = "Fingertip%d" % index
			var tip_mesh := SphereMesh.new()
			tip_mesh.radius = 0.0095
			tip_mesh.height = 0.019
			fingertip.mesh = tip_mesh
			fingertip.material_override = hand_material
			fingertip.position = Vector3(0.020, -0.031 + index * 0.028, -0.036)
			fingertip.scale = Vector3(0.92, 0.92, 0.92)
			hand_root.add_child(fingertip)

		# Thumb crosses the back strap toward the support side.
		var thumb := MeshInstance3D.new()
		thumb.name = "Thumb"
		var thumb_mesh := CapsuleMesh.new()
		thumb_mesh.radius = 0.0105
		thumb_mesh.height = 0.055
		thumb.mesh = thumb_mesh
		thumb.material_override = hand_material
		thumb.position = Vector3(0.002, 0.040, 0.040)
		thumb.rotation = Vector3(0.20, 0.0, -0.92)
		hand_root.add_child(thumb)

		# Support hand braces the left panel, fingers reaching the front strap.
		var support_hand := MeshInstance3D.new()
		support_hand.name = "ViewSupportHand"
		var support_mesh := SphereMesh.new()
		support_mesh.radius = 0.029
		support_mesh.height = 0.060
		support_hand.mesh = support_mesh
		support_hand.material_override = hand_material
		support_hand.position = Vector3(-0.032, -0.016, -0.010)
		support_hand.scale = Vector3(0.80, 1.05, 0.94)
		hand_root.add_child(support_hand)
		for index in 2:
			var support_fingers := MeshInstance3D.new()
			support_fingers.name = "ViewSupportFingers%d" % index
			var support_finger_mesh := CapsuleMesh.new()
			support_finger_mesh.radius = 0.010
			support_finger_mesh.height = 0.048
			support_fingers.mesh = support_finger_mesh
			support_fingers.material_override = knuckle_material
			support_fingers.position = Vector3(-0.011, -0.012 - index * 0.026, -0.040)
			support_fingers.rotation = Vector3(0.0, 0.0, PI * 0.5)
			hand_root.add_child(support_fingers)
		var support_thumb := MeshInstance3D.new()
		support_thumb.name = "ViewSupportThumb"
		var support_thumb_mesh := CapsuleMesh.new()
		support_thumb_mesh.radius = 0.009
		support_thumb_mesh.height = 0.050
		support_thumb.mesh = support_thumb_mesh
		support_thumb.material_override = hand_material
		support_thumb.position = Vector3(-0.032, 0.020, -0.026)
		support_thumb.rotation = Vector3(0.0, 0.0, 0.10)
		hand_root.add_child(support_thumb)

	# Forearms are metre-scale pivot-space meshes updated from the wrist every
	# frame, so they reach the frame edge while the pistol is tiny and detailed.
	_view_forearm_r = _add_view_forearm(
		_view_pivot,
		"ViewForearmR",
		Vector3(0.050, -0.090, 0.020),
		Vector3(0.255, -0.365, 0.240),
		0.048,
		sleeve_material
	)
	_view_forearm_l = _add_view_forearm(
		_view_pivot,
		"ViewForearmL",
		Vector3(-0.050, -0.100, -0.030),
		Vector3(-0.300, -0.360, 0.230),
		0.045,
		sleeve_material
	)


func _add_view_forearm(
	parent: Node3D,
	node_name: String,
	start: Vector3,
	end: Vector3,
	radius: float,
	material: Material
) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius * 0.76
	mesh.height = maxf(start.distance_to(end), 0.001)
	mesh.radial_segments = 10
	mesh.rings = 1
	var forearm := MeshInstance3D.new()
	forearm.name = node_name
	forearm.mesh = mesh
	forearm.material_override = material
	forearm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(forearm)
	_update_view_forearm(forearm, start, end)
	return forearm


func _update_view_forearm(forearm: MeshInstance3D, start: Vector3, end: Vector3) -> void:
	if forearm == null:
		return
	var mesh := forearm.mesh as CylinderMesh
	var direction := end - start
	var length := direction.length()
	if mesh == null or length < 0.001:
		return
	mesh.height = length
	direction /= length
	var reference := Vector3.UP
	if absf(direction.dot(reference)) > 0.97:
		reference = Vector3.RIGHT
	var x_axis := reference.cross(direction).normalized()
	var z_axis := x_axis.cross(direction).normalized()
	forearm.transform = Transform3D(
		Basis(x_axis, direction, z_axis),
		(start + end) * 0.5
	)


## Keeps the two sleeves anchored to the moving grip. The gun's local transform
## already includes scale, aim yaw, bob, and recoil.
func _sync_view_arms() -> void:
	if _gun == null or _grip == null:
		return
	var right_wrist: Vector3 = _gun.transform * _grip.transform * Vector3(0.030, 0.042, 0.060)
	var left_wrist: Vector3 = _gun.transform * _grip.transform * Vector3(-0.042, -0.012, -0.028)
	_update_view_forearm(_view_forearm_r, right_wrist, Vector3(0.255, -0.365, 0.240))
	_update_view_forearm(_view_forearm_l, left_wrist, Vector3(-0.300, -0.360, 0.230))


## Moves the pistol out of the hand and under the camera. The world gun keeps
## its normal animation path; only the active view is reparented.
func _enter_viewmodel() -> void:
	if _view_active or _gun == null or _view_pivot == null:
		return
	_view_active = true
	_gun.reparent(_view_pivot, false)
	_gun.position = Vector3.ZERO
	# A slight yaw exposes the slide profile instead of staring at the flat
	# back of the box; it eases to zero so the sights line up when aiming.
	_gun.rotation = Vector3(PI * 0.5, VIEWMODEL_YAW, 0.0)
	_gun.scale = Vector3.ONE * VIEWMODEL_SCALE
	_gun.position = Vector3.ZERO
	_gun.visible = armed
	_sync_view_arms()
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
	if _gun != null:
		_gun.rotation = Vector3(
			PI * 0.5,
			lerpf(VIEWMODEL_YAW, 0.0, _view_aim),
			0.0
		)
	_sync_view_arms()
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
