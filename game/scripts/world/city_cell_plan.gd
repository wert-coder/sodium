class_name CityCellPlan
extends RefCounted
## Pure data for one 128 m city cell.
##
## Plans are produced on worker threads and consumed on the main thread, so
## they contain no nodes, materials, or other engine resources. Block specs are
## generated once at startup; planning a cell clips them to the cell rectangle
## and expands deterministic facade details such as windows.

var coord := Vector2i.ZERO
var rect := Rect2()

## Sidewalk slabs as world-space XZ rectangles. These carry collision.
var slabs: Array[Rect2] = []

## Raised park, plaza, and path surfaces. Visual only: the sidewalk underneath
## already owns the collision.
var grass_rects: Array[Rect2] = []
var plaza_rects: Array[Rect2] = []
var path_rects: Array[Rect2] = []

## Building boxes: {center: Vector3 (base centre), size: Vector3, color: Color,
## tiers: Array[Dictionary], roof: Array[Dictionary]}.
var buildings: Array[Dictionary] = []

## Curb boxes as world-space transforms. Curbs are visual only.
var curbs: Array[Transform3D] = []

## Streetlight bases: {position: Vector3, lit: bool}.
var streetlights: Array[Dictionary] = []

## Neon bands: {center: Vector3, size: Vector3, color: Color}.
var neon: Array[Dictionary] = []

## Facade windows, split by look so each cell only needs three materials.
var windows_warm: Array[Transform3D] = []
var windows_cool: Array[Transform3D] = []
var windows_dark: Array[Transform3D] = []
## Bright ground-floor shop windows, batched separately from upper floors.
var windows_shop: Array[Transform3D] = []

## Park furniture. Trees carry a uniform scale in their transform.
var trees: Array[Transform3D] = []
var benches: Array[Transform3D] = []
var planters: Array[Transform3D] = []
## Fountains: {center: Vector3, radius: float}.
var fountains: Array[Dictionary] = []

## Lane paint clipped to this cell: {position, size, yaw}.
var paint_center: Array[Transform3D] = []
var paint_edge: Array[Transform3D] = []
var paint_crosswalk: Array[Transform3D] = []


func is_empty() -> bool:
	return (
		slabs.is_empty()
		and buildings.is_empty()
		and grass_rects.is_empty()
		and plaza_rects.is_empty()
	)


func node_count() -> int:
	return slabs.size() + buildings.size() + streetlights.size() + neon.size() \
		+ trees.size() + benches.size() + planters.size() + fountains.size()
