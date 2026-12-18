class_name TrafficDebug
extends Node3D
## Developer overlay for the AI lane graph, sidewalk graph, and light state.
##
## F3 toggles it. While visible it rebuilds an ImmediateMesh at 10 Hz with the
## lane centre lines, sidewalk graph, each car's and pedestrian's remaining
## path, and a colour-coded marker per intersection. Green paths are moving,
## yellow braking, red waiting, cyan pedestrians. Nothing is built while the
## overlay is hidden, so it costs nothing in a normal session.

const REFRESH_INTERVAL := 0.1
const LANE_WIDTH := 0.16
const PATH_WIDTH := 0.24
const GRAPH_WIDTH := 0.10
const MARKER_LENGTH := 7.0
const MARKER_WIDTH := 0.5
const MARKER_HEIGHT := 0.32
const LANE_COLOR := Color(0.35, 0.85, 1.0, 0.30)
const SIDEWALK_COLOR := Color(0.38, 0.62, 1.0, 0.55)
const CROSSING_COLOR := Color(0.78, 0.55, 1.0, 0.85)
const PEDESTRIAN_COLOR := Color(0.20, 1.0, 0.95, 0.90)
const PATH_MOVING := Color(0.30, 1.0, 0.55, 0.85)
const PATH_BRAKING := Color(1.0, 0.82, 0.20, 0.95)
const PATH_WAITING := Color(1.0, 0.24, 0.20, 0.95)
const PATH_DETOUR := Color(1.0, 0.42, 0.92, 0.95)
const SIGNAL_RED := Color(1.0, 0.20, 0.16, 0.95)
const SIGNAL_YELLOW := Color(1.0, 0.82, 0.12, 0.95)
const SIGNAL_GREEN := Color(0.20, 1.0, 0.38, 0.95)

var director: TrafficDirector = null
var road_centers: Array[float] = []
var road_centers_x: Array[float] = []
var road_centers_z: Array[float] = []
var road_widths_x: Array[float] = []
var road_widths_z: Array[float] = []
var sidewalk_graph: SidewalkGraph = null

var _enabled := false
var _refresh := 0.0
var _mesh := ImmediateMesh.new()
var _instance := MeshInstance3D.new()
var _legend: Label = null


func _ready() -> void:
	add_to_group("traffic_debug")
	process_mode = Node.PROCESS_MODE_ALWAYS

	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.render_priority = 2

	_instance.name = "DebugMesh"
	_instance.mesh = _mesh
	_instance.material_override = material
	_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_instance.visible = false
	add_child(_instance)

	var layer := CanvasLayer.new()
	# Below the HUD, map, and pause layers: debug text never covers a menu.
	layer.layer = 5
	add_child(layer)
	_legend = Label.new()
	_legend.text = "AI DEBUG  (F3)\npaths: green moving · yellow braking · red waiting · magenta detour · cyan pedestrians\nsidewalks: blue · crossings: violet\nlights: left marker north-south · right marker east-west"
	_legend.position = Vector2(24, 88)
	_legend.add_theme_font_size_override("font_size", 13)
	_legend.add_theme_color_override("font_color", Color(0.85, 0.92, 1.0, 0.9))
	_legend.add_theme_color_override("font_outline_color", Color(0.01, 0.02, 0.04, 0.9))
	_legend.add_theme_constant_override("outline_size", 4)
	_legend.visible = false
	layer.add_child(_legend)

	for argument in OS.get_cmdline_user_args():
		if argument == "--traffic-debug":
			set_enabled(true)


func setup(
	director_ref: TrafficDirector,
	centers: Array[float],
	graph_ref: SidewalkGraph = null
) -> void:
	setup_axes(director_ref, centers, centers, [], [], graph_ref)


func setup_axes(
	director_ref: TrafficDirector,
	x_centers: Array[float],
	z_centers: Array[float],
	x_widths: Array[float],
	z_widths: Array[float],
	graph_ref: SidewalkGraph = null
) -> void:
	director = director_ref
	road_centers_x = x_centers.duplicate()
	road_centers_z = z_centers.duplicate()
	road_widths_x = x_widths.duplicate()
	road_widths_z = z_widths.duplicate()
	road_centers.clear()
	for value in x_centers:
		if not road_centers.has(value):
			road_centers.append(value)
	for value in z_centers:
		if not road_centers.has(value):
			road_centers.append(value)
	road_centers.sort()
	sidewalk_graph = graph_ref
	if _enabled:
		_rebuild()


func set_enabled(value: bool) -> void:
	_enabled = value
	_instance.visible = value
	_legend.visible = value
	if value:
		_rebuild()


