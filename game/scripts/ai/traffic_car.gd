class_name TrafficCar
extends Vehicle
## Ambient traffic that can also be carjacked.
##
## While unoccupied it follows lane waypoints through a small road graph, turns
## at intersections, stops at signals, reserves intersections to avoid gridlock,
## and wraps at the city edge. Once the player enters, the AI path and sensor are
## released, the driver is ejected as a fleeing pedestrian, and the same shared
## [Vehicle] driving loop used by parked cars takes over.

const PedestrianScript := preload("res://scripts/ai/pedestrian.gd")

## Pre-baked paint variants. Palette packing collapses each car to three
## surfaces, so 48 ambient cars cost a fraction of the old box-car draw calls.
const SEDAN_SILVER := preload(
	"res://assets/third_party/tevy/family_sedan/traffic_silver.glb"
)
const SEDAN_GRAPHITE := preload(
	"res://assets/third_party/tevy/family_sedan/traffic_graphite.glb"
)
const SEDAN_RED := preload(
	"res://assets/third_party/tevy/family_sedan/traffic_red.glb"
)
const SEDAN_TEAL := preload(
	"res://assets/third_party/tevy/family_sedan/traffic_teal.glb"
)
const SEDAN_GOLD := preload(
	"res://assets/third_party/tevy/family_sedan/traffic_gold.glb"
)
const SEDAN_VARIANTS := [
	{"color": Color(0.55, 0.55, 0.58), "scene": SEDAN_SILVER},
	{"color": Color(0.30, 0.33, 0.40), "scene": SEDAN_GRAPHITE},
	{"color": Color(0.48, 0.15, 0.16), "scene": SEDAN_RED},
	{"color": Color(0.16, 0.30, 0.36), "scene": SEDAN_TEAL},
	{"color": Color(0.58, 0.48, 0.28), "scene": SEDAN_GOLD},
]

const LANE_OFFSET := 3.0
const SENSOR_LENGTH := 9.0
## The driver bust is only legible through the glass up close. Hiding it past
## this range removes one draw call per distant traffic car without changing
## the carjack path: the player is always inside the range when they can reach
## the door.
const DRIVER_VISIBLE_RANGE := 60.0
## A car's cast shadow and emissive lamp plates are sub-pixel well before the
## 220 m visibility ring, but each one costs a draw (and the shadow a full
## second pass over the body). Keep them at street distance only.
const BODY_SHADOW_RANGE := 85.0
const LAMP_VISIBLE_RANGE := 130.0
const CRUISE_ACCELERATION := 7.0
const BRAKE_DECELERATION := 26.0
const STEER_ACCELERATION := 24.0
const STEER_RATE := 8.0
const TURN_LIMIT := 6.5
const APPROACH_DISTANCE := 10.0
const EXIT_DISTANCE := 10.0
const RESERVE_DISTANCE := 20.0
const TURN_SPEED_DISTANCE := 17.0
const STOP_DISTANCE := APPROACH_DISTANCE
const SIGNAL_COMMIT_DISTANCE := 13.0
## Sensor and pedestrian scans at 10 Hz instead of every physics tick. A car
## covers at most 1.4 m in 0.1 s at cruising speed, so the cached gap is still
## current; this removes two raycasts and a pedestrian shape query per car per
## frame, which dominated the 48-car ambient traffic budget.
const SENSOR_SCAN_INTERVAL := 0.1
const PEDESTRIAN_SCAN_INTERVAL := 0.12
## Local detour: swing one lane inward (toward the centre line) or outward
## around a stopped car or small obstruction, then rejoin the lane.
const DETOUR_SHIFT := 2.6
const DETOUR_SPEED := 6.0
const DETOUR_CONFIRM_TIME := 0.15
const DETOUR_MIN_GAP := 5.2
const DETOUR_PASS_DISTANCE := 8.0
const DETOUR_END_MARGIN := 1.0
const DETOUR_RETRY_TIME := 0.8
const DETOUR_TIMEOUT := 5.0
## If the car is already too close to turn out, back up once to make room.
const REVERSE_SPEED := 2.2
const REVERSE_TIME := 1.3
const REVERSE_COOLDOWN := 0.25
## A moving car only hurts someone when it is actually closing on them. A
## parked car touched by the player stays harmless.
const PLAYER_IMPACT_SPEED := 3.2
const PLAYER_IMPACT_COOLDOWN := 0.85
const DESTINATION_MIN_DISTANCE := 70.0
## A small hysteresis bonus for carrying straight on. It must stay in metres:
## scaling the whole Manhattan score made the bonus grow with distance, so
## cars ignored every useful turn until their far axis was exhausted.
const STRAIGHT_PREFERENCE := 1.5

var direction := Vector3.RIGHT
var destination := Vector3.ZERO
var body_color := Color(0.55, 0.55, 0.58)
var driver_color := Color(0.2, 0.24, 0.32)
var cruise_speed := 10.0
var bounds := 140.0
var road_centers: Array[float] = []
## Authored axis road lines and carriageway widths. Empty on synthetic probes,
## which fall back to the legacy single `road_centers` list at LANE_OFFSET.
var road_centers_x: Array[float] = []
var road_centers_z: Array[float] = []
var road_widths_x: Array[float] = []
var road_widths_z: Array[float] = []
var _current_lane_offset := LANE_OFFSET
var _next_lane_offset := LANE_OFFSET
var _approach_distance := APPROACH_DISTANCE
var sidewalk_graph: SidewalkGraph = null
var director: TrafficDirector = null
var turns_taken := 0
var signal_stops := 0
var detours_taken := 0
var stuck_recoveries := 0
var current_signal_state := TrafficDirector.LIGHT_GREEN
var carjacked := false
var carjack_announced := false
var _abandoned := false
var _sensor: RayCast3D
var _rear_sensor: RayCast3D
var _visual_root: Node3D = null
var _body_batch: MeshInstance3D = null
var _body_shadow := true
var _lamp_cluster: Node3D = null
var _lamp_meshes: Array[MeshInstance3D] = []
var _lamps_visible := true
var _taillight_material: StandardMaterial3D
var _rider_visual: Node3D = null
var _driver_visual: Node3D = null
var _driver_near := true
var _headlight_beam: SpotLight3D = null
var _schedule_speed_scale := 1.0
var _braking := false
var _rng := RandomNumberGenerator.new()

var _path: Array[Vector3] = []
var _next_direction := Vector3.ZERO
var _intersection_center := Vector3.ZERO
var _intersection_key := Vector2i(-1, -1)
var _has_reservation := false
var _waiting := false
var _was_signal_stopped := false
var _blocked_for := 0.0
var _detour_active := false
var _detour_offset := Vector3.ZERO
var _detour_blocker: Object = null
var _detour_anchor := Vector3.ZERO
var _detour_elapsed := 0.0
var _detour_cooldown := 0.0
var _reverse_time := 0.0
var _player_hit_cooldown := 0.0
var _walk_shape: BoxShape3D = null
var _walk_query: PhysicsShapeQueryParameters3D = null
var _scan_timer := 0.0
var _pedestrian_timer := 0.0
var _blocker: Object = null
var _blocker_gap := INF
var _pedestrian_gap := INF
var _layout: Dictionary = VehicleBody.LAYOUTS["sedan"]


