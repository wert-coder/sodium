class_name Vehicle
extends CharacterBody3D
## Shared driving for parked cars and stolen traffic.
##
## Subclasses own their visuals, collision layers, and AI. The base class owns
## the player-driven loop: a raycast-style chassis with a pure [Drivetrain] and
## [VehicleDynamics] model, plus gravity, collision response, crash checks, and
## engine audio. A vehicle only reads input while `driver` is true, so ambient
## traffic can share the same body without accidentally responding to the
## player, and the AI keeps its cheap lane-following motion.

const TOP_SPEED := 28.0
const ACCELERATION := 12.0
const BRAKE_FORCE := 25.0
const TURN_SPEED := 1.8
## Rain handling. The road stays drivable, but a wet carriageway costs
## acceleration, top speed, steering response, and braking distance. The
## factors are pure so the HUD and tests can compare them without a car.
const WET_GRIP_FLOOR := 0.78
const WET_BRAKE_FLOOR := 0.62
const WET_STEER_FLOOR := 0.78
const WET_TOP_SPEED_FLOOR := 0.92
const WEATHER_SAMPLE_INTERVAL := 0.4
## Below this closing speed a bumper touch is a nudge, not a crash. This is
## what keeps a parked or stopped car from hurting someone who walks into it.
const PEDESTRIAN_IMPACT_SPEED := 3.2
## One car-to-car contact is resolved once by the first body to see it. Both
## cars receive the shared cooldown so the other body's post-move check cannot
## apply the same hit twice.
const CAR_CRASH_COOLDOWN := 0.7
## A wall or curb hit needs real closing speed. The vertical curb lip is a
## static body, so this is also what stops a car from taking damage while it
## rolls over the marked service driveway.
const WORLD_CRASH_SPEED := 7.5
## CharacterBody3D will not climb a step on its own. A car bumps up a 12 cm
## city curb at any real speed, so the controller tests a body-height lift
## before the move and takes a small speed cut for the bump.
const STEP_HEIGHT := 0.20
const STEP_MIN_SPEED := 1.5
const STEP_COOLDOWN := 0.22
const STEP_SPEED_LOSS := 0.86
## Civilians are layer 16; police officers are layer 128. Both use the same
## knockdown contract, so a bumper probe must see both or an officer reads as
## un-hittable by traffic.
const PEDESTRIAN_LAYER := 16 | 128
const PEDESTRIAN_HIT_COOLDOWN_MS := 1400
## The slice tracks body condition so the garage has something to sell. E4-8
## adds progressive engine wear, bonnet smoke, stall/restart, and saved panel
## damage on top of the same condition resource.
const MAX_CONDITION := 100.0
## Small-arms and melee damage are scaled so a civilian car takes about as many
## hits as a cruiser: seven body shots or a long fist fight.
const FIREARM_DAMAGE_SCALE := 0.55
const MELEE_DAMAGE_SCALE := 0.30
## Shared blast used by every wreck. The radius covers the adjacent lane; the
## falloff keeps a bystander at the edge hurt but not instantly killed.
const BLAST_RADIUS := 8.5
const BLAST_DAMAGE_CENTER := 95.0
const BLAST_DAMAGE_EDGE := 18.0
const BLAST_IMPULSE_CENTER := 14.0
const BLAST_IMPULSE_EDGE := 5.0
const WRECK_FIRE_SECONDS := 14.0
const WRECK_SMOKE_SECONDS := 32.0
const WRECK_FX_LIMIT := 8
## Skid feedback starts when the rear axle actually slides, not merely when the
## tyres carry a cornering slip angle. The handbrake and a hard launch add a
## deliberate chirp on top of the slip-driven level.
const SKID_LATERAL_START := 0.9
const SKID_LATERAL_FULL := 4.5
const SKID_SLIP_START := 0.16
const SKID_SLIP_FULL := 0.50
const SKID_HANDBRAKE_LEVEL := 0.58
const SKID_LAUNCH_LEVEL := 0.22

## Emitted after a directional impact applies condition damage. The player
## controller listens for this to kick the chase camera; tests use it to prove
## the correct body zone was hit.
signal impact_registered(strength: float, zone: String)
## Emitted once when the body becomes a persistent wreck.
signal wrecked
## Emitted when a damaged engine cuts out and when it restarts. The player
## controller refreshes the HUD and shows the once-per-stall notice.
signal engine_state_changed(stalled: bool)

var driver := false
var speed := 0.0
## Handling and economy family. Subclasses and spawners set this before the
## body enters the tree; an unknown id falls back to the sedan so older saves
## and test fixtures keep working.
var vehicle_class := VehicleClass.DEFAULT_ID
var condition := MAX_CONDITION
## A destroyed body is a persistent burnt shell: it leaves traffic and police
## groups, stops simulating, stays solid, and never blinks out on a timer.
var destroyed := false
## Per-panel damage in 0..100. Kept separate from condition so a front-end
## wreck can dim the headlights and a rear hit can crumple the boot without
## averaging the two together.
var zone_damage := {"front": 0.0, "rear": 0.0, "left": 0.0, "right": 0.0}
## Pure drivetrain and planar chassis. They are shared by the parked sedan and
## a carjacked traffic car so both feel identical once the player is inside.
var drivetrain := Drivetrain.new()
var dynamics := VehicleDynamics.new()
var pedestrians_hit := 0
var crashes := 0
## 0–1 tyre-slip feedback used by the audio loops and the skid FX.
var skid_intensity := 0.0
## E4-8 engine state. A stalled engine cuts drive but leaves steering, brakes,
## and a coasting body; it restarts itself after a short crank so a bad crash
## never strands the player without a recovery route.
var engine_stalled := false
var stall_cooldown := 0.0
var restart_time_left := 0.0
## E4-9 crash reaction. A car-to-car hit adds a short coast, a separation
## velocity, and a yaw kick; all three decay so control returns without input.
var crash_stun := 0.0
var crash_push := Vector3.ZERO
var crash_yaw_rate := 0.0
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
## Sampled from the world clock so handling follows the same rain the player
## sees on the road. Ambient traffic samples it too, but only the player car
## feeds it into the driving loop.
var road_wetness := 0.0
var _weather_clock: WorldClock = null
var _weather_timer := 0.0
var _steer_input := 0.0
var _step_cooldown := 0.0
var _pedestrian_hits: Dictionary = {}
var _crash_cooldown := 0.0
var _pre_move_velocity := Vector3.ZERO
var _ped_shape: BoxShape3D = null
var _ped_query: PhysicsShapeQueryParameters3D = null
var _damage_performance := {}
var _damage_performance_dirty := true
var _performance_condition := -1.0
var _engine_smoke: EngineSmoke = null
static var _wreck_material: StandardMaterial3D = null