func is_enabled() -> bool:
	return _enabled


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_traffic_debug"):
		set_enabled(not _enabled)
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not _enabled:
		return
	_refresh -= delta
	if _refresh > 0.0:
		return
	_refresh = REFRESH_INTERVAL
	_rebuild()


func _rebuild() -> void:
	_mesh.clear_surfaces()
	if director == null or road_centers_x.is_empty() or road_centers_z.is_empty():
		return

	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := CityGenerator.CITY_EXTENT
	var y := 0.18

	for index in road_centers_z.size():
		var road: float = road_centers_z[index]
		var lane := TrafficCar.LANE_OFFSET
		if index < road_widths_z.size():
			lane = clampf(road_widths_z[index] * 0.214, 2.5, 3.3)
		for side in [-lane, lane]:
			_quad(
				Vector3(-half, y, road + side),
				Vector3(half, y, road + side),
				LANE_WIDTH,
				LANE_COLOR
			)
	for index in road_centers_x.size():
		var road: float = road_centers_x[index]
		var lane := TrafficCar.LANE_OFFSET
		if index < road_widths_x.size():
			lane = clampf(road_widths_x[index] * 0.214, 2.5, 3.3)
		for side in [-lane, lane]:
			_quad(
				Vector3(road + side, y, -half),
				Vector3(road + side, y, half),
				LANE_WIDTH,
				LANE_COLOR
			)

	if sidewalk_graph != null:
		var graph_y := 0.17
		for id in sidewalk_graph.node_count():
			var from := sidewalk_graph.point(id)
			from.y = graph_y
			for neighbor in sidewalk_graph.astar.get_point_connections(id):
				if int(neighbor) <= id:
					continue
				var to := sidewalk_graph.point(int(neighbor))
				to.y = graph_y
				var color := (
					CROSSING_COLOR
					if sidewalk_graph.is_crossing(id, int(neighbor))
					else SIDEWALK_COLOR
				)
				_quad(from, to, GRAPH_WIDTH, color)

	for x in road_centers_x.size():
		for z in road_centers_z.size():
			var key := Vector2i(x, z)
			var center := Vector3(road_centers_x[x], MARKER_HEIGHT, road_centers_z[z])
			_quad(
				center + Vector3(-2.4, 0, 0),
				center + Vector3(-2.4, 0, MARKER_LENGTH),
				MARKER_WIDTH,
				_signal_color(director.light_state(key, Vector3.FORWARD))
			)
			_quad(
				center + Vector3(2.4, 0, -MARKER_LENGTH * 0.5),
				center + Vector3(2.4, 0, MARKER_LENGTH * 0.5),
				MARKER_WIDTH,
				_signal_color(director.light_state(key, Vector3.RIGHT))
			)

	for node in get_tree().get_nodes_in_group("traffic"):
		var car := node as TrafficCar
		if car == null:
			continue
		var leg := car.debug_leg()
		var color := PATH_MOVING
		if leg["detour"]:
			color = PATH_DETOUR
		elif leg["waiting"]:
			color = PATH_WAITING
		elif leg["braking"]:
			color = PATH_BRAKING
		var from := car.global_position + Vector3.UP * 0.2
		for point in leg["path"]:
			_quad(from, point + Vector3.UP * 0.2, PATH_WIDTH, color)
			from = point + Vector3.UP * 0.2

	for node in get_tree().get_nodes_in_group("pedestrians"):
		var pedestrian := node as Pedestrian
		if pedestrian == null:
			continue
		var from := pedestrian.global_position + Vector3.UP * 0.22
		for point in pedestrian.debug_path():
			var next := point + Vector3.UP * 0.22
			_quad(from, next, PATH_WIDTH, PEDESTRIAN_COLOR)
			from = next
	_mesh.surface_end()


func _signal_color(state: int) -> Color:
	match state:
		TrafficDirector.LIGHT_GREEN:
			return SIGNAL_GREEN
		TrafficDirector.LIGHT_YELLOW:
			return SIGNAL_YELLOW
		_:
			return SIGNAL_RED


## Adds a flat, camera-independent strip between two points as two triangles.
func _quad(from: Vector3, to: Vector3, width: float, color: Color) -> void:
	var span := to - from
	span.y = 0.0
	if span.length_squared() < 0.0001:
		return
	var side := Vector3(-span.z, 0.0, span.x).normalized() * width * 0.5
	var a := from - side
	var b := from + side
	var c := to + side
	var d := to - side

	_mesh.surface_set_color(color)
	_mesh.surface_add_vertex(a)
	_mesh.surface_add_vertex(b)
	_mesh.surface_add_vertex(c)
	_mesh.surface_set_color(color)
	_mesh.surface_add_vertex(a)
	_mesh.surface_add_vertex(c)
	_mesh.surface_add_vertex(d)
