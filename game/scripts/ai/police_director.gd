class_name PoliceDirector
extends Node3D
## Per-district heat and the police response.
##
## Crimes add heat to the district where they happen. Heat decays after a quiet
## period. Crossing the alert line sends officers to investigate; wanted and
## lockdown send armed officers and pursuit cruisers after the player, and a
## lockdown seals one approach with a roadblock.

signal heat_changed(district: int, value: float, tier: int)
signal district_changed(district: int)
signal officer_dispatched(district: int, officer: PoliceOfficer)
signal officer_engaged(district: int, officer: PoliceOfficer)
signal officer_down(district: int, officer: PoliceOfficer)
signal cruiser_dispatched(district: int, cruiser: PoliceCruiser)
signal roadblock_deployed(district: int, cruiser: PoliceCruiser)
signal pit_attempted(district: int, cruiser: PoliceCruiser, target: Vehicle)
signal player_arrested(district: int, fine: int)
signal heat_cleared

const PoliceOfficerScript := preload("res://scripts/ai/police_officer.gd")
const PoliceCruiserScript := preload("res://scripts/ai/police_cruiser.gd")

const MAX_HEAT := 100.0
const GUNSHOT_HEAT := 20.0
const ASSAULT_HEAT := 12.0
const LETHAL_ASSAULT_HEAT := 35.0
const OFFICER_ASSAULT_HEAT := 30.0
const OFFICER_DOWN_HEAT := 60.0
const DECAY_DELAY := 8.0
const DECAY_RATE := 3.0
## One radio response per district per window. Heat still rises and falls with
## every crime, but a burst of gunfire cannot summon a fresh wave each shot:
## responding officers keep their assignment until the tier actually climbs.
const RESPONSE_COOLDOWN := 8.0
## A crime opens a radio call, not a teleport. The nearest patrol still has to
## hear the call and cross the block; distant officers take longer. Wanted and
## lockdown calls are prioritised, but even they never appear on the spot.
const RESPONSE_DELAY_MIN := 3.5
const RESPONSE_DELAY_MAX := 9.0
const RESPONSE_DELAY_WANTED := 0.65
const RESPONSE_DELAY_LOCKDOWN := 0.45
const ALERT_THRESHOLD := 20.0
const WANTED_THRESHOLD := 50.0
const LOCKDOWN_THRESHOLD := 80.0
const SUSPICION_SECONDS := 12.0
const PERCEPTION_INTERVAL := 0.2
const OFFICER_SEED := 20261202
const PATROL_RADIUS := 110.0
const MAX_PATROL_NODES := 10
const DISTRICT_NAMES := ["DOWNTOWN", "LOWLINE", "ASH ROW", "KILNWORKS", "MERIDIAN"]
const STATE_NAMES := ["CALM", "INVESTIGATING", "WANTED", "LOCKDOWN"]
## Four patrol officers plus one traffic and one sergeant guarantee all three
## uniforms are visible in the opening foot patrol.
const OFFICER_LIVERIES := [0, 0, 0, 0, 1, 2]
const RESPONDER_COUNTS := [0, 2, 3, 6, 7]
## Six patrol officers plus a handful of cruiser crews. The cap keeps a long
## siege from growing the roster without bound; a cruiser with no slot left
## still holds the scene with its light bar.
const MAX_OFFICERS := 12
## No pursuit cars at alert; one at wanted; two pursuits plus one roadblock at
## lockdown.
const CRUISER_COUNTS := [0, 0, 1, 3, 4]
const CRUISER_LANE_OFFSET := 3.0
## Spawn far enough away that the siren arrives before the car does. The old
## 64-86 m entry put a cruiser on the player in about four seconds and read as
## a car materialising at the end of the street.
const CRUISER_SPAWN_DISTANCES := [110.0, 140.0, 170.0]
const CRUISER_SPAWN_SEPARATION := 18.0
## Higher tiers field several cars. A short gap between entries lets the player
## hear each siren arrive instead of watching the whole fleet pop in together.
const CRUISER_ENTRY_SPACING := 2.5
const CRUISER_MAX_RANGE := 260.0
const CRUISER_REFRESH := 0.5
## A wanted suspect who stands still, keeps their hands off a weapon, and lets
## an officer close the distance is taken in rather than shot. The fine is a
## share of cash on hand, capped like the medical bill.
const ARREST_RANGE := 2.6
const ARREST_HOLD := 1.5
const ARREST_MAX_SPEED := 0.9
const ARREST_FINE_RATE := 0.15
const ARREST_FINE_CAP := 750
## A PIT only answers a wanted or lockdown chase, never a tier-one call.
const PIT_MIN_TIER := 2
## Six officers cover the centre plus the east, west, and north approaches.
const START_NODES := [
	[CityGenerator.CENTER_INDEX, CityGenerator.CENTER_INDEX, 0],
	[CityGenerator.CENTER_INDEX, CityGenerator.CENTER_INDEX, 2],
	[CityGenerator.CENTER_INDEX + 1, CityGenerator.CENTER_INDEX, 1],
	[CityGenerator.CENTER_INDEX, CityGenerator.CENTER_INDEX + 1, 1],
	[CityGenerator.CENTER_INDEX - 2, CityGenerator.CENTER_INDEX, 2],
	[CityGenerator.CENTER_INDEX, CityGenerator.CENTER_INDEX - 2, 3],
]