static func grip_for(wetness: float) -> float:
	return lerpf(1.0, WET_GRIP_FLOOR, clampf(wetness, 0.0, 1.0))


static func brake_for(wetness: float) -> float:
	return lerpf(BRAKE_FORCE, BRAKE_FORCE * WET_BRAKE_FLOOR, clampf(wetness, 0.0, 1.0))


static func steer_for(wetness: float) -> float:
	return lerpf(TURN_SPEED, TURN_SPEED * WET_STEER_FLOOR, clampf(wetness, 0.0, 1.0))


static func top_speed_for(wetness: float) -> float:
	return lerpf(TOP_SPEED, TOP_SPEED * WET_TOP_SPEED_FLOOR, clampf(wetness, 0.0, 1.0))


## Resolves the class table once per call. The dictionary is tiny and the
## driving loop already allocates its damage-performance cache, so this stays
## out of the per-frame cost without a second cached copy to invalidate.
func class_spec() -> Dictionary:
	return VehicleClass.spec(vehicle_class)


## Dry/wet ceiling for this class. The sedan returns exactly [method
## top_speed_for], so existing handling tests and the HUD keep their numbers.
func effective_top_speed(wetness: float) -> float:
	var spec := class_spec()
	return (
		top_speed_for(wetness)
		* float(spec.get("top_speed", TOP_SPEED))
		/ TOP_SPEED
	)


## Paint and glass names are shared by the imported sedan and the procedural
## kits. The class is normalised here so a save that predates classes loads as
## a sedan instead of failing validation.
func set_vehicle_class(id: String) -> void:
	vehicle_class = VehicleClass.resolve(id)
	_mark_damage_dirty()


func vehicle_name() -> String:
	return VehicleClass.name_for(vehicle_class)


func vehicle_category() -> String:
	return VehicleClass.category_for(vehicle_class)


func is_two_wheeler() -> bool:
	return VehicleClass.is_two_wheeler(vehicle_class)


## Whether the player can take the wheel. Scripted event cars override this:
## their physics step ignores the player and would carry a passenger away.
func can_be_entered() -> bool:
	return not destroyed


## Called by the player controller after it has moved the camera into the car.
## Traffic overrides this to leave the AI graph and eject its driver.
func set_driver(value: bool) -> void:
	if value and destroyed:
		return
	if driver == value:
		return
	driver = value
	if driver:
		_mark_damage_dirty()
		drivetrain.reset(speed)
		dynamics.reset(speed)
		Sfx.start_engine()
		if engine_stalled:
			Sfx.set_engine_running(false)
		Radio.enter_vehicle()
	else:
		Sfx.stop_engine()
		_stop_engine_smoke()
		Radio.exit_vehicle()
		halt()


## Cached damage performance for the current condition and panel damage. The
## dictionary is rebuilt only when damage or repair changes the car, so the
## driving loop never allocates per frame.
func damage_performance() -> Dictionary:
	if _damage_performance_dirty or not is_equal_approx(_performance_condition, condition):
		_damage_performance = VehicleDamage.performance_for(condition, zone_damage)
		_performance_condition = condition
		_damage_performance_dirty = false
	return _damage_performance


func engine_smoke_level() -> float:
	return VehicleDamage.smoke_level(condition)


func engine_smoke_node() -> EngineSmoke:
	return _engine_smoke


## Cuts the engine after a hard hit at low condition. Drive drops to zero but
## the car keeps steering and braking and restarts itself after a short crank.
func stall_engine() -> void:
	if destroyed or engine_stalled:
		return
	engine_stalled = true
	restart_time_left = VehicleDamage.STALL_RESTART_SECONDS
	stall_cooldown = VehicleDamage.STALL_COOLDOWN
	Sfx.set_engine_running(false)
	Sfx.play("engine_stall", -5.0, 0.96)
	_ensure_engine_smoke()
	if _engine_smoke != null:
		_engine_smoke.burst(24.0)
	engine_state_changed.emit(true)


func restart_engine() -> void:
	if not engine_stalled:
		return
	engine_stalled = false
	restart_time_left = 0.0
	if driver:
		Sfx.set_engine_running(true)
		Sfx.play("engine_restart", -9.0, 1.0)
	engine_state_changed.emit(false)


## Shared post-damage hook. Any source (crash, bullet, fist, blast) updates the
## cached performance, starts bonnet smoke, and can stall a low-condition car.
func _register_damage(damage: float) -> void:
	_mark_damage_dirty()
	if (
		not destroyed
		and damage >= VehicleDamage.SMOKE_BURST_DAMAGE
		and condition < 70.0
	):
		_ensure_engine_smoke()
		if _engine_smoke != null:
			_engine_smoke.burst(damage)
	if (
		driver
		and not destroyed
		and VehicleDamage.should_stall(condition, damage, stall_cooldown)
	):
		stall_engine()
	_update_engine_smoke()


func _tick_damage(delta: float) -> void:
	stall_cooldown = maxf(0.0, stall_cooldown - delta)
	if engine_stalled:
		restart_time_left = maxf(0.0, restart_time_left - delta)
		if restart_time_left <= 0.0:
			restart_engine()
	_update_engine_smoke()


