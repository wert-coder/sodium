class_name VehicleTransition
extends RefCounted
## Pure path and timing maths for the vehicle enter/exit camera move.
##
## The body travels along a quadratic curve through the door opening rather
## than snapping from the pavement to the seat. Tests can evaluate the same
## curve without a scene, and the player controller only owns state and
## collision.

const ENTER_SECONDS := 0.42
const EXIT_SECONDS := 0.34
const SEAT_HEIGHT := 0.9
## Sedan half-width plus a hand's width, so the door point sits outside the
## shell rather than inside the bodywork.
const HALF_WIDTH := 1.05
const DOOR_GAP := 0.24
const DOOR_HEIGHT := 0.55
const EXIT_GAP := 0.7


static func eased(t: float) -> float:
	return smoothstep(0.0, 1.0, clampf(t, 0.0, 1.0))


## Quadratic Bezier from the standing spot through the open door to the seat.
static func path_point(from: Vector3, via: Vector3, to: Vector3, t: float) -> Vector3:
	var e := eased(t)
	return from.lerp(via, e).lerp(via.lerp(to, e), e)


static func seat_point(car_position: Vector3, height := SEAT_HEIGHT) -> Vector3:
	return car_position + Vector3.UP * height


static func door_point(
	car_position: Vector3,
	right: Vector3,
	side: float,
	half_width := HALF_WIDTH
) -> Vector3:
	return (
		car_position
		+ right * side * (half_width + DOOR_GAP)
		+ Vector3.UP * DOOR_HEIGHT
	)


## Candidate exit directions, entry side first, then the other side, then the
## nose and tail. `right` and `forward` must be planar unit vectors.
static func exit_directions(right: Vector3, forward: Vector3, side: float) -> Array[Vector3]:
	var facing := 1.0 if side >= 0.0 else -1.0
	var directions: Array[Vector3] = [
		right * facing,
		right * -facing,
		forward,
		-forward,
	]
	return directions


static func exit_offset(half_width := HALF_WIDTH) -> float:
	return half_width + EXIT_GAP
