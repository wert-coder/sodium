class_name CityMap
extends RefCounted
## Shared city-map geometry and icon drawing for the minimap and full map.
##
## The map is north-up: +X points east, +Z points south. All positions are
## Vector2(x, z) in metres; callers convert them to screen space with a centre
## and a pixels-per-metre scale. Geometry comes from the city's cached map
## layout, never from streamed cells, so the map is complete before the player
## has visited a district.

const EXTENT := CityGenerator.CITY_EXTENT

const BACKGROUND := Color(0.026, 0.038, 0.050)
const ROAD_FILL := Color(0.075, 0.098, 0.120)
const BLOCK_FILL := Color(0.052, 0.070, 0.086)
const BLOCK_EDGE := Color(0.095, 0.125, 0.148)
const BUILDING_FILL := Color(0.145, 0.180, 0.205)
const BUILDING_EDGE := Color(0.245, 0.310, 0.355)
const BUILDING_LANDMARK := Color(0.315, 0.435, 0.500)
const PARK_FILL := Color(0.080, 0.190, 0.135)
const PARK_EDGE := Color(0.135, 0.300, 0.205)
const PLAZA_FILL := Color(0.165, 0.150, 0.130)
const PLAZA_EDGE := Color(0.260, 0.235, 0.195)
const PATH_FILL := Color(0.290, 0.255, 0.195)
const WATER_FILL := Color(0.105, 0.235, 0.300)
const ROAD_EDGE := Color(0.220, 0.290, 0.340)
const ROAD_LINE := Color(0.850, 0.710, 0.320, 0.26)
const PLAYER := Color("#F5F2E8")
const OBJECTIVE := Color("#6FE3C1")
const VEHICLE := Color("#7CC7FF")
const OWNED_CAR := Color("#FFD166")
const POLICE := Color("#FF4D5E")
const POLICE_BLUE := Color("#4D8DFF")
const SAFEHOUSE := Color("#45E0D0")
const INTERIOR_SERVICE := Color("#E0A458")
const SERVICE_AMMO := Color("#F5C451")
const SERVICE_GARAGE := Color("#7CC7FF")
const SERVICE_CAR_LOT := Color("#FF9F6E")
const MUTED := Color("#93A4B1")
const STREET_LABEL := Color(0.610, 0.690, 0.750, 0.82)
const DISTRICT_LABEL := Color(0.850, 0.900, 0.930, 0.10)
const OUTLINE := Color(0.010, 0.015, 0.025, 0.85)

const DISTRICT_NAMES := [
	"DOWNTOWN", "LOWLINE", "ASH ROW", "KILNWORKS", "MERIDIAN",
]
const DISTRICT_TINTS := [
	Color(0.075, 0.120, 0.165),
	Color(0.145, 0.115, 0.085),
	Color(0.090, 0.135, 0.100),
	Color(0.130, 0.105, 0.085),
	Color(0.060, 0.140, 0.160),
]
## Thirty roads cross the grid in each direction. Index 0 is the north/west
## road, matching the surveyed road centres from west/north to east/south.
const AVENUE_NAMES := [
	"WESTGATE AVE", "FOUNDRY AVE", "CANAL AVE", "PARK AVE", "5TH AVE",
	"4TH AVE", "3RD AVE", "2ND AVE", "1ST AVE", "CENTRAL AVE", "MAIN AVE",
	"MARKET AVE", "BROADWAY", "EAST AVE", "HARBOR AVE", "DOCK AVE",
	"TERMINAL AVE", "RAILYARD AVE", "MILL AVE", "GASWORKS AVE",
	"IRON AVE", "STOCKYARD AVE", "PACKING AVE", "RIVER AVE",
	"SOUTHGATE AVE", "COUNTY AVE", "UNION AVE", "ORCHARD AVE",
	"SUMMIT AVE", "RIDGE AVE",
]
const STREET_NAMES := [
	"NORTH TERMINAL", "NORTH YARD", "NORTH 9TH ST", "NORTH 7TH ST",
	"NORTH 5TH ST", "NORTH 3RD ST", "NORTH 1ST ST", "CIVIC ST",
	"GRAND ST", "MARKET ST", "MAIN ST", "CENTRAL ST", "SOUTH 1ST ST",
	"SOUTH 3RD ST", "SOUTH 5TH ST", "SOUTH 7TH ST", "SOUTH 9TH ST",
	"SOUTH YARD", "SOUTH TERMINAL", "FREIGHT ST", "WAREHOUSE ST",
	"FACTORY ST", "BOILER ST", "SMELTER ST", "CANAL ST", "RIVER ST",
	"DOCK ST", "PIER ST", "COUNTY ST", "RIDGE ST",
]