func _mark_damage_dirty() -> void:
	_damage_performance_dirty = true


func _ensure_engine_smoke() -> void:
	if _engine_smoke != null and is_instance_valid(_engine_smoke):
		return
	_engine_smoke = EngineSmoke.new()
	_engine_smoke.name = "EngineSmoke"
	_engine_smoke.position = Vector3(0.0, 1.22, -1.45)
	add_child(_engine_smoke)


func _update_engine_smoke() -> void:
	var level := VehicleDamage.smoke_level(condition)
	if level > 0.0 and driver:
		_ensure_engine_smoke()
	if _engine_smoke != null and is_instance_valid(_engine_smoke):
		_engine_smoke.set_level(level, driver)


func _stop_engine_smoke() -> void:
	if _engine_smoke != null and is_instance_valid(_engine_smoke):
		_engine_smoke.clear()


## Stops the chassis in place and clears the motion model. Zeroing only
## [member speed] is not enough: the drivetrain keeps its own forward speed and
## writes it back on the next drive frame, so a car meant to be parked has to
## reset here.
func halt() -> void:
	speed = 0.0
	velocity = Vector3.ZERO
	_steer_input = 0.0
	skid_intensity = 0.0
	drivetrain.reset()
	dynamics.reset()
	reset_crash_motion()


func _physics_process(delta: float) -> void:
	_tick_weather(delta)
	if destroyed:
		return
	if driver:
		_drive(delta)
	else:
		_coast_crash(delta)


## Binds once to the city clock, then refreshes slowly. Weather changes are
## signalled immediately, so a test or save load never drives one frame on the
## previous road state.
func _tick_weather(delta: float) -> void:
	_weather_timer -= delta
	if _weather_clock == null or not is_instance_valid(_weather_clock):
		_weather_clock = get_tree().get_first_node_in_group("world_clock") as WorldClock
		if _weather_clock == null:
			return
		if not _weather_clock.weather_changed.is_connected(_on_weather_changed):
			_weather_clock.weather_changed.connect(_on_weather_changed)
		road_wetness = _weather_clock.wetness
		_weather_timer = WEATHER_SAMPLE_INTERVAL
		return
	if _weather_timer > 0.0:
		return
	_weather_timer = WEATHER_SAMPLE_INTERVAL
	road_wetness = _weather_clock.wetness


func _on_weather_changed(_state: String) -> void:
	if _weather_clock != null and is_instance_valid(_weather_clock):
		road_wetness = _weather_clock.wetness


func is_wet_handling() -> bool:
	return road_wetness > 0.45


## Player-driven chassis. The pure model supplies forward/lateral speed and
## yaw rate; this loop turns them into a collision-checked velocity so walls,
## curbs, and other cars can slide the body without the simulation skating
## through geometry. The collision-corrected velocity is fed back into the
## model the same frame.
func _drive(delta: float) -> void:
	_tick_damage(delta)
	_tick_crash_motion(delta)
	var performance := damage_performance()
	var spec := class_spec()
	var throttle := Input.get_action_strength("accelerate")
	var brake := Input.get_action_strength("brake_reverse")
	var steer := Input.get_action_strength("move_left") - Input.get_action_strength("move_right")
	var handbrake := Input.is_action_pressed("handbrake")
	var wet := road_wetness
	# A hard shunt briefly lifts the driver off the throttle. Steering stays
	# live so the player can catch the spin instead of riding it into a wall.
	if engine_stalled or crash_stun > 0.0:
		throttle = 0.0
	steer = clampf(steer + float(performance["steer_pull"]), -1.0, 1.0)
	var top_speed := effective_top_speed(wet) * float(performance["top_speed"])
	dynamics.step(
		delta,
		drivetrain,
		throttle,
		brake,
		steer,
		handbrake,
		wet,
		top_speed,
		float(performance["power"]) * float(spec.get("power", 1.0)),
		float(performance["brakes"]) * float(spec.get("brakes", 1.0)),
		float(spec.get("grip", 1.0)),
		float(spec.get("steer", 1.0))
	)

	# Rotate first, then express the body-frame velocity in the new heading.
	# Rotating after the move would leave the world velocity pointing along the
	# old heading and read back as artificial sideways slip every frame.
	rotation.y += (dynamics.yaw_rate + crash_yaw_rate) * delta
	var forward := -global_transform.basis.z
	var left := -global_transform.basis.x
	var planar := forward * dynamics.forward_speed + left * dynamics.lateral_speed + crash_push
	velocity.x = planar.x
	velocity.z = planar.z
	velocity.y -= gravity * delta
	_step_cooldown = maxf(0.0, _step_cooldown - delta)
	_try_step_up(delta)
	_pre_move_velocity = velocity
	move_and_slide()

	forward = -global_transform.basis.z
	left = -global_transform.basis.x
	dynamics.sync_from_velocity(velocity.dot(forward), velocity.dot(left))
	speed = dynamics.forward_speed
	_after_move(delta)
	_update_vehicle_audio(throttle, handbrake, top_speed)


## True while a car-to-car hit still owns part of the motion. Parked cars use
## this to fall back into their normal sleeping state once the shove decays.
func is_crashing() -> bool:
	return (
		crash_stun > 0.0
		or absf(crash_yaw_rate) > 0.01
		or crash_push.length_squared() > 0.01
	)


func reset_crash_motion() -> void:
	crash_stun = 0.0
	crash_push = Vector3.ZERO
	crash_yaw_rate = 0.0
	_crash_cooldown = 0.0


func _tick_crash_motion(delta: float) -> void:
	crash_stun = maxf(0.0, crash_stun - delta)
	crash_yaw_rate = move_toward(crash_yaw_rate, 0.0, VehicleImpact.SPIN_DECAY * delta)
	crash_push = crash_push.move_toward(Vector3.ZERO, VehicleImpact.PUSH_DRAG * delta)


