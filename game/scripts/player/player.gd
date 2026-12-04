class_name PlayerController
extends CharacterBody3D
## On-foot movement, camera input, and vehicle enter/exit.
## The body never rotates; the visual mesh faces the movement direction.

signal died
signal respawned

const WALK_SPEED := 6.0
const SPRINT_SPEED := 10.0
const JUMP_VELOCITY := 5.0
const ACCELERATION := 30.0
const AIR_ACCELERATION := 8.0
const TURN_RATE := 12.0
const ENTER_RANGE := 4.5
const EXIT_OFFSET := 2.2
const STEP_HEIGHT := 0.35
const COYOTE_TIME := 0.12
const JUMP_BUFFER_TIME := 0.12
const GROUND_DECELERATION := 22.0
const SPAWN_POSITION := Vector3(0.0, 0.2, 27.0)
const MAX_HEALTH := 100.0
## A death holds the body on the ground before the safehouse respawn.
const DEATH_DELAY := 2.2
## Grace period after waking up; traffic cannot take health during it.
const RESPAWN_INVULNERABILITY := 2.0
## The safehouse sidewalk, just east of the safehouse trigger so respawning
## does not immediately autosave over the death state.
const RESPAWN_POSITION := Vector3(3.0, 0.2, 36.0)
const HIT_COOLDOWN := 0.55
const KNOCKBACK_TIME := 0.5
const KNOCKBACK_DRAG := 7.0
const MELEE_HIT_STUN := 0.25
const MELEE_KNOCKBACK_SPEED := 0.85
const FIREARM_HIT_STUN := 0.12
const FIREARM_KNOCKBACK_SPEED := 0.6
const STEP_DISTANCE := 2.2
## World (1) + drivable cars (4) + traffic (8) + melee targets (32) + police (128).
const ON_FOOT_MASK := 45 | 128

@onready var camera_rig: CameraRig = $CameraRig
@onready var visual: Node3D = $Visual
@onready var melee: MeleeController = $Melee
@onready var firearm: FirearmController = $Firearm

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var health := MAX_HEALTH
var dead := false
var in_vehicle := false
var current_car: Vehicle = null
var hud: HUD = null
var footsteps_played := 0
var _death_time_left := 0.0
var _hit_cooldown := 0.0
var _knockback_time := 0.0
var _step_distance := 0.0
var _step_variant := 0
var _coyote_time := 0.0
var _jump_buffer := 0.0
var _sprint_blend := 0.0


func _ready() -> void:
	add_to_group("player")
	floor_snap_length = 0.5
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Wires the HUD after the composition root has created it. Combat and health
## feedback stay signal-driven so the melee state machine owns no UI.
func attach_hud(hud_ref: HUD) -> void:
	hud = hud_ref
	if hud == null:
		return
	hud.set_health(health)
	hud.set_stamina(melee.stamina, MeleeController.MAX_STAMINA)
	if not melee.stamina_changed.is_connected(hud.set_stamina):
		melee.stamina_changed.connect(hud.set_stamina)
	if not melee.hit_landed.is_connected(_on_melee_hit_landed):
		melee.hit_landed.connect(_on_melee_hit_landed)
	if not melee.target_health_changed.is_connected(hud.show_target):
		melee.target_health_changed.connect(hud.show_target)
	if not melee.guard_broken.is_connected(_on_guard_broken):
		melee.guard_broken.connect(_on_guard_broken)
	if not melee.attack_refused.is_connected(_on_attack_refused):
		melee.attack_refused.connect(_on_attack_refused)
	if not melee.grabbed.is_connected(_on_grabbed):
		melee.grabbed.connect(_on_grabbed)

	hud.set_weapon_name("Pistol")
	hud.set_weapon_visible(firearm.armed)
	hud.set_ammo(firearm.magazine, firearm.reserve)
	hud.set_aiming(firearm.aiming)
	hud.set_reloading(firearm.reloading)
	hud.set_firearm_spread(firearm.current_spread())
	if not firearm.armed_changed.is_connected(hud.set_weapon_visible):
		firearm.armed_changed.connect(hud.set_weapon_visible)
	if not firearm.ammo_changed.is_connected(hud.set_ammo):
		firearm.ammo_changed.connect(hud.set_ammo)
	if not firearm.aim_changed.is_connected(hud.set_aiming):
		firearm.aim_changed.connect(hud.set_aiming)
	if not firearm.reload_state_changed.is_connected(hud.set_reloading):
		firearm.reload_state_changed.connect(hud.set_reloading)
	if not firearm.hit_landed.is_connected(_on_firearm_hit_landed):
		firearm.hit_landed.connect(_on_firearm_hit_landed)
	if not firearm.spread_changed.is_connected(hud.set_firearm_spread):
		firearm.spread_changed.connect(hud.set_firearm_spread)


