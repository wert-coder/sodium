class_name TrafficDirector
extends Node
## Traffic lights and first-come-first-served reservations for city intersections.
##
## Each intersection runs the same 24-second north-south / east-west cycle with a
## deterministic per-intersection offset, so the city does not flash in unison.
## Cars stop before the stop line on yellow/red and still reserve an intersection
## before entering it, so perpendicular turns cannot deadlock.

const LIGHT_RED := 0
const LIGHT_YELLOW := 1
const LIGHT_GREEN := 2

const CYCLE := 24.0
const GREEN_TIME := 9.0
const YELLOW_TIME := 2.0
const ALL_RED_TIME := 1.0
const NS_YELLOW_START := GREEN_TIME
const EW_GREEN_START := GREEN_TIME + YELLOW_TIME + ALL_RED_TIME
const EW_YELLOW_START := EW_GREEN_START + GREEN_TIME

var elapsed := 0.0

var _reserved: Dictionary = {}


func _ready() -> void:
	add_to_group("traffic_director")


func _process(delta: float) -> void:
	elapsed = fposmod(elapsed + delta, CYCLE)


## Light state for `direction` at `time`. Pure so tests and debug tools can
## inspect any phase without advancing the clock.
func light_state_at(key: Vector2i, direction: Vector3, time: float) -> int:
	var t := fposmod(time + _offset_for(key), CYCLE)
	if absf(direction.x) > absf(direction.z):
		if t >= EW_GREEN_START and t < EW_YELLOW_START:
			return LIGHT_GREEN
		if t >= EW_YELLOW_START and t < EW_YELLOW_START + YELLOW_TIME:
			return LIGHT_YELLOW
		return LIGHT_RED
	if t < NS_YELLOW_START:
		return LIGHT_GREEN
	if t < NS_YELLOW_START + YELLOW_TIME:
		return LIGHT_YELLOW
	return LIGHT_RED


func light_state(key: Vector2i, direction: Vector3) -> int:
	return light_state_at(key, direction, elapsed)


func _offset_for(key: Vector2i) -> float:
	return fposmod(float(key.x * 5 + key.y * 7), CYCLE)


func request(key: Vector2i, car: Node) -> bool:
	var holder: Variant = _reserved.get(key)
	if holder == null or holder == car:
		_reserved[key] = car
		return true
	return false


func release(key: Vector2i, car: Node) -> void:
	if _reserved.get(key) == car:
		_reserved.erase(key)


func clear() -> void:
	_reserved.clear()


func reserved_count() -> int:
	return _reserved.size()