## A hit car without a current driver still needs a few frames of motion so a
## parked car can be shunted and a spun traffic car can coast to a stop. The
## forward speed bleeds off quickly; the lateral push and yaw carry the slide.
func _coast_crash(delta: float) -> void:
	if destroyed or not is_crashing():
		return
	_tick_crash_motion(delta)
	rotation.y += crash_yaw_rate * delta
	speed = move_toward(speed, 0.0, 6.0 * delta)
	var forward := -global_transform.basis.z
	var planar := forward * speed + crash_push
	velocity.x = planar.x
	velocity.z = planar.z
	velocity.y -= gravity * delta
	_pre_move_velocity = velocity
	move_and_slide()
	_after_move(delta)


## Applies the shared side of a car-to-car hit. The caller has already matched
## the pair, so this sets the cooldown, damages the panel at `point`, and adds
## an impulse away from the other body. `push_dir` points away from the other
## car in world space.
func receive_car_crash(closing: float, point: Vector3, push_dir: Vector3) -> void:
	if destroyed or closing <= 0.0:
		return
	_crash_cooldown = CAR_CRASH_COOLDOWN
	crashes += 1
	var damage_speed := VehicleImpact.damage_speed(closing)
	apply_impact_damage(damage_speed, to_local(point))
	if destroyed:
		return
	var push := Vector3(push_dir.x, 0.0, push_dir.z)
	if push.length_squared() < 0.001:
		push = -global_transform.basis.z
	push = push.normalized()
	var lever := point - global_position
	lever.y = 0.0
	crash_stun = maxf(crash_stun, VehicleImpact.stun_seconds(closing))
	crash_push = (crash_push + push * VehicleImpact.push_speed(closing)).limit_length(
		VehicleImpact.MAX_PUSH_SPEED
	)
	crash_yaw_rate = clampf(
		crash_yaw_rate + VehicleImpact.spin_rate(closing, lever, push),
		-VehicleImpact.MAX_SPIN_RATE,
		VehicleImpact.MAX_SPIN_RATE
	)
	speed *= VehicleImpact.speed_retention(closing)
	dynamics.forward_speed = speed


## CharacterBody3D cannot climb a ledge on its own, so a curb currently acts as
## a wall. If the planned move is blocked but the same move clears after a
## 20 cm body lift, raise the chassis and take a small speed cut. Building
## walls and props are taller than the lift, so they still stop the car.
func _try_step_up(delta: float) -> void:
	if _step_cooldown > 0.0 or not is_on_floor():
		return
	if absf(dynamics.forward_speed) < STEP_MIN_SPEED:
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
	_step_cooldown = STEP_COOLDOWN
	dynamics.forward_speed *= STEP_SPEED_LOSS
	dynamics.lateral_speed *= STEP_SPEED_LOSS
	velocity.x *= STEP_SPEED_LOSS
	velocity.z *= STEP_SPEED_LOSS


## Engine, rolling-tyre, and skid beds share the driven-car lifecycle. The
## roll bed follows road speed and rain; the skid bed follows the rear axle's
## real slip so a gentle corner stays quiet while a handbrake slide screams.
func _update_vehicle_audio(throttle: float, handbrake: bool, top_speed: float) -> void:
	skid_intensity = _skid_level(throttle, handbrake)
	Sfx.update_engine(
		clampf(drivetrain.rpm / Drivetrain.REDLINE_RPM, 0.0, 1.0),
		throttle,
		1.0 - condition_ratio()
	)
	Sfx.update_tyres(
		clampf(absf(speed) / maxf(top_speed, 1.0), 0.0, 1.0),
		skid_intensity,
		road_wetness
	)


func _skid_level(throttle: float, handbrake: bool) -> float:
	var lateral := clampf(
		(absf(dynamics.lateral_speed) - SKID_LATERAL_START)
		/ (SKID_LATERAL_FULL - SKID_LATERAL_START),
		0.0,
		1.0
	)
	var slip := clampf(
		(absf(dynamics.slip_rear) - SKID_SLIP_START)
		/ (SKID_SLIP_FULL - SKID_SLIP_START),
		0.0,
		1.0
	)
	var level := maxf(lateral, slip)
	if handbrake and absf(speed) > 2.0:
		level = maxf(level, SKID_HANDBRAKE_LEVEL)
	if throttle > 0.7 and absf(speed) < 3.5:
		level = maxf(level, SKID_LAUNCH_LEVEL)
	return level


## Shared post-move checks for every vehicle: pedestrian impacts, crash
## feedback, and a small cooldown so one bumper cannot drain a walker.
func _after_move(delta: float) -> void:
	_crash_cooldown = maxf(0.0, _crash_cooldown - delta)
	_prune_pedestrian_hits()
	# move_and_slide clips the velocity into the obstacle, and the chassis sync
	# then reports a near-zero speed on the impact frame. Use the planar
	# velocity the car carried into the move for both the gate and the hit:
	# reading clipped `speed` after the move under-damaged a fast bumper and
	# made signf(0) point the probe at the car's own origin.
	var impact_velocity := Vector3(_pre_move_velocity.x, 0.0, _pre_move_velocity.z)
	var impact_speed := impact_velocity.length()
	if impact_speed < absf(speed):
		impact_velocity = -global_transform.basis.z * speed
		impact_speed = absf(speed)
	if impact_speed < PEDESTRIAN_IMPACT_SPEED:
		return
	_check_pedestrian_impact(impact_speed, impact_velocity)
	_check_vehicle_crash()
	_check_world_crash()


func _prune_pedestrian_hits() -> void:
	if _pedestrian_hits.is_empty():
		return
	var now := Time.get_ticks_msec()
	for id in _pedestrian_hits.keys():
		if now >= int(_pedestrian_hits[id]):
			_pedestrian_hits.erase(id)