func setup(
	move_direction: Vector3,
	start_position: Vector3,
	move_speed: float,
	color: Color,
	bounds_value := 140.0,
	class_id := VehicleClass.DEFAULT_ID
) -> void:
	direction = move_direction.normalized()
	position = start_position
	cruise_speed = move_speed
	body_color = color
	bounds = bounds_value
	set_vehicle_class(class_id)


## Supplies the irregular street plan. `road_centers` stays populated as the
## sorted union for legacy callers, while lane planning reads the axis lists
## and per-road widths.
func setup_road_axes(
	x_centers: Array[float],
	z_centers: Array[float],
	x_widths: Array[float],
	z_widths: Array[float]
) -> void:
	road_centers_x = x_centers.duplicate()
	road_centers_z = z_centers.duplicate()
	road_widths_x = x_widths.duplicate()
	road_widths_z = z_widths.duplicate()


func _ready() -> void:
	collision_layer = 8
	# 1 world + 2 player + 4 drivable cars + 8 other traffic. The body hits the
	# player; only the forward sensor ignores them.
	collision_mask = 15
	add_to_group("traffic")
	vehicle_class = VehicleClass.resolve(vehicle_class)
	_layout = VehicleBody.layout(VehicleClass.style_for(vehicle_class))
	_rng.seed = hash(Vector2i(int(position.x * 10.0), int(position.z * 10.0))) ^ int(cruise_speed * 1000.0)
	# Stagger the throttled scans so 48 cars never share the same tick.
	_scan_timer = _rng.randf() * SENSOR_SCAN_INTERVAL
	_pedestrian_timer = _rng.randf() * PEDESTRIAN_SCAN_INTERVAL
	look_at(global_position + direction, Vector3.UP)
	_build_visual()
	_build_sensor()
	speed = cruise_speed
	_pick_destination()
	_plan_next_leg()


func _build_visual() -> void:
	var visual := Node3D.new()
	visual.name = "Visual"
	_visual_root = visual
	add_child(visual)

	_taillight_material = StandardMaterial3D.new()
	_taillight_material.albedo_color = Color(0.55, 0.03, 0.03)
	_taillight_material.emission_enabled = true
	_taillight_material.emission = Color(1, 0.04, 0.02)
	_taillight_material.emission_energy_multiplier = 2.0
	_taillight_material.roughness = 0.25

	var style := VehicleClass.style_for(vehicle_class)
	if style == "sedan":
		_build_sedan_visual(visual)
	else:
		_build_procedural_visual(visual, style)

	if style != "bike":
		_add_driver_visual(visual)

	var beam := SpotLight3D.new()
	var beam_points := _layout.get("beam", []) as Array
	var beam_at := Vector3(0.0, 0.74, -2.24)
	if not beam_points.is_empty():
		# Average the lamp mounts so a two-lamp car keeps one beam centred
		# between them and a bike's single mount stays where it was authored.
		var sum := Vector3.ZERO
		for point in beam_points:
			sum += point as Vector3
		beam_at = sum / float(beam_points.size()) + Vector3(0.0, 0.02, -0.14)
	beam.position = beam_at
	beam.rotation.x = -0.06
	beam.light_color = Color(1, 0.92, 0.76)
	beam.light_energy = 5.0
	beam.spot_range = 26.0
	beam.spot_angle = 32.0
	beam.shadow_enabled = false
	# Foliage lives on visual layer 2. A beam raking a park canopy from below
	# turns the whole crown neon, so traffic headlights skip it.
	beam.light_cull_mask = 0xFFFFFFFF & ~(1 << 1)
	visual.add_child(beam)
	_headlight_beam = beam

	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = _layout["collision"] as Vector3
	collision.shape = shape
	collision.position.y = float(_layout["collision_y"])
	add_child(collision)


func _build_sedan_visual(visual: Node3D) -> void:
	var sedan := _pick_sedan().instantiate() as Node3D
	if sedan != null:
		sedan.name = "Sedan"
		# Source faces +Z; TrafficCar.look_at() treats -Z as forward.
		sedan.rotation.y = PI
		visual.add_child(sedan)
		# The pre-baked car arrives as three mesh nodes with identical textured
		# materials that the importer duplicated per node. Weld them into one
		# mesh so a visible car costs two draws (lit pass and shadow) instead of
		# five. Wheels now join the shadow pass, invisible at traffic distance.
		_body_batch = MeshBatch.merge_textured(sedan, "TrafficBodyBatch")

	_lamp_cluster = Node3D.new()
	_lamp_cluster.name = "LampCluster"
	visual.add_child(_lamp_cluster)

	var headlight := StandardMaterial3D.new()
	headlight.albedo_color = Color(1, 0.95, 0.8)
	headlight.emission_enabled = true
	headlight.emission = Color(1, 0.92, 0.7)
	headlight.emission_energy_multiplier = 4.0
	headlight.roughness = 0.18
	for point in _layout["headlights"] as Array:
		var at := point as Vector3
		_add_box(
			_lamp_cluster,
			"Headlight",
			Vector3(0.30, 0.10, 0.05),
			Vector3(at.x, at.y, at.z),
			headlight
		)

	for point in _layout["taillights"] as Array:
		var at := point as Vector3
		_add_box(
			_lamp_cluster,
			"Taillight",
			Vector3(0.34, 0.11, 0.05),
			Vector3(at.x, at.y, at.z),
			_taillight_material
		)

	# The four lamp plates are tiny and share the glass box; one vertex-coloured
	# merge removes three draws per visible traffic car. The brake light still
	# animates because both plates are baked from the same emissive material.
	MeshBatch.merge_vertex_colored(_lamp_cluster, "LampBatch")


## Coupe, muscle, van, and bike share the procedural body kit used by parked
## cars. Wheels are welded in for ambient traffic and the rider is bolted to a
## bike; the shared lamp materials stay addressable so LOD, wrecking, and
## carjacking can hide or dim them without rebuilding the mesh.
func _build_procedural_visual(visual: Node3D, style: String) -> void:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = body_color
	paint.metallic = 0.55
	paint.roughness = 0.28
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.035, 0.048, 0.062)
	glass.metallic = 0.62
	glass.roughness = 0.06
	var trim := StandardMaterial3D.new()
	trim.albedo_color = Color(0.085, 0.095, 0.11)
	trim.metallic = 0.35
	trim.roughness = 0.58
	var headlight := StandardMaterial3D.new()
	headlight.albedo_color = Color(1, 0.95, 0.8)
	headlight.emission_enabled = true
	headlight.emission = Color(1, 0.92, 0.7)
	headlight.emission_energy_multiplier = 4.0
	headlight.roughness = 0.18
	var is_bike := style == "bike"
	var model := VehicleBody.build(
		style,
		{
			"paint": paint,
			"glass": glass,
			"trim": trim,
			"headlight": headlight,
			"taillight": _taillight_material,
		},
		false,
		is_bike
	)
	visual.add_child(model)
	_body_batch = model.get_node_or_null("Paint") as MeshInstance3D
	_lamp_meshes.clear()
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := child as MeshInstance3D
		if mesh_instance == null:
			continue
		var override := mesh_instance.material_override
		if override == headlight or override == _taillight_material:
			_lamp_meshes.append(mesh_instance)
	if is_bike:
		_rider_visual = model.get_node_or_null("Rider") as Node3D