## Draws the road grid as asphalt with one filled rectangle per city block.
## `center` is the world point displayed at `origin`; `pixels_per_meter`
## controls the zoom. Callers are responsible for clipping.
static func draw_city(
	canvas: CanvasItem,
	center: Vector2,
	origin: Vector2,
	pixels_per_meter: float,
	city: CityGenerator = null,
	view_rect := Rect2()
) -> void:
	var half := EXTENT * pixels_per_meter
	var city_origin := origin + (Vector2.ZERO - center) * pixels_per_meter
	var footprint := Rect2(city_origin - Vector2(half, half), Vector2(half, half) * 2.0)
	canvas.draw_rect(footprint, ROAD_FILL)

	# Each block draws its own planned footprint, so narrow side-street lots
	# and deep rail parcels read on the map exactly as they stand in the world.
	for column in CityGenerator.GRID_SIZE:
		for row in CityGenerator.GRID_SIZE:
			var rect := Rect2()
			if city != null:
				rect = _world_rect_to_screen(
					city.block_rect(column, row), center, origin, pixels_per_meter
				)
			else:
				var world := Vector2(
					(column - CityGenerator.CENTER_INDEX) * CityGenerator.PITCH,
					(row - CityGenerator.CENTER_INDEX) * CityGenerator.PITCH
				)
				var screen := origin + (world - center) * pixels_per_meter
				var block_extent := Vector2(
					CityGenerator.BLOCK_SIZE, CityGenerator.BLOCK_SIZE
				) * (0.5 * pixels_per_meter)
				rect = Rect2(screen - block_extent, block_extent * 2.0)
			if view_rect.size.x > 0.0 and not view_rect.intersects(rect):
				continue
			canvas.draw_rect(rect, BLOCK_FILL)
			if pixels_per_meter > 1.3:
				canvas.draw_rect(rect, BLOCK_EDGE, false, 1.0)

	if city != null and pixels_per_meter > 1.25:
		_draw_road_lines(canvas, city, center, origin, pixels_per_meter, view_rect)
	canvas.draw_rect(footprint, ROAD_EDGE, false, maxf(1.0, pixels_per_meter * 0.35))


static func _draw_road_lines(
	canvas: CanvasItem,
	city: CityGenerator,
	center: Vector2,
	origin: Vector2,
	pixels_per_meter: float,
	view_rect: Rect2
) -> void:
	var half := EXTENT * pixels_per_meter
	var x_roads := city.road_centers_x if not city.road_centers_x.is_empty() else city.road_centers
	var z_roads := city.road_centers_z if not city.road_centers_z.is_empty() else city.road_centers
	for road_x in x_roads:
		var screen_x := origin.x + (road_x - center.x) * pixels_per_meter
		if view_rect.size.x > 0.0 and (screen_x < view_rect.position.x or screen_x > view_rect.end.x):
			continue
		canvas.draw_dashed_line(
			Vector2(screen_x, origin.y - half),
			Vector2(screen_x, origin.y + half),
			ROAD_LINE,
			1.0,
			9.0,
			true
		)
	for road_z in z_roads:
		var screen_y := origin.y + (road_z - center.y) * pixels_per_meter
		if view_rect.size.y > 0.0 and (screen_y < view_rect.position.y or screen_y > view_rect.end.y):
			continue
		canvas.draw_dashed_line(
			Vector2(origin.x - half, screen_y),
			Vector2(origin.x + half, screen_y),
			ROAD_LINE,
			1.0,
			9.0,
			true
		)