## A short body-sized probe at the front bumper. Pedestrians are deliberately
## not in the car's collision mask (they should never stop a vehicle), so this
## is what turns a fast bumper into a knockdown.
func _check_pedestrian_impact(impact_speed: float, travel: Vector3) -> void:
	var forward := travel.normalized()
	var center := global_position + forward * 2.35 + Vector3.UP * 0.8
	if _ped_query == null:
		_ped_shape = BoxShape3D.new()
		_ped_shape.size = Vector3(2.0, 1.5, 2.2)
		_ped_query = PhysicsShapeQueryParameters3D.new()
		_ped_query.shape = _ped_shape
		_ped_query.collision_mask = PEDESTRIAN_LAYER
		_ped_query.exclude = [get_rid()]
	_ped_query.transform = Transform3D(Basis(Vector3.UP, rotation.y), center)
	var hits := get_world_3d().direct_space_state.intersect_shape(_ped_query, 8)
	var now := Time.get_ticks_msec()
	for hit in hits:
		var pedestrian := hit.get("collider") as Node3D
		if pedestrian == null or not pedestrian.has_method("take_vehicle_hit"):
			continue
		if _pedestrian_hits.get(pedestrian.get_instance_id(), 0) > now:
			continue
		var to_ped := pedestrian.global_position - global_position
		to_ped.y = 0.0
		if to_ped.dot(forward) < 0.8:
			continue
		_pedestrian_hits[pedestrian.get_instance_id()] = now + PEDESTRIAN_HIT_COOLDOWN_MS
		var damage := clampf(impact_speed * 1.9, 8.0, 42.0)
		var impulse := forward * (3.5 + impact_speed * 0.55)
		impulse.y = 0.0
		if bool(pedestrian.call("take_vehicle_hit", damage, impulse, pedestrian.global_position)):
			pedestrians_hit += 1
			speed = move_toward(speed, 0.0, 9.0)
			_spawn_crash_fx(pedestrian.global_position, impact_speed)
			Sfx.play("impact", -3.0, 0.9)
			Sfx.play("tyre_screech", -13.0, 0.92)
			# Camera feedback only; a body strike does not crumple the car.
			impact_registered.emit(impact_speed, "front")
			break


## Two-car collisions are resolved once by the first body to reach this check.
## Both bodies take panel damage, receive opposite separation impulses, and can
## spin out; the shared cooldown on both cars stops the other body's post-move
## check from applying the same contact twice. Player-involved hits use the
## non-positional crash voice, while ambient shunts are positional so a crash
## across the district does not sound like it happened at the player's door.
func _check_vehicle_crash() -> void:
	if _crash_cooldown > 0.0:
		return
	for index in get_slide_collision_count():
		var collision := get_slide_collision(index)
		var other := collision.get_collider() as Vehicle
		if other == null or other == self or other.destroyed:
			continue
		if other._crash_cooldown > 0.0:
			continue
		var normal := collision.get_normal()
		normal.y = 0.0
		if normal.length_squared() < 0.001:
			continue
		normal = normal.normalized()
		var closing := VehicleImpact.closing_speed(
			_pre_move_velocity, other._pre_move_velocity, normal
		)
		if not VehicleImpact.is_crash(closing):
			continue
		var point := collision.get_position()
		var player_involved := driver or other.driver
		receive_car_crash(closing, point, normal)
		other.receive_car_crash(closing, point, -normal)
		_spawn_crash_fx(point, closing)
		if player_involved:
			Sfx.play_crash(closing, road_wetness)
		else:
			Sfx.play_crash_at(closing, road_wetness, point)
		break


## Walls, buildings, and unreached curbs are static bodies, not Vehicles. A
## driven car that hits one at speed loses condition and sparks just like a
## car-to-car crash. Floor contacts and shallow ramp normals are ignored so
## ordinary driving and the service driveway never tick damage.
func _check_world_crash() -> void:
	if _crash_cooldown > 0.0:
		return
	for index in get_slide_collision_count():
		var collision := get_slide_collision(index)
		var other := collision.get_collider()
		# Only world geometry damages the car. Hitting the player or a
		# pedestrian is handled elsewhere and should not count as a wall crash.
		if not (other is StaticBody3D):
			continue
		var normal := collision.get_normal()
		if normal.y > 0.55:
			continue
		var closing := -normal.dot(_pre_move_velocity)
		if closing < WORLD_CRASH_SPEED:
			continue
		_crash_cooldown = 0.7
		crashes += 1
		var point := collision.get_position()
		apply_impact_damage(closing, to_local(point))
		_spawn_crash_fx(point, closing)
		Sfx.play_crash(closing, road_wetness)
		break


## Small, short-lived spark burst. It is intentionally cheaper than the firearm
## impact FX because city traffic can generate several of these in a minute.
func _spawn_crash_fx(point: Vector3, strength: float) -> void:
	var root: Node = get_parent()
	if root == null:
		return
	for index in 3:
		var spark := MeshInstance3D.new()
		spark.name = "CrashSpark"
		spark.add_to_group("vehicle_fx")
		var mesh := SphereMesh.new()
		mesh.radius = 0.045
		mesh.height = 0.09
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(1.0, 0.68, 0.28, 1.0)
		material.emission_enabled = true
		material.emission = Color(1.0, 0.48, 0.12, 1.0)
		material.emission_energy_multiplier = 3.0
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mesh.material = material
		spark.mesh = mesh
		root.add_child(spark)
		spark.global_position = point
		var scatter := Vector3(
			randf_range(-0.5, 0.5),
			randf_range(0.15, 0.55),
			randf_range(-0.5, 0.5)
		) * clampf(strength / 10.0, 0.6, 1.6)
		var tween := spark.create_tween()
		tween.set_parallel(true)
		tween.tween_property(spark, "global_position", point + scatter, 0.2 + index * 0.02)
		tween.tween_property(spark, "scale", Vector3.ONE * 0.05, 0.22 + index * 0.02)
		tween.chain().tween_callback(spark.queue_free)