func _pick_sedan() -> PackedScene:
	var best: PackedScene = SEDAN_SILVER
	var best_distance := INF
	for variant in SEDAN_VARIANTS:
		var color: Color = variant["color"]
		var distance := (
			pow(color.r - body_color.r, 2.0)
			+ pow(color.g - body_color.g, 2.0)
			+ pow(color.b - body_color.b, 2.0)
		)
		if distance < best_distance:
			best_distance = distance
			best = variant["scene"] as PackedScene
	return best


func _add_box(
	parent: Node,
	node_name: String,
	size: Vector3,
	box_position: Vector3,
	material: Material
) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.name = node_name
	mesh.mesh = box
	mesh.material_override = material
	mesh.position = box_position
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mesh)
	return mesh


## A small driver silhouette inside the glass so an occupied traffic car reads
## as occupied. It disappears when the player pulls the driver out.
func _add_driver_visual(parent: Node3D) -> void:
	var coat := StandardMaterial3D.new()
	coat.albedo_color = driver_color
	coat.roughness = 0.9

	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.68, 0.52, 0.42)
	skin.roughness = 0.8

	_driver_visual = Node3D.new()
	_driver_visual.name = "DriverVisual"
	_driver_visual.position = _layout.get("seat", Vector3(-0.34, 1.02, 0.12)) as Vector3
	parent.add_child(_driver_visual)

	# The silhouette is seen through tinted glass at traffic distance; a
	# high-resolution capsule and sphere here cost ~7,700 triangles per car.
	var torso := MeshInstance3D.new()
	var torso_mesh := CapsuleMesh.new()
	torso_mesh.radius = 0.17
	torso_mesh.height = 0.42
	torso_mesh.radial_segments = 8
	torso_mesh.rings = 4
	torso.mesh = torso_mesh
	torso.material_override = coat
	torso.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_driver_visual.add_child(torso)

	var head := MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.14
	head_mesh.height = 0.28
	head_mesh.radial_segments = 8
	head_mesh.rings = 4
	head.mesh = head_mesh
	head.material_override = skin
	head.position.y = 0.31
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_driver_visual.add_child(head)

	# Coat and skin collapse to one surface. The driver node itself stays so
	# the carjack ejection can hide the bust without touching the car lamps.
	MeshBatch.merge_vertex_colored(_driver_visual, "DriverBatch")


## Distance LOD for the driver bust, cast shadow, and lamp plates. The nodes
## stay in the tree so the carjack ejection can still hide the driver without
## rebuilding the visual; only the visibility state flips.
func _tick_visual_lod() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var distance_sq := camera.global_position.distance_squared_to(global_position)
	var near := distance_sq < DRIVER_VISIBLE_RANGE * DRIVER_VISIBLE_RANGE
	if _driver_visual != null and near != _driver_near:
		_driver_near = near
		_driver_visual.visible = near
	var shadow_on := distance_sq < BODY_SHADOW_RANGE * BODY_SHADOW_RANGE
	if _body_batch != null and shadow_on != _body_shadow:
		_body_shadow = shadow_on
		_body_batch.cast_shadow = (
			GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if shadow_on
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)
	var lamps_on := distance_sq < LAMP_VISIBLE_RANGE * LAMP_VISIBLE_RANGE
	if lamps_on != _lamps_visible:
		_lamps_visible = lamps_on
		_set_lamps_visible(lamps_on)


func _set_lamps_visible(value: bool) -> void:
	if _lamp_cluster != null:
		_lamp_cluster.visible = value
	for mesh_instance in _lamp_meshes:
		if is_instance_valid(mesh_instance):
			mesh_instance.visible = value


func _build_sensor() -> void:
	_sensor = RayCast3D.new()
	_sensor.name = "ForwardSensor"
	_sensor.position = Vector3(0, 0.7, 0)
	_sensor.target_position = Vector3(0, 0, -SENSOR_LENGTH)
	# World + drivable cars + traffic. Layer 2 (player on foot) is deliberately
	# excluded so cars do not pre-brake for someone standing in the lane.
	_sensor.collision_mask = 13
	_sensor.exclude_parent = true
	# Queried by force_raycast_update() on the 10 Hz scan timer instead of
	# every physics tick; an always-on raycast costs one query per car per frame.
	_sensor.enabled = false
	add_child(_sensor)

	# Short backward probe used before a stuck car backs up to make room for a
	# detour. It sees the same solid bodies as the forward sensor.
	_rear_sensor = RayCast3D.new()
	_rear_sensor.name = "RearSensor"
	_rear_sensor.position = Vector3(0, 0.7, 0)
	_rear_sensor.target_position = Vector3(0, 0, 4.5)
	_rear_sensor.collision_mask = 13
	_rear_sensor.exclude_parent = true
	_rear_sensor.enabled = false
	add_child(_rear_sensor)


