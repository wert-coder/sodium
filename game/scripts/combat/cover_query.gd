class_name CoverQuery
extends RefCounted
## Finds points around an actor that break an attacker's line of sight (E3-4).
##
## The query is geometry-agnostic: it samples rings around the actor, rejects
## points without floor or body clearance, then traces from the threat's eye to
## crouch and standing heights. A point that blocks the crouch ray but clears
## the standing ray is low cover; a point that blocks both is high cover.
##
## Threat positions are eye positions. Callers should add their own eye height
## (for the player, roughly 1.4 m) before calling.

class CoverPoint:
	var position := Vector3.ZERO
	## True when the point blocks both crouch and standing sight lines.
	var high := false
	var score := 0.0
	var distance := 0.0
	var threat_distance := 0.0
	var normal := Vector3.UP

const LOW_HEIGHT := 0.85
const HIGH_HEIGHT := 1.65
const THREAT_TOO_CLOSE := 2.5
const COVER_MASK := 1 | 4 | 8
const FLOOR_MASK := 1
const BODY_CLEARANCE := 0.38
const RING_RADII: Array[float] = [2.0, 3.5]
const RING_STEPS := 16
const MIN_SEPARATION := 1.0
const MAX_RESULTS := 6


## Returns the best cover points around `origin`, highest score first.
## `threat` is the threat's eye position, not its feet.
static func find_points(
	space: PhysicsDirectSpaceState3D,
	origin: Vector3,
	threat: Vector3,
	max_results := MAX_RESULTS
) -> Array[CoverPoint]:
	var found: Array[CoverPoint] = []
	if space == null or max_results <= 0:
		return found
	if origin.distance_to(threat) < THREAT_TOO_CLOSE:
		return found

	for radius in RING_RADII:
		for step in RING_STEPS:
			var angle := TAU * float(step) / float(RING_STEPS)
			var candidate := origin + Vector3(sin(angle), 0.0, cos(angle)) * radius
			var point := _evaluate(space, origin, threat, candidate)
			if point != null:
				found.append(point)

	found.sort_custom(func(a: CoverPoint, b: CoverPoint) -> bool: return a.score > b.score)
	var result: Array[CoverPoint] = []
	for point in found:
		var duplicate := false
		for kept in result:
			if kept.position.distance_to(point.position) < MIN_SEPARATION:
				duplicate = true
				break
		if duplicate:
			continue
		result.append(point)
		if result.size() >= max_results:
			break
	return result


## Convenience wrapper for agents that only need the best point.
static func find_best(
	space: PhysicsDirectSpaceState3D,
	origin: Vector3,
	threat: Vector3
) -> CoverPoint:
	var points := find_points(space, origin, threat, 1)
	return points[0] if not points.is_empty() else null


## True while the point still breaks the threat's crouch sight line.
static func is_protected(
	space: PhysicsDirectSpaceState3D,
	threat: Vector3,
	position: Vector3,
	high: bool
) -> bool:
	if space == null:
		return false
	var height := HIGH_HEIGHT if high else LOW_HEIGHT
	return not _ray(space, threat, position + Vector3.UP * height, COVER_MASK).is_empty()


static func _evaluate(
	space: PhysicsDirectSpaceState3D,
	origin: Vector3,
	threat: Vector3,
	candidate: Vector3
) -> CoverPoint:
	var floor_hit := _ray(
		space,
		candidate + Vector3.UP * 1.6,
		candidate + Vector3.DOWN * 1.2,
		FLOOR_MASK
	)
	if floor_hit.is_empty():
		return null
	var ground: Vector3 = floor_hit["position"] + Vector3.UP * 0.02
	if not _has_body_clearance(space, ground):
		return null

	var low_hit := _ray(space, threat, ground + Vector3.UP * LOW_HEIGHT, COVER_MASK)
	if low_hit.is_empty():
		return null
	var high_hit := _ray(space, threat, ground + Vector3.UP * HIGH_HEIGHT, COVER_MASK)

	var point := CoverPoint.new()
	point.position = ground
	point.high = not high_hit.is_empty()
	point.distance = ground.distance_to(origin)
	point.threat_distance = ground.distance_to(threat)
	if point.threat_distance < THREAT_TOO_CLOSE:
		return null
	point.normal = low_hit.get("normal", Vector3.UP)
	# Prefer close cover, but avoid standing right on top of the threat.
	point.score = 100.0 - point.distance * 5.0 - absf(point.threat_distance - 7.0) * 1.5
	if point.high:
		point.score += 8.0
	return point


static func _has_body_clearance(space: PhysicsDirectSpaceState3D, ground: Vector3) -> bool:
	var shape := SphereShape3D.new()
	shape.radius = BODY_CLEARANCE
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(
		Basis.IDENTITY,
		ground + Vector3.UP * (BODY_CLEARANCE + 0.05)
	)
	query.collision_mask = COVER_MASK
	query.collide_with_areas = false
	return space.intersect_shape(query, 1).is_empty()


static func _ray(
	space: PhysicsDirectSpaceState3D,
	from: Vector3,
	to: Vector3,
	mask: int
) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, mask)
	query.collide_with_areas = false
	return space.intersect_ray(query)