## Collision damage is deliberately forgiving: a hard hit costs a visible
## chunk of condition and feeds the shared wear model, but the car keeps
## driving until the condition reaches zero or a low-condition hit stalls it.
## The default front zone keeps older callers and fixtures working while the
## live crash checks pass the real impact point through [method apply_impact_damage].
func apply_crash_damage(impact_speed: float, zone := "front") -> float:
	var before := condition
	var damage := (
		VehicleDamage.damage_for(impact_speed)
		* float(class_spec().get("damage_taken", 1.0))
	)
	condition = maxf(0.0, condition - damage)
	if zone_damage.has(zone):
		zone_damage[zone] = VehicleDamage.accumulate(float(zone_damage[zone]), damage)
	_register_damage(damage)
	_check_wreck(before)
	return damage


## Direct condition damage used by bullets, fists, and blasts. The impact point
## picks the damaged panel so a shot through the boot still dims the rear lamps.
func apply_hit_damage(damage: float, local_point: Vector3) -> float:
	if destroyed or damage <= 0.0:
		return 0.0
	var before := condition
	damage *= float(class_spec().get("damage_taken", 1.0))
	var zone := VehicleDamage.zone_for(local_point)
	condition = maxf(0.0, condition - damage)
	if zone_damage.has(zone):
		zone_damage[zone] = VehicleDamage.accumulate(float(zone_damage[zone]), damage)
	_on_impact_damage(zone, damage, local_point)
	_register_damage(damage)
	_check_wreck(before)
	return damage


## Every vehicle takes small-arms fire. Seven body shots wreck a civilian car,
## matching the cruiser contract that already existed.
func take_firearm_hit(damage: float, _impulse: Vector3, hit_point: Vector3) -> bool:
	if destroyed:
		return false
	_spawn_damage_sparks(hit_point)
	apply_hit_damage(damage * FIREARM_DAMAGE_SCALE, to_local(hit_point))
	return true


func take_melee_hit(damage: float, _impulse: Vector3, hit_point: Vector3) -> bool:
	if destroyed:
		return false
	_spawn_damage_sparks(hit_point)
	apply_hit_damage(damage * MELEE_DAMAGE_SCALE, to_local(hit_point))
	return true


## Blast damage from another wreck. Kept separate from crash damage so the
## falloff can pass a real damage figure instead of pretending a speed.
func take_blast(
	damage: float,
	impulse: Vector3,
	source_position: Vector3
) -> void:
	if destroyed or damage <= 0.0:
		return
	apply_hit_damage(damage, to_local(source_position))
	if not destroyed:
		velocity += impulse * 0.35
		speed = maxf(0.0, speed - damage * 0.25)


func _check_wreck(before: float) -> void:
	if before > 0.0 and condition <= 0.0 and not destroyed:
		explode()


## Turns the vehicle into a persistent burnt shell. Callers can reach this via
## crash damage, gunfire, melee, or another vehicle's blast.
func explode() -> void:
	if destroyed:
		return
	destroyed = true
	if driver:
		set_driver(false)
	engine_stalled = false
	restart_time_left = 0.0
	speed = 0.0
	velocity = Vector3.ZERO
	drivetrain.reset()
	dynamics.reset()
	skid_intensity = 0.0
	reset_crash_motion()
	remove_from_group("cars")
	remove_from_group("traffic")
	remove_from_group("police_cruisers")
	set_physics_process(false)
	collision_layer = 4
	collision_mask = 0
	_apply_wreck_visual()
	_spawn_explosion_fx()
	_apply_explosion_damage()
	_on_wrecked()
	Sfx.play_at(
		"explosion", global_position + Vector3.UP, -1.5, 1.0, 120.0, 30.0
	)
	wrecked.emit()


## Visual hook for subclasses that need to stop lamps, sirens, or skid FX. The
## shared bonnet smoke and any pending restart die with the engine.
func _on_wrecked() -> void:
	engine_stalled = false
	restart_time_left = 0.0
	_stop_engine_smoke()


func _apply_wreck_visual() -> void:
	var overlay := _wreck_overlay()
	for node in find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh != null and mesh.material_overlay == null:
			mesh.material_overlay = overlay
	for node in find_children("*", "Light3D", true, false):
		var light := node as Light3D
		if light != null:
			light.visible = false


static func _wreck_overlay() -> StandardMaterial3D:
	if _wreck_material == null:
		_wreck_material = StandardMaterial3D.new()
		_wreck_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_wreck_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_wreck_material.albedo_color = Color(0.055, 0.045, 0.04, 0.78)
	return _wreck_material


func _spawn_damage_sparks(point: Vector3) -> void:
	var burst := CPUParticles3D.new()
	burst.one_shot = true
	burst.amount = 10
	burst.lifetime = 0.35
	burst.explosiveness = 1.0
	burst.direction = Vector3.UP
	burst.spread = 70.0
	burst.initial_velocity_min = 2.5
	burst.initial_velocity_max = 6.0
	burst.gravity = Vector3(0.0, -9.8, 0.0)
	var spark := SphereMesh.new()
	spark.radius = 0.025
	spark.height = 0.05
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("#FFC46B")
	material.emission_enabled = true
	material.emission = Color("#FF9A3C")
	material.emission_energy_multiplier = 5.0
	spark.material = material
	burst.mesh = spark
	_add_fx(burst)
	burst.global_position = point
	var tree := get_tree()
	if tree != null:
		tree.create_timer(0.7).timeout.connect(burst.queue_free)