func _physics_process(delta: float) -> void:
	_tick_weather(delta)
	if driver:
		_drive(delta)
		return
	if _abandoned:
		return
	if is_crashing():
		# A shunted car leaves the lane graph for a moment: it coasts on the
		# separation impulse and yaw kick, then the normal AI picks the route
		# back up once the slide has bled off.
		_tick_visual_lod()
		_coast_crash(delta)
		if not destroyed:
			_handle_player_impact()
		return
	_tick_visual_lod()
	_tick_schedule()
	_tick_scans(delta)
	_player_hit_cooldown = maxf(0.0, _player_hit_cooldown - delta)
	if _path.is_empty():
		_plan_next_leg()
	if _path.is_empty():
		return

	var along := (_intersection_center - global_position).dot(direction)
	current_signal_state = _signal_state_for_approach()
	var hold_for_light := _must_stop_for_signal(along, current_signal_state)
	_update_reservation(along, hold_for_light)

	var blocker: Object = null
	if is_instance_valid(_blocker):
		blocker = _blocker
	else:
		# A scan target can be freed earlier in the same physics frame, usually
		# a traffic car retired by the streamer or a wreck cleanup. Do not feed
		# a dangling reference into the typed detour helper.
		_blocker = null
		_blocker_gap = INF
	var blocker_gap := _blocker_gap
	var pedestrian_gap := _pedestrian_gap
	_update_detour(delta, along, hold_for_light, blocker, blocker_gap)

	var target_speed := cruise_speed
	if _reverse_time > 0.0:
		target_speed = -REVERSE_SPEED
	elif _waiting:
		# Creep to the stop line, then hold until the intersection is granted.
		var gap := global_position.distance_to(_path[0])
		target_speed = clampf(gap * 0.8, 0.0, cruise_speed)
		if gap < 1.6:
			target_speed = 0.0
	elif _detour_active:
		target_speed = minf(cruise_speed, DETOUR_SPEED)
		if blocker != null and not _is_detour_blocker(blocker):
			target_speed = _sensor_speed_cap(blocker_gap, target_speed)
	elif not _inside_reserved_turn():
		target_speed = _sensor_speed_cap(blocker_gap, target_speed)
	if _reverse_time <= 0.0 and _is_turning() \
		and global_position.distance_to(_intersection_center) < _approach_distance + 7.0:
		target_speed = minf(target_speed, TURN_LIMIT)
	if _reverse_time <= 0.0:
		target_speed = minf(target_speed, _pedestrian_speed_cap(pedestrian_gap))
	target_speed = minf(target_speed, _pursuit_speed_cap())
	if _reverse_time <= 0.0 and not _detour_active and not _path.is_empty():
		var to_waypoint := _path[0] - global_position
		to_waypoint.y = 0.0
		if to_waypoint.length_squared() > 0.01:
			var desired_yaw := atan2(-to_waypoint.x, -to_waypoint.z)
			var heading_error := absf(angle_difference(rotation.y, desired_yaw))
			target_speed *= lerpf(1.0, 0.55, clampf(heading_error / PI, 0.0, 1.0))

	_braking = target_speed < speed - 0.1
	# Rush hour moves the grid faster; after dark and in rain the same lane
	# carries a slower, more spaced-out flow. Waiting and reversing scale too,
	# so a wet car creeps rather than lunges.
	target_speed *= _schedule_speed_scale
	var rate := BRAKE_DECELERATION if target_speed < speed else CRUISE_ACCELERATION
	speed = move_toward(speed, target_speed, rate * delta)
	_set_brake_lights(_braking)

	var reversing := _reverse_time > 0.0
	if reversing:
		# Keep the car pointing down the lane while it backs straight up.
		var desired := direction * speed
		velocity.x = move_toward(velocity.x, desired.x, STEER_ACCELERATION * delta)
		velocity.z = move_toward(velocity.z, desired.z, STEER_ACCELERATION * delta)
		rotation.y = lerp_angle(
			rotation.y,
			_direction_yaw(direction),
			STEER_RATE * delta
		)
	elif _detour_active:
		# Aim at a short look-ahead point on the shifted line so the car leaves
		# the blocked lane quickly, then keep the offset until it is passed.
		var to_target := _detour_target() - global_position
		to_target.y = 0.0
		if to_target.length_squared() > 0.01:
			var desired := to_target.normalized() * speed
			velocity.x = move_toward(velocity.x, desired.x, STEER_ACCELERATION * delta)
			velocity.z = move_toward(velocity.z, desired.z, STEER_ACCELERATION * delta)
			if velocity.length_squared() > 0.25:
				rotation.y = lerp_angle(
					rotation.y,
					atan2(-velocity.x, -velocity.z),
					STEER_RATE * delta
				)
	else:
		var to_waypoint := _path[0] - global_position
		to_waypoint.y = 0.0
		if to_waypoint.length() < 1.2:
			_path.pop_front()
			if _path.is_empty():
				_complete_leg()
		else:
			var desired := to_waypoint.normalized() * speed
			velocity.x = move_toward(velocity.x, desired.x, STEER_ACCELERATION * delta)
			velocity.z = move_toward(velocity.z, desired.z, STEER_ACCELERATION * delta)
			if velocity.length_squared() > 0.25:
				rotation.y = lerp_angle(rotation.y, atan2(-velocity.x, -velocity.z), STEER_RATE * delta)

	velocity.y -= gravity * delta
	move_and_slide()
	_after_move(delta)
	_handle_player_impact()
	if _wrap_at_bounds():
		_plan_next_leg()


## Refresh the two throttled scans. The forward raycast and the pedestrian box
## query are the expensive parts of the traffic loop, so they run at ~10 Hz
## with a per-car phase offset instead of once per physics tick.
func _tick_scans(delta: float) -> void:
	_scan_timer -= delta
	if _scan_timer <= 0.0:
		_scan_timer = SENSOR_SCAN_INTERVAL
		_blocker = null
		_blocker_gap = INF
		if _sensor != null:
			_sensor.force_raycast_update()
			if _sensor.is_colliding():
				_blocker = _sensor.get_collider()
				_blocker_gap = global_position.distance_to(_sensor.get_collision_point())
	_pedestrian_timer -= delta
	if _pedestrian_timer <= 0.0:
		_pedestrian_timer = PEDESTRIAN_SCAN_INTERVAL
		_pedestrian_gap = _pedestrian_gap_ahead()


## True while the cached forward scan sees another traffic car. Used by the
## queue check so a following car recognises a red-light queue without
## forcing a fresh raycast on every recursion.
func sees_traffic_car() -> bool:
	return _blocker is TrafficCar


## Ambient traffic follows the same timetable as the crowd: rush hour speeds
## the flow up, night thins it out, and rain slows it down. Headlight beams are
## only necessary after dark or in heavy weather, so daytime traffic stops
## paying for 48 spotlights.
func _tick_schedule() -> void:
	if _weather_clock == null or not is_instance_valid(_weather_clock):
		return
	_schedule_speed_scale = CitySchedule.traffic_speed_multiplier(
		_weather_clock.hour,
		road_wetness
	)
	if _headlight_beam != null:
		_headlight_beam.visible = (
			_weather_clock.night_factor > 0.18 or road_wetness > 0.5
		)


## Hands the car to the player: stop AI, release the intersection, hide the
## driver, and put a fleeing pedestrian on the pavement. The base class then
## starts the shared driving loop.
func set_driver(value: bool) -> void:
	if value and not driver:
		_become_player_car()
	super.set_driver(value)


## A shunted traffic car drops its intersection claim and detour so the rest of
## the grid does not queue behind a spinning body, then coasts through the hit.
func receive_car_crash(closing: float, point: Vector3, push_dir: Vector3) -> void:
	super.receive_car_crash(closing, point, push_dir)
	_release_reservation()
	_cancel_detour()
	_waiting = false


## A wreck is no longer a traffic actor: hide the driver bust, sensors, and
## headlight beam, then let the shared body finish the cleanup.
func _on_wrecked() -> void:
	super._on_wrecked()
	if _driver_visual != null:
		_driver_visual.visible = false
	if _sensor != null:
		_sensor.enabled = false
	if _rear_sensor != null:
		_rear_sensor.enabled = false
	if _headlight_beam != null:
		_headlight_beam.visible = false
	_set_lamps_visible(false)
	_lamps_visible = false
	if _rider_visual != null:
		_rider_visual.visible = false
	_release_reservation()
	_path.clear()


