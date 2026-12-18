class_name SidewalkGraph
extends RefCounted
## Deterministic sidewalk and crosswalk graph derived from the city block grid.
##
## Each block contributes four corner nodes 1.5 m inside its slab. Ring edges
## connect those corners around the block. Crossing edges exist only where the
## city paints a crosswalk, so a route between two blocks always crosses at an
## intersection instead of jaywalking.
##
## The graph is built once by CityGenerator and shared by every pedestrian. It
## uses no randomness: the same block layout always produces the same nodes,
## edges, and A* paths.

const NODE_INSET := 1.5
const SIDEWALK_Y := 0.12
const ROAD_Y := 0.0
const CORNER_OFFSETS := [
	Vector3(-1.0, 0.0, -1.0),
	Vector3(1.0, 0.0, -1.0),
	Vector3(1.0, 0.0, 1.0),
	Vector3(-1.0, 0.0, 1.0),
]

var astar := AStar3D.new()
var points: Array[Vector3] = []
var block_centers: Array[Vector3] = []
## Crossing edges keyed by Vector2i(min_id, max_id).
var crossing_edges: Dictionary = {}
var edge_count := 0

var _grid_size := 0
var _block_size := 0.0
var _pitch := 0.0
var _radius := 0.0
var _origin_offset := 0.0
var _block_nodes: Array = []
## Irregular layout tables. Empty for the legacy uniform `build`.
var _layout_centers_x: Array[float] = []
var _layout_centers_z: Array[float] = []
var _layout_half_x: Array[float] = []
var _layout_half_z: Array[float] = []
var _layout_rects: Array[Rect2] = []


## Builds the real city graph from per-block footprints. The plan already
## carries an X and a Z centre and size per block, so corners sit 1.5 m inside
## each slab and crossings still meet only at the painted intersections.
func build_layout(block_rects: Array[Rect2], grid_size: int) -> void:
	astar.clear()
	points.clear()
	block_centers.clear()
	crossing_edges.clear()
	_block_nodes.clear()
	edge_count = 0
	_grid_size = grid_size
	_block_size = 0.0
	_pitch = 0.0
	_radius = 0.0
	_origin_offset = 0.0
	_layout_centers_x.clear()
	_layout_centers_z.clear()
	_layout_half_x.clear()
	_layout_half_z.clear()
	_layout_rects.clear()

	if block_rects.size() != grid_size * grid_size:
		return
	for i in grid_size:
		var column: Array = []
		for j in grid_size:
			var rect := block_rects[i * grid_size + j]
			_layout_rects.append(rect)
			var center_2d := rect.get_center()
			if j == 0:
				_layout_centers_x.append(center_2d.x)
				_layout_half_x.append(rect.size.x * 0.5)
			if i == 0:
				_layout_centers_z.append(center_2d.y)
				_layout_half_z.append(rect.size.y * 0.5)
			var center := Vector3(center_2d.x, SIDEWALK_Y, center_2d.y)
			block_centers.append(center)
			var radius_x := rect.size.x * 0.5 - NODE_INSET
			var radius_z := rect.size.y * 0.5 - NODE_INSET

			var ids: Array[int] = []
			for corner in 4:
				var corner_offset: Vector3 = CORNER_OFFSETS[corner]
				var point := center + Vector3(
					corner_offset.x * radius_x, 0.0,
					corner_offset.z * radius_z
				)
				var id := points.size()
				points.append(point)
				astar.add_point(id, point)
				ids.append(id)
			column.append(ids)

			_connect(ids[0], ids[1])
			_connect(ids[1], ids[2])
			_connect(ids[2], ids[3])
			_connect(ids[3], ids[0])
		_block_nodes.append(column)

	_connect_crossings(grid_size)


func build(road_centers: Array[float], grid_size: int, block_size: float, pitch: float) -> void:
	astar.clear()
	points.clear()
	block_centers.clear()
	crossing_edges.clear()
	_block_nodes.clear()
	edge_count = 0
	_layout_centers_x.clear()
	_layout_centers_z.clear()
	_layout_half_x.clear()
	_layout_half_z.clear()
	_layout_rects.clear()
	_grid_size = grid_size
	_block_size = block_size
	_pitch = pitch
	_radius = block_size * 0.5 - NODE_INSET
	# Derive the block origin from the outermost road centre so the graph stays
	# aligned if the road layout changes. Falls back to the grid formula when the
	# caller has no road data.
	_origin_offset = (grid_size - 1) * pitch * 0.5
	if not road_centers.is_empty():
		var sorted := road_centers.duplicate()
		sorted.sort()
		_origin_offset = float(sorted[sorted.size() - 1]) + pitch * 0.5

	for i in grid_size:
		var column: Array = []
		for j in grid_size:
			var center := Vector3(i * pitch - _origin_offset, SIDEWALK_Y, j * pitch - _origin_offset)
			block_centers.append(center)

			var ids: Array[int] = []
			for corner in 4:
				var point: Vector3 = center + CORNER_OFFSETS[corner] * _radius
				var id := points.size()
				points.append(point)
				astar.add_point(id, point)
				ids.append(id)
			column.append(ids)

			# Ring sidewalk around the block.
			_connect(ids[0], ids[1])
			_connect(ids[1], ids[2])
			_connect(ids[2], ids[3])
			_connect(ids[3], ids[0])
		_block_nodes.append(column)

	for i in grid_size:
		_layout_centers_x.append(i * pitch - _origin_offset)
		_layout_centers_z.append(i * pitch - _origin_offset)
		_layout_half_x.append(block_size * 0.5)
		_layout_half_z.append(block_size * 0.5)
	_connect_crossings(grid_size)