func _apply_explosion_damage() -> void:
	var world := get_world_3d()
	if world == null:
		return
	var shape := SphereShape3D.new()
	shape.radius = BLAST_RADIUS
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP)
	query.collision_mask = 1 | 2 | 4 | 8 | 16 | 128
	query.collide_with_areas = false
	query.exclude = [get_rid()]
	var seen: Dictionary = {}
	for hit in world.direct_space_state.intersect_shape(query, 48):
		var body := hit.get("collider") as Node3D
		if body == null or seen.has(body.get_instance_id()) or body == self:
			continue
		seen[body.get_instance_id()] = true
		var offset := body.global_position - global_position
		offset.y = 0.0
		var distance := offset.length()
		if distance > BLAST_RADIUS + 1.5:
			continue
		if distance < 0.01:
			offset = Vector3.FORWARD
			distance = 0.01
		var falloff := clampf(
			1.0 - (distance - 1.0) / maxf(BLAST_RADIUS - 1.0, 1.0),
			0.0,
			1.0
		)
		var damage := lerpf(BLAST_DAMAGE_EDGE, BLAST_DAMAGE_CENTER, falloff)
		var impulse := (
			offset.normalized()
			* lerpf(BLAST_IMPULSE_EDGE, BLAST_IMPULSE_CENTER, falloff)
		)
		if body.has_method("take_blast"):
			body.call("take_blast", damage, impulse, global_position)
		elif body.has_method("take_vehicle_hit"):
			body.call(
				"take_vehicle_hit",
				damage * 0.8,
				impulse,
				body.global_position + Vector3.UP
			)
		elif body.has_method("take_firearm_hit"):
			body.call(
				"take_firearm_hit", damage, impulse, body.global_position + Vector3.UP
			)
	# A driver is moved to layer 0 while seated, so the shape query cannot see
	# them. Reach through the player's current-car reference and apply the
	# centre blast explicitly.
	var driver_player := get_tree().get_first_node_in_group("player")
	if (
		driver_player != null
		and driver_player.get("current_car") == self
		and driver_player.has_method("take_blast")
	):
		driver_player.call(
			"take_blast",
			BLAST_DAMAGE_CENTER,
			Vector3.UP * BLAST_IMPULSE_CENTER,
			global_position
		)
	_shake_player_camera()


func _shake_player_camera() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	var distance := player.global_position.distance_to(global_position)
	if distance > 35.0:
		return
	var camera_rig := player.get("camera_rig") as Node
	if camera_rig != null and camera_rig.has_method("add_impact_shake"):
		camera_rig.call("add_impact_shake", 34.0 * (1.0 - distance / 35.0) + 8.0)


func _spawn_explosion_fx() -> void:
	var host := _fx_host()
	if host == null:
		return
	var fireball_material := StandardMaterial3D.new()
	fireball_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fireball_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fireball_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fireball_material.albedo_color = Color(1.0, 0.66, 0.20, 0.78)
	fireball_material.emission_enabled = true
	fireball_material.emission = Color("#FF8A2A")
	fireball_material.emission_energy_multiplier = 5.0

	# Hot core, then a wider fireball shell. Two unequal spheres read as a
	# rolling explosion instead of one bubble that only changes scale.
	for index in 2:
		var flash := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.75 + index * 0.5
		sphere.height = sphere.radius * 2.0
		sphere.material = fireball_material
		flash.mesh = sphere
		host.add_child(flash)
		flash.global_position = global_position + Vector3.UP * (0.8 + index * 0.18)
		var tween := flash.create_tween()
		tween.set_parallel(true)
		tween.tween_property(
			flash,
			"scale",
			Vector3.ONE * (5.0 if index == 0 else 7.0),
			0.38 + index * 0.12
		)
		tween.tween_property(
			flash, "rotation", Vector3(0.0, 2.4 * (index + 1), 0.0), 0.5
		)
		tween.chain().tween_callback(flash.queue_free)

	var shock := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.86
	ring.outer_radius = 1.0
	ring.rings = 24
	ring.ring_segments = 12
	var ring_material := StandardMaterial3D.new()
	ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ring_material.albedo_color = Color(1.0, 0.72, 0.34, 0.7)
	ring_material.emission_enabled = true
	ring_material.emission = Color("#FFB35C")
	ring_material.emission_energy_multiplier = 3.0
	ring.material = ring_material
	shock.mesh = ring
	host.add_child(shock)
	shock.global_position = global_position + Vector3.UP * 0.16
	var shock_tween := shock.create_tween()
	shock_tween.set_parallel(true)
	shock_tween.tween_property(shock, "scale", Vector3(8.5, 1.0, 8.5), 0.44)
	shock_tween.tween_property(ring_material, "albedo_color:a", 0.0, 0.5)
	shock_tween.chain().tween_callback(shock.queue_free)

	var light := OmniLight3D.new()
	light.light_color = Color("#FF9A3C")
	light.light_energy = 12.0
	light.omni_range = 26.0
	light.shadow_enabled = false
	host.add_child(light)
	light.global_position = global_position + Vector3.UP * 1.2
	var light_tween := light.create_tween()
	light_tween.tween_property(light, "light_energy", 0.0, 0.7)
	light_tween.tween_callback(light.queue_free)

	_spawn_particle_burst(
		host,
		global_position + Vector3.UP * 0.7,
		56,
		1.15,
		Vector2(4.0, 14.0),
		Color("#FFB057"),
		Color("#FF6A1E"),
		0.09,
		65.0
	)
	_spawn_particle_burst(
		host,
		global_position + Vector3.UP * 0.5,
		30,
		1.5,
		Vector2(5.0, 13.0),
		Color("#8C7A68"),
		Color("#3A3632"),
		0.11,
		55.0
	)
	_start_wreck_fire(host)


func _spawn_particle_burst(
	host: Node3D,
	at: Vector3,
	amount: int,
	lifetime: float,
	velocity: Vector2,
	albedo: Color,
	emission: Color,
	radius: float,
	spread: float
) -> void:
	var burst := CPUParticles3D.new()
	burst.one_shot = true
	burst.amount = amount
	burst.lifetime = lifetime
	burst.explosiveness = 0.94
	burst.direction = Vector3.UP
	burst.spread = spread
	burst.initial_velocity_min = velocity.x
	burst.initial_velocity_max = velocity.y
	burst.gravity = Vector3(0.0, -7.5, 0.0)
	var chunk := SphereMesh.new()
	chunk.radius = radius
	chunk.height = radius * 2.0
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = albedo
	material.emission_enabled = true
	material.emission = emission
	material.emission_energy_multiplier = 4.0
	chunk.material = material
	burst.mesh = chunk
	host.add_child(burst)
	burst.global_position = at
	var tree := get_tree()
	if tree != null:
		tree.create_timer(lifetime + 0.8).timeout.connect(burst.queue_free)


