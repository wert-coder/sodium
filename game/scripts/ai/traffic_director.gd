class_name TrafficDirector
extends Node
## First-come-first-served reservations for city intersections.
##
## Straight-line traffic only needed a priority rule. Once cars turn, two
## perpendicular turns can occupy the same box and deadlock, so each car holds
## a single intersection reservation from before the crosswalk until it exits.

var _reserved: Dictionary = {}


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