var city: CityGenerator = null
var player: Node3D = null
var officers: Array[PoliceOfficer] = []
var cruisers: Array[PoliceCruiser] = []
var heat: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
var current_district := 0
var crimes_reported := 0
var dispatched_count := 0
var pit_count := 0
var arrests := 0

var _cooldown: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
var _response_cooldown: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
var _last_dispatched_tier: Array[int] = [0, 0, 0, 0, 0]
## Where the last response was sent. Re-reporting the same firefight does not
## open a new radio call; a crime in another part of the district can.
var _last_dispatch_position: Array[Vector3] = [
	Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO
]
var _district_timer := 0.0
var _perception_timer := 0.0
var _cruiser_timer := 0.0
var _cruiser_spawn_delay := 0.0
var _last_crime_msec := 0
var _cruiser_serial := 0
var _arrest_timer := 0.0
## Officer id -> {officer, position, tier, delay}. A queued call is visible in
## heat immediately but only reaches the officer when the timer expires.
var _pending_responses: Dictionary = {}


func setup(city_ref: CityGenerator, player_ref: Node3D) -> void:
	add_to_group("police_director")
	city = city_ref
	player = player_ref
	if city == null or player == null:
		return
	for index in START_NODES.size():
		_spawn_officer(index)
	current_district = city.district_at_world(player.global_position)
	district_changed.emit(current_district)
	_district_timer = 0.25


func _process(delta: float) -> void:
	if city == null or player == null:
		return
	for district in heat.size():
		_response_cooldown[district] = maxf(0.0, _response_cooldown[district] - delta)
		if _cooldown[district] > 0.0:
			_cooldown[district] = maxf(0.0, _cooldown[district] - delta)
			continue
		if heat[district] <= 0.0:
			continue
		# An active chase keeps the district hot. Heat only starts decaying
		# once every officer and cruiser has lost the suspect, so a wanted car
		# does not drive away while it still has the player in sight.
		if _district_is_active(district):
			_cooldown[district] = DECAY_DELAY
			continue
		var previous := heat[district]
		heat[district] = maxf(0.0, heat[district] - DECAY_RATE * delta)
		if not is_equal_approx(previous, heat[district]):
			_last_dispatched_tier[district] = mini(
				_last_dispatched_tier[district],
				tier_for(district)
			)
			if heat[district] <= 0.0:
				_last_dispatch_position[district] = Vector3.ZERO
			heat_changed.emit(district, heat[district], tier_for(district))

	_district_timer = maxf(0.0, _district_timer - delta)
	if _district_timer <= 0.0:
		_district_timer = 0.25
		var district := city.district_at_world(player.global_position)
		if district != current_district:
			current_district = district
			district_changed.emit(district)

	_perception_timer = maxf(0.0, _perception_timer - delta)
	if _perception_timer <= 0.0:
		_perception_timer = PERCEPTION_INTERVAL
		_update_perception()

	_tick_arrest(delta)
	_tick_pit()

	_cruiser_timer = maxf(0.0, _cruiser_timer - delta)
	_cruiser_spawn_delay = maxf(0.0, _cruiser_spawn_delay - delta)
	if _cruiser_timer <= 0.0:
		_cruiser_timer = CRUISER_REFRESH
		_refresh_cruisers()

	_tick_pending_responses(delta)


func report_gunshot(world_position: Vector3) -> void:
	_report(world_position, GUNSHOT_HEAT)


func report_assault(world_position: Vector3, lethal: bool) -> void:
	_report(world_position, LETHAL_ASSAULT_HEAT if lethal else ASSAULT_HEAT)


## A non-lethal hit on an officer. A down is handled by the officer's signal so
## one killing blow cannot be counted twice.
func report_officer_attacked(world_position: Vector3) -> void:
	_report(world_position, OFFICER_ASSAULT_HEAT)


func report_crime(world_position: Vector3, amount: float) -> void:
	_report(world_position, amount)


