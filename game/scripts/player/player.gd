class_name PlayerController
extends CharacterBody3D
## On-foot movement, camera input, and vehicle enter/exit.
## The body never rotates; the visual mesh faces the movement direction.

signal died
signal respawned
signal arrested

const WALK_SPEED := 5.0
const SPRINT_SPEED := 8.6
const WALK_SLOW_SPEED := 2.6
const CROUCH_SPEED := 2.8
const JUMP_VELOCITY := 4.8
const ACCELERATION := 18.0
const AIR_ACCELERATION := 7.0
const TURN_RATE := 12.0
const ENTER_RANGE := 4.5
const STEP_HEIGHT := 0.35
## Driving look: the wheel stops the camera from snapping while the player
## looks around, then eases it back behind the car once the mouse settles.
const DRIVE_LOOK_HOLD := 1.6
const DRIVE_CAMERA_RECENTER := 7.0
const DRIVE_PITCH := -0.16
const COYOTE_TIME := 0.12
const JUMP_BUFFER_TIME := 0.12
const GROUND_DECELERATION := 26.0
const BLEED_HEALTH_RATE := 0.55
const BLEED_FLOOR := 5.0
const BANDAGE_HEAL := 8.0
const MAX_BANDAGES := 2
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
## Sitting on a bench restores health slowly once bleeding has stopped.
const SEATED_HEAL_RATE := 3.0
## World (1) + drivable cars (4) + traffic (8) + melee targets (32) + police (128).
const ON_FOOT_MASK := 45 | 128


## The body glides through the door opening before the seat snap, so entering
## or leaving a car never teleports the camera across the pavement.
enum RideTransition { NONE, ENTERING, EXITING }

@onready var camera_rig: CameraRig = $CameraRig
@onready var visual: Node3D = $Visual
@onready var melee: MeleeController = $Melee
@onready var firearm: FirearmController = $Firearm
@onready var player_rig: PlayerRig = $PlayerRig

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var health := MAX_HEALTH
var dead := false
var in_vehicle := false
var current_car: Vehicle = null
var hud: HUD = null
var footsteps_played := 0
var bleeding := 0.0
var bandages := MAX_BANDAGES
var wounds: Array[Dictionary] = []
var crouched := false
var seated := false
var _seat_stand_position := Vector3.ZERO
var _seat_rest_time := 0.0
var _death_time_left := 0.0
var _hit_cooldown := 0.0
var _knockback_time := 0.0
## World-space direction the most recent impact pushes the body toward. The rig
## converts it to local space and leans the body away from the hit.
var _hit_direction := Vector3.ZERO
var _step_distance := 0.0
var _step_variant := 0
var _coyote_time := 0.0
var _jump_buffer := 0.0
var _sprint_blend := 0.0
var _crouch_blend := 0.0
var _look_hold := 0.0
var _condition_timer := 0.0
var _was_on_floor := true
var _ride_transition := RideTransition.NONE
var _ride_time := 0.0
var _ride_from := Vector3.ZERO
var _ride_via := Vector3.ZERO
var _ride_exit := Vector3.ZERO
var _ride_side := 1.0
var _ride_car: Vehicle = null
var _ride_yaw_from := 0.0
var _ride_yaw_to := 0.0
var _doorway_blend := 0.0
var _doorway_scan := 0.0
var _in_doorway := false
var _door_sound_cooldown := 0.0
var _city_cache: CityGenerator = null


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
	if not melee.hit_landed.is_connected(_on_melee_hit_landed):
		melee.hit_landed.connect(_on_melee_hit_landed)
	if not melee.target_health_changed.is_connected(hud.show_target):
		melee.target_health_changed.connect(hud.show_target)
	if not melee.attack_refused.is_connected(_on_attack_refused):
		melee.attack_refused.connect(_on_attack_refused)
	if not melee.grabbed.is_connected(_on_grabbed):
		melee.grabbed.connect(_on_grabbed)

	_refresh_condition()
	if camera_rig and not camera_rig.view_changed.is_connected(hud.set_view_mode):
		camera_rig.view_changed.connect(hud.set_view_mode)
	if camera_rig:
		hud.set_view_mode(camera_rig.view_mode())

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


func _on_attack_refused(reason: String) -> void:
	if reason == "nothing":
		GameState.show_toast("Nothing to grab")


func _on_grabbed(target: Node3D) -> void:
	var display_name := "target"
	if target != null and target.has_method("melee_display_name"):
		display_name = str(target.call("melee_display_name"))
	GameState.show_toast("Grabbed %s — attack to throw, grab to drop" % display_name)


