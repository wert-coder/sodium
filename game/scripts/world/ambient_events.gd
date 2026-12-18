class_name AmbientEvents
extends Node3D
## Wandering city incidents the player can stumble on: a street race, a
## mugging in progress, and a car broken down at the kerb.
##
## Ambient events are not quests. One plays at a time a short walk or drive
## from the player, runs on its own, and resolves whether or not the player
## ever sees it: racers sprint their lane and vanish over the next block, a
## mugger takes a purse or is interrupted and runs, a stranded driver makes a
## call and pulls away. Walking up to a mugging scares the mugger off;
## knocking him down before he escapes pays a small reward. Nothing here is
## persisted, so a reload never strands half an incident.
##
## Placement is deterministic for a given player position: it snaps to the
## nearest road (race, breakdown) or sidewalk node (mugging), chooses the side
## the player is facing, and never stages inside the opening plaza. Tests call
## [method start_event] with an explicit origin to stage one on demand.

signal event_started(kind: String)
signal event_finished(kind: String, outcome: String)

const KIND_RACE := "street_race"
const KIND_MUGGING := "mugging"
const KIND_BREAKDOWN := "breakdown"
const KINDS: Array[String] = [KIND_RACE, KIND_MUGGING, KIND_BREAKDOWN]

const RacerScene := preload("res://scenes/vehicles/ambient_racer.tscn")
const PedestrianScript := preload("res://scripts/ai/pedestrian.gd")

## The sidewalk block around the safehouse and its job boards. Incidents never
## stage inside it, so a courier drop or a shakedown prompt is not crowded out
## by a passing scene; races may still run through the nearby streets.
const PLAZA_CENTER := Vector3(0.0, 0.0, 54.0)
const PLAZA_RADIUS := 22.0

## Street events are a little more frequent than the audio cues that colour
## the same streets, so a session where the player stands still still sees
## something happen within a couple of minutes.
const EVENT_INTERVAL_DAY := Vector2(48.0, 88.0)
const EVENT_INTERVAL_NIGHT := Vector2(62.0, 112.0)
const EVENT_INTERVAL_RAIN := Vector2(44.0, 80.0)
const EVENT_SEED := 0x2A6B4
const FIRST_EVENT_DELAY := 24.0

const RACE_STAGE_TIME := 2.4
const RACE_MAX_TIME := 20.0
const RACE_LENGTH := 120.0
const RACE_GRID_GAP := 14.0
const RACE_COLORS: Array[Color] = [
	Color(0.48, 0.15, 0.16),
	Color(0.16, 0.30, 0.36),
]

const MUGGING_HOLD_TIME := 16.0
const MUGGING_FLEE_TIME := 8.0
const MUGGING_INTERRUPT_RADIUS := 5.5
const MUGGING_REWARD := 40

const BREAKDOWN_WAIT_TIME := 14.0
const BREAKDOWN_RUN_TIMEOUT := 30.0

const SCENE_MIN_DISTANCE := 32.0
const SCENE_MAX_DISTANCE := 84.0
const JUNCTION_CLEARANCE := 12.0

var player: PlayerController = null
var city: CityGenerator = null
var clock: WorldClock = null

var kind := ""
var active := false
var last_outcome := ""

var _rng := RandomNumberGenerator.new()
var _event_timer := FIRST_EVENT_DELAY
var _scheduler_enabled := true
var _total := 0
var _last_kind := ""
var _phase := ""
var _phase_time := 0.0
var _origin := Vector3.ZERO

var _actors: Array[Node3D] = []
var _racers: Array[AmbientRacer] = []
var _mugger: Pedestrian = null
var _victim: Pedestrian = null
var _breakdown_car: AmbientRacer = null
var _breakdown_driver: Pedestrian = null
var _rewarded := false


func _ready() -> void:
	add_to_group("ambient_events")
	_rng.seed = EVENT_SEED
	# Acceptance suites stage ambient scenes explicitly. Random staging during
	# an unrelated suite would change pedestrian counts and camera subjects, so
	# a redirected save root also keeps the scheduler idle.
	if SaveManager.test_storage:
		_scheduler_enabled = false


func setup(
	player_ref: PlayerController,
	city_ref: CityGenerator,
	clock_ref: WorldClock = null
) -> void:
	player = player_ref
	city = city_ref
	clock = clock_ref