func _become_player_car() -> void:
	if _abandoned:
		return
	_abandoned = true
	carjacked = true
	_release_reservation()
	_cancel_detour()
	_path.clear()
	_waiting = false
	_has_reservation = false
	remove_from_group("traffic")
	add_to_group("cars")
	collision_layer = 4
	# Roadblock cruisers park with physics switched off; taking the wheel has to
	# wake the body or the stolen car would sit frozen in the lane.
	set_physics_process(true)
	if _sensor != null:
		_sensor.enabled = false
	if _rear_sensor != null:
		_rear_sensor.enabled = false
	if _driver_visual != null:
		_driver_visual.visible = false
	if _rider_visual != null:
		_rider_visual.visible = false
	# Taking the wheel moves the car inside every LOD range; restore the full
	# visual now because the driving branch skips the LOD tick.
	if _body_batch != null and not _body_shadow:
		_body_shadow = true
		_body_batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if not _lamps_visible:
		_lamps_visible = true
		_set_lamps_visible(true)
	# Keep a little momentum, but make the first seconds controllable.
	speed = clampf(speed, 0.0, 6.0)
	_eject_driver()


## True when the director may move this car to another lane far from the
## player. Police cruisers opt out: a pursuit or a roadblock is a scene, not
## background traffic, and a carjack hands the body to the player.
func can_recycle() -> bool:
	if driver or carjacked or _abandoned or destroyed:
		return false
	if is_in_group("police_cruisers"):
		return false
	if get("roadblock_mode") == true or get("pursuing") == true:
		return false
	if get("retiring") == true or get("destroyed") == true:
		return false
	return true


## Moves an off-screen car onto a fresh lane between min_distance and
## max_distance from the player, aimed down a legal travel direction. The
## destination is re-planned from the new point, so the car keeps its own route
## instead of teleporting onto a fixed rail.
func recycle_to(
	center: Vector3,
	rng: RandomNumberGenerator,
	min_distance: float,
	max_distance: float
) -> bool:
	var x_centers := _axis_x_centers()
	var z_centers := _axis_z_centers()
	if x_centers.is_empty() or z_centers.is_empty():
		return false
	for _attempt in 14:
		var horizontal := rng.randf() < 0.5
		var sign_value := 1.0 if rng.randf() < 0.5 else -1.0
		var road_index: int
		var road: float
		var lane_offset: float
		if horizontal:
			road_index = rng.randi_range(0, z_centers.size() - 1)
			road = z_centers[road_index]
			lane_offset = _lane_magnitude_for_width(road_widths_z, road_index)
		else:
			road_index = rng.randi_range(0, x_centers.size() - 1)
			road = x_centers[road_index]
			lane_offset = _lane_magnitude_for_width(road_widths_x, road_index)
		var along := clampf(
			rng.randfn(0.0, bounds * 0.38),
			-bounds + 28.0,
			bounds - 28.0
		)
		var point := Vector3.ZERO
		var lane_direction := Vector3.ZERO
		if horizontal:
			point = Vector3(along, 0.05, road + lane_offset * sign_value)
			lane_direction = Vector3(sign_value, 0.0, 0.0)
		else:
			point = Vector3(road - lane_offset * sign_value, 0.05, along)
			lane_direction = Vector3(0.0, 0.0, sign_value)
		var distance := point.distance_to(center)
		if distance < min_distance or distance > max_distance:
			continue
		if absf(point.x) > bounds - 20.0 or absf(point.z) > bounds - 20.0:
			continue
		var camera := get_viewport().get_camera_3d()
		if camera != null and camera.is_position_in_frustum(point + Vector3.UP * 1.0):
			continue
		if not _lane_point_free(point):
			continue

		global_position = point
		direction = lane_direction
		rotation.y = atan2(-lane_direction.x, -lane_direction.z)
		speed = 6.0
		velocity = Vector3.ZERO
		# A recycled car is background traffic again, not a car that has been
		# carrying a shunt dent around the city for the whole session.
		repair_vehicle()
		_path.clear()
		_release_reservation()
		_cancel_detour()
		_waiting = false
		_pick_destination()
		_plan_next_leg()
		return true
	return false


func _lane_point_free(point: Vector3) -> bool:
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.4, 1.5, 5.2)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = 1 | 4 | 8
	query.transform = Transform3D(Basis.IDENTITY, point + Vector3.UP * 0.9)
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


## True once, on the first entry, so the HUD can announce the carjacking without
## repeating the toast every time the player re-enters the stolen car.
func consume_carjack_notice() -> bool:
	if not carjacked or carjack_announced:
		return false
	carjack_announced = true
	return true


func _eject_driver() -> void:
	if sidewalk_graph == null:
		return
	var door := (
		global_position
		- global_transform.basis.x * 1.35
		+ global_transform.basis.z * 0.35
		+ Vector3.UP * 0.15
	)
	var node := sidewalk_graph.nearest_node(door)
	if node < 0:
		return
	var walker := PedestrianScript.new()
	walker.setup(
		sidewalk_graph,
		node,
		_rng.randf_range(1.3, 1.7),
		driver_color,
		hash(Vector2i(int(global_position.x * 10.0), int(global_position.z * 10.0))) ^ 0x5F3759DF
	)
	var host := get_parent()
	if host == null:
		host = get_tree().current_scene
	if host != null:
		host.add_child(walker)
		var seat := (
			global_position
			+ global_transform.basis * Vector3(-0.34, 0.05, 0.12)
		)
		walker.global_position = seat
		# The body steps from the seat line out through the driver door while
		# the 0.42 s enter glide carries the camera into the cabin.
		walker.emerge_from_car(seat, door)
		# Run toward the nearest pavement instead of straight out into the
		# carriageway.
		var toward_pavement := sidewalk_graph.point(node) - global_position
		toward_pavement.y = 0.0
		var threat := global_position
		if toward_pavement.length_squared() > 0.01:
			threat -= toward_pavement.normalized() * 2.5
		walker.panic_from(threat, 6.5)


###### Road graph ######