## Clears every district and sends officers back to their patrol corners.
func clear_heat() -> void:
	for district in heat.size():
		heat[district] = 0.0
		_cooldown[district] = 0.0
		_response_cooldown[district] = 0.0
		_last_dispatched_tier[district] = 0
		_last_dispatch_position[district] = Vector3.ZERO
		heat_changed.emit(district, 0.0, 0)
	_pending_responses.clear()
	for officer in officers:
		officer.recall()
	_clear_cruisers()
	_cruiser_spawn_delay = 0.0
	_last_crime_msec = 0
	heat_cleared.emit()


func get_heat(district: int) -> float:
	if district < 0 or district >= heat.size():
		return 0.0
	return heat[district]


## A suspect who stands still with an officer on top of them is arrested. The
## timer only runs while the conditions hold, so running, driving, or drawing a
## weapon cancels the arrest.
func _tick_arrest(delta: float) -> void:
	if not _can_arrest():
		_arrest_timer = 0.0
		return
	_arrest_timer += delta
	if _arrest_timer >= ARREST_HOLD:
		_arrest_player()


func _can_arrest() -> bool:
	if city == null or player == null or not is_instance_valid(player):
		return false
	if current_district < 0 or current_district >= heat.size():
		return false
	if heat[current_district] <= 0.0 or tier_for(current_district) < 1:
		return false
	if player.get("dead") == true or player.get("in_vehicle") == true:
		return false
	if _player_is_armed():
		return false
	if player is CharacterBody3D:
		if (player as CharacterBody3D).velocity.length() > ARREST_MAX_SPEED:
			return false
	for officer in officers:
		if officer == null or not is_instance_valid(officer) or officer.is_down():
			continue
		if officer.global_position.distance_to(player.global_position) <= ARREST_RANGE:
			return true
	return false


func arrest_fine() -> int:
	return mini(ARREST_FINE_CAP, int(floor(float(GameState.money) * ARREST_FINE_RATE)))


func _arrest_player() -> void:
	if city == null or player == null:
		return
	var district := current_district
	var fine := arrest_fine()
	_arrest_timer = 0.0
	arrests += 1
	clear_heat()
	player_arrested.emit(district, fine)


## Advances the compliance timer while the director's own process is paused.
## Acceptance probes use this instead of waiting out the hold in real time.
func advance_arrest(seconds: float) -> void:
	var remaining := maxf(seconds, 0.0)
	while remaining > 0.0:
		var step := minf(remaining, 0.1)
		_tick_arrest(step)
		remaining -= step


## A wanted or lockdown cruiser behind the suspect's car tries a rear-quarter
## PIT. The cruiser's own cooldown and geometry decide whether it lands.
func _tick_pit() -> void:
	if player == null or city == null:
		return
	if tier_for(current_district) < PIT_MIN_TIER:
		return
	if player.get("in_vehicle") != true:
		return
	var car_value: Variant = player.get("current_car")
	if not (car_value is Vehicle):
		return
	var car := car_value as Vehicle
	if car.destroyed:
		return
	for cruiser in cruisers:
		if not is_instance_valid(cruiser) or not cruiser.pursuing:
			continue
		if cruiser.global_position.distance_to(player.global_position) > 18.0:
			continue
		if cruiser.try_pit(car):
			pit_count += 1
			pit_attempted.emit(current_district, cruiser, car)


func get_save_data() -> Dictionary:
	var heat_values: Array[float] = []
	for value in heat:
		heat_values.append(value)
	return {
		"heat": heat_values,
		"district": current_district,
		"crimes_reported": crimes_reported,
		"arrests": arrests,
		"pits": pit_count,
	}


## Restores per-district heat after the player is placed. A missing block (an
## older save) clears the board instead of inheriting a live chase. A restored
## wanted district reopens its radio call so officers answer the load.
func load_save_data(data: Dictionary) -> void:
	if city == null or player == null:
		return
	# Clear the live chase (recall officers, retire cruisers, reset radio
	# timers) before applying the saved heat so a load never stacks two
	# responses on the same street.
	clear_heat()
	var saved_heat: Array = []
	var heat_value: Variant = data.get("heat", [])
	if typeof(heat_value) == TYPE_ARRAY:
		saved_heat = heat_value as Array
	for district in heat.size():
		var value := 0.0
		if district < saved_heat.size():
			var raw: Variant = saved_heat[district]
			if typeof(raw) == TYPE_FLOAT or typeof(raw) == TYPE_INT:
				value = clampf(float(raw), 0.0, MAX_HEAT)
		heat[district] = value
		_cooldown[district] = DECAY_DELAY if value > 0.0 else 0.0
		_response_cooldown[district] = 0.0
		_last_dispatched_tier[district] = 0
		_last_dispatch_position[district] = Vector3.ZERO
	crimes_reported = int(data.get("crimes_reported", 0))
	arrests = int(data.get("arrests", 0))
	pit_count = int(data.get("pits", 0))
	_pending_responses.clear()
	_arrest_timer = 0.0
	_last_crime_msec = Time.get_ticks_msec() if total_heat() > 0.0 else 0
	current_district = city.district_at_world(player.global_position)
	district_changed.emit(current_district)
	for district in heat.size():
		heat_changed.emit(district, heat[district], tier_for(district))
	var best_tier := 0
	var best_district := current_district
	for district in heat.size():
		var tier := tier_for(district)
		if tier > best_tier:
			best_tier = tier
			best_district = district
	if best_tier >= 1:
		_dispatch(best_district, player.global_position)