func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	if player.dead:
		# A knockout sends the player to the safehouse; a staged purse or race
		# should not be waiting when they come back.
		dismiss_active("abandoned")
		return
	if not active:
		if not _scheduler_enabled:
			return
		_event_timer -= delta
		if _event_timer <= 0.0:
			_event_timer = _roll_interval()
			_try_start_random()
		return
	_phase_time += delta
	match kind:
		KIND_RACE:
			_tick_race()
		KIND_MUGGING:
			_tick_mugging()
		KIND_BREAKDOWN:
			_tick_breakdown()


func is_active() -> bool:
	return active


## Enables or disables random staging. Explicit [method start_event] calls
## still work, so a capture or a test can compose a scene on demand.
func set_scheduler_enabled(enabled: bool) -> void:
	_scheduler_enabled = enabled


func active_kind() -> String:
	return kind


func active_phase() -> String:
	return _phase


func event_origin() -> Vector3:
	return _origin


func event_count() -> int:
	return _total


func active_actor_count() -> int:
	var count := 0
	for actor in _actors:
		if actor != null and is_instance_valid(actor):
			count += 1
	return count


func racers() -> Array[AmbientRacer]:
	return _racers.duplicate()


## Seconds until the next unprompted event. Tests shorten this instead of
## waiting on wall-clock time.
func time_to_next_event() -> float:
	return _event_timer


func set_time_to_next_event(seconds: float) -> void:
	_event_timer = seconds


## Forces one event at or near `origin`. An empty kind picks by the current
## roll. Returns false when another event is live or the placement is blocked.
func start_event(
	kind_name := "",
	origin := Vector3.INF
) -> bool:
	if active or player == null or city == null:
		return false
	var chosen := kind_name
	if chosen == "":
		chosen = _next_kind()
	elif not KINDS.has(chosen):
		return false
	var place := origin
	if place == Vector3.INF:
		place = player.global_position
	last_outcome = ""
	_rewarded = false
	var started := false
	match chosen:
		KIND_RACE:
			started = _stage_race(place)
		KIND_MUGGING:
			started = _stage_mugging(place)
		KIND_BREAKDOWN:
			started = _stage_breakdown(place)
	if not started:
		return false
	kind = chosen
	active = true
	_total += 1
	_last_kind = chosen
	_phase_time = 0.0
	event_started.emit(kind)
	return true


## Ends the live event and removes every actor. Used by tests, death cleanup,
## and a save load that must not resume a half-played scene.
func dismiss_active(outcome := "cleared") -> void:
	if not active:
		return
	_finish(outcome)


## Steps the event clock without touching actor physics. The acceptance suite
## uses it to reach a phase boundary without waiting real seconds; actors still
## travel through the normal physics loop.
func advance_for_test(seconds: float) -> void:
	var remaining := maxf(seconds, 0.0)
	while remaining > 0.0 and active:
		var step := minf(remaining, 0.1)
		remaining -= step
		_phase_time += step
		match kind:
			KIND_RACE:
				_tick_race()
			KIND_MUGGING:
				_tick_mugging()
			KIND_BREAKDOWN:
				_tick_breakdown()


# --- Scheduling -------------------------------------------------------------

## Event family for one scheduler roll: street racing owns the night, muggings
## own the day, and rain sends more cars to the kerb and fewer racers out.
static func choose_kind(hour: float, weather: String, roll: float) -> String:
	var raining := weather == "rain" or weather == "storm"
	var night := hour >= 19.0 or hour < 6.0
	if raining:
		if roll < 0.12:
			return KIND_RACE
		if roll < 0.52:
			return KIND_MUGGING
		return KIND_BREAKDOWN
	if night:
		if roll < 0.52:
			return KIND_RACE
		if roll < 0.80:
			return KIND_MUGGING
		return KIND_BREAKDOWN
	if roll < 0.30:
		return KIND_RACE
	if roll < 0.72:
		return KIND_MUGGING
	return KIND_BREAKDOWN


## Seconds between street scenes for the current hour and weather. Mirrors the
## ambience scheduler so audio cues and real incidents share a city rhythm.
static func event_interval(hour: float, weather: String) -> Vector2:
	var night := hour >= 19.0 or hour < 6.0
	if weather == "rain" or weather == "storm":
		return EVENT_INTERVAL_RAIN
	if night:
		return EVENT_INTERVAL_NIGHT
	return EVENT_INTERVAL_DAY