func _unhandled_input(event: InputEvent) -> void:
	if dead:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		camera_rig.apply_look(event.relative)
		_look_hold = DRIVE_LOOK_HOLD

	if event is InputEventMouseButton and event.pressed and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()

	if event.is_action_pressed("enter_vehicle"):
		if in_vehicle:
			exit_vehicle()
		else:
			try_enter_vehicle()
	if event.is_action_pressed("radio_toggle") and in_vehicle:
		Radio.toggle()
		get_viewport().set_input_as_handled()
	if event.is_action_pressed("radio_next") and in_vehicle:
		Radio.cycle_station()
		get_viewport().set_input_as_handled()
	if event.is_action_pressed("toggle_view") and not in_vehicle:
		var mode := camera_rig.toggle_view()
		GameState.show_toast("%s — V or R3 to cycle" % CameraRig.view_name(mode))
		if hud:
			hud.set_view_mode(mode)
		get_viewport().set_input_as_handled()
	if event.is_action_pressed("crouch") and not in_vehicle:
		crouched = not crouched
		_refresh_condition()
		get_viewport().set_input_as_handled()
	if event.is_action_pressed("bandage"):
		use_bandage()
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	_hit_cooldown = maxf(0.0, _hit_cooldown - delta)

	if dead:
		_death_time_left = maxf(0.0, _death_time_left - delta)
		if _death_time_left <= 0.0:
			respawn()
		return

	if _ride_transition != RideTransition.NONE:
		_tick_ride_transition(delta)
		return

	if in_vehicle:
		_follow_vehicle(delta)
		return

	_apply_stick_look(delta)

	if seated:
		velocity = Vector3.ZERO
		_tick_bleeding(delta)
		_seat_rest_time += delta
		if _seat_rest_time > 0.25 and bleeding <= 0.01 and health < MAX_HEALTH:
			health = minf(MAX_HEALTH, health + SEATED_HEAL_RATE * delta)
			if hud:
				hud.set_health(health)
		if Input.is_action_just_pressed("jump") or Input.is_action_just_pressed("crouch"):
			stand_up()
		# The bench path returns before the normal locomotion blocker update, so
		# a view toggle while seated left the body stuck in the old visibility.
		_update_visual_visibility()
		return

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

	var was_on_floor := is_on_floor()
	var fall_speed := velocity.y
	if not is_on_floor():
		velocity.y -= gravity * delta

	_tick_bleeding(delta)
	_crouch_blend = move_toward(_crouch_blend, 1.0 if crouched else 0.0, delta * 6.0)
	camera_rig.set_crouch(_crouch_blend)

	var combat_scale := melee.movement_scale() if melee != null else 1.0
	if firearm != null:
		combat_scale = minf(combat_scale, firearm.movement_scale())
	var can_jump := melee == null or not melee.blocks_jump()
	if firearm != null and firearm.blocks_jump():
		can_jump = false
	if crouched:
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
	# Analogue sticks walk when tilted and run when pushed; keyboard and
	# digital bindings stay at full deflection. Diagonals are clamped to 1.
	var analog_scale := minf(input_dir.length(), 1.0)
	var direction := camera_rig.global_basis * Vector3(input_dir.x, 0.0, input_dir.y)
	direction.y = 0.0
	if direction.length_squared() > 0.001:
		direction = direction.normalized()

	# Running is never gated by combat state; a chase should never strand the
	# player at a walk. Punching, blocking, and grabs still slow the body.
	var wants_sprint := Input.is_action_pressed("sprint") and direction.length_squared() > 0.001
	var wants_walk := Input.is_action_pressed("walk")
	var sprinting := (
		wants_sprint and not crouched
		and not wants_walk
	)
	var target_speed := WALK_SPEED
	if crouched:
		target_speed = CROUCH_SPEED
	elif wants_walk:
		target_speed = WALK_SLOW_SPEED
	elif sprinting:
		target_speed = SPRINT_SPEED
	target_speed *= combat_scale
	target_speed *= _injury_speed_scale()
	target_speed *= analog_scale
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
	var planar_speed := Vector2(velocity.x, velocity.z).length()
	camera_rig.set_strafe_lean(input_dir.x * clampf(planar_speed / WALK_SPEED, 0.0, 1.35))

	var facing_locked := melee != null and melee.locks_facing()
	if firearm != null and firearm.locks_facing():
		facing_locked = true
		visual.rotation.y = lerp_angle(
			visual.rotation.y,
			camera_rig.rotation.y,
			TURN_RATE * delta
		)
	elif direction.length_squared() > 0.01 and not facing_locked:
		var target_yaw := atan2(-direction.x, -direction.z)
		visual.rotation.y = lerp_angle(visual.rotation.y, target_yaw, TURN_RATE * delta)

	_try_step_up(delta)
	move_and_slide()

	# Landing weight: the camera dips and the body absorbs the fall instead of
	# snapping from air to ground in a single frame.
	if not was_on_floor and is_on_floor() and fall_speed < -4.0:
		var impact := clampf((-fall_speed - 4.0) / 10.0, 0.0, 1.0)
		camera_rig.add_landing_kick(0.035 + impact * 0.10)
		Sfx.play("footstep_2", -12.0 + impact * 5.0, 0.82)
	_update_footsteps(delta)
	_was_on_floor = is_on_floor()
	_tick_doorway(delta)
	_update_visual_visibility()
	_condition_timer -= delta
	if _condition_timer <= 0.0:
		_condition_timer = 0.35
		_refresh_condition()