func total_heat() -> float:
	var total := 0.0
	for value in heat:
		total += value
	return total


func tier_for(district: int) -> int:
	return tier_for_value(get_heat(district))


func active_investigations() -> int:
	var count := 0
	for officer in officers:
		if officer.is_investigating():
			count += 1
	return count


func engaged_officers() -> int:
	var count := 0
	for officer in officers:
		if officer.is_engaged():
			count += 1
	return count


static func tier_for_value(value: float) -> int:
	if value >= LOCKDOWN_THRESHOLD:
		return 3
	if value >= WANTED_THRESHOLD:
		return 2
	if value >= ALERT_THRESHOLD:
		return 1
	return 0


static func district_name(district: int) -> String:
	if district < 0 or district >= DISTRICT_NAMES.size():
		return "UNKNOWN"
	return DISTRICT_NAMES[district]


static func state_name(tier: int) -> String:
	if tier < 0 or tier >= STATE_NAMES.size():
		return "CALM"
	return STATE_NAMES[tier]


func _report(world_position: Vector3, amount: float) -> void:
	if city == null or amount <= 0.0:
		return
	var district := city.district_at_world(world_position)
	crimes_reported += 1
	_last_crime_msec = Time.get_ticks_msec()
	heat[district] = minf(MAX_HEAT, heat[district] + amount)
	_cooldown[district] = DECAY_DELAY
	heat_changed.emit(district, heat[district], tier_for(district))
	# Respond once, not once per shot. A burst of gunfire raises heat, but the
	# same officers stay on the call until the district actually escalates, the
	# radio window reopens for a crime elsewhere, or the incident goes quiet.
	var tier := tier_for(district)
	var moved := (
		_last_dispatch_position[district] == Vector3.ZERO
		or _last_dispatch_position[district].distance_to(world_position) > 45.0
	)
	if tier > _last_dispatched_tier[district] or (
		tier > 0 and _response_cooldown[district] <= 0.0 and moved
	):
		_last_dispatched_tier[district] = tier
		_response_cooldown[district] = RESPONSE_COOLDOWN
		_last_dispatch_position[district] = world_position
		_dispatch(district, world_position)


func _dispatch(district: int, world_position: Vector3) -> void:
	var tier := tier_for(district)
	if tier <= 0:
		return
	var pool: Array[PoliceOfficer] = []
	for officer in officers:
		if officer.is_down():
			continue
		if officer.home_district == district:
			pool.append(officer)
	if pool.is_empty():
		for officer in officers:
			if not officer.is_down():
				pool.append(officer)
	pool.sort_custom(
		func(a: PoliceOfficer, b: PoliceOfficer) -> bool:
			return (
				a.global_position.distance_squared_to(world_position)
				< b.global_position.distance_squared_to(world_position)
			)
	)
	var responders := mini(RESPONDER_COUNTS[tier], pool.size())
	for index in responders:
		var officer := pool[index]
		var distance := officer.global_position.distance_to(world_position)
		var delay := lerpf(
			RESPONSE_DELAY_MIN,
			RESPONSE_DELAY_MAX,
			clampf(distance / 120.0, 0.0, 1.0)
		)
		if tier >= 3:
			delay *= RESPONSE_DELAY_LOCKDOWN
		elif tier >= 2:
			delay *= RESPONSE_DELAY_WANTED
		# A repeated call for the same officer keeps the earliest radio slot
		# instead of resetting the wait every time the district reports again.
		var id := officer.get_instance_id()
		var pending: Dictionary = _pending_responses.get(id, {})
		var wait := maxf(delay, 0.1)
		if not pending.is_empty():
			wait = minf(wait, float(pending["delay"]))
		_pending_responses[id] = {
			"officer": officer,
			"position": world_position,
			"tier": tier,
			"delay": wait,
		}
	_sync_cruisers(district, tier)