## Paints the real building footprints. At overview zoom the block fill is
## enough; from neighbourhood zoom upward the individual footprints make the
## map read like a survey rather than a checkerboard.
static func draw_buildings(
	canvas: CanvasItem,
	city: CityGenerator,
	center: Vector2,
	origin: Vector2,
	pixels_per_meter: float,
	view_rect := Rect2()
) -> void:
	if city == null or pixels_per_meter < 0.55:
		return
	# The 200 px minimap sits just above 1.1 px/m, where per-building outlines
	# stop reading as detail and start costing one unbatched draw each. Keep
	# them for the full map's closer zoom levels instead.
	var outline := pixels_per_meter > 1.3
	for entry in city.map_buildings:
		var rect: Rect2 = entry["rect"]
		var screen := _world_rect_to_screen(rect, center, origin, pixels_per_meter)
		if view_rect.size.x > 0.0 and not view_rect.intersects(screen):
			continue
		var district := clampi(
			int(entry.get("district", 0)), 0, DISTRICT_NAMES.size() - 1
		)
		var color := BUILDING_FILL.lerp(DISTRICT_TINTS[district], 0.62)
		if bool(entry.get("landmark", false)):
			color = BUILDING_LANDMARK
		canvas.draw_rect(screen, color)
		if outline:
			canvas.draw_rect(screen, BUILDING_EDGE, false, 1.0)


## Parks, plazas, paths, and fountains from the same cached layout. Paths draw
## over the grass/plaza fills, then water goes on top.
static func draw_landmarks(
	canvas: CanvasItem,
	city: CityGenerator,
	center: Vector2,
	origin: Vector2,
	pixels_per_meter: float,
	view_rect := Rect2()
) -> void:
	if city == null:
		return
	for entry in city.map_parks:
		var rect: Rect2 = entry["rect"]
		var screen := _world_rect_to_screen(rect, center, origin, pixels_per_meter)
		if view_rect.size.x > 0.0 and not view_rect.intersects(screen):
			continue
		canvas.draw_rect(screen, PARK_FILL)
		if pixels_per_meter > 1.1:
			canvas.draw_rect(screen, PARK_EDGE, false, 1.0)
	for entry in city.map_plazas:
		var rect: Rect2 = entry["rect"]
		var screen := _world_rect_to_screen(rect, center, origin, pixels_per_meter)
		if view_rect.size.x > 0.0 and not view_rect.intersects(screen):
			continue
		canvas.draw_rect(screen, PLAZA_FILL)
		if pixels_per_meter > 1.1:
			canvas.draw_rect(screen, PLAZA_EDGE, false, 1.0)
	for entry in city.map_paths:
		var rect: Rect2 = entry["rect"]
		var screen := _world_rect_to_screen(rect, center, origin, pixels_per_meter)
		if view_rect.size.x > 0.0 and not view_rect.intersects(screen):
			continue
		canvas.draw_rect(screen, PATH_FILL)
	for entry in city.map_water:
		var water_center: Vector2 = entry["center"]
		var screen := origin + (water_center - center) * pixels_per_meter
		if view_rect.size.x > 0.0 and not view_rect.has_point(screen):
			continue
		canvas.draw_circle(screen, maxf(1.2, float(entry["radius"]) * pixels_per_meter), WATER_FILL)


## Amber dots mark enterable counters that offer a service: cafés, markets,
## and office front desks. Positions come from the same building records the
## streamer uses, so the map is complete before those rooms are loaded.
static func draw_interior_services(
	canvas: CanvasItem,
	city: CityGenerator,
	center: Vector2,
	origin: Vector2,
	pixels_per_meter: float,
	view_rect := Rect2()
) -> void:
	if city == null or pixels_per_meter < 0.9:
		return
	for position in interior_service_points(city):
		var point := origin + (Vector2(position.x, position.z) - center) * pixels_per_meter
		if view_rect.size.x > 0.0 and not view_rect.has_point(point):
			continue
		canvas.draw_circle(point, 3.2, OUTLINE)
		canvas.draw_circle(point, 2.0, INTERIOR_SERVICE)


## World positions of enterable service counters. Shared by the full map and
## its tests so the dots and the world prompts cannot drift apart.
static func interior_service_points(city: CityGenerator) -> Array[Vector3]:
	var points: Array[Vector3] = []
	if city == null:
		return points
	for raw in city.enterable_buildings:
		var entry := raw as Dictionary
		var layout := String(entry.get("layout", ""))
		if (
			layout != "cafe"
			and layout != "market"
			and layout != "reception"
			and layout != "club"
		):
			continue
		points.append(entry["room_center"] as Vector3)
	return points