func _on_melee_hit_landed(_target: Node3D, _damage: float, _hit_point: Vector3) -> void:
	if hud:
		hud.flash_hit()


func _on_firearm_hit_landed(
	target: Node3D,
	_damage: float,
	_hit_point: Vector3,
	headshot: bool
) -> void:
	if hud == null or target == null:
		return
	if target.has_method("melee_display_name") and target.has_method("melee_health"):
		hud.show_target(
			str(target.call("melee_display_name")),
			float(target.call("melee_health")),
			float(target.call("melee_max_health"))
		)
	if headshot:
		hud.flash_headshot()
		Sfx.play("hitmarker", -9.0, 1.18)
	else:
		hud.flash_hit()
		Sfx.play("hitmarker", -11.0, 1.0)


func _on_guard_broken() -> void:
	if hud:
		hud.flash_stamina()
	GameState.show_toast("Guard broken")


func _on_attack_refused(reason: String) -> void:
	if reason == "stamina":
		if hud:
			hud.flash_stamina()
		GameState.show_toast("Out of stamina")
	elif reason == "nothing":
		GameState.show_toast("Nothing to grab")


func _on_grabbed(target: Node3D) -> void:
	var display_name := "target"
	if target != null and target.has_method("melee_display_name"):
		display_name = str(target.call("melee_display_name"))
	GameState.show_toast("Grabbed %s — attack to throw, grab to drop" % display_name)


func _unhandled_input(event: InputEvent) -> void:
	if dead:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not in_vehicle:
		camera_rig.apply_look(event.relative)

	if event is InputEventMouseButton and event.pressed and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()

	if event.is_action_pressed("enter_vehicle"):
		if in_vehicle:
			exit_vehicle()
		else:
			try_enter_vehicle()


func _physics_process(delta: float) -> void:
	_hit_cooldown = maxf(0.0, _hit_cooldown - delta)

	if dead:
		_death_time_left = maxf(0.0, _death_time_left - delta)
		if _death_time_left <= 0.0:
			respawn()
		return

	if in_vehicle:
		_follow_vehicle(delta)
		return

	_apply_stick_look(delta)

	if _knockback_time > 0.0:
		# A vehicle hit wins over player input for a moment: keep the launch arc
		# and bleed horizontal speed so the knockback reads as an impact.
		_knockback_time = maxf(0.0, _knockback_time - delta)
		_step_distance = 0.0
		if not is_on_floor():
			velocity.y -= gravity * delta
		velocity.x = move_toward(velocity.x, 0.0, KNOCKBACK_DRAG * delta)
		velocity.z = move_toward(velocity.z, 0.0, KNOCKBACK_DRAG * delta)
		move_and_slide()
		return

	if not is_on_floor():
		velocity.y -= gravity * delta

	var combat_scale := melee.movement_scale() if melee != null else 1.0
	if firearm != null:
		combat_scale = minf(combat_scale, firearm.movement_scale())
	var staggered := melee != null and melee.is_staggered()
	var can_jump := melee == null or not melee.blocks_jump()
	if firearm != null and firearm.blocks_jump():
		can_jump = false

	# Coyote time and a buffered jump make ledge and stair jumps forgiving
	# without changing the tuned jump height. Releasing early cuts the arc.
	if is_on_floor():
		_coyote_time = COYOTE_TIME
	else:
		_coyote_time = maxf(0.0, _coyote_time - delta)
	_jump_buffer = maxf(0.0, _jump_buffer - delta)
	if Input.is_action_just_pressed("jump"):
		_jump_buffer = JUMP_BUFFER_TIME
	if _jump_buffer > 0.0 and _coyote_time > 0.0 and can_jump:
		velocity.y = JUMP_VELOCITY
		_jump_buffer = 0.0
		_coyote_time = 0.0
	if Input.is_action_just_released("jump") and velocity.y > 0.0:
		velocity.y *= 0.55

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := camera_rig.global_basis * Vector3(input_dir.x, 0.0, input_dir.y)
	direction.y = 0.0
	if direction.length_squared() > 0.001:
		direction = direction.normalized()

	var sprinting := Input.is_action_pressed("sprint") and direction.length_squared() > 0.001
	var target_speed := SPRINT_SPEED if sprinting else WALK_SPEED
	target_speed *= combat_scale
	if staggered:
		target_speed = 0.0
	var target := direction * target_speed
	var accel := ACCELERATION
	if not is_on_floor():
		accel = AIR_ACCELERATION
	elif direction.length_squared() < 0.001:
		accel = GROUND_DECELERATION
	velocity.x = move_toward(velocity.x, target.x, accel * delta)
	velocity.z = move_toward(velocity.z, target.z, accel * delta)

	var sprint_ratio := clampf(
		(Vector2(velocity.x, velocity.z).length() - WALK_SPEED)
		/ maxf(SPRINT_SPEED - WALK_SPEED, 0.01),
		0.0,
		1.0
	)
	_sprint_blend = move_toward(_sprint_blend, sprint_ratio, delta * 5.0)
	camera_rig.set_sprint_blend(_sprint_blend)

	var facing_locked := melee != null and melee.locks_facing()
	if firearm != null and firearm.locks_facing():
		facing_locked = true
		visual.rotation.y = lerp_angle(
			visual.rotation.y,
			camera_rig.rotation.y,
			TURN_RATE * delta
		)
	elif direction.length_squared() > 0.01 and not facing_locked and not staggered:
		var target_yaw := atan2(-direction.x, -direction.z)
		visual.rotation.y = lerp_angle(visual.rotation.y, target_yaw, TURN_RATE * delta)

	_try_step_up(delta)
	move_and_slide()
	_update_footsteps(delta)