func _start_wreck_fire(host: Node3D) -> void:
	if get_tree().get_nodes_in_group("wreck_fx").size() >= WRECK_FX_LIMIT:
		return
	var fire := CPUParticles3D.new()
	fire.amount = 18
	fire.lifetime = 0.75
	fire.direction = Vector3.UP
	fire.spread = 28.0
	fire.initial_velocity_min = 0.6
	fire.initial_velocity_max = 2.4
	fire.gravity = Vector3(0.0, 1.2, 0.0)
	fire.scale_amount_min = 0.5
	fire.scale_amount_max = 1.4
	fire.add_to_group("wreck_fx")
	var flame := SphereMesh.new()
	flame.radius = 0.16
	flame.height = 0.42
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(1.0, 0.52, 0.12, 0.75)
	material.emission_enabled = true
	material.emission = Color("#FF6A1E")
	material.emission_energy_multiplier = 4.0
	flame.material = material
	fire.mesh = flame
	host.add_child(fire)
	fire.global_position = global_position + Vector3.UP * 0.7
	var smoke := CPUParticles3D.new()
	smoke.amount = 14
	smoke.lifetime = 3.6
	smoke.direction = Vector3.UP
	smoke.spread = 18.0
	smoke.initial_velocity_min = 0.8
	smoke.initial_velocity_max = 2.2
	smoke.gravity = Vector3(0.0, 0.5, 0.0)
	smoke.scale_amount_min = 1.0
	smoke.scale_amount_max = 2.6
	smoke.add_to_group("wreck_fx")
	var puff := SphereMesh.new()
	puff.radius = 0.55
	puff.height = 1.1
	var smoke_material := StandardMaterial3D.new()
	smoke_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smoke_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_material.albedo_color = Color(0.09, 0.09, 0.10, 0.38)
	puff.material = smoke_material
	smoke.mesh = puff
	host.add_child(smoke)
	smoke.global_position = global_position + Vector3.UP * 1.3
	var tree := get_tree()
	if tree != null:
		tree.create_timer(WRECK_FIRE_SECONDS).timeout.connect(
			func() -> void:
				if is_instance_valid(fire):
					fire.emitting = false
					tree.create_timer(1.2).timeout.connect(fire.queue_free)
		)
		tree.create_timer(WRECK_SMOKE_SECONDS).timeout.connect(
			func() -> void:
				if is_instance_valid(smoke):
					smoke.emitting = false
					tree.create_timer(4.0).timeout.connect(smoke.queue_free)
		)


func _fx_host() -> Node3D:
	var host := get_parent()
	if host == null and get_tree() != null:
		host = get_tree().current_scene
	return host


func _add_fx(node: Node3D) -> void:
	var host := _fx_host()
	if host != null:
		host.add_child(node)


## Classifies the impact in the car's local frame, records the damage on that
## panel, and notifies subclasses so the visual layer can crumple the correct
## side. Returns the condition damage applied.
func apply_impact_damage(impact_speed: float, local_point: Vector3) -> float:
	var zone := VehicleDamage.zone_for(local_point)
	var damage := apply_crash_damage(impact_speed, zone)
	impact_registered.emit(impact_speed, zone)
	_on_impact_damage(zone, damage, local_point)
	return damage


## Visual hook. The base vehicle has no body mesh; [Car] overrides it.
func _on_impact_damage(_zone: String, _damage: float, _local_point: Vector3) -> void:
	pass


## Visual hook for a full garage repair.
func _on_repair_damage() -> void:
	pass


## Visual hook for a loaded condition and panel set. [Car] rebuilds dents and
## lamp wear from it; the base vehicle only needs the state.
func _on_damage_restored() -> void:
	pass


func zone_damage_for(zone: String) -> float:
	return float(zone_damage.get(zone, 0.0))


func zone_damage_ratio(zone: String) -> float:
	return VehicleDamage.severity(zone_damage_for(zone))


func directional_damage() -> Dictionary:
	return zone_damage.duplicate()


func worst_damage_zone() -> String:
	var worst := "front"
	for zone in VehicleDamage.ZONES:
		if zone_damage_for(zone) > zone_damage_for(worst):
			worst = zone
	return worst


func needs_repair() -> bool:
	return condition < MAX_CONDITION - 0.5


func repair_vehicle() -> void:
	condition = MAX_CONDITION
	for zone in zone_damage.keys():
		zone_damage[zone] = 0.0
	engine_stalled = false
	restart_time_left = 0.0
	stall_cooldown = 0.0
	reset_crash_motion()
	_mark_damage_dirty()
	if driver:
		Sfx.set_engine_running(true)
	_stop_engine_smoke()
	_on_repair_damage()


## Restores a saved condition and directional damage before the car is driven.
## Visual subclasses rebuild their panels through `_on_damage_restored`.
func restore_damage_state(saved_condition: float, saved_zones: Dictionary) -> void:
	condition = clampf(saved_condition, 0.0, MAX_CONDITION)
	for zone in zone_damage.keys():
		zone_damage[zone] = clampf(
			float(saved_zones.get(zone, 0.0)),
			0.0,
			VehicleDamage.MAX_ZONE_DAMAGE
		)
	engine_stalled = false
	restart_time_left = 0.0
	stall_cooldown = 0.0
	reset_crash_motion()
	_mark_damage_dirty()
	_on_damage_restored()


func condition_ratio() -> float:
	return condition / MAX_CONDITION


func _exit_tree() -> void:
	if driver:
		Sfx.stop_engine()
		Radio.exit_vehicle()