## Advances queued radio calls. Public so acceptance probes can step the delay
## deterministically while the director's own `_process` is paused.
func advance_pending_responses(seconds: float) -> void:
	var remaining := maxf(seconds, 0.0)
	while remaining > 0.0:
		var step := minf(remaining, 0.1)
		_tick_pending_responses(step)
		remaining -= step


## Advances the cruiser entry clock and fleet refresh while the director's own
## `_process` is paused. Used by acceptance probes for staggered entries.
func advance_cruiser_spawns(seconds: float) -> void:
	var remaining := maxf(seconds, 0.0)
	while remaining > 0.0:
		var step := minf(remaining, 0.1)
		_cruiser_spawn_delay = maxf(0.0, _cruiser_spawn_delay - step)
		_refresh_cruisers()
		remaining -= step


func pending_response_count() -> int:
	return _pending_responses.size()


func _tick_pending_responses(delta: float) -> void:
	if _pending_responses.is_empty():
		return
	var ready: Array[int] = []
	for id in _pending_responses.keys():
		var data: Dictionary = _pending_responses[id]
		data["delay"] = float(data["delay"]) - delta
		if float(data["delay"]) <= 0.0:
			ready.append(int(id))
	for id in ready:
		var data: Dictionary = _pending_responses[id]
		_pending_responses.erase(id)
		var officer := data["officer"] as PoliceOfficer
		if not is_instance_valid(officer) or officer.is_down():
			continue
		var position: Vector3 = data["position"]
		var district := city.district_at_world(position) if city != null else 0
		if tier_for(district) <= 0:
			continue
		var tier := int(data["tier"])
		if tier >= 2 and player != null:
			officer.pursue(player, tier)
		else:
			officer.investigate(position)
		dispatched_count += 1
		officer_dispatched.emit(district, officer)


## Keeps the pursuit fleet matched to the current heat. Cruisers are only
## removed in the field when they fall far behind; a new one enters from the
## nearest clear lane so the pressure never depends on one car surviving.
func _refresh_cruisers() -> void:
	_prune_cruisers()
	if player == null:
		return
	var best_tier := 0
	var best_district := current_district
	for district in heat.size():
		var tier := tier_for(district)
		if tier > best_tier:
			best_tier = tier
			best_district = district
	for index in range(cruisers.size() - 1, -1, -1):
		var cruiser := cruisers[index]
		if not is_instance_valid(cruiser):
			cruisers.remove_at(index)
			continue
		if cruiser.global_position.distance_to(player.global_position) > CRUISER_MAX_RANGE:
			_retire_cruiser(index)
	_sync_cruisers(best_district, best_tier)


func _sync_cruisers(district: int, tier: int) -> void:
	if player == null or city == null:
		return
	# A stolen cruiser is the player's car now, not a responder. Drop it from the
	# fleet before counting or the director would retire or respawn around it.
	_prune_cruisers()
	if tier < 3:
		_remove_roadblocks()
	var target: int = CRUISER_COUNTS[clampi(tier, 0, CRUISER_COUNTS.size() - 1)]
	while cruisers.size() > target:
		var farthest := _farthest_cruiser_index()
		if farthest < 0:
			break
		_retire_cruiser(farthest)
	if tier < 2:
		# The next wanted call must be able to answer immediately; the spacing
		# only applies to additional cars inside the same response.
		_cruiser_spawn_delay = 0.0
		return
	while cruisers.size() < target:
		var want_roadblock := tier >= 3 and not _has_roadblock()
		var cruiser := _spawn_cruiser(district, want_roadblock)
		if cruiser == null and want_roadblock:
			cruiser = _spawn_cruiser(district, false)
		if cruiser == null:
			break


func _spawn_cruiser(district: int, roadblock: bool) -> PoliceCruiser:
	if _cruiser_spawn_delay > 0.0:
		return null
	var spot := _cruiser_spot(roadblock)
	if spot.is_empty():
		return null
	var start: Vector3 = spot["position"]
	var direction: Vector3 = spot["direction"]
	var cruiser: PoliceCruiser = PoliceCruiserScript.new()
	_cruiser_serial += 1
	cruiser.name = "Cruiser%d" % _cruiser_serial
	cruiser.setup_road_axes(
		city.road_centers_x,
		city.road_centers_z,
		city.road_widths_x,
		city.road_widths_z
	)
	if roadblock:
		var block_direction := direction.rotated(Vector3.UP, PI * 0.5)
		cruiser.setup_roadblock(
			city.road_centers,
			city.sidewalk_graph,
			start,
			direction,
			PoliceCruiser.yaw_for(block_direction),
			CityGenerator.CITY_EXTENT
		)
	else:
		cruiser.setup_pursuit(
			player,
			city.road_centers,
			city.sidewalk_graph,
			start,
			direction,
			CityGenerator.CITY_EXTENT
		)
	add_child(cruiser)
	cruisers.append(cruiser)
	_cruiser_spawn_delay = CRUISER_ENTRY_SPACING
	if roadblock:
		roadblock_deployed.emit(district, cruiser)
	else:
		cruiser_dispatched.emit(district, cruiser)
	return cruiser