## Applies right-stick camera input. `Input.get_vector` honours the per-action
## deadzones registered in InputSetup, so drift below 25% is ignored.
func _apply_stick_look(delta: float) -> void:
	var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if look.length_squared() > 0.0:
		camera_rig.apply_stick_look(look, delta)


## Plays a deterministic footstep every STEP_DISTANCE metres while grounded.
func _update_footsteps(delta: float) -> void:
	if not is_on_floor():
		_step_distance = 0.0
		return
	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	if horizontal_speed < 1.0:
		_step_distance = 0.0
		return
	_step_distance += horizontal_speed * delta
	if _step_distance < STEP_DISTANCE:
		return
	_step_distance = fmod(_step_distance, STEP_DISTANCE)
	_step_variant = (_step_variant + 1) % 3
	footsteps_played += 1
	var loudness := -10.0 + minf(horizontal_speed, 10.0) * 0.2
	Sfx.play("footstep_%d" % (_step_variant + 1), loudness, 0.96 + 0.03 * _step_variant)


## CharacterBody3D cannot climb a ledge on its own. If forward motion is blocked
## but the same motion clears at knee height, lift the body so curbs and low
## steps are walkable while walls still block.
func _try_step_up(delta: float) -> void:
	if not is_on_floor():
		return
	var motion := Vector3(velocity.x, 0.0, velocity.z) * delta
	if motion.length_squared() < 0.000001:
		return
	if not test_move(global_transform, motion):
		return
	if test_move(global_transform, Vector3.UP * STEP_HEIGHT):
		return
	var raised := global_transform
	raised.origin.y += STEP_HEIGHT
	if test_move(raised, motion):
		return
	global_position.y += STEP_HEIGHT


func _follow_vehicle(delta: float) -> void:
	if not is_instance_valid(current_car):
		exit_vehicle()
		return
	global_position = current_car.global_position + Vector3.UP * 0.9
	velocity = Vector3.ZERO
	_sprint_blend = 0.0
	camera_rig.set_sprint_blend(0.0)
	camera_rig.rotation.y = lerp_angle(camera_rig.rotation.y, current_car.rotation.y, 6.0 * delta)
	if hud:
		hud.set_speed(absf(current_car.speed) * 3.6)


func try_enter_vehicle() -> void:
	var nearest: Vehicle = null
	var best := ENTER_RANGE
	for group in ["cars", "traffic"]:
		for node in get_tree().get_nodes_in_group(group):
			if not is_instance_valid(node):
				continue
			var car := node as Vehicle
			if car == null:
				continue
			var distance := global_position.distance_to(car.global_position)
			if distance < best:
				best = distance
				nearest = car

	if nearest == null:
		Sfx.play("error", -10.0)
		GameState.show_toast("No vehicle nearby")
		return

	enter_vehicle(nearest)


