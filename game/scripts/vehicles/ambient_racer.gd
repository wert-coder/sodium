class_name AmbientRacer
extends Car
## Scripted car motion for ambient street events.
##
## The street race and the roadside breakdown both need a car that pulls away
## and drives down a straight lane without a player at the wheel. The player
## chassis reads the input singleton, so this subclass replaces the drive step
## with a speed controller that eases the nose back toward the lane whenever a
## scrape nudges it offline, watches the lane ahead for queued traffic, and
## stops when it reaches the end of its run.
##
## It keeps the normal body and collision shape so it still reads as a driven
## car and blocks traffic, and it reuses the cosmetic wheel rig. It never takes
## part in the crash-damage model and never starts the shared engine loop; an
## event car is a scripted prop with a driver's silhouette.

## How far ahead a stopped or slow car is noticed. A 24 m/s racer needs about
## 26 m to stop under full braking, so the probe starts looking beyond that.
const PROBE_LENGTH := 30.0
const PROBE_HEIGHT := 0.7
const RACE_ACCELERATION := 7.5
const RACE_BRAKE := 11.0
const LANE_CORRECTION := 2.4
const ARRIVE_RADIUS := 3.5

var cruise_speed := 21.0
var route_end := Vector3.ZERO
var launched := false

var _probe: RayCast3D = null
var _distance := 0.0


func _ready() -> void:
	super._ready()
	# Pose as a driven car for the visual layer only: the detail model, wheel
	# rig, and suspension travel all come from the normal player-car setup,
	# but the shared engine loop is never started.
	_ensure_detail_model()
	_setup_detail_rig()
	_set_detail_visible(true)
	_build_probe()


func _physics_process(delta: float) -> void:
	if destroyed:
		speed = 0.0
		velocity = Vector3.ZERO
		return
	if not launched:
		velocity = Vector3.ZERO
		return
	if route_end != Vector3.ZERO and global_position.distance_to(route_end) <= ARRIVE_RADIUS:
		speed = 0.0
		velocity = Vector3.ZERO
		return
	var target := cruise_speed
	if _probe != null and _probe.is_colliding():
		target = 0.0
	var rate := RACE_BRAKE if target < speed else RACE_ACCELERATION
	speed = move_toward(speed, target, rate * delta)
	var to_end := route_end - global_position
	to_end.y = 0.0
	if to_end.length_squared() > 0.01:
		rotation.y = lerp_angle(
			rotation.y,
			atan2(-to_end.x, -to_end.z),
			clampf(LANE_CORRECTION * delta, 0.0, 1.0)
		)
	var forward := -global_transform.basis.z
	velocity.x = forward.x * speed
	velocity.z = forward.z * speed
	velocity.y -= gravity * delta
	move_and_slide()
	_distance += maxf(speed, 0.0) * delta
	_update_wheels(delta)


## Starts the run. The caller sets the heading before calling, so the car
## holds its lane for the whole leg instead of steering.
func launch(speed_value: float, end_position: Vector3) -> void:
	cruise_speed = maxf(speed_value, 1.0)
	route_end = end_position
	launched = true


## A scripted car has no player drive step. Taking one over would leave the
## player watching the script carry them down the lane, so the interaction
## prompt and the controller both skip these cars.
func can_be_entered() -> bool:
	return false


func is_finished() -> bool:
	if destroyed:
		return true
	if not launched:
		return false
	if route_end != Vector3.ZERO and global_position.distance_to(route_end) <= ARRIVE_RADIUS:
		return true
	return speed <= 0.05 and _distance > 2.0 and _probe != null and _probe.is_colliding()


## Metres covered since launch. Used by the acceptance suite to prove the car
## actually drove instead of being teleported between two poses.
func distance_travelled() -> float:
	return _distance


func _build_probe() -> void:
	_probe = RayCast3D.new()
	_probe.name = "LaneProbe"
	_probe.position = Vector3(0.0, PROBE_HEIGHT, -2.9)
	_probe.target_position = Vector3(0.0, 0.0, -PROBE_LENGTH)
	# Cars only: kerbs, bollards, and the player's on-foot body must not stop a
	# scripted car, but parked and ambient traffic should.
	_probe.collision_mask = 4 | 8
	_probe.add_exception(self)
	_probe.enabled = true
	add_child(_probe)
