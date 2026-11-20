class_name CityGenerator
extends Node3D
## Builds the vertical-slice city from primitives with a deterministic seed.
##
## Static block content (sidewalks, buildings, curbs, streetlights, neon) is
## described once as immutable block data. [CityStreamer] clips that data into
## 128 m cells and attaches the cells around the player. Ground, lane paint,
## signals, the sidewalk graph, and gameplay actors are global: they are never
## unloaded, so traffic and missions survive cell boundaries.
##
## Gameplay is wired by main.gd.

const GRID_SIZE := 5
const BLOCK_SIZE := 40.0
const ROAD_WIDTH := 14.0
const PITCH := BLOCK_SIZE + ROAD_WIDTH
const SEED := 20261114
const TRAFFIC_COUNT := 14
const PEDESTRIAN_COUNT := 14

## Streaming grid. The slice footprint is exactly 2×2 cells.
const CELL_SIZE := 128.0
const CITY_EXTENT := 128.0

const CarScene := preload("res://scenes/vehicles/car.tscn")
const TrafficCarScript := preload("res://scripts/ai/traffic_car.gd")
const TrafficDirectorScript := preload("res://scripts/ai/traffic_director.gd")
const TrafficSignalsScript := preload("res://scripts/ai/traffic_signals.gd")
const TrafficDebugScript := preload("res://scripts/ai/traffic_debug.gd")
const SidewalkGraphScript := preload("res://scripts/ai/sidewalk_graph.gd")
const PedestrianScript := preload("res://scripts/ai/pedestrian.gd")
const CityStreamerScript := preload("res://scripts/world/city_streamer.gd")

const BUILDING_COLORS := [
	Color(0.34, 0.35, 0.39),
	Color(0.28, 0.30, 0.35),
	Color(0.42, 0.38, 0.34),
	Color(0.24, 0.26, 0.31),
	Color(0.33, 0.40, 0.45),
	Color(0.39, 0.33, 0.31),
]
const NEON_COLORS := [Color("#45E0D0"), Color("#FF4FA3"), Color("#FFB25E")]
const TRAFFIC_COLORS := [
	Color(0.55, 0.55, 0.58),
	Color(0.30, 0.33, 0.40),
	Color(0.48, 0.15, 0.16),
	Color(0.16, 0.30, 0.36),
	Color(0.58, 0.48, 0.28),
]
const JACKET_COLORS := [
	Color(0.20, 0.24, 0.32),
	Color(0.35, 0.22, 0.20),
	Color(0.22, 0.32, 0.26),
	Color(0.42, 0.36, 0.24),
	Color(0.15, 0.15, 0.18),
]

var rng := RandomNumberGenerator.new()
var road_centers: Array[float] = []
var sidewalk_graph: SidewalkGraph = null
var building_bounds: Array[AABB] = []
var cells: Node3D = null
var streamer: CityStreamer = null

var _materials: Dictionary = {}
var _building_materials: Dictionary = {}
var _blocks: Array[Dictionary] = []
var _cell_coords: Array[Vector2i] = []
var _traffic_director: TrafficDirector = null


func generate() -> void:
	rng.seed = SEED
	road_centers = _compute_road_centers()
	_cell_coords = _compute_cell_coords()
	_create_materials()
	_build_block_specs()

	sidewalk_graph = SidewalkGraphScript.new()
	sidewalk_graph.build(road_centers, GRID_SIZE, BLOCK_SIZE, PITCH)

	_create_ground()
	cells = Node3D.new()
	cells.name = "Cells"
	add_child(cells)
	_create_lane_markings()

	_traffic_director = TrafficDirectorScript.new()
	_traffic_director.name = "TrafficDirector"
	add_child(_traffic_director)

	var signals: TrafficSignals = TrafficSignalsScript.new()
	signals.name = "TrafficSignals"
	add_child(signals)
	signals.setup(_traffic_director, road_centers)

	var traffic_debug: TrafficDebug = TrafficDebugScript.new()
	traffic_debug.name = "TrafficDebug"
	add_child(traffic_debug)
	traffic_debug.setup(_traffic_director, road_centers, sidewalk_graph)

	_spawn_drivable_cars()
	_spawn_traffic()
	_spawn_pedestrians()
	print(
		"[City] Generated %d×%d blocks across %d cells, %d road lines"
		% [GRID_SIZE, GRID_SIZE, _cell_coords.size(), road_centers.size()]
	)