func _roll_interval() -> float:
	var hour := clock.hour if clock != null else 21.5
	var weather := clock.weather if clock != null else "clear"
	var span := event_interval(hour, weather)
	return _rng.randf_range(span.x, span.y)


func _next_kind() -> String:
	var hour := clock.hour if clock != null else 21.5
	var weather := clock.weather if clock != null else "clear"
	var picked := choose_kind(hour, weather, _rng.randf())
	if picked == _last_kind and KINDS.size() > 1:
		# Back-to-back muggings on the same corner read as a bug, not a city.
		var index := KINDS.find(picked)
		picked = KINDS[(index + 1) % KINDS.size()]
	return picked


func _try_start_random() -> void:
	for _attempt in 3:
		if start_event(_next_kind()):
			return


# --- Street race ------------------------------------------------------------

func _stage_race(near: Vector3) -> bool:
	var frame := _road_frame(near)
	if frame.is_empty():
		return false
	var direction: Vector3 = frame["direction"]
	var sign_value: float = frame["sign"]
	var right: Vector3 = direction.cross(Vector3.UP).normalized()
	var near_along := _along(near, frame)
	var lead := _lead_distance(24.0, 2.2)
	var start := Vector3.ZERO
	var end := Vector3.ZERO
	for shift in [0.0, 12.0, 24.0, 36.0, -10.0]:
		var candidate := _road_point(frame, near_along + (lead + shift) * sign_value) \
			+ right * 3.0
		if candidate.distance_to(near) < 14.0:
			continue
		if _too_close_to_plaza(candidate) or _near_junction(candidate):
			continue
		if _near_junction(candidate - direction * RACE_GRID_GAP):
			continue
		var finish := candidate + direction * RACE_LENGTH
		if _outside_city(candidate) or _outside_city(finish):
			continue
		if not _lane_clear(candidate):
			continue
		if not _lane_clear(candidate - direction * RACE_GRID_GAP):
			continue
		start = candidate
		end = finish
		break
	if start == Vector3.ZERO:
		return false

	_origin = start
	_racers.clear()
	for index in 2:
		var car: AmbientRacer = RacerScene.instantiate() as AmbientRacer
		if car == null:
			continue
		car.name = "Racer%d" % index
		car.body_color = RACE_COLORS[index]
		car.rotation.y = atan2(-direction.x, -direction.z)
		car.route_end = end
		add_child(car)
		var spot := start - direction * (RACE_GRID_GAP * float(index))
		car.global_position = spot + Vector3.UP * 0.05
		_racers.append(car)
		_actors.append(car)
	if _racers.size() != 2:
		_discard_actors()
		return false
	_phase = "stage"
	Sfx.play_at(
		"car_horn",
		start + Vector3.UP * 1.2,
		-9.0,
		0.94,
		90.0,
		12.0,
		"Ambience"
	)
	if city != null:
		city.scare_pedestrians(start, 16.0)
	return true


func _tick_race() -> void:
	if _phase == "stage":
		if _phase_time < RACE_STAGE_TIME:
			return
		_phase = "run"
		_phase_time = 0.0
		for index in _racers.size():
			var car := _racers[index]
			if car == null or not is_instance_valid(car):
				continue
			car.launch(23.5 + float(index) * 1.2, car.route_end)
		var lead := _racers[0] if not _racers.is_empty() else null
		if lead != null and is_instance_valid(lead):
			Sfx.play_at(
				"tyre_screech",
				lead.global_position,
				-6.0,
				1.0,
				70.0,
				9.0,
				"Ambience"
			)
		return
	if _phase != "run":
		return
	var finished := 0
	for car in _racers:
		if car == null or not is_instance_valid(car):
			continue
		if car.is_finished():
			finished += 1
	if finished >= _racers.size():
		_finish("finished")
		return
	if _phase_time > RACE_MAX_TIME:
		_finish("timeout")


# --- Mugging ----------------------------------------------------------------