func _plan_next_leg() -> void:
	_path.clear()
	_release_reservation()
	_cancel_detour()
	_waiting = false
	_was_signal_stopped = false
	_intersection_key = Vector2i(-1, -1)

	var x_centers := _axis_x_centers()
	var z_centers := _axis_z_centers()
	if x_centers.is_empty() or z_centers.is_empty():
		# Test probes and fallback mode: drive straight forever.
		_next_direction = direction
		_path.append(global_position + direction * 20.0)
		return

	var horizontal := absf(direction.x) > 0.1
	var sign_axis := signf(direction.x) if horizontal else signf(direction.z)
	var origin := global_position.x if horizontal else global_position.z
	var lateral_centers := z_centers if horizontal else x_centers
	var cross_centers := x_centers if horizontal else z_centers
	var lateral_probe := (
		global_position.z - _current_lane_offset * signf(direction.x)
		if horizontal
		else global_position.x + _current_lane_offset * signf(direction.z)
	)
	var lateral_index := _nearest_index(lateral_centers, lateral_probe)
	var current_road: float = lateral_centers[lateral_index]
	_current_lane_offset = _lane_magnitude_for_width(
		road_widths_z if horizontal else road_widths_x, lateral_index
	)

	var candidates: Array[float] = []
	for road in cross_centers:
		if (road - origin) * sign_axis > 12.0:
			candidates.append(road)
	if candidates.is_empty():
		# Beyond the last road line: teleport to the opposite edge, then plan
		# the first intersection from there.
		if horizontal:
			global_position.x = -bounds * sign_axis
		else:
			global_position.z = -bounds * sign_axis
		_plan_next_leg()
		return

	candidates.sort()
	var next_road: float = candidates[0] if sign_axis > 0.0 else candidates[-1]
	var next_index := _index_of_in(cross_centers, next_road)
	var center := (
		Vector3(next_road, 0.0, current_road)
		if horizontal
		else Vector3(current_road, 0.0, next_road)
	)
	_intersection_center = center
	_intersection_key = (
		Vector2i(next_index, lateral_index)
		if horizontal
		else Vector2i(lateral_index, next_index)
	)

	# The clear box is the crossing road's carriageway, not a nominal pitch.
	var x_half := _half_width_at_x(next_road)
	var z_half := _half_width_at_z(current_road)
	_approach_distance = (x_half if horizontal else z_half) + 3.0

	_next_direction = _choose_turn()
	var next_horizontal := absf(_next_direction.x) > 0.1
	var exit_distance := (x_half if next_horizontal else z_half) + 3.0
	_next_lane_offset = (
		_lane_magnitude_at_z(center.z)
		if next_horizontal
		else _lane_magnitude_at_x(center.x)
	)
	var entry := center - direction * _approach_distance \
		+ _offset_for(direction, _current_lane_offset)
	var exit := center + _next_direction * exit_distance \
		+ _offset_for(_next_direction, _next_lane_offset)

	_path.append(entry)
	if _next_direction == direction:
		_path.append(exit)
	else:
		# Quadratic Bezier through the corner where the two lane lines meet.
		# This keeps turns on the road instead of cutting across the sidewalk.
		var control := (
			Vector3(exit.x, 0.0, entry.z)
			if horizontal
			else Vector3(entry.x, 0.0, exit.z)
		)
		_path.append(_bezier(entry, control, exit, 0.35))
		_path.append(_bezier(entry, control, exit, 0.7))
		_path.append(exit)


func _choose_turn() -> Vector3:
	var options: Array[Vector3] = [
		direction,
		direction.rotated(Vector3.UP, -PI * 0.5),
		direction.rotated(Vector3.UP, PI * 0.5),
	]
	# Ambient cars are not random walkers: each one carries a cross-city
	# destination and picks the legal forward turn that reduces the grid
	# distance to it. The small straight preference stops needless weaving.
	if destination != Vector3.ZERO \
		and not _axis_x_centers().is_empty() \
		and not _axis_z_centers().is_empty():
		var best := direction
		var best_score := INF
		for option in options:
			var exit := _intersection_center + option * EXIT_DISTANCE \
				+ _lane_offset_at(option, _intersection_center)
			var score := (
				absf(exit.x - destination.x)
				+ absf(exit.z - destination.z)
			)
			if option == direction:
				score -= STRAIGHT_PREFERENCE
			if score < best_score:
				best_score = score
				best = option
		if best != direction:
			turns_taken += 1
		return best

	var roll := _rng.randf()
	var result := direction
	if roll >= 0.55 and roll < 0.8:
		result = direction.rotated(Vector3.UP, -PI * 0.5)
	elif roll >= 0.8:
		result = direction.rotated(Vector3.UP, PI * 0.5)
	result = _snap_axis(result)
	if result != direction:
		turns_taken += 1
	return result


## Picks a new map point at least one district away. Destinations come from the
## same axis road lines the lane follower already uses, so the route is always
## drivable and no new pathfinding graph is needed.
func _pick_destination() -> void:
	var x_centers := _axis_x_centers()
	var z_centers := _axis_z_centers()
	if x_centers.is_empty() or z_centers.is_empty():
		destination = global_position + direction * 120.0
		return
	var best := Vector3.ZERO
	var best_distance := -1.0
	for _attempt in 6:
		var x: float = x_centers[_rng.randi_range(0, x_centers.size() - 1)]
		var z: float = z_centers[_rng.randi_range(0, z_centers.size() - 1)]
		var point := Vector3(x, 0.0, z)
		var distance := point.distance_to(global_position)
		if distance >= DESTINATION_MIN_DISTANCE:
			destination = point
			return
		if distance > best_distance:
			best_distance = distance
			best = point
	destination = best if best_distance > 1.0 else global_position + direction * 120.0


## A following car should wait behind a queue at a red light or a car holding
## an intersection reservation; overtaking those would run the light. The check
## walks up to twelve cars ahead so a whole queue is recognised, not only its lead.
func is_holding_for_signal(depth := 0) -> bool:
	if _waiting or _was_signal_stopped:
		return true
	if depth >= 12 or not sees_traffic_car():
		return false
	var other := _blocker as TrafficCar
	return other.is_holding_for_signal(depth + 1)


func is_detouring() -> bool:
	return _detour_active


## Called every physics tick before speed control. It only starts a detour when
## a stationary obstruction has been confirmed, the car is clear of the next
## intersection, and one side of the obstruction has room for the body.
func _update_detour(
	delta: float,
	along: float,
	hold_for_light: bool,
	blocker: Object,
	gap: float
) -> void:
	_detour_cooldown = maxf(0.0, _detour_cooldown - delta)
	if _reverse_time > 0.0:
		_reverse_time = maxf(0.0, _reverse_time - delta)
		if _reverse_time <= 0.0:
			_detour_cooldown = REVERSE_COOLDOWN
		return

	if _detour_active:
		_detour_elapsed += delta
		var passed := not (is_instance_valid(_detour_blocker) and _detour_blocker is Node3D)
		if not passed:
			passed = (global_position - _detour_anchor).dot(direction) > DETOUR_PASS_DISTANCE
		if passed or _detour_elapsed >= DETOUR_TIMEOUT:
			_finish_detour()
		return

	if blocker == null or hold_for_light or _waiting or not _blocker_is_stationary(blocker):
		_blocked_for = 0.0
		return
	if _is_queue_blocker(blocker):
		_blocked_for = 0.0
		return
	if speed > DETOUR_SPEED:
		_blocked_for = 0.0
		return

	_blocked_for += delta
	if _blocked_for < DETOUR_CONFIRM_TIME:
		return
	if not _detour_has_room(along, blocker):
		if _blocked_for > 2.4:
			_try_reverse()
		return
	if _blocked_for > 2.4 and gap >= DETOUR_MIN_GAP:
		_try_reverse()
		return
	if gap < DETOUR_MIN_GAP:
		_try_reverse()
		return
	if _detour_cooldown > 0.0 or speed < -0.1:
		return
	_try_detour(blocker)