## Walk-up shop icon. Shape carries the same information as colour so the
## three services stay distinct on a small minimap: ammo is a round, the
## garage is a bay, and the lot is a sedan silhouette.
static func draw_service(
	canvas: CanvasItem,
	center: Vector2,
	kind: String,
	size := 7.0
) -> void:
	canvas.draw_circle(center, size * 0.95, OUTLINE)
	match kind:
		"garage":
			var bay := Rect2(
				center - Vector2(size, size) * 0.5,
				Vector2(size, size)
			)
			canvas.draw_rect(bay, SERVICE_GARAGE, false, 2.0)
			canvas.draw_line(
				center + Vector2(-size * 0.5, 0.0),
				center + Vector2(size * 0.5, 0.0),
				SERVICE_GARAGE,
				2.0
			)
		"lot":
			var body := Rect2(
				center - Vector2(size * 0.68, size * 0.42),
				Vector2(size * 1.36, size * 0.84)
			)
			canvas.draw_rect(body, SERVICE_CAR_LOT)
			canvas.draw_rect(body, OUTLINE, false, 1.0)
			for side in [-1.0, 1.0]:
				canvas.draw_circle(
					center + Vector2(size * 0.38 * side, size * 0.5),
					maxf(1.1, size * 0.17),
					OUTLINE
				)
		_:
			canvas.draw_circle(center, size * 0.62, SERVICE_AMMO)
			canvas.draw_circle(center, size * 0.2, OUTLINE)


## Street names for the full map. They appear only when the zoom makes the
## lettering legible; at city overview they would be an unreadable smear.
static func draw_street_labels(
	canvas: CanvasItem,
	city: CityGenerator,
	center: Vector2,
	origin: Vector2,
	pixels_per_meter: float,
	view_rect := Rect2()
) -> void:
	if city == null or pixels_per_meter < 1.6:
		return
	var font := ThemeDB.fallback_font
	var size := 10
	var step := 360.0
	var z_roads := city.road_centers_z if not city.road_centers_z.is_empty() else city.road_centers
	var x_roads := city.road_centers_x if not city.road_centers_x.is_empty() else city.road_centers
	for index in z_roads.size():
		var road_z: float = z_roads[index]
		var screen_y := origin.y + (road_z - center.y) * pixels_per_meter
		if view_rect.size.y > 0.0 and (screen_y < view_rect.position.y - 8.0 or screen_y > view_rect.end.y + 8.0):
			continue
		var name: String = STREET_NAMES[index % STREET_NAMES.size()]
		var start_x := floorf((center.x - 500.0) / step) * step
		for x_index in 4:
			var world_x := start_x + x_index * step
			var screen_x := origin.x + (world_x - center.x) * pixels_per_meter
			if view_rect.size.x > 0.0 and (screen_x < view_rect.position.x or screen_x > view_rect.end.x):
				continue
			_draw_label(canvas, font, name, Vector2(screen_x, screen_y - 5.0), size)
	for index in x_roads.size():
		var road_x: float = x_roads[index]
		var screen_x := origin.x + (road_x - center.x) * pixels_per_meter
		if view_rect.size.x > 0.0 and (screen_x < view_rect.position.x - 8.0 or screen_x > view_rect.end.x + 8.0):
			continue
		var name: String = AVENUE_NAMES[index % AVENUE_NAMES.size()]
		var start_z := floorf((center.y - 500.0) / step) * step
		for z_index in 4:
			var world_z := start_z + z_index * step
			var screen_y := origin.y + (world_z - center.y) * pixels_per_meter
			if view_rect.size.y > 0.0 and (screen_y < view_rect.position.y or screen_y > view_rect.end.y):
				continue
			canvas.draw_set_transform(Vector2(screen_x + 5.0, screen_y), -PI * 0.5, Vector2.ONE)
			_draw_label(canvas, font, name, Vector2.ZERO, size)
			canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func draw_district_labels(
	canvas: CanvasItem,
	city: CityGenerator,
	center: Vector2,
	origin: Vector2,
	pixels_per_meter: float,
	view_rect := Rect2()
) -> void:
	if city == null or pixels_per_meter < 0.75:
		return
	var font := ThemeDB.fallback_font
	for i in range(0, CityGenerator.GRID_SIZE, 6):
		for j in range(0, CityGenerator.GRID_SIZE, 6):
			var block_position := city.block_center(i, j)
			var world := Vector2(block_position.x, block_position.z)
			var screen := origin + (world - center) * pixels_per_meter
			if view_rect.size.x > 0.0 and not view_rect.has_point(screen):
				continue
			var district := city.district_at(i, j)
			var text: String = DISTRICT_NAMES[
				clampi(district, 0, DISTRICT_NAMES.size() - 1)
			]
			canvas.draw_string(
				font,
				screen - Vector2(text.length() * 3.0, 0.0),
				text,
				HORIZONTAL_ALIGNMENT_LEFT,
				-1.0,
				15,
				DISTRICT_LABEL
			)