func _stage_mugging(near: Vector3) -> bool:
	var spot := _sidewalk_spot(near, SCENE_MIN_DISTANCE, SCENE_MAX_DISTANCE)
	if spot == Vector3.ZERO:
		return false
	if _too_close_to_plaza(spot):
		return false
	var tangent := _sidewalk_tangent(spot)
	var mugger_pos := spot + tangent * 1.15
	var seed_value := _event_seed(spot)
	_victim = PedestrianScript.new() as Pedestrian
	_victim.name = "MuggingVictim"
	_victim.setup_post(
		city.sidewalk_graph,
		spot,
		_yaw_toward(spot, mugger_pos),
		PedestrianActivity.Kind.CORNERED,
		seed_value,
		Color(0.44, 0.52, 0.62),
		city
	)
	add_child(_victim)
	_actors.append(_victim)

	_mugger = PedestrianScript.new() as Pedestrian
	_mugger.name = "Mugger"
	_mugger.setup_post(
		city.sidewalk_graph,
		mugger_pos,
		_yaw_toward(mugger_pos, spot),
		PedestrianActivity.Kind.TALK,
		seed_value + 7919,
		Color(0.14, 0.15, 0.18),
		city
	)
	add_child(_mugger)
	_actors.append(_mugger)

	_origin = spot
	_phase = "hold"
	return true


func _tick_mugging() -> void:
	if _mugger == null or not is_instance_valid(_mugger):
		_finish("despawned")
		return
	if _mugger.hit_count > 0 or _mugger.state == Pedestrian.State.DEFEATED:
		_on_mugger_hit()
	if _phase == "hold":
		if player.global_position.distance_to(_mugger.global_position) \
				<= MUGGING_INTERRUPT_RADIUS:
			_begin_mugging_flee("interrupted")
		elif _phase_time >= MUGGING_HOLD_TIME:
			_begin_mugging_flee("took_purse")
		return
	if _phase == "flee" and _phase_time >= MUGGING_FLEE_TIME:
		_finish(last_outcome)


func _begin_mugging_flee(outcome: String) -> void:
	last_outcome = outcome
	_phase = "flee"
	_phase_time = 0.0
	if _mugger != null and is_instance_valid(_mugger) \
			and _mugger.state != Pedestrian.State.DEFEATED:
		_mugger.panic_from(_victim.global_position, MUGGING_FLEE_TIME)
	if _victim != null and is_instance_valid(_victim):
		_victim.panic_from(_mugger.global_position, 5.0)


func _on_mugger_hit() -> void:
	if _phase != "flee":
		_begin_mugging_flee("stopped")
	else:
		last_outcome = "stopped"
	if _rewarded:
		return
	_rewarded = true
	GameState.add_money(MUGGING_REWARD)
	Sfx.play("cash", -6.0, 0.94)
	GameState.show_toast("Mugging stopped — $%d" % MUGGING_REWARD)


# --- Breakdown --------------------------------------------------------------

func _stage_breakdown(near: Vector3) -> bool:
	var frame := _road_frame(near)
	if frame.is_empty():
		return false
	var direction: Vector3 = frame["direction"]
	var sign_value: float = frame["sign"]
	var right: Vector3 = direction.cross(Vector3.UP).normalized()
	var lead := _lead_distance(34.0, 1.2)
	var car_pos := Vector3.ZERO
	var route_end := Vector3.ZERO
	for shift in [0.0, 14.0, 28.0, 42.0, -14.0]:
		var base := _road_point(frame, _along(near, frame) + (lead + shift) * sign_value)
		# A car stopped on a crosswalk or in the middle of a junction reads as
		# a traffic bug, so the kerbside scene stays clear of both.
		if _near_junction(base):
			continue
		var candidate := base + right * 5.2
		if candidate.distance_to(near) < 18.0:
			continue
		if _too_close_to_plaza(candidate):
			continue
		var finish := candidate + direction * 70.0
		if _outside_city(candidate) or _outside_city(finish):
			continue
		if not _lane_clear(candidate, 4.2):
			continue
		car_pos = candidate
		route_end = finish
		break
	if car_pos == Vector3.ZERO:
		return false

	_breakdown_car = RacerScene.instantiate() as AmbientRacer
	if _breakdown_car == null:
		return false
	_breakdown_car.name = "BrokenDownCar"
	_breakdown_car.body_color = Color(0.42, 0.36, 0.24)
	_breakdown_car.rotation.y = atan2(-direction.x, -direction.z)
	_breakdown_car.route_end = route_end
	add_child(_breakdown_car)
	_breakdown_car.global_position = car_pos + Vector3.UP * 0.05
	_actors.append(_breakdown_car)

	var driver_pos := car_pos + right * 2.9 + direction * 0.9
	driver_pos.y = city.sidewalk_graph.sidewalk_height(driver_pos)
	_breakdown_driver = PedestrianScript.new() as Pedestrian
	_breakdown_driver.name = "BreakdownDriver"
	_breakdown_driver.setup_post(
		city.sidewalk_graph,
		driver_pos,
		_yaw_toward(driver_pos, car_pos),
		PedestrianActivity.Kind.PHONE,
		_event_seed(driver_pos),
		Color(0.30, 0.34, 0.28),
		city
	)
	add_child(_breakdown_driver)
	_actors.append(_breakdown_driver)

	_origin = car_pos
	_phase = "wait"
	Sfx.play_at("car_horn", car_pos + Vector3.UP, -14.0, 0.82, 55.0, 8.0, "Ambience")
	return true


