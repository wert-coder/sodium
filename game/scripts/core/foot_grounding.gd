class_name FootGrounding
extends RefCounted
## Shared foot-contact maths for the player, police, and crowd.
##
## The imported walker's clip has two deterministic stance windows. Keeping the
## phase maths here lets the player's two-bone IK, the procedural officers, and
## the acceptance suite agree on when a foot is planted. Everything is static
## and allocation-free so the crowd can call the cheap helpers without a physics
## query or a node.

## Ankle joint height above the contact plane at rest.
const ANKLE_HEIGHT := 0.078
## Toe joint height above the sole at rest.
const TOE_HEIGHT := 0.021
## Largest upward visual correction from a delayed curb step. The walkers track
## their slab height at 1.2 m/s, so this covers the gap without ever lowering a
## body through the pavement.
const MAX_LIFT := 0.20
## The walk clip is authored at 1.0333 s. The left foot is planted from the
## forward contact until 0.60 of the cycle; the right foot takes over at 0.50,
## leaving a short double-support overlap.
const LEFT_STANCE_END := 0.60
const RIGHT_STANCE_START := 0.50
const STANCE_BLEND := 0.08
## Slopes steeper than this are walls, not walkable ground.
const MAX_GROUND_ANGLE := 0.62
const MIN_NORMAL_Y := 0.35


static func smoothstep(edge0: float, edge1: float, value: float) -> float:
	if is_equal_approx(edge0, edge1):
		return 0.0 if value < edge0 else 1.0
	var t := clampf((value - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## How strongly a foot should be pinned this frame. One means a full plant,
## zero lets the swing animation own the foot. `phase` is the walk clip's
## normalised playhead; `left` selects the foot.
static func stance_weight(phase: float, left: bool) -> float:
	var p := fposmod(phase, 1.0)
	if left:
		return 1.0 - smoothstep(
			LEFT_STANCE_END - STANCE_BLEND * 0.5,
			LEFT_STANCE_END + STANCE_BLEND * 0.5,
			p
		)
	return smoothstep(
		RIGHT_STANCE_START - STANCE_BLEND * 0.5,
		RIGHT_STANCE_START + STANCE_BLEND * 0.5,
		p
	)


## Upward-only correction for a body whose root has not finished tracking a
## raised slab. Never pulls the body down, so a trailing foot on a lower curb
## can hang naturally instead of being driven through the slab.
static func ground_lift(current_y: float, ground_y: float, limit := MAX_LIFT) -> float:
	return clampf(ground_y - current_y, 0.0, limit)


## Minimal rotation that tips the body's up axis onto the ground normal,
## clamped so a steep face cannot fold the character over. The result is meant
## for a local-space tilt pivot.
static func slope_quaternion(normal: Vector3, max_angle := MAX_GROUND_ANGLE) -> Quaternion:
	var n := normal
	if n.length_squared() < 0.000001 or n.y < MIN_NORMAL_Y:
		return Quaternion.IDENTITY
	n = n.normalized()
	var q := Quaternion(Vector3.UP, n)
	var angle := q.get_angle()
	if angle > max_angle:
		var axis := q.get_axis()
		if axis.length_squared() < 0.000001:
			return Quaternion.IDENTITY
		q = Quaternion(axis, max_angle)
	return q


## Projects a direction onto the plane described by `normal`, preserving its
## facing. Used to lay the foot sole along a slope instead of through it.
static func project_on_plane(direction: Vector3, normal: Vector3) -> Vector3:
	var n := normal.normalized()
	var projected := direction - n * direction.dot(n)
	if projected.length_squared() < 0.000001:
		return direction
	return projected.normalized()


## Clamps a target ankle position to the reachable sphere of the leg.
static func clamp_reach(
	hip: Vector3,
	ankle: Vector3,
	thigh_length: float,
	calf_length: float
) -> Vector3:
	var span := ankle - hip
	var distance := span.length()
	var minimum := absf(thigh_length - calf_length) + 0.001
	var maximum := thigh_length + calf_length - 0.001
	if distance < 0.000001:
		return hip + Vector3.DOWN * minimum
	if distance >= minimum and distance <= maximum:
		return ankle
	return hip + span.normalized() * clampf(distance, minimum, maximum)


## Analytic two-bone knee. The pole is the current animated knee offset, so the
## solved leg keeps bending the way the clip intended instead of popping
## through the character's forward axis.
static func solve_knee(
	hip: Vector3,
	ankle: Vector3,
	pole: Vector3,
	thigh_length: float,
	calf_length: float
) -> Vector3:
	var span := ankle - hip
	var distance := clampf(
		span.length(),
		absf(thigh_length - calf_length) + 0.001,
		thigh_length + calf_length - 0.001
	)
	var direction := span.normalized()
	if direction.length_squared() < 0.000001:
		direction = Vector3.DOWN
	var along := (
		thigh_length * thigh_length
		- calf_length * calf_length
		+ distance * distance
	) / (2.0 * distance)
	var height := sqrt(maxf(thigh_length * thigh_length - along * along, 0.0))
	var pole_direction := pole - direction * pole.dot(direction)
	if pole_direction.length_squared() < 0.000001:
		pole_direction = direction.cross(Vector3.RIGHT)
		if pole_direction.length_squared() < 0.000001:
			pole_direction = direction.cross(Vector3.FORWARD)
	pole_direction = pole_direction.normalized()
	return hip + direction * along + pole_direction * height


## Safe quaternion from one direction to another; opposite vectors get a
## deterministic perpendicular axis instead of a NaN.
static func aim_quaternion(from: Vector3, to: Vector3) -> Quaternion:
	if from.length_squared() < 0.000001 or to.length_squared() < 0.000001:
		return Quaternion.IDENTITY
	var a := from.normalized()
	var b := to.normalized()
	if a.dot(b) < -0.99999:
		var axis := a.cross(Vector3.UP)
		if axis.length_squared() < 0.000001:
			axis = a.cross(Vector3.RIGHT)
		return Quaternion(axis.normalized(), PI)
	return Quaternion(a, b)