func enter_vehicle(car: Vehicle) -> void:
	if car == null or in_vehicle:
		return
	if melee:
		melee.cancel_action()
	if firearm:
		firearm.cancel_action()
	in_vehicle = true
	current_car = car
	visual.visible = false
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	Sfx.play("door", -8.0, 0.95)
	car.set_driver(true)
	if car is TrafficCar and car.consume_carjack_notice():
		Sfx.play("melee_grab", -5.0, 0.92)
		GameState.show_toast("Carjacked — driver pulled out")
	camera_rig.rotation.y = car.rotation.y
	camera_rig.set_driving(true)
	global_position = car.global_position + Vector3.UP * 0.9


func exit_vehicle() -> void:
	if not in_vehicle:
		return

	var car := current_car
	in_vehicle = false
	current_car = null
	visual.visible = true
	collision_layer = 2
	collision_mask = ON_FOOT_MASK
	velocity = Vector3.ZERO
	Sfx.play("door", -8.0, 1.05)

	if is_instance_valid(car):
		var side := car.global_basis.x.normalized()
		global_position = car.global_position + side * -EXIT_OFFSET + Vector3.UP * 0.15
		car.set_driver(false)
		camera_rig.rotation.y = car.rotation.y
		camera_rig.set_driving(false)
	else:
		global_position += Vector3.UP

	if hud:
		hud.set_speed(0.0)


## Facing used by the minimap and full map. While driving this is the car's
## heading; on foot it is the movement direction, or the camera when idle.
func get_facing_yaw() -> float:
	if in_vehicle and is_instance_valid(current_car):
		return current_car.rotation.y
	if Vector2(velocity.x, velocity.z).length_squared() > 0.25:
		return visual.rotation.y
	return camera_rig.rotation.y


## Melee damage entry point. A held block toward the attacker absorbs most of
## the hit and spends stamina; a depleted guard breaks and staggers the player.
## Returns the health actually removed so tests can verify the block rule.
func take_melee_hit(damage: float, source_position: Vector3, impulse := Vector3.ZERO) -> float:
	if in_vehicle or dead:
		return 0.0
	var blocked := melee != null and melee.try_block_hit(source_position)
	var final_damage := damage
	if blocked:
		final_damage = maxf(1.0, damage * MeleeController.BLOCK_DAMAGE_SCALE)
		Sfx.play("melee_block", -4.0, 1.02)
	else:
		_knockback_time = minf(KNOCKBACK_TIME, MELEE_HIT_STUN)
		velocity = Vector3(impulse.x, 0.0, impulse.z).limit_length(MELEE_KNOCKBACK_SPEED)
	health = maxf(0.0, health - final_damage)
	if hud:
		hud.set_health(health)
	if not blocked:
		Sfx.play("melee_hit", -6.0, 0.8)
	if health <= 0.0:
		_die()
	return final_damage


## Police firearm entry point. Blocking does not stop a bullet, but the hit
## still knocks the player back and updates the HUD.
func take_firearm_hit(damage: float, impulse: Vector3, _hit_point: Vector3) -> float:
	if in_vehicle or dead:
		return 0.0
	_knockback_time = FIREARM_HIT_STUN
	velocity = Vector3(impulse.x, 0.0, impulse.z).limit_length(FIREARM_KNOCKBACK_SPEED)
	health = maxf(0.0, health - damage)
	Sfx.play("impact", -4.0, 0.78)
	if hud:
		hud.set_health(health)
		hud.flash_damage()
	if health <= 0.0:
		_die()
	return damage


## Called by ambient traffic on body contact. Applies knockback and damage; the
## short cooldown prevents one bumper from draining health across many frames.
func hit_by_vehicle(impulse: Vector3, damage: float) -> void:
	if in_vehicle or dead or _hit_cooldown > 0.0:
		return
	_hit_cooldown = HIT_COOLDOWN
	_knockback_time = KNOCKBACK_TIME
	velocity = impulse
	health = maxf(0.0, health - damage)
	Sfx.play("impact", -2.0, 0.9)
	if hud:
		hud.set_health(health)
	GameState.show_toast("Hit by traffic! -%d health" % int(round(damage)))
	if health <= 0.0:
		_die()