func _tick_breakdown() -> void:
	if _phase == "wait":
		if _phase_time < BREAKDOWN_WAIT_TIME:
			return
		_phase = "pull_away"
		_phase_time = 0.0
		if _breakdown_driver != null and is_instance_valid(_breakdown_driver):
			Sfx.play_at(
				"door",
				_breakdown_driver.global_position,
				-8.0,
				0.96,
				45.0,
				7.0,
				"Ambience"
			)
			_breakdown_driver.queue_free()
			_breakdown_driver = null
		if _breakdown_car != null and is_instance_valid(_breakdown_car):
			_breakdown_car.launch(8.5, _breakdown_car.route_end)
		return
	if _phase != "pull_away":
		return
	if _breakdown_car == null or not is_instance_valid(_breakdown_car):
		_finish("drove_off")
		return
	if _breakdown_car.is_finished():
		_finish("drove_off")
		return
	if _phase_time > BREAKDOWN_RUN_TIMEOUT:
		_finish("stalled")


# --- Shared ----------------------------------------------------------------

func _finish(outcome: String) -> void:
	if not active:
		return
	active = false
	last_outcome = outcome
	var finished_kind := kind
	kind = ""
	_phase = ""
	_phase_time = 0.0
	_origin = Vector3.ZERO
	_racers.clear()
	_mugger = null
	_victim = null
	_breakdown_car = null
	_breakdown_driver = null
	for actor in _actors:
		if actor != null and is_instance_valid(actor):
			actor.queue_free()
	_actors.clear()
	event_finished.emit(finished_kind, outcome)


## Removes actors staged before the event became active (an instantiation
## failure midway through a race or breakdown).
func _discard_actors() -> void:
	for actor in _actors:
		if actor != null and is_instance_valid(actor):
			actor.queue_free()
	_actors.clear()
	_racers.clear()
	_mugger = null
	_victim = null
	_breakdown_car = null
	_breakdown_driver = null


## How far ahead of the player to stage a road scene. A moving car needs more
## braking room than a pedestrian, so a race never spawns a stopped grid on
## top of a player already travelling at speed.
func _lead_distance(base: float, per_speed: float) -> float:
	if player == null or not is_instance_valid(player):
		return base
	if not player.in_vehicle or not is_instance_valid(player.current_car):
		return base
	return clampf(base + absf(player.current_car.speed) * per_speed, base, 72.0)


func _road_frame(near: Vector3) -> Dictionary:
	if city == null or city.road_centers.is_empty():
		return {}
	var x_centers := city.road_centers_x \
		if not city.road_centers_x.is_empty() else city.road_centers
	var z_centers := city.road_centers_z \
		if not city.road_centers_z.is_empty() else city.road_centers
	var x_road := _nearest_road_in(x_centers, near.x)
	var z_road := _nearest_road_in(z_centers, near.z)
	var horizontal := absf(near.z - z_road) <= absf(near.x - x_road)
	var axis := Vector3.RIGHT if horizontal else Vector3.BACK
	var forward := _player_forward()
	var sign_value := 1.0 if forward.dot(axis) >= 0.0 else -1.0
	return {
		"horizontal": horizontal,
		"road": z_road if horizontal else x_road,
		"axis": axis,
		"sign": sign_value,
		"direction": axis * sign_value,
	}


func _nearest_road_in(centers: Array[float], value: float) -> float:
	var best := 0.0
	var best_distance := INF
	for center in centers:
		var distance := absf(center - value)
		if distance < best_distance:
			best_distance = distance
			best = center
	return best


func _along(near: Vector3, frame: Dictionary) -> float:
	return near.x if bool(frame["horizontal"]) else near.z