func _connect_crossings(grid_size: int) -> void:
	for i in grid_size:
		for j in grid_size:
			if i + 1 < grid_size:
				var left: Array = _block_nodes[i][j]
				var right: Array = _block_nodes[i + 1][j]
				# Crossings across the north-south road between the pair.
				if j > 0:
					_connect(left[1], right[0], {
						"intersection": Vector2i(i, j - 1),
						"axis": Vector3.RIGHT,
					})
				if j < grid_size - 1:
					_connect(left[2], right[3], {
						"intersection": Vector2i(i, j),
						"axis": Vector3.RIGHT,
					})
			if j + 1 < grid_size:
				var top: Array = _block_nodes[i][j]
				var bottom: Array = _block_nodes[i][j + 1]
				# Crossings across the east-west road between the pair.
				if i > 0:
					_connect(top[3], bottom[0], {
						"intersection": Vector2i(i - 1, j),
						"axis": Vector3.BACK,
					})
				if i < grid_size - 1:
					_connect(top[2], bottom[1], {
						"intersection": Vector2i(i, j),
						"axis": Vector3.BACK,
					})


func node_count() -> int:
	return points.size()


## Block index owning a graph node. Each block contributes four corner nodes
## in a fixed order, so the division is exact and needs no lookup table.
func block_of_node(id: int) -> int:
	if id < 0 or id >= points.size():
		return -1
	return id / 4


## Block index containing a world position, using the same plan tables as
## [method sidewalk_height]. Trip planning uses this to reject errands on the
## walker's current block without a nearest-node search.
func block_of_position(position: Vector3) -> int:
	if _grid_size <= 0:
		return -1
	if _layout_centers_x.size() == _grid_size and _layout_centers_z.size() == _grid_size:
		var i := _nearest_layout_index(_layout_centers_x, position.x)
		var j := _nearest_layout_index(_layout_centers_z, position.z)
		return i * _grid_size + j
	var i := clampi(roundi((position.x + _origin_offset) / _pitch), 0, _grid_size - 1)
	var j := clampi(roundi((position.z + _origin_offset) / _pitch), 0, _grid_size - 1)
	return i * _grid_size + j


func _nearest_layout_index(centers: Array[float], value: float) -> int:
	var best := 0
	var best_distance := INF
	for index in centers.size():
		var distance := absf(centers[index] - value)
		if distance < best_distance:
			best_distance = distance
			best = index
	return best


func point(id: int) -> Vector3:
	if id < 0 or id >= points.size():
		return Vector3.ZERO
	return points[id]


func block_node(i: int, j: int, corner: int) -> int:
	if i < 0 or j < 0 or i >= _grid_size or j >= _grid_size or corner < 0 or corner > 3:
		return -1
	return int((_block_nodes[i][j] as Array)[corner])


func nearest_node(position: Vector3) -> int:
	var best := -1
	var best_distance := INF
	for id in points.size():
		var dx := points[id].x - position.x
		var dz := points[id].z - position.z
		var distance := dx * dx + dz * dz
		if distance < best_distance:
			best_distance = distance
			best = id
	return best


func find_path(from: int, to: int) -> Array[int]:
	var result: Array[int] = []
	if from < 0 or to < 0 or from >= points.size() or to >= points.size():
		return result
	result.assign(astar.get_id_path(from, to))
	return result


## Returns the crossing metadata for an edge, or an empty dictionary for a
## sidewalk ring edge.
func crossing_info(a: int, b: int) -> Dictionary:
	return crossing_edges.get(_edge_key(a, b), {})


func is_crossing(a: int, b: int) -> bool:
	return crossing_edges.has(_edge_key(a, b))


## Height a pedestrian's feet should follow: the raised slab over a block, the
## road surface everywhere else.
func sidewalk_height(position: Vector3) -> float:
	if _grid_size <= 0:
		return ROAD_Y
	if _layout_centers_x.size() == _grid_size and _layout_centers_z.size() == _grid_size:
		var i := _nearest_layout_index(_layout_centers_x, position.x)
		var j := _nearest_layout_index(_layout_centers_z, position.z)
		var center := block_centers[i * _grid_size + j]
		if (
			absf(position.x - center.x) <= _layout_half_x[i]
			and absf(position.z - center.z) <= _layout_half_z[j]
		):
			return SIDEWALK_Y
		return ROAD_Y
	var i := clampi(roundi((position.x + _origin_offset) / _pitch), 0, _grid_size - 1)
	var j := clampi(roundi((position.z + _origin_offset) / _pitch), 0, _grid_size - 1)
	var center := block_centers[i * _grid_size + j]
	var half := _block_size * 0.5
	if absf(position.x - center.x) <= half and absf(position.z - center.z) <= half:
		return SIDEWALK_Y
	return ROAD_Y


## True when every node can be reached from node 0. Tests use this to catch a
## missing crossing that would strand pedestrians on an island.
func is_connected_graph() -> bool:
	if points.is_empty():
		return false
	var seen := {0: true}
	var queue: Array[int] = [0]
	while not queue.is_empty():
		var id: int = queue.pop_back()
		for neighbor in astar.get_point_connections(id):
			if not seen.has(neighbor):
				seen[neighbor] = true
				queue.append(int(neighbor))
	return seen.size() == points.size()


func _connect(a: int, b: int, info: Dictionary = {}) -> void:
	if a < 0 or b < 0 or a == b or astar.are_points_connected(a, b):
		return
	astar.connect_points(a, b, true)
	edge_count += 1
	if not info.is_empty():
		crossing_edges[_edge_key(a, b)] = info


func _edge_key(a: int, b: int) -> Vector2i:
	return Vector2i(mini(a, b), maxi(a, b))