## A lane point 110-170 m from the player, aimed back toward them. Pursuit cars
## enter from behind or from a street the player cannot see; a roadblock may
## enter ahead because it is stationary. Every candidate is tested against
## world and vehicle geometry.
func _cruiser_spot(roadblock: bool) -> Dictionary:
	var origin := player.global_position
	var forward := -player.global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.001:
		forward = Vector3(0.0, 0.0, -1.0)
	forward = forward.normalized()
	# Orbit cameras can look over the player's shoulder. Use the camera heading
	# when one exists so a car never appears inside the current view.
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		var camera_forward := -camera.global_transform.basis.z
		camera_forward.y = 0.0
		if camera_forward.length_squared() > 0.001:
			forward = camera_forward.normalized()
	var best: Dictionary = {}
	var best_score := INF
	for axis in 2:
		var line := origin.x if axis == 0 else origin.z
		var centers: Array[float] = (
			city.road_centers_x if axis == 0 else city.road_centers_z
		)
		var widths: Array[float] = (
			city.road_widths_x if axis == 0 else city.road_widths_z
		)
		var road_index := _nearest_road_index(centers, line)
		var road: float = centers[road_index]
		var lane_offset := CRUISER_LANE_OFFSET
		if road_index < widths.size():
			lane_offset = clampf(widths[road_index] * 0.214, 2.5, 3.3)
		for sign_value in [1.0, -1.0]:
			var direction := (
				Vector3(0.0, 0.0, sign_value)
				if axis == 0
				else Vector3(sign_value, 0.0, 0.0)
			)
			for distance in CRUISER_SPAWN_DISTANCES:
				var point := Vector3.ZERO
				# A roadblock sits in the lane the player would use to reach
				# it, so its lane side is opposite the oncoming direction that
				# a pursuit car uses.
				var lane_sign: float = -sign_value if roadblock else sign_value
				if axis == 0:
					point = Vector3(
						road - lane_offset * lane_sign,
						0.05,
						origin.z - direction.z * distance
					)
				else:
					point = Vector3(
						origin.x - direction.x * distance,
						0.05,
						road + lane_offset * lane_sign
					)
				if (
					absf(point.x) > CityGenerator.CITY_EXTENT - 14.0
					or absf(point.z) > CityGenerator.CITY_EXTENT - 14.0
				):
					continue
				if not _cruiser_spot_free(point):
					continue
				var ahead := (point - origin).dot(forward)
				# A pursuit car may only appear ahead when a building or prop
				# hides the entry. Otherwise it enters from behind.
				if not roadblock and ahead > 8.0 and not _cruiser_spot_hidden(point):
					continue
				var score := absf(distance - 130.0)
				if roadblock:
					if ahead < 8.0:
						score += 50.0
				elif ahead > 8.0:
					score += 120.0
				for existing in cruisers:
					if (
						is_instance_valid(existing)
						and existing.global_position.distance_squared_to(point)
						< CRUISER_SPAWN_SEPARATION * CRUISER_SPAWN_SEPARATION
					):
						score += 100.0
				if score < best_score:
					best_score = score
					best = {"position": point, "direction": direction}
	return best


func _cruiser_spot_free(point: Vector3) -> bool:
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.2, 1.2, 4.8)
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	params.collision_mask = 1 | 4 | 8 | 32 | 128
	params.transform = Transform3D(Basis.IDENTITY, point + Vector3.UP * 0.95)
	return get_world_3d().direct_space_state.intersect_shape(params, 1).is_empty()


## True when static world geometry blocks the line from the player's view to a
## candidate lane point, so an ahead-of-the-player entry stays out of sight.
func _cruiser_spot_hidden(point: Vector3) -> bool:
	var camera := get_viewport().get_camera_3d()
	var from := player.global_position + Vector3.UP * 1.4
	if camera != null:
		from = camera.global_position
	var query := PhysicsRayQueryParameters3D.create(
		from, point + Vector3.UP * 0.8, 1
	)
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _nearest_road_index(centers: Array[float], value: float) -> int:
	if centers.is_empty():
		return 0
	var best := 0
	var best_distance := INF
	for index in centers.size():
		var distance := absf(centers[index] - value)
		if distance < best_distance:
			best_distance = distance
			best = index
	return best