## Applies right-stick camera input. `Input.get_vector` honours the per-action
## deadzones registered in InputSetup, so drift below 25% is ignored.
func _apply_stick_look(delta: float) -> void:
	var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if look.length_squared() > 0.0:
		camera_rig.apply_stick_look(look, delta)
		_look_hold = DRIVE_LOOK_HOLD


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
	if crouched:
		loudness -= 7.0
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
	global_position = current_car.global_position + Vector3.UP * _ride_height(current_car)
	velocity = Vector3.ZERO
	_sprint_blend = 0.0
	camera_rig.set_sprint_blend(0.0)
	_apply_stick_look(delta)
	_look_hold = maxf(0.0, _look_hold - delta)
	# Mouse/right-stick look wins for a moment, then the chase camera eases
	# back behind the car so the road stays framed without fighting the driver.
	if _look_hold <= 0.0:
		camera_rig.rotation.y = lerp_angle(
			camera_rig.rotation.y,
			current_car.rotation.y,
			DRIVE_CAMERA_RECENTER * delta
		)
	var speed_ratio := clampf(
		absf(current_car.speed) / maxf(current_car.effective_top_speed(0.0), 1.0),
		0.0,
		1.0
	)
	var slip_ratio := clampf(
		maxf(
			absf(current_car.dynamics.lateral_speed) / 4.5,
			absf(current_car.dynamics.slip_rear) / 0.5
		),
		0.0,
		1.0
	)
	camera_rig.set_drive_state(speed_ratio, slip_ratio)
	if hud:
		hud.set_speed(absf(current_car.speed) * 3.6)


## Crash feedback for the chase camera. The vehicle emits the closing speed;
## the camera turns it into a short shake so a wall hit reads in the body.
func _on_vehicle_impact(strength: float, zone: String) -> void:
	camera_rig.add_impact_shake(strength)
	if hud != null and current_car != null:
		_refresh_vehicle_condition()
		hud.flash_vehicle_damage(zone)


## Feeds the driving HUD the body percentage and the worst damaged panel. A
## straight car shows just the percentage; a smoking or stalled engine appends
## its state so the power loss has a visible cause.
func _refresh_vehicle_condition() -> void:
	if hud == null or current_car == null:
		return
	var worst := current_car.worst_damage_zone()
	var zone := worst if current_car.zone_damage_for(worst) > 0.5 else ""
	var state := ""
	if current_car.engine_stalled:
		state = "STALLED"
	elif current_car.engine_smoke_level() >= 0.62:
		state = "SMOKING"
	elif current_car.engine_smoke_level() > 0.0:
		state = "STEAMING"
	hud.set_vehicle_condition(
		current_car.condition_ratio() * 100.0,
		zone,
		state,
		current_car.vehicle_name()
	)


## E4-8: a low-condition crash can cut the engine. The restart is automatic, so
## the notice explains the short silence instead of asking for input.
func _on_vehicle_engine_state(stalled: bool) -> void:
	if not in_vehicle:
		return
	_refresh_vehicle_condition()
	if stalled:
		GameState.show_toast("Engine stalled — restarting")


func try_enter_vehicle() -> void:
	var nearest: Vehicle = null
	var best := ENTER_RANGE
	for group in ["cars", "traffic", "police_cruisers"]:
		for node in get_tree().get_nodes_in_group(group):
			if not is_instance_valid(node):
				continue
			var car := node as Vehicle
			if car == null:
				continue
			if not car.can_be_entered():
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
	if not car.can_be_entered():
		return
	if car.destroyed:
		GameState.show_toast("That car is a burnt shell")
		return
	if _ride_transition != RideTransition.NONE:
		_cancel_ride_transition()
	if seated:
		stand_up()
	if melee:
		melee.cancel_action()
	if firearm:
		firearm.cancel_action()
	in_vehicle = true
	current_car = car
	if hud:
		hud.set_driving(true)
		_refresh_vehicle_condition()
	crouched = false
	_crouch_blend = 0.0
	# Entering resets the view to a road-readable pitch; the player can still
	# look around with the mouse, and the chase camera recenters after a pause.
	camera_rig.set_look_pitch(DRIVE_PITCH)
	_look_hold = 0.0
	camera_rig.set_crouch(0.0)
	_doorway_blend = 0.0
	_doorway_scan = 0.0
	camera_rig.set_doorway(0.0)
	visual.visible = false
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	Sfx.play("door", -8.0, 0.95)
	car.set_driver(true)
	if car.impact_registered.is_connected(_on_vehicle_impact):
		car.impact_registered.disconnect(_on_vehicle_impact)
	car.impact_registered.connect(_on_vehicle_impact)
	if car.engine_state_changed.is_connected(_on_vehicle_engine_state):
		car.engine_state_changed.disconnect(_on_vehicle_engine_state)
	car.engine_state_changed.connect(_on_vehicle_engine_state)
	camera_rig.set_drive_state(0.0, 0.0)
	if car is TrafficCar and car.consume_carjack_notice():
		Sfx.play("melee_grab", -5.0, 0.92)
		GameState.show_toast("Carjacked — driver pulled out")
	camera_rig.set_driving(true)
	_ride_from = global_position
	_ride_side = _side_for(car, global_position)
	_ride_car = car
	_ride_yaw_from = camera_rig.rotation.y
	_ride_yaw_to = car.rotation.y
	_ride_time = 0.0
	_ride_transition = RideTransition.ENTERING
	_ride_via = VehicleTransition.door_point(
		car.global_position,
		_vehicle_right(car),
		_ride_side,
		_door_width(car)
	)
	# A test or save can already stand exactly at the seat. Skip the glide
	# instead of playing a zero-length curve.
	if global_position.distance_squared_to(
		VehicleTransition.seat_point(car.global_position, _ride_height(car))
	) < 0.01:
		_finish_ride_transition()


