class_name Minimap
extends Control
## North-up minimap anchored above the health bar.
##
## Redraws at 10 Hz, not every frame: the per-frame path is one float
## comparison. The 10 Hz draw does the node lookups and drawing. Shows the
## road grid, the active mission marker, drivable cars, the safehouse, and the
## player arrow.

const MAP_SIZE := 200.0
const RANGE_METERS := 180.0
const REFRESH_INTERVAL := 0.1
const EDGE_MARGIN := 10.0
const BOTTOM_OFFSET := 156.0

var player: PlayerController = null

var _refresh := 0.0


func _ready() -> void:
	add_to_group("minimap")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	anchor_left = 0.0
	anchor_top = 1.0
	anchor_right = 0.0
	anchor_bottom = 1.0
	offset_left = 24.0
	offset_top = -MAP_SIZE - BOTTOM_OFFSET
	offset_right = 24.0 + MAP_SIZE
	offset_bottom = -BOTTOM_OFFSET


func setup(player_ref: PlayerController) -> void:
	player = player_ref


func pixels_per_meter() -> float:
	return MAP_SIZE / RANGE_METERS


## Maps a world position to minimap-local pixels. North is up; the player is at
## the centre. Public so tests and future UI can verify marker placement.
func world_to_local(world: Vector3) -> Vector2:
	var center := _player_world()
	return Vector2(MAP_SIZE, MAP_SIZE) * 0.5 + (Vector2(world.x, world.z) - center) * pixels_per_meter()


func _process(delta: float) -> void:
	_refresh += delta
	if _refresh < REFRESH_INTERVAL:
		return
	_refresh = 0.0
	queue_redraw()


func _draw() -> void:
	var map_size := Vector2(MAP_SIZE, MAP_SIZE)
	var center := _player_world()
	var origin := map_size * 0.5
	var inner := Rect2(
		Vector2(EDGE_MARGIN, EDGE_MARGIN),
		map_size - Vector2(EDGE_MARGIN, EDGE_MARGIN) * 2.0
	)

	var view_rect := Rect2(Vector2.ZERO, map_size)
	draw_rect(view_rect, CityMap.BACKGROUND)
	var city := get_tree().get_first_node_in_group("city") as CityGenerator
	CityMap.draw_city(self, center, origin, pixels_per_meter(), city, view_rect)
	if city != null:
		CityMap.draw_buildings(self, city, center, origin, pixels_per_meter(), view_rect)
		CityMap.draw_landmarks(self, city, center, origin, pixels_per_meter(), view_rect)

	var safehouse := get_tree().get_first_node_in_group("safehouse") as Node3D
	if safehouse != null:
		var point := CityMap.clamp_to_rect(world_to_local(safehouse.global_position), inner)
		CityMap.draw_safehouse(self, point)

	for shop in service_points():
		CityMap.draw_service(self, shop["point"], shop["kind"])

	var marker := _active_marker()
	if not marker.is_empty():
		var world: Vector3 = marker["position"]
		var point := world_to_local(world)
		var clamped := CityMap.clamp_to_rect(point, inner)
		var color: Color = marker.get("color", CityMap.OBJECTIVE)
		if clamped != point:
			color.a = 0.68
		CityMap.draw_objective(self, clamped, color)

	var job := _job_marker()
	if not job.is_empty():
		var job_world: Vector3 = job["position"]
		var job_point := world_to_local(job_world)
		var job_clamped := CityMap.clamp_to_rect(job_point, inner)
		var job_color: Color = job.get("color", CityMap.OBJECTIVE)
		if job_clamped != job_point:
			job_color.a = 0.68
		CityMap.draw_objective(self, job_clamped, job_color, 5.0)

	var theft := _theft_marker()
	if not theft.is_empty():
		var theft_world: Vector3 = theft["position"]
		var theft_point := world_to_local(theft_world)
		var theft_clamped := CityMap.clamp_to_rect(theft_point, inner)
		var theft_color: Color = theft.get("color", CityMap.OBJECTIVE)
		if theft_clamped != theft_point:
			theft_color.a = 0.68
		CityMap.draw_objective(self, theft_clamped, theft_color, 5.0)

	var shakedown := _intimidation_marker()
	if not shakedown.is_empty():
		var shakedown_world: Vector3 = shakedown["position"]
		var shakedown_point := world_to_local(shakedown_world)
		var shakedown_clamped := CityMap.clamp_to_rect(shakedown_point, inner)
		var shakedown_color: Color = shakedown.get("color", CityMap.OBJECTIVE)
		if shakedown_clamped != shakedown_point:
			shakedown_color.a = 0.68
		CityMap.draw_objective(self, shakedown_clamped, shakedown_color, 5.0)

	for node in get_tree().get_nodes_in_group("cars"):
		var car := node as Node3D
		if car == null or not is_instance_valid(car):
			continue
		if player != null and is_instance_valid(player) and player.in_vehicle and player.current_car == car:
			continue
		var point := world_to_local(car.global_position)
		if inner.has_point(point):
			if car.is_in_group("owned_car"):
				CityMap.draw_owned_vehicle(self, point)
			else:
				CityMap.draw_vehicle(self, point)

	for blip in police_points():
		var point: Vector2 = blip["point"]
		var alpha := 0.68 if bool(blip["offscreen"]) else 1.0
		CityMap.draw_police(self, point, 5.5, bool(blip["roadblock"]), alpha)

	if player != null and is_instance_valid(player):
		CityMap.draw_player(self, origin, player.get_facing_yaw())

	CityMap.draw_north(self, Vector2(map_size.x * 0.5, 16.0))
	CityMap.draw_scale_bar(self, Vector2(14.0, map_size.y - 14.0), pixels_per_meter(), 50.0)
	_draw_frame(map_size)


