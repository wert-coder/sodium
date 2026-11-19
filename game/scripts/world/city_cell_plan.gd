class_name CityCellPlan
extends RefCounted
## Pure data for one 128 m city cell.
##
## Plans are produced on worker threads and consumed on the main thread, so
## they contain no nodes, materials, or other engine resources. Blocks are
## generated once at startup; planning a cell only clips the block data to the
## cell rectangle.

var coord := Vector2i.ZERO
var rect := Rect2()

## Sidewalk slabs as world-space XZ rectangles.
var slabs: Array[Rect2] = []

## Building boxes: {center: Vector3 (base centre), size: Vector3, color: Color}.
var buildings: Array[Dictionary] = []

## Curb boxes as world-space transforms. Curbs are visual only.
var curbs: Array[Transform3D] = []

## Streetlight base positions: the pole rises from (x, 0, z).
var streetlights: Array[Vector3] = []

## Neon bands: {center: Vector3, size: Vector3, color: Color}.
var neon: Array[Dictionary] = []


func is_empty() -> bool:
	return slabs.is_empty() and buildings.is_empty()


func node_count() -> int:
	return slabs.size() + buildings.size() + streetlights.size() + neon.size()
