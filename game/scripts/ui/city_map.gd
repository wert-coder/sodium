class_name CityMap
extends RefCounted
## Shared city-map geometry and icon drawing for the minimap and full map.
##
## The map is north-up: +X points east, +Z points south. All positions are
## Vector2(x, z) in metres; callers convert them to screen space with a centre
## and a pixels-per-metre scale.

const EXTENT := CityGenerator.CITY_EXTENT

const BACKGROUND := Color(0.035, 0.045, 0.065)
const BLOCK_FILL := Color(0.105, 0.125, 0.165)
const BLOCK_EDGE := Color(0.20, 0.23, 0.29)
const PARK_FILL := Color(0.10, 0.22, 0.14)
const PLAZA_FILL := Color(0.20, 0.19, 0.17)
const ROAD_EDGE := Color(0.27, 0.30, 0.36)
const PLAYER := Color("#F2F0EA")
const OBJECTIVE := Color("#6FE3C1")
const VEHICLE := Color("#7CC7FF")
const POLICE := Color("#FF4D5E")
const POLICE_BLUE := Color("#4D8DFF")
const SAFEHOUSE := Color("#45E0D0")
const MUTED := Color("#9AA3B2")
const OUTLINE := Color(0.01, 0.015, 0.025, 0.85)


## Draws the road grid as asphalt with one filled rectangle per city block.
## `center` is the world point displayed at `origin`; `pixels_per_meter`
## controls the zoom. Callers are responsible for clipping.
static func draw_city(
	canvas: CanvasItem,
	center: Vector2,
	origin: Vector2,
	pixels_per_meter: float
) -> void:
	var half := EXTENT * pixels_per_meter
	var city_origin := origin + (Vector2.ZERO - center) * pixels_per_meter
	var footprint := Rect2(city_origin - Vector2(half, half), Vector2(half, half) * 2.0)
	canvas.draw_rect(footprint, BACKGROUND)

	var block_size := CityGenerator.BLOCK_SIZE * pixels_per_meter
	var block_extent := Vector2(block_size, block_size) * 0.5
	var offset := (CityGenerator.GRID_SIZE - 1) * CityGenerator.PITCH * 0.5
	for column in CityGenerator.GRID_SIZE:
		for row in CityGenerator.GRID_SIZE:
			var world := Vector2(
				column * CityGenerator.PITCH - offset,
				row * CityGenerator.PITCH - offset
			)
			var screen := origin + (world - center) * pixels_per_meter
			var rect := Rect2(screen - block_extent, Vector2(block_size, block_size))
			canvas.draw_rect(rect, BLOCK_FILL)
			if pixels_per_meter > 1.4:
				canvas.draw_rect(rect, BLOCK_EDGE, false, 1.0)

	canvas.draw_rect(footprint, ROAD_EDGE, false, 1.0)


## Paints parks and plazas over the block grid so the map reads as more than
## uniform grey rectangles. Call right after [method draw_city].
static func draw_landmarks(
	canvas: CanvasItem,
	city: CityGenerator,
	center: Vector2,
	origin: Vector2,
	pixels_per_meter: float
) -> void:
	var block_size := CityGenerator.BLOCK_SIZE * pixels_per_meter
	var half := block_size * 0.5
	for i in CityGenerator.GRID_SIZE:
		for j in CityGenerator.GRID_SIZE:
			var kind := city.block_kind(i, j)
			if kind == "buildings":
				continue
			var world := city.block_center(i, j)
			var screen := origin + (Vector2(world.x, world.z) - center) * pixels_per_meter
			var color := PARK_FILL if kind == "park" else PLAZA_FILL
			canvas.draw_rect(
				Rect2(screen - Vector2(half, half), Vector2(block_size, block_size)),
				color
			)


static func draw_objective(canvas: CanvasItem, center: Vector2, color: Color, size := 7.0) -> void:
	var points := PackedVector2Array([
		center + Vector2.UP * size,
		center + Vector2.RIGHT * size,
		center + Vector2.DOWN * size,
		center + Vector2.LEFT * size,
	])
	canvas.draw_colored_polygon(points, color)
	var outline := points.duplicate()
	outline.append(points[0])
	canvas.draw_polyline(outline, OUTLINE, 1.5, true)


static func draw_vehicle(canvas: CanvasItem, center: Vector2, size := 4.5) -> void:
	var rect := Rect2(center - Vector2(size, size) * 0.5, Vector2(size, size))
	canvas.draw_rect(rect, VEHICLE)
	canvas.draw_rect(rect, OUTLINE, false, 1.0)


## Police blip: a red/blue diamond matching the cruiser light bar. Roadblocks
## add a pale crossbar so a sealed approach reads differently from a pursuit.
static func draw_police(
	canvas: CanvasItem,
	center: Vector2,
	size := 5.5,
	roadblock := false,
	alpha := 1.0
) -> void:
	var red := POLICE
	var blue := POLICE_BLUE
	red.a *= alpha
	blue.a *= alpha
	var top := center + Vector2.UP * size
	var right := center + Vector2.RIGHT * size
	var bottom := center + Vector2.DOWN * size
	var left := center + Vector2.LEFT * size
	canvas.draw_colored_polygon(PackedVector2Array([top, left, bottom]), red)
	canvas.draw_colored_polygon(PackedVector2Array([top, right, bottom]), blue)
	var outline := PackedVector2Array([top, right, bottom, left, top])
	var edge := OUTLINE
	edge.a *= alpha
	canvas.draw_polyline(outline, edge, 1.4, true)
	if roadblock:
		var bar := PLAYER
		bar.a *= alpha
		canvas.draw_line(
			center + Vector2(-size * 1.35, 0.0),
			center + Vector2(size * 1.35, 0.0),
			bar,
			2.0,
			true
		)


static func draw_safehouse(canvas: CanvasItem, center: Vector2, radius := 5.0) -> void:
	canvas.draw_arc(center, radius, 0.0, TAU, 24, SAFEHOUSE, 2.0, true)
	canvas.draw_circle(center, 1.8, SAFEHOUSE)


static func draw_player(
	canvas: CanvasItem,
	center: Vector2,
	yaw: float,
	size := 8.0
) -> void:
	var forward := Vector2.UP.rotated(-yaw)
	var right := forward.orthogonal()
	var points := PackedVector2Array([
		center + forward * size,
		center - forward * size * 0.55 + right * size * 0.62,
		center - forward * size * 0.2,
		center - forward * size * 0.55 - right * size * 0.62,
	])
	canvas.draw_colored_polygon(points, PLAYER)
	var outline := points.duplicate()
	outline.append(points[0])
	canvas.draw_polyline(outline, OUTLINE, 1.5, true)


static func draw_north(canvas: CanvasItem, position: Vector2) -> void:
	var font := ThemeDB.fallback_font
	canvas.draw_string(font, position + Vector2(-4.0, 0.0), "N", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, MUTED)
	canvas.draw_line(position + Vector2(0.0, 4.0), position + Vector2(0.0, 13.0), MUTED, 1.0, true)


## Keeps an off-screen marker inside `rect` by clamping each screen axis.
static func clamp_to_rect(point: Vector2, rect: Rect2) -> Vector2:
	return Vector2(
		clampf(point.x, rect.position.x, rect.end.x),
		clampf(point.y, rect.position.y, rect.end.y)
	)