## Creates the streamer and cold-loads the cells around the spawn point before
## the first frame. Boundary crossings after this are asynchronous.
func start_streaming(player_ref: Node3D) -> CityStreamer:
	streamer = CityStreamerScript.new()
	streamer.name = "Streamer"
	streamer.setup(self, player_ref)
	add_child(streamer)
	streamer.load_initial()
	return streamer


func _compute_road_centers() -> Array[float]:
	var centers: Array[float] = []
	var offset := (GRID_SIZE - 1) * PITCH * 0.5
	for i in GRID_SIZE - 1:
		centers.append(-offset + i * PITCH + PITCH * 0.5)
	return centers


func _compute_cell_coords() -> Array[Vector2i]:
	var coords: Array[Vector2i] = []
	var min_cell := floori(-CITY_EXTENT / CELL_SIZE)
	var max_cell := ceili(CITY_EXTENT / CELL_SIZE) - 1
	for x in range(min_cell, max_cell + 1):
		for z in range(min_cell, max_cell + 1):
			coords.append(Vector2i(x, z))
	return coords


func _block_center(i: int, j: int) -> Vector3:
	var offset := (GRID_SIZE - 1) * PITCH * 0.5
	return Vector3(i * PITCH - offset, 0.0, j * PITCH - offset)


## Buildings and ambient spawns share the same deterministic stream as the
## original slice, so the streaming refactor does not reshuffle traffic. Every
## random decision happens once here, before any cell can be requested; load
## order therefore cannot change the city.
func _build_block_specs() -> void:
	_blocks.clear()
	building_bounds.clear()
	for i in GRID_SIZE:
		for j in GRID_SIZE:
			var center := _block_center(i, j)
			var buildings := _plan_buildings(center, i, j)
			_blocks.append({
				"center": center,
				"sidewalk": Rect2(
					center.x - BLOCK_SIZE * 0.5,
					center.z - BLOCK_SIZE * 0.5,
					BLOCK_SIZE,
					BLOCK_SIZE
				),
				"curbs": _block_curbs(center),
				"buildings": buildings,
				"streetlight": center + Vector3(-18.5, 0.0, 18.5),
				"neon": _plan_neon(buildings),
			})