## Distance bar with a length chosen to stay between 42 and 130 pixels.
static func draw_scale_bar(
	canvas: CanvasItem,
	position: Vector2,
	pixels_per_meter: float,
	preferred_meters := 100.0
) -> void:
	if pixels_per_meter <= 0.0:
		return
	var meters := preferred_meters
	var pixels := meters * pixels_per_meter
	if pixels > 130.0:
		meters = 50.0
		pixels = meters * pixels_per_meter
	if pixels < 42.0:
		meters = 200.0
		pixels = meters * pixels_per_meter
	var color := MUTED
	color.a = 0.82
	canvas.draw_line(position, position + Vector2(pixels, 0.0), color, 2.0, true)
	canvas.draw_line(position + Vector2(0.0, -4.0), position + Vector2(0.0, 4.0), color, 1.5, true)
	canvas.draw_line(
		position + Vector2(pixels, -4.0),
		position + Vector2(pixels, 4.0),
		color,
		1.5,
		true
	)
	canvas.draw_string(
		ThemeDB.fallback_font,
		position + Vector2(0.0, -8.0),
		"%d m" % int(meters),
		HORIZONTAL_ALIGNMENT_LEFT,
		-1.0,
		10,
		color
	)


static func _draw_label(
	canvas: CanvasItem,
	font: Font,
	text: String,
	position: Vector2,
	font_size: int
) -> void:
	canvas.draw_string(
		font,
		position + Vector2(1.0, 1.0),
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1.0,
		font_size,
		Color(0.0, 0.0, 0.0, 0.62)
	)
	canvas.draw_string(
		font,
		position,
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1.0,
		font_size,
		STREET_LABEL
	)


static func _world_rect_to_screen(
	rect: Rect2,
	center: Vector2,
	origin: Vector2,
	pixels_per_meter: float
) -> Rect2:
	var top_left := origin + (rect.position - center) * pixels_per_meter
	return Rect2(top_left, rect.size * pixels_per_meter)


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


## The player's purchased car gets a warm gold blip instead of the cyan used by
## every other drivable car, so it is findable after parking anywhere in the
## city.
static func draw_owned_vehicle(canvas: CanvasItem, center: Vector2, size := 7.0) -> void:
	var rect := Rect2(center - Vector2(size, size) * 0.5, Vector2(size, size))
	canvas.draw_rect(rect, OWNED_CAR)
	canvas.draw_rect(rect, OUTLINE, false, 1.5)
	canvas.draw_circle(center, maxf(1.2, size * 0.18), OUTLINE)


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
	canvas.draw_circle(center, radius + 1.0, Color(0.01, 0.02, 0.03, 0.65))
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
	canvas.draw_circle(center, size * 0.9, Color(0.95, 0.98, 1.0, 0.10))
	canvas.draw_colored_polygon(points, PLAYER)
	var outline := points.duplicate()
	outline.append(points[0])
	canvas.draw_polyline(outline, OUTLINE, 1.5, true)


static func draw_north(canvas: CanvasItem, position: Vector2) -> void:
	var font := ThemeDB.fallback_font
	canvas.draw_circle(position, 10.0, Color(0.02, 0.03, 0.045, 0.72))
	canvas.draw_arc(position, 10.0, 0.0, TAU, 20, Color(0.27, 0.85, 0.75, 0.28), 1.0, true)
	canvas.draw_string(
		font,
		position + Vector2(-4.0, 4.0),
		"N",
		HORIZONTAL_ALIGNMENT_LEFT,
		-1.0,
		11,
		Color("#D8E2E8")
	)
	canvas.draw_line(position + Vector2(0.0, 5.0), position + Vector2(0.0, 8.0), MUTED, 1.0, true)


## Keeps an off-screen marker inside `rect` by clamping each screen axis.
static func clamp_to_rect(point: Vector2, rect: Rect2) -> Vector2:
	return Vector2(
		clampf(point.x, rect.position.x, rect.end.x),
		clampf(point.y, rect.position.y, rect.end.y)
	)
