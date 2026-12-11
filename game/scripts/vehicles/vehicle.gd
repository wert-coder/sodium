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
const VEHICLE_CRASH_SPEED := 5.0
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
## The slice tracks body condition so the garage has something to sell. Full
## vehicle damage (smoke, engine failure, persistence) belongs to E4-8.
const MAX_CONDITION := 100.0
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

var driver := false
var speed := 0.0
var condition := MAX_CONDITION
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


static func grip_for(wetness: float) -> float:
	return lerpf(1.0, WET_GRIP_FLOOR, clampf(wetness, 0.0, 1.0))


static func brake_for(wetness: float) -> float:
	return lerpf(BRAKE_FORCE, BRAKE_FORCE * WET_BRAKE_FLOOR, clampf(wetness, 0.0, 1.0))


static func steer_for(wetness: float) -> float:
	return lerpf(TURN_SPEED, TURN_SPEED * WET_STEER_FLOOR, clampf(wetness, 0.0, 1.0))


static func top_speed_for(wetness: float) -> float:
	return lerpf(TOP_SPEED, TOP_SPEED * WET_TOP_SPEED_FLOOR, clampf(wetness, 0.0, 1.0))


## Called by the player controller after it has moved the camera into the car.
## Traffic overrides this to leave the AI graph and eject its driver.
func set_driver(value: bool) -> void:
	if driver == value:
		return
	driver = value
	if driver:
		drivetrain.reset(speed)
		dynamics.reset(speed)
		Sfx.start_engine()
	else:
		Sfx.stop_engine()
		speed = 0.0
		velocity = Vector3.ZERO
		_steer_input = 0.0
		skid_intensity = 0.0
		drivetrain.reset()
		dynamics.reset()


func _physics_process(delta: float) -> void:
	_tick_weather(delta)
	if not driver:
		return
	_drive(delta)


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
	var throttle := Input.get_action_strength("accelerate")
	var brake := Input.get_action_strength("brake_reverse")
	var steer := Input.get_action_strength("move_left") - Input.get_action_strength("move_right")
	var handbrake := Input.is_action_pressed("handbrake")
	var wet := road_wetness
	dynamics.step(
		delta,
		drivetrain,
		throttle,
		brake,
		steer,
		handbrake,
		wet,
		top_speed_for(wet)
	)

	# Rotate first, then express the body-frame velocity in the new heading.
	# Rotating after the move would leave the world velocity pointing along the
	# old heading and read back as artificial sideways slip every frame.
	rotation.y += dynamics.yaw_rate * delta
	var forward := -global_transform.basis.z
	var left := -global_transform.basis.x
	var planar := forward * dynamics.forward_speed + left * dynamics.lateral_speed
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
	_update_vehicle_audio(throttle, handbrake, top_speed_for(wet))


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
		clampf(drivetrain.rpm / Drivetrain.REDLINE_RPM, 0.0, 1.0), throttle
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
	# then reports a near-zero speed on the impact frame. Gate the collision
	# checks on the velocity the car carried into the move, or a wall hit would
	# silently skip damage in the same frame that stopped the car.
	var impact_speed := maxf(absf(speed), _pre_move_velocity.length())
	if impact_speed < PEDESTRIAN_IMPACT_SPEED:
		return
	_check_pedestrian_impact()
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
func _check_pedestrian_impact() -> void:
	var forward := -global_transform.basis.z * signf(speed)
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
		var impact_speed := absf(speed)
		var damage := clampf(impact_speed * 1.9, 8.0, 42.0)
		var impulse := forward.normalized() * (3.5 + impact_speed * 0.55)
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


## Player-driven collisions with another car are visual and audible events;
## the simulation itself stays arcade-simple and keeps both bodies on the road.
func _check_vehicle_crash() -> void:
	if _crash_cooldown > 0.0:
		return
	for index in get_slide_collision_count():
		var collision := get_slide_collision(index)
		var other := collision.get_collider() as Vehicle
		if other == null or other == self:
			continue
		if not driver and not other.driver:
			continue
		var own_speed := maxf(absf(speed), _pre_move_velocity.length())
		if own_speed < VEHICLE_CRASH_SPEED and absf(other.speed) < VEHICLE_CRASH_SPEED:
			continue
		_crash_cooldown = 0.7
		crashes += 1
		var impact_speed := maxf(own_speed, absf(other.speed))
		if absf(speed) > absf(other.speed):
			other.speed = minf(other.speed, 3.0)
		speed = minf(speed, 3.5)
		var point := collision.get_position()
		apply_impact_damage(impact_speed, to_local(point))
		_spawn_crash_fx(point, maxf(absf(speed), VEHICLE_CRASH_SPEED))
		Sfx.play_crash(impact_speed, road_wetness)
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
## chunk of condition, but the car still drives until E4-8 adds breakdowns.
## The default front zone keeps older callers and fixtures working while the
## live crash checks pass the real impact point through [method apply_impact_damage].
func apply_crash_damage(impact_speed: float, zone := "front") -> float:
	var damage := VehicleDamage.damage_for(impact_speed)
	condition = maxf(0.0, condition - damage)
	if zone_damage.has(zone):
		zone_damage[zone] = VehicleDamage.accumulate(float(zone_damage[zone]), damage)
	return damage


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
	_on_repair_damage()


func condition_ratio() -> float:
	return condition / MAX_CONDITION


func _exit_tree() -> void:
	if driver:
		Sfx.stop_engine()