## Thin bezel with brighter corner brackets. The map is clipped, so the frame
## is drawn inside the control rather than around it.
func _draw_frame(map_size: Vector2) -> void:
	var edge := Color(0.27, 0.85, 0.75, 0.42)
	var dark := Color(0.01, 0.015, 0.025, 0.90)
	draw_rect(Rect2(Vector2.ZERO, map_size), dark, false, 2.0)
	draw_rect(Rect2(Vector2.ONE, map_size - Vector2.ONE * 2.0), edge, false, 1.0)
	var corner := Color(0.45, 0.95, 0.85, 0.85)
	var arm := 10.0
	for corner_data in [
		[Vector2(2.0, 2.0), Vector2(1.0, 1.0)],
		[Vector2(map_size.x - 2.0, 2.0), Vector2(-1.0, 1.0)],
		[Vector2(2.0, map_size.y - 2.0), Vector2(1.0, -1.0)],
		[Vector2(map_size.x - 2.0, map_size.y - 2.0), Vector2(-1.0, -1.0)],
	]:
		var origin: Vector2 = corner_data[0]
		var direction: Vector2 = corner_data[1]
		draw_line(origin, origin + Vector2(direction.x * arm, 0.0), corner, 2.0, true)
		draw_line(origin, origin + Vector2(0.0, direction.y * arm), corner, 2.0, true)


func _player_world() -> Vector2:
	if player == null or not is_instance_valid(player):
		return Vector2.ZERO
	return Vector2(player.global_position.x, player.global_position.z)


func _active_marker() -> Dictionary:
	var mission := get_tree().get_first_node_in_group("mission")
	if mission == null or not mission.has_method("get_active_marker"):
		return {}
	return mission.get_active_marker()


## Courier drop marker. Kept separate from the mission marker so an active run
## doesn't hide the main objective on the minimap.
func _job_marker() -> Dictionary:
	var job := get_tree().get_first_node_in_group("delivery_job")
	if job == null or not job.has_method("get_active_marker"):
		return {}
	return job.get_active_marker()


## Theft target marker. It follows the stolen car until the job ends.
func _theft_marker() -> Dictionary:
	var job := get_tree().get_first_node_in_group("theft_job")
	if job == null or not job.has_method("get_active_marker"):
		return {}
	return job.get_active_marker()


## Shakedown debtor marker. It follows the mark until the job ends.
func _intimidation_marker() -> Dictionary:
	var job := get_tree().get_first_node_in_group("intimidation_job")
	if job == null or not job.has_method("get_active_marker"):
		return {}
	return job.get_active_marker()


## Walk-up shops inside the minimap window. Static services stay unclamped so
## the minimap is not permanently ringed by shop icons once the player leaves
## the plaza; the full map still shows all three. Public for tests.
func service_points() -> Array[Dictionary]:
	var points: Array[Dictionary] = []
	if get_tree() == null:
		return points
	var map_size := size
	if map_size.x <= 0.0 or map_size.y <= 0.0:
		map_size = Vector2(MAP_SIZE, MAP_SIZE)
	var inner := Rect2(
		Vector2(EDGE_MARGIN, EDGE_MARGIN),
		map_size - Vector2(EDGE_MARGIN, EDGE_MARGIN) * 2.0
	)
	for node in get_tree().get_nodes_in_group("service_points"):
		var service := node as Node3D
		if service == null or not is_instance_valid(service):
			continue
		var point := world_to_local(service.global_position)
		if not inner.has_point(point):
			continue
		points.append({
			"point": point,
			"kind": String(service.call("map_kind")),
		})
	return points


## Active police cruisers projected into minimap space. Off-screen cruisers
## clamp to the inset edge so a pursuit direction still reads. Public so tests
## can verify marker placement without reading pixels.
func police_points() -> Array[Dictionary]:
	var points: Array[Dictionary] = []
	if get_tree() == null:
		return points
	var map_size := size
	if map_size.x <= 0.0 or map_size.y <= 0.0:
		map_size = Vector2(MAP_SIZE, MAP_SIZE)
	var inner := Rect2(
		Vector2(EDGE_MARGIN, EDGE_MARGIN),
		map_size - Vector2(EDGE_MARGIN, EDGE_MARGIN) * 2.0
	)
	for node in get_tree().get_nodes_in_group("police_cruisers"):
		var cruiser := node as Node3D
		if cruiser == null or not is_instance_valid(cruiser):
			continue
		var point := world_to_local(cruiser.global_position)
		var clamped := CityMap.clamp_to_rect(point, inner)
		points.append({
			"point": clamped,
			"offscreen": clamped != point,
			"roadblock": bool(cruiser.get("roadblock_mode")),
		})
	return points
