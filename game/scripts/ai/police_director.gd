class_name PoliceDirector
extends Node3D
## Per-district heat and the police response.
##
## Crimes add heat to the district where they happen. Heat decays after a quiet
## period. Crossing the alert line sends officers to investigate; wanted and
## lockdown send armed officers after the player. Officers have health, chase,
## use a baton at close range, and return fire at higher tiers.

signal heat_changed(district: int, value: float, tier: int)
signal district_changed(district: int)
signal officer_dispatched(district: int, officer: PoliceOfficer)
signal officer_engaged(district: int, officer: PoliceOfficer)
signal officer_down(district: int, officer: PoliceOfficer)
signal heat_cleared

const PoliceOfficerScript := preload("res://scripts/ai/police_officer.gd")

const MAX_HEAT := 100.0
const GUNSHOT_HEAT := 20.0
const ASSAULT_HEAT := 12.0
const LETHAL_ASSAULT_HEAT := 35.0
const OFFICER_ASSAULT_HEAT := 30.0
const OFFICER_DOWN_HEAT := 60.0
const DECAY_DELAY := 8.0
const DECAY_RATE := 3.0
const ALERT_THRESHOLD := 20.0
const WANTED_THRESHOLD := 50.0
const LOCKDOWN_THRESHOLD := 80.0
const SUSPICION_SECONDS := 12.0
const PERCEPTION_INTERVAL := 0.2
const OFFICER_SEED := 20261202
const PATROL_RADIUS := 110.0
const MAX_PATROL_NODES := 10
const DISTRICT_NAMES := ["DOWNTOWN", "COMMERCIAL", "RESIDENTIAL", "INDUSTRIAL"]
const STATE_NAMES := ["CALM", "INVESTIGATING", "WANTED", "LOCKDOWN"]
const RESPONDER_COUNTS := [0, 2, 3, 6]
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
var heat: Array[float] = [0.0, 0.0, 0.0, 0.0]
var current_district := 0
var crimes_reported := 0
var dispatched_count := 0

var _cooldown: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _district_timer := 0.0
var _perception_timer := 0.0
var _last_crime_msec := 0


func setup(city_ref: CityGenerator, player_ref: Node3D) -> void:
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
		if _cooldown[district] > 0.0:
			_cooldown[district] = maxf(0.0, _cooldown[district] - delta)
			continue
		if heat[district] <= 0.0:
			continue
		var previous := heat[district]
		heat[district] = maxf(0.0, heat[district] - DECAY_RATE * delta)
		if not is_equal_approx(previous, heat[district]):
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
		heat_changed.emit(district, 0.0, 0)
	for officer in officers:
		officer.recall()
	_last_crime_msec = 0
	heat_cleared.emit()


func get_heat(district: int) -> float:
	if district < 0 or district >= heat.size():
		return 0.0
	return heat[district]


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
		if tier >= 2 and player != null:
			pool[index].pursue(player, tier)
		else:
			pool[index].investigate(world_position)
		dispatched_count += 1
		officer_dispatched.emit(district, pool[index])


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
	officer.downed.connect(_on_officer_downed.bind(officer))
	add_child(officer)
	officers.append(officer)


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
