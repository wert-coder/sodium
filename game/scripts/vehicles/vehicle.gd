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

const TOP_SPEED := 22.0
const ACCELERATION := 12.0
const BRAKE_FORCE := 25.0
const TURN_SPEED := 1.8
## Rain handling. The road stays drivable, but a wet carriageway costs
## acceleration, top speed, steering response, and braking distance. The
## factors are pure so the HUD and tests can compare them without a car.
const WET_GRIP_FLOOR := 0.72
const WET_BRAKE_FLOOR := 0.58
const WET_STEER_FLOOR := 0.72
const WET_TOP_SPEED_FLOOR := 0.90
const WEATHER_SAMPLE_INTERVAL := 0.4
## Below this closing speed a bumper touch is a nudge, not a crash. This is
## what keeps a parked or stopped car from hurting someone who walks into it.
const PEDESTRIAN_IMPACT_SPEED := 3.2
const VEHICLE_CRASH_SPEED := 5.0
## A wall or curb hit needs real closing speed. The vertical curb lip is a
## static body, so this is also what stops a car from taking damage while it
## rolls over the marked service driveway.
const WORLD_CRASH_SPEED := 5.0
const PEDESTRIAN_LAYER := 16
const PEDESTRIAN_HIT_COOLDOWN_MS := 1400
## The slice tracks body condition so the garage has something to sell. Full
## vehicle damage (smoke, engine failure, persistence) belongs to E4-8.
const MAX_CONDITION := 100.0

var driver := false
var speed := 0.0
var condition := MAX_CONDITION
## Pure drivetrain and planar chassis. They are shared by the parked sedan and
## a carjacked traffic car so both feel identical once the player is inside.
var drivetrain := Drivetrain.new()
var dynamics := VehicleDynamics.new()
var pedestrians_hit := 0
var crashes := 0
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
## Sampled from the world clock so handling follows the same rain the player
## sees on the road. Ambient traffic samples it too, but only the player car
## feeds it into the driving loop.
var road_wetness := 0.0
var _weather_clock: WorldClock = null
var _weather_timer := 0.0
var _steer_input := 0.0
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
	_pre_move_velocity = velocity
	move_and_slide()

	forward = -global_transform.basis.z
	left = -global_transform.basis.x
	dynamics.sync_from_velocity(velocity.dot(forward), velocity.dot(left))
	speed = dynamics.forward_speed
	_after_move(delta)
	Sfx.update_engine(clampf(drivetrain.rpm / Drivetrain.REDLINE_RPM, 0.0, 1.0))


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
		apply_crash_damage(impact_speed)
		var point := collision.get_position()
		_spawn_crash_fx(point, maxf(absf(speed), VEHICLE_CRASH_SPEED))
		Sfx.play("impact", -2.0, 0.82)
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
		apply_crash_damage(closing)
		var point := collision.get_position()
		_spawn_crash_fx(point, closing)
		Sfx.play("impact", -2.0, 0.82)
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
func apply_crash_damage(impact_speed: float) -> float:
	var damage := clampf(impact_speed * 1.2, 4.0, 28.0)
	condition = maxf(0.0, condition - damage)
	return damage


func needs_repair() -> bool:
	return condition < MAX_CONDITION - 0.5


func repair_vehicle() -> void:
	condition = MAX_CONDITION


func condition_ratio() -> float:
	return condition / MAX_CONDITION


func _exit_tree() -> void:
	if driver:
		Sfx.stop_engine()