func _has_roadblock() -> bool:
	for cruiser in cruisers:
		if is_instance_valid(cruiser) and cruiser.roadblock_mode and not cruiser.driver:
			return true
	return false


func _remove_roadblocks() -> void:
	for index in range(cruisers.size() - 1, -1, -1):
		var cruiser := cruisers[index]
		if is_instance_valid(cruiser) and cruiser.roadblock_mode and not cruiser.driver:
			cruisers.remove_at(index)
			cruiser.depart()


func _farthest_cruiser_index() -> int:
	var best := -1
	var best_distance := -1.0
	for index in cruisers.size():
		var cruiser := cruisers[index]
		if not is_instance_valid(cruiser) or cruiser.driver:
			continue
		var distance := cruiser.global_position.distance_squared_to(player.global_position)
		if distance > best_distance:
			best_distance = distance
			best = index
	return best


func _retire_cruiser(index: int) -> void:
	var cruiser := cruisers[index]
	cruisers.remove_at(index)
	if not is_instance_valid(cruiser) or cruiser.driver:
		return
	# A destroyed cruiser is a scene, not a pooled extra. Leave the burnt shell
	# in the street instead of deleting it when the fleet count drops.
	if cruiser.destroyed:
		return
	# A car the player can see must not blink out. Let it drive away unless it
	# is already far beyond the pursuit range or has been destroyed.
	var distance := INF
	if player != null and is_instance_valid(player):
		distance = cruiser.global_position.distance_to(player.global_position)
	if distance > CRUISER_MAX_RANGE * 0.6:
		cruiser.queue_free()
	else:
		cruiser.depart()


func _clear_cruisers() -> void:
	for cruiser in cruisers:
		# A carjacked cruiser belongs to the player; clearing heat must not
		# delete the car out from under them. Anything else drives off.
		if is_instance_valid(cruiser) and not cruiser.driver:
			cruiser.depart()
	cruisers.clear()


func _prune_cruisers() -> void:
	for index in range(cruisers.size() - 1, -1, -1):
		var cruiser := cruisers[index]
		if (
			not is_instance_valid(cruiser)
			or cruiser.is_queued_for_deletion()
			or cruiser.driver
			or cruiser.retiring
			or cruiser.destroyed
		):
			cruisers.remove_at(index)


func _update_perception() -> void:
	if player == null or city == null:
		return
	if player.get("dead") == true:
		return
	var suspect := _player_is_suspect()
	for officer in officers:
		if officer.is_down():
			continue
		var district := city.district_at_world(officer.global_position)
		var tier := tier_for(district)
		if tier <= 0:
			if officer.is_engaged():
				officer.recall()
			continue
		if officer.is_engaged():
			officer.engagement_tier = maxi(officer.engagement_tier, tier)
			continue
		var distance := officer.global_position.distance_to(player.global_position)
		var range := 26.0 if tier == 1 else 45.0
		if distance > range:
			continue
		if not suspect and tier < 2:
			continue
		if _can_see(officer):
			officer.pursue(player, tier)
			officer_engaged.emit(district, officer)


func _player_is_suspect() -> bool:
	if _player_is_armed():
		return true
	if _last_crime_msec <= 0:
		return false
	return Time.get_ticks_msec() - _last_crime_msec <= int(SUSPICION_SECONDS * 1000.0)


## True while police in this district still have the player. Engaged officers
## within shouting distance or a pursuing cruiser within sight range hold the
## heat, so the response does not dissolve mid-chase.
func _district_is_active(district: int) -> bool:
	if player == null or not is_instance_valid(player):
		return false
	# An investigation still winds down on the quiet timer: only a wanted or
	# lockdown chase pins the district hot. Otherwise responding officers
	# standing near the suspect would keep a tier-one call alive forever.
	if tier_for(district) < 2:
		return false
	var player_district := district
	if city != null:
		player_district = city.district_at_world(player.global_position)
	for officer in officers:
		if officer == null or not is_instance_valid(officer):
			continue
		if not officer.is_engaged():
			continue
		if officer.global_position.distance_to(player.global_position) > 80.0:
			continue
		if district == player_district:
			return true
		if city != null and city.district_at_world(officer.global_position) == district:
			return true
	for cruiser in cruisers:
		if not is_instance_valid(cruiser) or not cruiser.pursuing:
			continue
		if cruiser.global_position.distance_to(player.global_position) > 120.0:
			continue
		if district == player_district:
			return true
		if city != null and city.district_at_world(cruiser.global_position) == district:
			return true
	return false