func _plan_buildings(center: Vector3, i: int, j: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var offsets := [Vector2(-8, -8), Vector2(8, -8), Vector2(-8, 8), Vector2(8, 8)]
	var chosen: Array[int] = []

	for quadrant in 4:
		if rng.randf() < 0.82:
			chosen.append(quadrant)
	if chosen.is_empty():
		chosen.append(rng.randi_range(0, 3))

	for quadrant in chosen:
		var foot: Vector2 = Vector2(center.x, center.z) + offsets[quadrant]
		var width := rng.randf_range(12.0, 15.0)
		var depth := rng.randf_range(12.0, 15.0)
		var height := rng.randf_range(8.0, 34.0)

		# One deliberate landmark for orientation.
		if i == 2 and j == 2 and quadrant == 1:
			width = 15.0
			depth = 15.0
			height = 52.0

		var color: Color = BUILDING_COLORS[rng.randi_range(0, BUILDING_COLORS.size() - 1)]
		var size := Vector3(width, height, depth)
		var base_center := Vector3(foot.x, 0.12, foot.y)
		result.append({"center": base_center, "size": size, "color": color})
		building_bounds.append(AABB(
			base_center - Vector3(width * 0.5, 0.0, depth * 0.5),
			Vector3(width, height, depth)
		))

	return result


func _plan_neon(buildings: Array[Dictionary]) -> Dictionary:
	if buildings.is_empty() or rng.randf() >= 0.35:
		return {}

	var tallest: Dictionary = buildings[0]
	for building in buildings:
		if (building["size"] as Vector3).y > (tallest["size"] as Vector3).y:
			tallest = building

	var building_size: Vector3 = tallest["size"]
	var center: Vector3 = tallest["center"]
	var color: Color = NEON_COLORS[rng.randi_range(0, NEON_COLORS.size() - 1)]
	return {
		"center": center + Vector3(0, building_size.y * 0.72, 0),
		"size": Vector3(building_size.x + 0.25, 0.35, building_size.z + 0.25),
		"color": color,
	}

## Materials

func _create_materials() -> void:
	_materials["asphalt"] = _make_material(Color("#23262D"), 0.65, 0.0)
	_materials["sidewalk"] = _make_material(Color("#6A6861"), 0.9, 0.0)
	_materials["curb"] = _make_material(Color("#8C897E"), 0.9, 0.0)
	_materials["lane"] = _make_material(Color("#DCD8CB"), 0.75, 0.0)
	_materials["centerline"] = _make_material(Color("#D8A63A"), 0.75, 0.0)
	_materials["metal"] = _make_material(Color("#43505A"), 0.4, 0.7)
	# Pre-create every building colour so cells only ever share materials.
	for color in BUILDING_COLORS:
		_building_material(color)


func get_materials() -> Dictionary:
	return _materials


func get_building_materials() -> Dictionary:
	return _building_materials


func _make_material(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material


func _building_material(color: Color) -> StandardMaterial3D:
	var key := color.to_html()
	if _building_materials.has(key):
		return _building_materials[key]
	var material := _make_material(color, 0.85, 0.0)
	_building_materials[key] = material
	return material


## Block data

func _block_curbs(center: Vector3) -> Array[Rect2]:
	var thickness := 0.3
	var half := BLOCK_SIZE * 0.5
	var edge := half - thickness * 0.5
	var rects: Array[Rect2] = []
	rects.append(Rect2(center.x - half, center.z - edge - thickness * 0.5, BLOCK_SIZE, thickness))
	rects.append(Rect2(center.x - half, center.z + edge - thickness * 0.5, BLOCK_SIZE, thickness))
	rects.append(Rect2(center.x - edge - thickness * 0.5, center.z - half, thickness, BLOCK_SIZE))
	rects.append(Rect2(center.x + edge - thickness * 0.5, center.z - half, thickness, BLOCK_SIZE))
	return rects


## Cell planning

func cell_rect(coord: Vector2i) -> Rect2:
	return Rect2(
		Vector2(coord.x * CELL_SIZE, coord.y * CELL_SIZE),
		Vector2(CELL_SIZE, CELL_SIZE)
	)


func cell_coord_at(position: Vector3) -> Vector2i:
	return Vector2i(
		floori(position.x / CELL_SIZE),
		floori(position.z / CELL_SIZE)
	)


## Distance from a world XZ point to a cell's axis-aligned bounds. Zero when
## the point is inside the cell.
func cell_distance(coord: Vector2i, point: Vector2) -> float:
	var rect := cell_rect(coord)
	var closest := Vector2(
		clampf(point.x, rect.position.x, rect.end.x),
		clampf(point.y, rect.position.y, rect.end.y)
	)
	return point.distance_to(closest)


func city_cell_coords() -> Array[Vector2i]:
	return _cell_coords


## Pure, thread-safe clip of the immutable block data to one cell. Called on
## worker threads by [CityStreamer]; creates no nodes or resources.
func plan_cell(coord: Vector2i) -> CityCellPlan:
	var plan := CityCellPlan.new()
	plan.coord = coord
	plan.rect = cell_rect(coord)

	for block in _blocks:
		var sidewalk: Rect2 = block["sidewalk"]
		var slab := sidewalk.intersection(plan.rect)
		if slab.has_area():
			plan.slabs.append(slab)

		var curbs: Array = block["curbs"]
		for curb in curbs:
			var curb_rect: Rect2 = curb
			var clipped := curb_rect.intersection(plan.rect)
			if clipped.has_area():
				plan.curbs.append(_curb_transform(clipped))

		var buildings: Array = block["buildings"]
		for building in buildings:
			var base: Vector3 = building["center"]
			if plan.rect.has_point(Vector2(base.x, base.z)):
				plan.buildings.append(building)

		var streetlight: Vector3 = block["streetlight"]
		if plan.rect.has_point(Vector2(streetlight.x, streetlight.z)):
			plan.streetlights.append(streetlight)

		var neon: Dictionary = block["neon"]
		if not neon.is_empty():
			var neon_center: Vector3 = neon["center"]
			if plan.rect.has_point(Vector2(neon_center.x, neon_center.z)):
				plan.neon.append(neon)

	return plan


func _curb_transform(rect: Rect2) -> Transform3D:
	var size := Vector3(rect.size.x, 0.16, rect.size.y)
	var center := Vector3(rect.get_center().x, 0.08, rect.get_center().y)
	return Transform3D(Basis.IDENTITY.scaled(size), center)


## Static world

func _create_ground() -> void:
	var body := StaticBody3D.new()
	body.name = "Ground"
	body.position = Vector3(0, -0.1, 0)
	body.collision_layer = 1
	body.collision_mask = 0

	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	# Keep the visual top at y=0, matching the collision shape. The old slab
	# was 0.4 m tall above the collision surface, which buried the sidewalks,
	# lane paint, and vehicle wheels.
	box.size = Vector3(700, 0.2, 700)
	mesh.mesh = box
	mesh.material_override = _materials["asphalt"]
	body.add_child(mesh)

	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(700, 0.2, 700)
	collision.shape = shape
	body.add_child(collision)

	add_child(body)
	body.add_to_group("world")


func _create_lane_markings() -> void:
	_create_center_lines()
	_create_edge_lines()
	_create_crosswalks()


func _create_center_lines() -> void:
	var transforms: Array[Transform3D] = []
	for z in road_centers:
		for segment in _lane_segments():
			var length: float = segment.y - segment.x
			var middle: float = (segment.x + segment.y) * 0.5
			for offset in [-0.14, 0.14]:
				transforms.append(_box_transform(Vector3(middle, 0.018, z + offset), Vector3(length, 0.02, 0.12)))
	for x in road_centers:
		for segment in _lane_segments():
			var length: float = segment.y - segment.x
			var middle: float = (segment.x + segment.y) * 0.5
			for offset in [-0.14, 0.14]:
				transforms.append(_box_transform(Vector3(x + offset, 0.018, middle), Vector3(0.12, 0.02, length)))
	_add_multimesh("CenterLines", BoxMesh.new(), transforms, _materials["centerline"])


func _create_edge_lines() -> void:
	var transforms: Array[Transform3D] = []
	var offset := 6.15
	for z in road_centers:
		for segment in _lane_segments():
			var length: float = segment.y - segment.x
			var middle: float = (segment.x + segment.y) * 0.5
			for side in [-1.0, 1.0]:
				transforms.append(_box_transform(Vector3(middle, 0.016, z + side * offset), Vector3(length, 0.02, 0.1)))
	for x in road_centers:
		for segment in _lane_segments():
			var length: float = segment.y - segment.x
			var middle: float = (segment.x + segment.y) * 0.5
			for side in [-1.0, 1.0]:
				transforms.append(_box_transform(Vector3(x + side * offset, 0.016, middle), Vector3(0.1, 0.02, length)))
	_add_multimesh("EdgeLines", BoxMesh.new(), transforms, _materials["lane"])


## Paint runs between crossings, not through them. Each intersection reserves
## its crosswalk band plus a small apron on both sides.
func _lane_segments() -> Array[Vector2]:
	var centers := road_centers.duplicate()
	centers.sort()
	var edges: Array[float] = [-CITY_EXTENT]
	for center in centers:
		edges.append(center - 9.3)
		edges.append(center + 9.3)
	edges.append(CITY_EXTENT)

	var segments: Array[Vector2] = []
	for index in range(0, edges.size() - 1, 2):
		var start := edges[index]
		var end := edges[index + 1]
		if end - start > 1.0:
			segments.append(Vector2(start, end))
	return segments


func _create_crosswalks() -> void:
	var transforms: Array[Transform3D] = []
	var stripe_size := Vector3(2.2, 0.02, 0.45)
	for x in road_centers:
		for z in road_centers:
			for side in [-1.0, 1.0]:
				var band_x: float = x + side * 8.2
				for step in range(-6, 7):
					transforms.append(_box_transform(Vector3(band_x, 0.02, z + step * 1.0), stripe_size))
				var band_z: float = z + side * 8.2
				for step in range(-6, 7):
					transforms.append(_box_transform(Vector3(x + step * 1.0, 0.02, band_z), stripe_size, PI * 0.5))
	_add_multimesh("Crosswalks", BoxMesh.new(), transforms, _materials["lane"])


func _box_transform(position: Vector3, size: Vector3, yaw := 0.0) -> Transform3D:
	var basis := Basis(Vector3.UP, yaw).scaled(size)
	return Transform3D(basis, position)


func _add_multimesh(node_name: String, mesh: Mesh, transforms: Array[Transform3D], material: Material) -> void:
	if transforms.is_empty():
		return
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for index in transforms.size():
		multimesh.set_instance_transform(index, transforms[index])
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multimesh
	instance.material_override = material
	add_child(instance)


## Actors

func _spawn_drivable_cars() -> void:
	var specs := [
		{"position": Vector3(-8, 0.05, 27), "rotation": PI * 0.5, "color": Color("#8E2F33")},
		{"position": Vector3(27, 0.05, -40), "rotation": 0.0, "color": Color("#2E4A5C")},
		{"position": Vector3(-27, 0.05, 60), "rotation": PI, "color": Color("#B08A3E")},
	]

	for spec in specs:
		var car: Car = CarScene.instantiate() as Car
		if car == null:
			continue
		car.position = spec["position"]
		car.rotation.y = spec["rotation"]
		car.body_color = spec["color"]
		add_child(car)


func _spawn_traffic() -> void:
	for index in TRAFFIC_COUNT:
		var horizontal := index % 2 == 0
		var direction_sign := 1.0 if rng.randf() < 0.5 else -1.0
		var road: float = road_centers[rng.randi_range(0, road_centers.size() - 1)]
		var direction: Vector3
		var start: Vector3
		var edge := CITY_EXTENT + 2.0

		if horizontal:
			var lane_z := road + 3.0 * direction_sign
			start = Vector3(rng.randf_range(-edge, edge), 0.05, lane_z)
			direction = Vector3(direction_sign, 0, 0)
		else:
			var lane_x := road - 3.0 * direction_sign
			start = Vector3(lane_x, 0.05, rng.randf_range(-edge, edge))
			direction = Vector3(0, 0, direction_sign)

		var color: Color = TRAFFIC_COLORS[rng.randi_range(0, TRAFFIC_COLORS.size() - 1)]
		var driver_color: Color = JACKET_COLORS[rng.randi_range(0, JACKET_COLORS.size() - 1)]
		var car: TrafficCar = TrafficCarScript.new()
		car.road_centers = road_centers
		car.director = _traffic_director
		car.sidewalk_graph = sidewalk_graph
		car.driver_color = driver_color
		car.setup(direction, start, rng.randf_range(9.0, 13.0), color)
		add_child(car)


func _spawn_pedestrians() -> void:
	var blocks: Array[Vector2i] = []
	for i in GRID_SIZE:
		for j in GRID_SIZE:
			blocks.append(Vector2i(i, j))

	var count := mini(PEDESTRIAN_COUNT, blocks.size())
	for index in count:
		var pick := rng.randi_range(0, blocks.size() - 1)
		var cell: Vector2i = blocks[pick]
		blocks.remove_at(pick)
		var corner := rng.randi_range(0, 3)
		var start_node := sidewalk_graph.block_node(cell.x, cell.y, corner)
		var color: Color = JACKET_COLORS[rng.randi_range(0, JACKET_COLORS.size() - 1)]
		var pedestrian: Pedestrian = PedestrianScript.new()
		pedestrian.setup(
			sidewalk_graph,
			start_node,
			rng.randf_range(1.2, 1.8),
			color,
			SEED + index * 7919 + start_node * 131
		)
		add_child(pedestrian)