func exit_vehicle() -> void:
	if _ride_transition == RideTransition.ENTERING:
		_finish_ride_transition()
	if not in_vehicle:
		return

	var car := current_car
	in_vehicle = false
	current_car = null
	velocity = Vector3.ZERO
	if is_instance_valid(car) and car.impact_registered.is_connected(_on_vehicle_impact):
		car.impact_registered.disconnect(_on_vehicle_impact)
	if is_instance_valid(car) and car.engine_state_changed.is_connected(_on_vehicle_engine_state):
		car.engine_state_changed.disconnect(_on_vehicle_engine_state)
	camera_rig.set_drive_state(0.0, 0.0)
	Sfx.play("door", -8.0, 1.05)
	if hud:
		hud.set_speed(0.0)
		hud.set_driving(false)
	if not is_instance_valid(car):
		_ride_transition = RideTransition.NONE
		_ride_car = null
		visual.visible = true
		collision_layer = 2
		collision_mask = ON_FOOT_MASK
		camera_rig.set_driving(false)
		global_position += Vector3.UP
		return

	# The chase camera stays on the door path until the body has stepped
	# clear, so it never cuts through the car shell. Collision and the body
	# itself return at once so interaction and save contracts stay immediate.
	_ride_from = global_position
	_ride_side = _side_for(car, global_position)
	_ride_via = VehicleTransition.door_point(
		car.global_position,
		_vehicle_right(car),
		_ride_side,
		_door_width(car)
	)
	_ride_exit = _find_exit_point(car, _ride_side)
	_ride_car = car
	_ride_yaw_from = camera_rig.rotation.y
	_ride_yaw_to = car.rotation.y
	_ride_time = 0.0
	_ride_transition = RideTransition.EXITING
	# Collision and the body return at once so existing interaction, traffic,
	# and save contracts stay immediate; only the camera path is animated.
	visual.visible = true
	collision_layer = 2
	collision_mask = ON_FOOT_MASK
	car.set_driver(false)
	camera_rig.set_driving(true)
	if global_position.distance_squared_to(_ride_exit) < 0.01:
		_finish_ride_transition()


## Advances the door glide. Public state readers below let the acceptance suite
## assert that the body travels instead of teleporting.
func _tick_ride_transition(delta: float) -> void:
	var car := _ride_car
	if not is_instance_valid(car):
		_cancel_ride_transition()
		return
	_ride_time += delta
	var duration := (
		VehicleTransition.ENTER_SECONDS
		if _ride_transition == RideTransition.ENTERING
		else VehicleTransition.EXIT_SECONDS
	)
	var t := clampf(_ride_time / maxf(duration, 0.01), 0.0, 1.0)
	var target := _ride_exit
	if _ride_transition == RideTransition.ENTERING:
		target = VehicleTransition.seat_point(car.global_position, _ride_height(car))
		_ride_via = VehicleTransition.door_point(
			car.global_position,
			_vehicle_right(car),
			_ride_side,
			_door_width(car)
		)
	global_position = VehicleTransition.path_point(_ride_from, _ride_via, target, t)
	camera_rig.rotation.y = lerp_angle(
		_ride_yaw_from, _ride_yaw_to, VehicleTransition.eased(t)
	)
	if t >= 1.0:
		_finish_ride_transition()


func _finish_ride_transition() -> void:
	var finished := _ride_transition
	_ride_transition = RideTransition.NONE
	_ride_car = null
	velocity = Vector3.ZERO
	if finished == RideTransition.ENTERING:
		if is_instance_valid(current_car):
			global_position = VehicleTransition.seat_point(
				current_car.global_position, _ride_height(current_car)
			)
		visual.visible = false
		collision_layer = 0
		collision_mask = 0
		camera_rig.set_driving(true)
	elif finished == RideTransition.EXITING:
		global_position = _ride_exit
		visual.visible = true
		collision_layer = 2
		collision_mask = ON_FOOT_MASK
		camera_rig.set_driving(false)


## Drops a transition without animating, used by teleports, retries, and death.
func _cancel_ride_transition() -> void:
	if _ride_transition == RideTransition.NONE:
		return
	var was_entering := _ride_transition == RideTransition.ENTERING
	_ride_transition = RideTransition.NONE
	_ride_car = null
	velocity = Vector3.ZERO
	if was_entering and in_vehicle:
		visual.visible = false
		collision_layer = 0
		collision_mask = 0
		camera_rig.set_driving(true)
	else:
		visual.visible = true
		collision_layer = 2
		collision_mask = ON_FOOT_MASK
		camera_rig.set_driving(false)


func is_vehicle_transition_active() -> bool:
	return _ride_transition != RideTransition.NONE


## 0–1 progress through the current enter or exit glide.
func vehicle_transition_progress() -> float:
	if _ride_transition == RideTransition.NONE:
		return 0.0
	var duration := (
		VehicleTransition.ENTER_SECONDS
		if _ride_transition == RideTransition.ENTERING
		else VehicleTransition.EXIT_SECONDS
	)
	return clampf(_ride_time / maxf(duration, 0.01), 0.0, 1.0)


func _vehicle_right(car: Vehicle) -> Vector3:
	var right := car.global_basis.x
	right.y = 0.0
	return right.normalized() if right.length_squared() > 0.000001 else Vector3.RIGHT