func _road_point(frame: Dictionary, along: float) -> Vector3:
	var road: float = frame["road"]
	if bool(frame["horizontal"]):
		return Vector3(along, 0.05, road)
	return Vector3(road, 0.05, along)


func _outside_city(point: Vector3) -> bool:
	var limit := CityGenerator.CITY_EXTENT - 20.0
	return absf(point.x) > limit or absf(point.z) > limit


## A staged car must not materialise inside queued, parked, or player-driven
## traffic. The radius covers a sedan plus its sensor gap; traffic keeps
## moving, so the scheduler retries a blocked spot on the next roll.
func _lane_clear(point: Vector3, radius := 5.0) -> bool:
	if city == null:
		return true
	for node in get_tree().get_nodes_in_group("cars"):
		var car := node as Node3D
		if car == null or not is_instance_valid(car):
			continue
		var flat := Vector2(
			car.global_position.x - point.x, car.global_position.z - point.z
		)
		if flat.length() < radius:
			return false
	for raw in city.traffic_cars:
		var traffic := raw as TrafficCar
		if traffic == null or not is_instance_valid(traffic):
			continue
		var flat := Vector2(
			traffic.global_position.x - point.x, traffic.global_position.z - point.z
		)
		if flat.length() < radius:
			return false
	return true


func _near_junction(point: Vector3) -> bool:
	if city == null:
		return false
	var x_centers := city.road_centers_x \
		if not city.road_centers_x.is_empty() else city.road_centers
	var z_centers := city.road_centers_z \
		if not city.road_centers_z.is_empty() else city.road_centers
	var x_clear := INF
	for center in x_centers:
		x_clear = minf(x_clear, absf(center - point.x))
	var z_clear := INF
	for center in z_centers:
		z_clear = minf(z_clear, absf(center - point.z))
	return x_clear < JUNCTION_CLEARANCE and z_clear < JUNCTION_CLEARANCE


func _too_close_to_plaza(point: Vector3) -> bool:
	return point.distance_to(PLAZA_CENTER) < PLAZA_RADIUS


func _sidewalk_spot(near: Vector3, min_distance: float, max_distance: float) -> Vector3:
	if city == null or city.sidewalk_graph == null:
		return Vector3.ZERO
	var forward := _player_forward()
	var best := Vector3.ZERO
	var best_score := -INF
	var fallback := Vector3.ZERO
	var fallback_distance := INF
	for raw in city.sidewalk_graph.points:
		var point := raw as Vector3
		var to := Vector3(point.x - near.x, 0.0, point.z - near.z)
		var distance := to.length()
		if distance < min_distance or distance > max_distance:
			continue
		if distance < fallback_distance:
			fallback_distance = distance
			fallback = point
		if to.length_squared() < 0.001:
			continue
		var facing := to.normalized().dot(forward)
		if facing < -0.1:
			continue
		var score := facing * 28.0 - absf(distance - (min_distance + max_distance) * 0.5) * 0.4
		if score > best_score:
			best_score = score
			best = point
	return best if best != Vector3.ZERO else fallback


func _sidewalk_tangent(point: Vector3) -> Vector3:
	var node := city.sidewalk_graph.nearest_node(point)
	if node >= 0:
		var neighbors := city.sidewalk_graph.astar.get_point_connections(node)
		for neighbor in neighbors:
			var other := city.sidewalk_graph.point(int(neighbor))
			var flat := Vector3(other.x - point.x, 0.0, other.z - point.z)
			if flat.length_squared() > 0.25:
				return flat.normalized()
	return Vector3.RIGHT


func _player_forward() -> Vector3:
	if player == null or not is_instance_valid(player):
		return Vector3.FORWARD
	var rig := player.camera_rig
	if rig != null:
		var forward := -rig.global_transform.basis.z
		forward.y = 0.0
		if forward.length_squared() > 0.001:
			return forward.normalized()
	return -player.global_transform.basis.z


func _yaw_toward(from: Vector3, toward: Vector3) -> float:
	var flat := Vector3(toward.x - from.x, 0.0, toward.z - from.z)
	if flat.length_squared() < 0.0001:
		return 0.0
	flat = flat.normalized()
	return atan2(-flat.x, -flat.z)


func _event_seed(point: Vector3) -> int:
	return EVENT_SEED + int(absf(point.x * 13.0 + point.z * 7.0)) + _total * 1049