func _player_is_armed() -> bool:
	if player == null:
		return false
	var firearm: Variant = player.get("firearm")
	if firearm is FirearmController:
		return firearm.is_armed()
	return false


func _can_see(officer: PoliceOfficer) -> bool:
	if player == null:
		return false
	var from := officer.global_position + Vector3.UP * 1.35
	var to := player.global_position + Vector3.UP * 1.1
	var query := PhysicsRayQueryParameters3D.create(from, to, 1 | 4 | 8)
	query.collide_with_areas = false
	var result := get_world_3d().direct_space_state.intersect_ray(query)
	return result.is_empty()


func _on_officer_downed(officer: PoliceOfficer) -> void:
	if city == null:
		return
	var district := city.district_at_world(officer.global_position)
	var was_calm := tier_for(district) == 0
	heat[district] = minf(MAX_HEAT, heat[district] + OFFICER_DOWN_HEAT)
	_cooldown[district] = DECAY_DELAY
	_last_crime_msec = Time.get_ticks_msec()
	heat_changed.emit(district, heat[district], tier_for(district))
	officer_down.emit(district, officer)
	if was_calm or tier_for(district) >= 2:
		_dispatch(district, officer.global_position)


func _spawn_officer(index: int) -> void:
	var entry: Array = START_NODES[index]
	var node := city.sidewalk_graph.block_node(entry[0], entry[1], entry[2])
	var origin := city.sidewalk_graph.point(node)
	var officer: PoliceOfficer = PoliceOfficerScript.new()
	officer.name = "Officer%d" % (index + 1)
	officer.setup(
		city.sidewalk_graph,
		node,
		_patrol_nodes(origin),
		city.district_at(entry[0], entry[1]),
		OFFICER_SEED + index * 3571 + node * 17,
		player
	)
	officer.set_livery(OFFICER_LIVERIES[index % OFFICER_LIVERIES.size()])
	officer.downed.connect(_on_officer_downed.bind(officer))
	add_child(officer)
	officers.append(officer)


## Puts a cruiser crew on the street when the car pulls up beside a stopped
## suspect. Each officer steps out at a rear door and joins the foot pursuit;
## the car itself keeps its light bar and follows the chase. Returns the number
## of officers actually deployed.
func deploy_from_cruiser(cruiser: PoliceCruiser) -> int:
	if city == null or player == null or cruiser == null:
		return 0
	if not is_instance_valid(cruiser):
		return 0
	var district := city.district_at_world(cruiser.global_position)
	var basis := cruiser.global_transform.basis
	var deployed := 0
	for side: float in [-1.0, 1.0]:
		if officers.size() >= MAX_OFFICERS:
			break
		var door := (
			cruiser.global_position
			+ basis.x * side * 1.45
			- basis.z * 0.7
		)
		var officer := spawn_dismount(door, player)
		if officer == null:
			continue
		officer.pursue(player, 2)
		dispatched_count += 1
		officer_dispatched.emit(district, officer)
		deployed += 1
	return deployed


## Dismounts a patrol officer at a car door. Used when the player carjacks a
## cruiser: the officer steps out and gives chase instead of vanishing with the
## car. The new officer joins the same roster so heat, perception, and the down
## signal keep working for it.
func spawn_dismount(at: Vector3, target_ref: Node3D = null) -> PoliceOfficer:
	if city == null:
		return null
	var node := city.sidewalk_graph.nearest_node(at)
	if node < 0:
		return null
	var officer: PoliceOfficer = PoliceOfficerScript.new()
	officer.name = "OfficerDismount%d" % (officers.size() + 1)
	officer.setup(
		city.sidewalk_graph,
		node,
		_patrol_nodes(at),
		city.district_at_world(at),
		OFFICER_SEED + (officers.size() + 1) * 7919,
		player
	)
	officer.set_livery(PoliceOfficer.Livery.PATROL)
	officer.downed.connect(_on_officer_downed.bind(officer))
	add_child(officer)
	officer.global_position = at
	officers.append(officer)
	var target := target_ref if target_ref != null else player
	if target != null:
		officer.pursue(target, 2)
	return officer


func _patrol_nodes(origin: Vector3) -> Array[int]:
	var found: Array[int] = []
	for node in city.sidewalk_graph.node_count():
		if city.sidewalk_graph.point(node).distance_to(origin) <= PATROL_RADIUS:
			found.append(node)
	if found.size() <= MAX_PATROL_NODES:
		return found
	var sampled: Array[int] = []
	var step := maxi(1, found.size() / MAX_PATROL_NODES)
	var index := 0
	while index < found.size() and sampled.size() < MAX_PATROL_NODES:
		sampled.append(found[index])
		index += step
	return sampled
