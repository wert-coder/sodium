class_name VehicleImpact
extends RefCounted
## Pure two-car collision math.
##
## Ambient traffic already avoids most contacts, but a player ram, a shoved
## parked car, or a missed sensor can still put two bodies together. This helper
## turns the closing speed into damage strength, a separation impulse, a short
## loss of control, and a yaw kick for off-centre hits. Keeping the numbers here
## lets the acceptance suite compare them without a physics scene.

const MIN_CLOSING_SPEED := 5.0
const MAX_CLOSING_SPEED := 32.0
## Below this a hit shoves and damages but does not spin the car out.
const SPIN_MIN_SPEED := 10.0
const MAX_PUSH_SPEED := 7.0
const MAX_SPIN_RATE := 2.2
const PUSH_DRAG := 9.0
const SPIN_DECAY := 3.4
const MIN_STUN := 0.30
const MAX_STUN := 1.05


## How fast the two bodies are closing along the contact normal. `normal`
## points from the other car toward this one, so a body moving into the contact
## has a negative relative velocity along it.
static func closing_speed(
	velocity_self: Vector3,
	velocity_other: Vector3,
	normal: Vector3
) -> float:
	return maxf(0.0, -(velocity_self - velocity_other).dot(normal))


## A bumper tap is not a crash. The same 5 m/s gate the player-car path uses
## keeps stop-and-go traffic from accumulating phantom damage.
static func is_crash(closing: float) -> bool:
	return closing >= MIN_CLOSING_SPEED


## Damage is scored from the closing speed, not either car's absolute speed,
## so two cars travelling together at 20 m/s only hurt each other if they
## actually converge.
static func damage_speed(closing: float) -> float:
	return clampf(closing, 0.0, MAX_CLOSING_SPEED)


## Separation impulse in metres per second. It starts just above walking pace
## and caps well below a full-speed shunt so a crash reads as a shove rather
## than a teleport.
static func push_speed(closing: float) -> float:
	return clampf(0.8 + closing * 0.26, 0.0, MAX_PUSH_SPEED)


## How long the car coasts without AI steering or full player control. A hard
## hit holds the slide for about a second.
static func stun_seconds(closing: float) -> float:
	return clampf(0.20 + closing * 0.035, MIN_STUN, MAX_STUN)


## Yaw kick from the contact lever. A square hit through the centre produces
## no torque; a corner hit spins the nose away from the impact. The result is
## capped so a 30 m/s shunt is dramatic but still recoverable.
static func spin_rate(closing: float, lever: Vector3, push_dir: Vector3) -> float:
	if closing < SPIN_MIN_SPEED:
		return 0.0
	var torque := Vector3.UP.dot(lever.cross(push_dir))
	var scale := clampf(
		(closing - SPIN_MIN_SPEED) / (MAX_CLOSING_SPEED - SPIN_MIN_SPEED),
		0.0,
		1.0
	)
	return clampf(torque * (0.9 + scale * 1.6), -MAX_SPIN_RATE, MAX_SPIN_RATE)


## Forward speed kept after the hit. Heavier contacts scrub more speed.
static func speed_retention(closing: float) -> float:
	var severity := clampf(
		(closing - MIN_CLOSING_SPEED) / (MAX_CLOSING_SPEED - MIN_CLOSING_SPEED),
		0.0,
		1.0
	)
	return lerpf(0.72, 0.30, severity)