func _vehicle_forward(car: Vehicle) -> Vector3:
	var forward := car.global_basis.z
	forward.y = 0.0
	return forward.normalized() if forward.length_squared() > 0.000001 else Vector3.FORWARD


func _vehicle_layout(car: Vehicle) -> Dictionary:
	return VehicleBody.layout(VehicleClass.style_for(car.vehicle_class))


func _ride_height(car: Vehicle) -> float:
	return float(_vehicle_layout(car).get("ride_height", VehicleTransition.SEAT_HEIGHT))


func _door_width(car: Vehicle) -> float:
	return float(_vehicle_layout(car).get("door_width", VehicleTransition.HALF_WIDTH))


## Which side of the car the body is on, so the door glide uses the near door.
func _side_for(car: Vehicle, point: Vector3) -> float:
	var offset := point - car.global_position
	offset.y = 0.0
	var side := signf(offset.dot(_vehicle_right(car)))
	return side if absf(side) > 0.01 else 1.0


## Walk-out point on the nearest clear side of the car. A short downward ray
## finds the pavement, then a capsule query rejects walls, poles, and benches.
func _find_exit_point(car: Vehicle, preferred_side: float) -> Vector3:
	var right := _vehicle_right(car)
	var forward := _vehicle_forward(car)
	var space := get_world_3d().direct_space_state
	var half_width := _door_width(car)
	for direction in VehicleTransition.exit_directions(right, forward, preferred_side):
		var probe := (
			car.global_position
			+ direction * VehicleTransition.exit_offset(half_width)
		)
		var ray := PhysicsRayQueryParameters3D.create(
			probe + Vector3.UP * 1.4, probe - Vector3.UP * 2.5, 1
		)
		ray.exclude = [car.get_rid()]
		var hit := space.intersect_ray(ray)
		if hit.is_empty():
			continue
		var point: Vector3 = hit["position"] + Vector3.UP * 0.18
		if _exit_clear(space, point, car):
			return point
	# Every side is blocked (rare): fall back to the door offset so the player
	# still leaves the vehicle instead of becoming stuck.
	return (
		car.global_position
		+ right * preferred_side * -VehicleTransition.exit_offset(half_width)
		+ Vector3.UP * 0.15
	)


func _exit_clear(space: PhysicsDirectSpaceState3D, point: Vector3, car: Vehicle) -> bool:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.32
	shape.height = 1.4
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, point + Vector3.UP * 0.72)
	query.collision_mask = 1
	query.exclude = [car.get_rid()]
	return space.intersect_shape(query, 1).is_empty()


## True while the body is crossing a shop/office doorway. The camera tucks in
## slightly so the frame and lintel cannot clip through the lens.
func is_in_doorway() -> bool:
	return _detect_doorway()


func doorway_blend() -> float:
	return _doorway_blend


func _tick_doorway(delta: float) -> void:
	_door_sound_cooldown = maxf(0.0, _door_sound_cooldown - delta)
	_doorway_scan -= delta
	if _doorway_scan <= 0.0:
		_doorway_scan = 0.2
		var was_inside := _in_doorway
		_in_doorway = _detect_doorway()
		if _in_doorway and not was_inside and _door_sound_cooldown <= 0.0:
			Sfx.play("door", -16.0, 1.25)
			_door_sound_cooldown = 0.8
	var target := 1.0 if _in_doorway else 0.0
	_doorway_blend = move_toward(_doorway_blend, target, delta * 4.0)
	camera_rig.set_doorway(_doorway_blend)


func _detect_doorway() -> bool:
	if _city_cache == null or not is_instance_valid(_city_cache):
		# The city registers itself so tests that add main.tscn as a child of
		# another scene still resolve the doorway records.
		_city_cache = get_tree().get_first_node_in_group("city") as CityGenerator
		if _city_cache == null:
			_city_cache = get_tree().current_scene.get_node_or_null("City") as CityGenerator
	if _city_cache == null:
		return false
	for raw in _city_cache.enterable_buildings:
		var entry := raw as Dictionary
		var door: Vector3 = entry.get("door", Vector3.ZERO)
		var planar := door - global_position
		planar.y = 0.0
		if planar.length_squared() > 4.0:
			continue
		var offset := global_position - door
		offset.y = 0.0
		var outward: Vector3 = entry.get("outward", Vector3.FORWARD)
		var tangent: Vector3 = entry.get("tangent", Vector3.RIGHT)
		var half_width := float(entry.get("door_width", 1.8)) * 0.5
		if absf(global_position.y - door.y) > 2.2:
			continue
		if absf(offset.dot(outward)) > 0.9:
			continue
		if absf(offset.dot(tangent)) > half_width + 0.15:
			continue
		return true
	return false


## Facing used by the minimap and full map. While driving this is the car's
## heading; on foot it is the movement direction, or the camera when idle.
func get_facing_yaw() -> float:
	if in_vehicle and is_instance_valid(current_car):
		return current_car.rotation.y
	if Vector2(velocity.x, velocity.z).length_squared() > 0.25:
		return visual.rotation.y
	return camera_rig.rotation.y