func _blocker_is_stationary(blocker: Object) -> bool:
	if blocker is Vehicle:
		return (blocker as Vehicle).speed < 1.0
	return true


func _is_queue_blocker(blocker: Object) -> bool:
	return blocker is TrafficCar and (blocker as TrafficCar).is_holding_for_signal()


func _try_reverse() -> void:
	if _detour_cooldown > 0.0 or _blocked_for < 1.0:
		return
	if _rear_sensor == null:
		_detour_cooldown = DETOUR_RETRY_TIME
		return
	_rear_sensor.force_raycast_update()
	if _rear_sensor.is_colliding():
		_detour_cooldown = DETOUR_RETRY_TIME
		return
	_blocked_for = 0.0
	_reverse_time = REVERSE_TIME
	stuck_recoveries += 1


## Shift toward the road centre first (a normal left-hand overtake), then try
## the curb side if a car is already using the centre or something blocks it.
func _try_detour(blocker: Object) -> void:
	var inward := _inward_direction()
	if inward.length_squared() < 0.01:
		return
	var anchor := _blocker_position(blocker)
	for side in [inward * DETOUR_SHIFT, -inward * DETOUR_SHIFT]:
		if not _detour_clear(anchor, side):
			continue
		_detour_active = true
		_detour_offset = side
		_detour_blocker = blocker
		_detour_anchor = anchor
		_detour_elapsed = 0.0
		_blocked_for = 0.0
		detours_taken += 1
		return
	_detour_cooldown = DETOUR_RETRY_TIME


## A body-sized swept probe beside the obstruction. The probe sits above the
## ground slab and below roof height, so it tests cars, walls, and buildings
## without treating the road surface as a collision.
func _detour_clear(anchor: Vector3, side: Vector3) -> bool:
	var shape := BoxShape3D.new()
	shape.size = (
		Vector3(9.0, 1.0, 1.7)
		if absf(direction.x) > 0.1
		else Vector3(1.7, 1.0, 9.0)
	)
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	params.collision_mask = 13
	params.exclude = [get_rid()]
	var center := anchor + direction * 2.0 + side
	center.y = 1.0
	params.transform = Transform3D(Basis.IDENTITY, center)
	return get_world_3d().direct_space_state.intersect_shape(params, 4).is_empty()


func _blocker_position(blocker: Object) -> Vector3:
	if blocker is Node3D:
		return (blocker as Node3D).global_position
	return global_position + direction * 6.0


## The detour must finish before the stop line, so a car blocked just short of
## an intersection waits instead of swinging across the box.
func _detour_has_room(along: float, blocker: Object) -> bool:
	var forward := (_blocker_position(blocker) - global_position).dot(direction)
	if forward <= 0.0:
		return false
	var blocker_along := along - forward
	return blocker_along > _approach_distance + DETOUR_PASS_DISTANCE + DETOUR_END_MARGIN


func _is_detour_blocker(blocker: Object) -> bool:
	return is_instance_valid(_detour_blocker) and blocker == _detour_blocker


## Absolute look-ahead on the shifted lane line. The waypoint anchors the lane
## laterally, so the offset target does not keep pulling farther left as the
## car moves (which would drift it into the oncoming lane).
func _detour_target() -> Vector3:
	var lookahead := clampf(absf(speed) * 0.75, 5.0, 11.0)
	var target := global_position + direction * lookahead
	if _path.is_empty():
		return target
	var lane := _path[0]
	if absf(direction.x) > 0.1:
		target.z = lane.z + _detour_offset.z
	else:
		target.x = lane.x + _detour_offset.x
	return target


func _finish_detour() -> void:
	_detour_active = false
	_detour_offset = Vector3.ZERO
	_detour_blocker = null
	_detour_elapsed = 0.0
	_detour_cooldown = 0.4


func _cancel_detour() -> void:
	_finish_detour()
	_detour_cooldown = 0.0
	_blocked_for = 0.0
	_reverse_time = 0.0


func _sensor_speed_cap(gap: float, current: float) -> float:
	if gap == INF:
		return current
	if gap < 3.4:
		return 0.0
	return minf(current, minf(cruise_speed * 0.62, (gap - 3.4) * 1.25))


func _inward_direction() -> Vector3:
	var lane := _lane_offset(direction)
	if lane.length_squared() < 0.01:
		return Vector3.ZERO
	return -lane.normalized()


func _direction_yaw(value: Vector3) -> float:
	return atan2(-value.x, -value.z)


func _axis_x_centers() -> Array[float]:
	return road_centers_x if not road_centers_x.is_empty() else road_centers


func _axis_z_centers() -> Array[float]:
	return road_centers_z if not road_centers_z.is_empty() else road_centers


func _lane_magnitude_for_width(widths: Array[float], index: int) -> float:
	if index >= 0 and index < widths.size():
		return clampf(widths[index] * 0.214, 2.5, 3.3)
	return LANE_OFFSET


func _lane_magnitude_at_x(x: float) -> float:
	var centers := _axis_x_centers()
	if centers.is_empty():
		return LANE_OFFSET
	return _lane_magnitude_for_width(
		road_widths_x, _nearest_index(centers, x)
	)


func _lane_magnitude_at_z(z: float) -> float:
	var centers := _axis_z_centers()
	if centers.is_empty():
		return LANE_OFFSET
	return _lane_magnitude_for_width(
		road_widths_z, _nearest_index(centers, z)
	)


func _half_width_at_x(x: float) -> float:
	var centers := _axis_x_centers()
	if centers.is_empty():
		return 7.0
	var index := _nearest_index(centers, x)
	if index < road_widths_x.size():
		return road_widths_x[index] * 0.5
	return 7.0


func _half_width_at_z(z: float) -> float:
	var centers := _axis_z_centers()
	if centers.is_empty():
		return 7.0
	var index := _nearest_index(centers, z)
	if index < road_widths_z.size():
		return road_widths_z[index] * 0.5
	return 7.0


## Lane centre displacement for a travel direction, relative to the road that
## carries that direction. The magnitude comes from that road's width.
func _lane_offset(travel_direction: Vector3) -> Vector3:
	return _offset_for(travel_direction, _current_lane_offset)


func _lane_offset_at(travel_direction: Vector3, center: Vector3) -> Vector3:
	if absf(travel_direction.x) > 0.1:
		return _offset_for(travel_direction, _lane_magnitude_at_z(center.z))
	return _offset_for(travel_direction, _lane_magnitude_at_x(center.x))


func _offset_for(travel_direction: Vector3, magnitude: float) -> Vector3:
	if absf(travel_direction.x) > 0.1:
		return Vector3(0, 0, magnitude * signf(travel_direction.x))
	return Vector3(-magnitude * signf(travel_direction.z), 0, 0)


