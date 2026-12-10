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
## The same window transforms packed as MultiMesh buffers (12 floats each).
## Planning fills these on a worker thread so the main-thread attach only
## copies one buffer instead of looping over thousands of instances.
var windows_warm_buffer := PackedFloat32Array()
var windows_cool_buffer := PackedFloat32Array()
var windows_dark_buffer := PackedFloat32Array()
var windows_shop_buffer := PackedFloat32Array()
## Street-level sills and lintels derived from the window transforms. Planning
## also packs these so the attach frame does not re-walk every facade.
var window_sills: Array[Transform3D] = []
var window_lintels: Array[Transform3D] = []
var window_sills_buffer := PackedFloat32Array()
var window_lintels_buffer := PackedFloat32Array()
## Tilted canvas awnings over some shop windows:
## {transform: Transform3D, color: Color}.
var awnings: Array[Dictionary] = []
## Illuminated shop sign boxes: {transform: Transform3D, color: Color}.
var shop_signs: Array[Dictionary] = []

## Park furniture. Trees carry a uniform scale in their transform.
var trees: Array[Transform3D] = []
var benches: Array[Transform3D] = []
## Street benches sit on the sidewalk ring outside building blocks. They are
## kept apart from park benches so only the park path gets decorative lamps.
var street_benches: Array[Transform3D] = []
var planters: Array[Transform3D] = []
## Fountains: {center: Vector3, radius: float}.
var fountains: Array[Dictionary] = []

## Street commerce. Café tables, chairs, umbrellas, and vendor carts are
## planned against real shop frontages, then batched per cell. Vendor services
## carry the same prompt contract as an interior counter.
var cafe_tables: Array[Transform3D] = []
var cafe_chairs: Array[Transform3D] = []
var cafe_umbrellas: Array[Transform3D] = []
var cafe_umbrella_colors: Array[Color] = []
var vendor_carts: Array[Transform3D] = []
var vendor_canopies: Array[Transform3D] = []
var vendor_canopy_colors: Array[Color] = []
var vendor_services: Array[Dictionary] = []

## Street furniture and road hardware. All are visual-only: they sit inside
## the sidewalk/road collision already, and stay small enough that walkers and
## cars pass around them without special-case physics.
var hydrants: Array[Transform3D] = []
var bins: Array[Transform3D] = []
var bollards: Array[Transform3D] = []
var manholes: Array[Transform3D] = []
var drains: Array[Transform3D] = []

## Lane paint clipped to this cell: {position, size, yaw}.
var paint_center: Array[Transform3D] = []
var paint_edge: Array[Transform3D] = []
var paint_crosswalk: Array[Transform3D] = []
## Rain puddles in the gutters and wheel ruts. They are hidden when the road is
## dry, so the dry city carries no visible puddle geometry.
var puddles: Array[Transform3D] = []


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


## Packs the window transforms into MultiMesh's 12-float instance layout:
## three basis rows, each followed by that row's origin component. Planning
## runs on a worker thread, so the main-thread attach only assigns the finished
## buffer instead of calling set_instance_transform thousands of times.
func build_buffers() -> void:
	windows_warm_buffer = _pack_transforms(windows_warm)
	windows_cool_buffer = _pack_transforms(windows_cool)
	windows_dark_buffer = _pack_transforms(windows_dark)
	windows_shop_buffer = _pack_transforms(windows_shop)
	_build_window_sills()
	window_sills_buffer = _pack_transforms(window_sills)
	window_lintels_buffer = _pack_transforms(window_lintels)


## Window sills are only laid on the lower storeys where the player can read
## them at street level. Upper floors keep the shader frame and skip the extra
## triangles. Runs during worker planning, not during the attach frame.
func _build_window_sills() -> void:
	window_sills.clear()
	window_lintels.clear()
	for source in [windows_warm, windows_cool, windows_dark, windows_shop]:
		for raw_transform in source:
			var window_transform: Transform3D = raw_transform
			if window_transform.origin.y > 26.0:
				continue
			var scale_x := window_transform.basis.x.length()
			var scale_y := window_transform.basis.y.length()
			var scale_z := window_transform.basis.z.length()
			if scale_x <= 0.001 or scale_y <= 0.001 or scale_z <= 0.001:
				continue
			var sill_size := (
				Vector3(scale_x * 1.16, 0.09, 0.34)
				if scale_z < scale_x
				else Vector3(0.34, 0.09, scale_z * 1.16)
			)
			var position := (
				window_transform.origin
				+ Vector3(0.0, -scale_y * 0.5 - 0.035, 0.0)
			)
			window_sills.append(Transform3D(Basis.IDENTITY.scaled(sill_size), position))
			var lintel_size := sill_size
			lintel_size.y = 0.08
			if lintel_size.x < 0.5:
				lintel_size.x = 0.24
			else:
				lintel_size.z = 0.24
			window_lintels.append(Transform3D(
				Basis.IDENTITY.scaled(lintel_size),
				window_transform.origin + Vector3(0.0, scale_y * 0.5 + 0.035, 0.0)
			))


static func _pack_transforms(transforms: Array[Transform3D]) -> PackedFloat32Array:
	var buffer := PackedFloat32Array()
	buffer.resize(transforms.size() * 12)
	var offset := 0
	for transform in transforms:
		var basis := transform.basis
		var origin := transform.origin
		buffer[offset] = basis.x.x
		buffer[offset + 1] = basis.y.x
		buffer[offset + 2] = basis.z.x
		buffer[offset + 3] = origin.x
		buffer[offset + 4] = basis.x.y
		buffer[offset + 5] = basis.y.y
		buffer[offset + 6] = basis.z.y
		buffer[offset + 7] = origin.y
		buffer[offset + 8] = basis.x.z
		buffer[offset + 9] = basis.y.z
		buffer[offset + 10] = basis.z.z
		buffer[offset + 11] = origin.z
		offset += 12
	return buffer