## Melee damage entry point. A held block toward the attacker absorbs most of
## the hit. Returns the health actually removed so tests can verify the rule.
func take_melee_hit(damage: float, source_position: Vector3, impulse := Vector3.ZERO) -> float:
	if in_vehicle or dead:
		return 0.0
	if seated:
		stand_up()
	var blocked := melee != null and melee.try_block_hit(source_position)
	var final_damage := damage
	if blocked:
		final_damage = maxf(1.0, damage * MeleeController.BLOCK_DAMAGE_SCALE)
		Sfx.play("melee_block", -4.0, 1.02)
	else:
		_knockback_time = minf(KNOCKBACK_TIME, MELEE_HIT_STUN)
		velocity = Vector3(impulse.x, 0.0, impulse.z).limit_length(MELEE_KNOCKBACK_SPEED)
		_hit_direction = _knockback_direction(impulse, source_position)
	health = maxf(0.0, health - final_damage)
	if not blocked:
		_record_wound(final_damage, source_position, "melee")
	if hud:
		hud.set_health(health)
		hud.flash_damage()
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
	if seated:
		stand_up()
	_knockback_time = FIREARM_HIT_STUN
	velocity = Vector3(impulse.x, 0.0, impulse.z).limit_length(FIREARM_KNOCKBACK_SPEED)
	_hit_direction = _knockback_direction(impulse)
	health = maxf(0.0, health - damage)
	_record_wound(damage, global_position - impulse.normalized(), "firearm")
	Sfx.play("impact", -4.0, 0.78)
	if hud:
		hud.set_health(health)
		hud.flash_damage()
	if health <= 0.0:
		_die()
	return damage


## Direction the most recent impact pushes the body toward, for the rig's
## directional flinch. Zero means no recent directional hit.
func hit_direction() -> Vector3:
	return _hit_direction


func _knockback_direction(impulse: Vector3, source_position := Vector3.ZERO) -> Vector3:
	var planar := Vector3(impulse.x, 0.0, impulse.z)
	if planar.length_squared() < 0.000001:
		planar = global_position - source_position
		planar.y = 0.0
	if planar.length_squared() < 0.000001:
		return Vector3.ZERO
	return planar.normalized()


## Blast entry point shared by every vehicle wreck. Unlike a bullet, a blast
## reaches a player sitting inside the exploding car, so it leaves the seat
## first and then applies the hit.
func take_blast(damage: float, impulse: Vector3, source_position: Vector3) -> float:
	if dead:
		return 0.0
	if in_vehicle:
		exit_vehicle()
	if seated:
		stand_up()
	health = maxf(0.0, health - damage)
	velocity = Vector3(
		impulse.x * 0.55,
		clampf(impulse.y * 0.45 + 2.0, 1.5, 8.0),
		impulse.z * 0.55
	)
	_knockback_time = KNOCKBACK_TIME
	_hit_direction = _knockback_direction(impulse, source_position)
	_record_wound(damage, source_position, "blast")
	Sfx.play("impact", -2.0, 0.72)
	if hud:
		hud.set_health(health)
		hud.flash_damage()
	GameState.show_toast("Caught in the blast! -%d health" % int(round(damage)))
	if health <= 0.0:
		_die()
	return damage


## Called by ambient traffic on body contact. Applies knockback and damage; the
## short cooldown prevents one bumper from draining health across many frames.
func hit_by_vehicle(impulse: Vector3, damage: float) -> void:
	if in_vehicle or dead or _hit_cooldown > 0.0:
		return
	if seated:
		stand_up()
	_hit_cooldown = HIT_COOLDOWN
	_knockback_time = KNOCKBACK_TIME
	velocity = impulse
	_hit_direction = _knockback_direction(impulse)
	health = maxf(0.0, health - damage)
	_record_wound(damage, source_position_for(impulse), "blunt")
	Sfx.play("impact", -2.0, 0.9)
	if hud:
		hud.set_health(health)
	GameState.show_toast("Hit by traffic! -%d health" % int(round(damage)))
	if health <= 0.0:
		_die()


## Puts the body at a mission checkpoint and clears transient movement state.
## Used by mission retry; does not change money or mission progress.
func teleport_to(target: Vector3) -> void:
	if seated:
		stand_up()
	if in_vehicle:
		exit_vehicle()
	_cancel_ride_transition()
	if melee:
		melee.cancel_action()
	if firearm:
		firearm.cancel_action()
	global_position = target
	velocity = Vector3.ZERO
	_knockback_time = 0.0
	_hit_direction = Vector3.ZERO
	_hit_cooldown = 0.0
	if hud:
		hud.set_speed(0.0)


## Restores health after a retry and grants a brief hit grace period.
func restore_health() -> void:
	if dead:
		return
	if seated:
		stand_up()
	health = MAX_HEALTH
	bleeding = 0.0
	wounds.clear()
	bandages = MAX_BANDAGES
	crouched = false
	_crouch_blend = 0.0
	if camera_rig:
		camera_rig.set_crouch(0.0)
	_hit_cooldown = 1.0
	if melee:
		melee.reset_state()
	if firearm:
		firearm.cancel_action()
	if hud:
		hud.set_health(health)
	_refresh_condition()