## Puts the body at a mission checkpoint and clears transient movement state.
## Used by mission retry; does not change money or mission progress.
func teleport_to(target: Vector3) -> void:
	if in_vehicle:
		exit_vehicle()
	if melee:
		melee.cancel_action()
	if firearm:
		firearm.cancel_action()
	global_position = target
	velocity = Vector3.ZERO
	_knockback_time = 0.0
	_hit_cooldown = 0.0
	if hud:
		hud.set_speed(0.0)


## Restores health after a retry and grants a brief hit grace period.
func restore_health() -> void:
	if dead:
		return
	health = MAX_HEALTH
	_hit_cooldown = 1.0
	if melee:
		melee.reset_state()
	if firearm:
		firearm.cancel_action()
	if hud:
		hud.set_health(health)


## Starts the death hold. Damage sources call this once when health reaches
## zero; the `died` signal carries the failure to the mission and consequences,
## and respawn() completes the hold when the timer expires.
func _die() -> void:
	if dead:
		return
	if in_vehicle:
		exit_vehicle()
	dead = true
	health = 0.0
	_death_time_left = DEATH_DELAY
	velocity = Vector3.ZERO
	_sprint_blend = 0.0
	camera_rig.set_sprint_blend(0.0)
	_knockback_time = 0.0
	_hit_cooldown = DEATH_DELAY + RESPAWN_INVULNERABILITY
	collision_layer = 0
	collision_mask = 0
	if melee:
		melee.reset_state()
	if firearm:
		firearm.cancel_action()
	if hud:
		hud.set_health(0.0)
	Sfx.play("error", -6.0, 0.85)
	died.emit()


## Wakes the player on the safehouse sidewalk with full health. The medical
## bill, knockout overlay, and respawn autosave live in DeathPenalty, which
## reacts to the `respawned` signal. Called by the death timer; tests may call
## it directly to skip the hold.
func respawn() -> void:
	if not dead:
		return
	dead = false
	_death_time_left = 0.0
	collision_layer = 2
	collision_mask = ON_FOOT_MASK
	global_position = RESPAWN_POSITION
	rotation.y = 0.0
	velocity = Vector3.ZERO
	health = MAX_HEALTH
	_knockback_time = 0.0
	_hit_cooldown = RESPAWN_INVULNERABILITY
	# Face west, back toward the safehouse.
	camera_rig.rotation.y = PI * 0.5
	if melee:
		melee.reset_state()
	if firearm:
		firearm.cancel_action()
	if hud:
		hud.set_speed(0.0)
		hud.set_health(health)
	respawned.emit()


func get_save_data() -> Dictionary:
	# A manual save during the death hold must not persist a dead body.
	var saved_position := RESPAWN_POSITION if dead else global_position
	var saved_health := MAX_HEALTH if dead else health
	return {
		"position": [saved_position.x, saved_position.y, saved_position.z],
		"rotation_y": rotation.y,
		"health": saved_health,
		"firearm": firearm.get_save_data() if firearm else {},
	}


func load_save_data(data: Dictionary) -> void:
	if in_vehicle:
		exit_vehicle()
	if dead:
		dead = false
		_death_time_left = 0.0
		collision_layer = 2
		collision_mask = ON_FOOT_MASK
		if hud:
			hud.hide_death()

	var position_data: Variant = data.get("position", [0.0, 0.2, 27.0])
	if typeof(position_data) == TYPE_ARRAY and position_data.size() == 3:
		global_position = Vector3(
			float(position_data[0]),
			maxf(float(position_data[1]), 0.1),
			float(position_data[2])
		)

	rotation.y = float(data.get("rotation_y", 0.0))
	health = clampf(float(data.get("health", MAX_HEALTH)), 0.0, MAX_HEALTH)
	velocity = Vector3.ZERO
	_hit_cooldown = 0.0
	_knockback_time = 0.0
	if melee:
		melee.reset_state()
	if firearm:
		firearm.cancel_action()
		var firearm_data: Variant = data.get("firearm", {})
		if typeof(firearm_data) == TYPE_DICTIONARY:
			firearm.load_save_data(firearm_data as Dictionary)
	camera_rig.rotation.y = rotation.y
	if hud:
		hud.set_health(health)