func _bezier(a: Vector3, control: Vector3, b: Vector3, t: float) -> Vector3:
	var inverse := 1.0 - t
	return a * inverse * inverse + control * 2.0 * inverse * t + b * t * t


func _snap_axis(value: Vector3) -> Vector3:
	if absf(value.x) > absf(value.z):
		return Vector3(signf(value.x), 0, 0)
	return Vector3(0, 0, signf(value.z))


func _nearest_index(centers: Array[float], value: float) -> int:
	var best := 0
	var best_distance := INF
	for index in centers.size():
		var distance := absf(centers[index] - value)
		if distance < best_distance:
			best_distance = distance
			best = index
	return best


func _index_of_in(centers: Array[float], value: float) -> int:
	for index in centers.size():
		if is_equal_approx(centers[index], value):
			return index
	return 0


func _update_reservation(along: float, hold_for_light: bool) -> void:
	if _has_reservation:
		if hold_for_light:
			# Do not sit on the reservation while stopped at a red light: the
			# cross street needs it during its green.
			_release_reservation()
			_waiting = true
		else:
			_waiting = false
		_update_signal_stop(hold_for_light)
		return
	if hold_for_light:
		_waiting = true
		_update_signal_stop(true)
		return
	_update_signal_stop(false)
	if director == null:
		_waiting = false
		return
	if along > 0.0 and along < _approach_distance * 2.0:
		if director.request(_intersection_key, self):
			_has_reservation = true
			_waiting = false
		else:
			_waiting = true
	else:
		_waiting = false


func _signal_state_for_approach() -> int:
	if director == null or _intersection_key.x < 0:
		return TrafficDirector.LIGHT_GREEN
	return director.light_state(_intersection_key, direction)


## Cars stop before the stop line on red, and on yellow unless they are close
## enough to clear the intersection safely.
func _must_stop_for_signal(along: float, state: int) -> bool:
	if along <= _approach_distance:
		return false
	if state == TrafficDirector.LIGHT_GREEN:
		return false
	if state == TrafficDirector.LIGHT_YELLOW:
		return along > _approach_distance + 3.0
	return true


func _update_signal_stop(active: bool) -> void:
	if active and not _was_signal_stopped:
		signal_stops += 1
	_was_signal_stopped = active


func _release_reservation() -> void:
	if _has_reservation and director != null:
		director.release(_intersection_key, self)
	_has_reservation = false


## Debug-facing snapshot of the leg in progress. The overlay reads this at
## 10 Hz while enabled; normal play never calls it.
func debug_leg() -> Dictionary:
	return {
		"path": _path.duplicate(),
		"waiting": _waiting,
		"braking": _braking,
		"signal": current_signal_state,
		"detour": _detour_active,
		"detour_offset": _detour_offset,
		"detours": detours_taken,
	}


func _inside_reserved_turn() -> bool:
	return _has_reservation and global_position.distance_to(_intersection_center) < 14.0


func _is_turning() -> bool:
	return _next_direction != direction


func _complete_leg() -> void:
	_release_reservation()
	_waiting = false
	direction = _next_direction
	_current_lane_offset = _next_lane_offset
	if destination != Vector3.ZERO and global_position.distance_to(destination) < 28.0:
		_pick_destination()
	_plan_next_leg()


func _exit_tree() -> void:
	_release_reservation()
	super._exit_tree()


###### Impacts and bounds ######

func _handle_player_impact() -> void:
	if _player_hit_cooldown > 0.0:
		return
	for index in get_slide_collision_count():
		var collider := get_slide_collision(index).get_collider()
		if collider is not PlayerController:
			continue
		var player := collider as PlayerController
		var push := player.global_position - global_position
		push.y = 0.0
		if push.length_squared() < 0.01:
			push = -global_transform.basis.z
		var impact := absf(speed)
		if impact < PLAYER_IMPACT_SPEED:
			return
		var travel := -global_transform.basis.z * signf(speed)
		if travel.dot(push.normalized()) < 0.25:
			return
		_player_hit_cooldown = PLAYER_IMPACT_COOLDOWN
		push = (push.normalized() + global_transform.basis.x * _rng.randf_range(-0.35, 0.35)).normalized()
		player.hit_by_vehicle(
			push * (2.0 + impact * 0.65) + Vector3.UP * 1.8,
			3.0 + impact * 1.2
		)
		speed = minf(speed, 1.5)
		break


## Long, narrow probe used to brake for a walker in the lane. It starts at the
## bumper and keeps the body width, so a pedestrian on the pavement is ignored.
func _pedestrian_gap_ahead() -> float:
	if _walk_query == null:
		_walk_shape = BoxShape3D.new()
		_walk_shape.size = Vector3(2.0, 1.5, 9.0)
		_walk_query = PhysicsShapeQueryParameters3D.new()
		_walk_query.shape = _walk_shape
		_walk_query.collision_mask = 16 | 128
		_walk_query.exclude = [get_rid()]
	var forward := direction if direction.length_squared() > 0.01 else -global_transform.basis.z
	forward = forward.normalized()
	var center := global_position + forward * 5.7 + Vector3.UP * 0.8
	# The lane can run along X or Z, so the long axis of the probe must follow
	# the car. An axis-aligned box would scan the pavement beside the car.
	var basis := Basis(Vector3.UP, atan2(-forward.x, -forward.z))
	_walk_query.transform = Transform3D(basis, center)
	var hits := get_world_3d().direct_space_state.intersect_shape(_walk_query, 8)
	var best := INF
	for hit in hits:
		var pedestrian := hit.get("collider") as Node3D
		if pedestrian == null or not pedestrian.has_method("take_vehicle_hit"):
			continue
		var to_ped := pedestrian.global_position - global_position
		to_ped.y = 0.0
		if to_ped.dot(forward.normalized()) < 0.5:
			continue
		best = minf(best, maxf(0.0, to_ped.length() - 2.2))
	return best


func _pedestrian_speed_cap(gap: float) -> float:
	if gap == INF:
		return INF
	return minf(cruise_speed, maxf(0.0, (gap - 2.0) * 1.8))


## Police cruisers override this to slow beside a nearby suspect instead of
## driving past. Civilian traffic always runs at its normal cap.
func _pursuit_speed_cap() -> float:
	return INF


func _set_brake_lights(active: bool) -> void:
	if _taillight_material == null:
		return
	_taillight_material.emission_energy_multiplier = 5.0 if active else 2.0


func _wrap_at_bounds() -> bool:
	if absf(direction.x) > 0.1:
		if global_position.x > bounds:
			global_position.x = -bounds
			_pick_destination()
			return true
		elif global_position.x < -bounds:
			global_position.x = bounds
			_pick_destination()
			return true
	else:
		if global_position.z > bounds:
			global_position.z = -bounds
			_pick_destination()
			return true
		elif global_position.z < -bounds:
			global_position.z = bounds
			_pick_destination()
			return true
	return false