## Starts the death hold. Damage sources call this once when health reaches
## zero; the `died` signal carries the failure to the mission and consequences,
## and respawn() completes the hold when the timer expires.
func _die() -> void:
	if dead:
		return
	if seated:
		stand_up()
	if in_vehicle:
		exit_vehicle()
	_cancel_ride_transition()
	dead = true
	health = 0.0
	bleeding = 0.0
	wounds.clear()
	crouched = false
	_death_time_left = DEATH_DELAY
	velocity = Vector3.ZERO
	_sprint_blend = 0.0
	camera_rig.set_sprint_blend(0.0)
	_knockback_time = 0.0
	_hit_direction = Vector3.ZERO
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
	if seated:
		stand_up()
	_cancel_ride_transition()
	dead = false
	_death_time_left = 0.0
	collision_layer = 2
	collision_mask = ON_FOOT_MASK
	global_position = RESPAWN_POSITION
	rotation.y = 0.0
	velocity = Vector3.ZERO
	health = MAX_HEALTH
	bleeding = 0.0
	wounds.clear()
	bandages = MAX_BANDAGES
	crouched = false
	_crouch_blend = 0.0
	camera_rig.set_crouch(0.0)
	_knockback_time = 0.0
	_hit_direction = Vector3.ZERO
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
	_refresh_condition()
	respawned.emit()


## Taken in by police: leave any seat, return to the safehouse sidewalk, and
## announce the arrest so missions and penalties can react. Health and
## inventory stay as they were, unlike a knockout.
func arrest() -> void:
	if dead:
		return
	if seated:
		stand_up()
	if in_vehicle:
		exit_vehicle()
	_cancel_ride_transition()
	collision_layer = 2
	collision_mask = ON_FOOT_MASK
	global_position = RESPAWN_POSITION
	rotation.y = 0.0
	velocity = Vector3.ZERO
	crouched = false
	_crouch_blend = 0.0
	camera_rig.set_crouch(0.0)
	_knockback_time = 0.0
	_hit_direction = Vector3.ZERO
	_hit_cooldown = RESPAWN_INVULNERABILITY
	camera_rig.rotation.y = PI * 0.5
	if melee:
		melee.reset_state()
	if firearm:
		firearm.cancel_action()
	if hud:
		hud.set_speed(0.0)
		hud.set_driving(false)
	_refresh_condition()
	arrested.emit()


func get_save_data() -> Dictionary:
	# A manual save during the death hold must not persist a dead body.
	var saved_position := RESPAWN_POSITION if dead else _save_position()
	var saved_health := MAX_HEALTH if dead else health
	return {
		"position": [saved_position.x, saved_position.y, saved_position.z],
		"rotation_y": rotation.y,
		"health": saved_health,
		"bleeding": 0.0 if dead else bleeding,
		"bandages": bandages,
		"wounds": wounds.duplicate(true),
		"crouched": false if dead else crouched,
		"view_mode": camera_rig.view_override() if camera_rig else -1,
		"firearm": firearm.get_save_data() if firearm else {},
	}


## Stable on-foot point for a save taken while riding or mid-door-glide.
## Persisting the seat or a mid-glide point put the loaded body inside the car,
## and the resumed glide then overwrote the restored position.
func _save_position() -> Vector3:
	if seated:
		return _seat_stand_position
	if in_vehicle and is_instance_valid(current_car):
		return _find_exit_point(current_car, _side_for(current_car, global_position))
	if _ride_transition == RideTransition.EXITING:
		return _ride_exit
	return global_position


func load_save_data(data: Dictionary) -> void:
	if in_vehicle:
		exit_vehicle()
	# Loading during a door glide must stop the glide; otherwise it keeps
	# advancing and replaces the position restored below.
	_cancel_ride_transition()
	if seated:
		# The save stores the stand point. Drop the seat pose and stale bench
		# reference before applying it, or the next stand-up teleports back.
		stand_up()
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
	bleeding = clampf(float(data.get("bleeding", 0.0)), 0.0, 1.0)
	bandages = clampi(int(data.get("bandages", MAX_BANDAGES)), 0, MAX_BANDAGES)
	wounds.clear()
	var wound_data: Variant = data.get("wounds", [])
	if typeof(wound_data) == TYPE_ARRAY:
		for entry in wound_data:
			if typeof(entry) == TYPE_DICTIONARY:
				wounds.append((entry as Dictionary).duplicate(true))
	crouched = bool(data.get("crouched", false))
	if camera_rig:
		var view_mode := int(data.get("view_mode", -1))
		if view_mode == -1 and bool(data.get("view_first", false)):
			view_mode = 1
		if view_mode >= 0 and view_mode <= 2:
			camera_rig.set_explicit_view_mode(view_mode)
		else:
			camera_rig.clear_view_override()
		camera_rig.set_crouch(1.0 if crouched else 0.0)
		if hud:
			hud.set_view_mode(camera_rig.view_mode())
	_condition_timer = 0.0
	velocity = Vector3.ZERO
	_hit_cooldown = 0.0
	_knockback_time = 0.0
	_hit_direction = Vector3.ZERO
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
	_refresh_condition()


func is_crouched() -> bool:
	return crouched


func is_seated() -> bool:
	return seated


