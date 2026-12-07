class_name FallReaction
extends RefCounted
## Authored knockdown and recovery shared by the player-facing characters.
##
## A reaction stores the horizontal direction the body is driven toward, the
## local rotation axis that tips its up vector onto that direction, and a small
## lift that keeps the lying body out of the pavement. The fall, ground hold,
## and rise are all eased, so a hit never snaps a walker from upright to flat.

enum Phase { UPRIGHT, FALLING, GROUNDED, RECOVERING }

## Fast enough to read as a hit, slow enough that the body does not teleport.
const FALL_SECONDS := 0.30
const RISE_SECONDS := 0.32
## Just short of horizontal, so a shoulder or hip still reads as contact.
const MAX_ANGLE := 1.47
## The pivot sits at the feet; this lift keeps the torso from sinking into the
## pavement once the body is horizontal.
const GROUND_LIFT := 0.16

var phase := Phase.UPRIGHT
var angle := 0.0
var lift := 0.0
var axis := Vector3.RIGHT
var direction := Vector3.FORWARD

var _elapsed := 0.0
var _rise_from := 0.0
var _fall_from := 0.0
var _lift_from := 0.0


## Start a fall toward `local_direction` in the owner's local space. A zero
## direction falls forward. Re-beginning while down restarts from the current
## angle, so a second hit never pops the body upright before it falls again.
func begin(local_direction: Vector3) -> void:
	var planar := Vector3(local_direction.x, 0.0, local_direction.z)
	if planar.length_squared() < 0.000001:
		planar = Vector3.FORWARD
	planar = planar.normalized()
	direction = planar
	axis = Vector3.UP.cross(planar).normalized()
	phase = Phase.FALLING
	_fall_from = angle
	_lift_from = lift
	_elapsed = 0.0
	_rise_from = 0.0


## Begin the stand-up half. Safe to call while already recovering; the body
## keeps whichever angle it has reached instead of snapping upright.
func recover() -> void:
	if phase == Phase.UPRIGHT or phase == Phase.RECOVERING:
		return
	phase = Phase.RECOVERING
	_elapsed = 0.0
	_rise_from = angle


## Drop the reaction without animating. Used by teleports, revives, and tests.
func reset() -> void:
	phase = Phase.UPRIGHT
	angle = 0.0
	lift = 0.0
	direction = Vector3.FORWARD
	axis = Vector3.RIGHT
	_elapsed = 0.0
	_rise_from = 0.0
	_fall_from = 0.0
	_lift_from = 0.0


func tick(delta: float) -> void:
	match phase:
		Phase.FALLING:
			_elapsed += maxf(delta, 0.0)
			var t := clampf(_elapsed / FALL_SECONDS, 0.0, 1.0)
			# Ease-out: the first part of the fall covers most of the angle,
			# then the body settles onto the ground instead of slamming flat.
			var eased := 1.0 - pow(1.0 - t, 3.0)
			angle = lerpf(_fall_from, MAX_ANGLE, eased)
			lift = lerpf(_lift_from, GROUND_LIFT, smoothstep(0.35, 1.0, t))
			if t >= 1.0:
				phase = Phase.GROUNDED
				_elapsed = 0.0
		Phase.GROUNDED:
			angle = MAX_ANGLE
			lift = GROUND_LIFT
		Phase.RECOVERING:
			_elapsed += maxf(delta, 0.0)
			var t := clampf(_elapsed / RISE_SECONDS, 0.0, 1.0)
			var eased := smoothstep(0.0, 1.0, t)
			angle = _rise_from * (1.0 - eased)
			lift = GROUND_LIFT * (1.0 - eased)
			if t >= 1.0:
				reset()


func quaternion() -> Quaternion:
	if angle <= 0.0001:
		return Quaternion.IDENTITY
	return Quaternion(axis, angle)


func is_upright() -> bool:
	return phase == Phase.UPRIGHT


func is_recovering() -> bool:
	return phase == Phase.RECOVERING


## Pure body tilt away from an impact. The owner passes a local planar
## direction; the returned quaternion tips the up axis toward it. Used for
## short flinches as well as full falls.
static func tilt_quaternion(local_direction: Vector3, tilt: float) -> Quaternion:
	var planar := Vector3(local_direction.x, 0.0, local_direction.z)
	if planar.length_squared() < 0.000001 or absf(tilt) < 0.0001:
		return Quaternion.IDENTITY
	planar = planar.normalized()
	return Quaternion(Vector3.UP.cross(planar).normalized(), tilt)