## Sits the body on a bench transform. The root stays on the walkable surface;
## the visual drops onto the seat and the camera lowers, so standing up is a
## short blend instead of a collision teleport.
func sit_at(seat_position: Vector3, facing_yaw: float, stand_position: Vector3) -> bool:
	if dead or in_vehicle or seated:
		return false
	if melee != null:
		melee.cancel_action()
	if firearm != null:
		firearm.set_armed(false)
	seated = true
	crouched = false
	_crouch_blend = 0.0
	_seat_rest_time = 0.0
	_seat_stand_position = stand_position
	velocity = Vector3.ZERO
	global_position = seat_position
	visual.rotation.y = facing_yaw
	camera_rig.set_crouch(0.0)
	camera_rig.set_seated(1.0)
	if player_rig != null:
		player_rig.set_seated(true)
	_refresh_condition()
	return true


func stand_up() -> void:
	if not seated:
		return
	seated = false
	_seat_rest_time = 0.0
	global_position = _seat_stand_position
	velocity = Vector3.ZERO
	camera_rig.set_seated(0.0)
	if player_rig != null:
		player_rig.set_seated(false)
	_refresh_condition()


## Field quality-of-life action: one bandage stops bleeding, clears the
## recorded wounds, and returns a small amount of health. Kept off the medkit
## economy so it can never replace the safehouse or a hospital.
func use_bandage() -> bool:
	if dead or in_vehicle:
		return false
	if bleeding <= 0.01 and wounds.is_empty():
		GameState.show_toast("No wounds to bandage")
		return false
	if bandages <= 0:
		Sfx.play("error", -9.0)
		GameState.show_toast("Out of bandages")
		return false
	bandages -= 1
	bleeding = 0.0
	wounds.clear()
	health = minf(MAX_HEALTH, health + BANDAGE_HEAL)
	Sfx.play("ui_confirm", -12.0, 0.86)
	GameState.show_toast("Bandaged — bleeding stopped")
	_refresh_condition()
	if hud:
		hud.set_health(health)
	return true


func _tick_bleeding(delta: float) -> void:
	if bleeding <= 0.01 or dead or in_vehicle:
		return
	if health > BLEED_FLOOR:
		health = maxf(BLEED_FLOOR, health - BLEED_HEALTH_RATE * bleeding * delta)
		if hud:
			hud.set_health(health)


func _record_wound(damage: float, source_position: Vector3, kind: String) -> void:
	if damage <= 0.0:
		return
	var flat := Vector3(source_position.x - global_position.x, 0.0, source_position.z - global_position.z)
	if flat.length_squared() < 0.0001:
		flat = Vector3.FORWARD
	flat = flat.normalized()
	var forward := -visual.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right := visual.global_basis.x
	right.y = 0.0
	right = right.normalized()
	var front_dot := forward.dot(flat)
	var side_dot := right.dot(flat)
	var zone := "CHEST"
	if front_dot < -0.45:
		zone = "BACK"
	elif absf(side_dot) > 0.55:
		zone = "LEG" if damage >= 20.0 else "ARM"
		if side_dot > 0.0:
			zone += " R"
		else:
			zone += " L"
	var severity := clampf(damage / 35.0, 0.15, 1.0)
	wounds.append({"zone": zone, "severity": severity, "kind": kind})
	while wounds.size() > 4:
		wounds.pop_front()
	# Small hits bruise and slow the player; penetrating or heavy hits bleed.
	var bleeds := kind == "firearm" or damage >= 25.0 or (kind == "melee" and damage >= 18.0)
	if bleeds:
		bleeding = clampf(bleeding + severity * 0.5, 0.0, 1.0)
		if bleeding > 0.4:
			GameState.show_toast("Bleeding — press H to bandage")
	_refresh_condition()


func _injury_speed_scale() -> float:
	var scale := 1.0
	for wound in wounds:
		if str(wound.get("zone", "")).begins_with("LEG"):
			scale -= 0.12 * float(wound.get("severity", 0.2))
	return clampf(scale, 0.66, 1.0)


func _refresh_condition() -> void:
	if hud == null:
		return
	var parts: Array[String] = []
	if bleeding > 0.05:
		parts.append("BLEEDING")
	var leg_wounded := false
	var arm_wounded := false
	for wound in wounds:
		var zone := str(wound.get("zone", ""))
		if zone.begins_with("LEG"):
			leg_wounded = true
		elif zone.begins_with("ARM"):
			arm_wounded = true
	if leg_wounded:
		parts.append("LIMPING")
	if arm_wounded:
		parts.append("ARM WOUND")
	if seated:
		parts.append("SEATED")
	elif crouched:
		parts.append("CROUCHED")
	if parts.is_empty():
		parts.append("STEADY")
	parts.append("%d BANDAGE%s" % [bandages, "" if bandages == 1 else "S"])
	var color := Color("#8FA5A0")
	if bleeding > 0.05:
		color = Color("#E56B6F")
	hud.set_condition(" · ".join(parts), color)
	if in_vehicle and current_car != null:
		_refresh_vehicle_condition()


func _update_visual_visibility() -> void:
	if in_vehicle or visual == null:
		return
	var first_person := camera_rig.view_blend() > 0.82
	var weapon_visible := firearm != null and firearm.armed
	if weapon_visible:
		return
	visual.visible = not first_person


## Last known knock direction for impacts that carry only an impulse. The
## velocity of the hit points away from the source, so the opposite side is the
## source.
func source_position_for(impulse: Vector3) -> Vector3:
	if impulse.length_squared() < 0.0001:
		return global_position - visual.global_basis.z * -2.0
	return global_position - impulse.normalized() * 2.0
