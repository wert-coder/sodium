class_name AmbientDirector
extends Node
## Layered city ambience: day/night traffic beds, weather rain, a distant
## construction site, and scheduled off-screen street events.
##
## The beds crossfade continuously from the world clock, so dawn and dusk are a
## slow change of traffic character rather than a switch. Rain sits on its own
## layer and ducks the street beds slightly, while one-shots (sirens, horns,
## dogs, site clanks) are positioned in the world so they pan and fade as the
## player turns or drives away.
##
## Placement is fixed and deterministic: the construction bed is anchored at a
## known block so its clanks keep the same bearing every session, and the event
## scheduler uses a seeded RNG that tests can reason about.

signal ambient_event(event_name: String)

## Full-volume bed levels. The Ambience bus default (-3 dB) makes the street
## bed sit under footsteps, engines, and dialogue.
const DAY_BED_DB := -19.0
const NIGHT_BED_DB := -22.0
const RAIN_BED_DB := -11.0
const CONSTRUCTION_BED_DB := -9.0
const SILENT_DB := -80.0

## Under-construction block east of the plaza. The site itself is outside the
## opening view, so the bed reads as a distant source of clanks and machinery.
const CONSTRUCTION_SITE := Vector3(216.0, 0.0, 108.0)
const CONSTRUCTION_MAX_DISTANCE := 360.0
const CONSTRUCTION_UNIT_SIZE := 45.0

const EVENT_INTERVAL_DAY := Vector2(8.0, 20.0)
const EVENT_INTERVAL_NIGHT := Vector2(13.0, 30.0)
const EVENT_INTERVAL_RAIN := Vector2(7.0, 16.0)
const EVENT_DISTANCE_MIN := 18.0
const EVENT_DISTANCE_MAX := 72.0
const EVENT_SEED := 0x5A17E

var player: Node3D = null
var world_clock: WorldClock = null

var _day_bed: AudioStreamPlayer = null
var _night_bed: AudioStreamPlayer = null
var _rain_bed: AudioStreamPlayer = null
var _construction_bed: AudioStreamPlayer3D = null
var _event_timer := 5.0
var _last_event_name := ""
var _event_total := 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group("ambient_director")
	_rng.seed = EVENT_SEED
	_day_bed = Sfx.start_ambient_loop("city_day_loop", SILENT_DB)
	_night_bed = Sfx.start_ambient_loop("city_night_loop", SILENT_DB)
	_rain_bed = Sfx.start_ambient_loop("rain_loop", SILENT_DB)
	_construction_bed = Sfx.start_ambient_loop_at(
		"construction_loop",
		CONSTRUCTION_SITE,
		SILENT_DB,
		CONSTRUCTION_MAX_DISTANCE,
		CONSTRUCTION_UNIT_SIZE
	)
	for bed in [_day_bed, _night_bed, _rain_bed, _construction_bed]:
		if bed != null:
			# Sfx itself runs while paused so the engine can be faded by the
			# menus; the beds follow the world and stop under the pause screen.
			bed.process_mode = Node.PROCESS_MODE_PAUSABLE


func setup(player_ref: Node3D, clock_ref: WorldClock) -> void:
	player = player_ref
	world_clock = clock_ref
	_update_beds()


func _process(delta: float) -> void:
	if world_clock == null:
		return
	_update_beds()
	_update_events(delta)


## Day and night bed weights for a clock hour. Day is full through the working
## day and both beds share the dawn and dusk ramps, so the street never cuts.
static func bed_mix(hour: float) -> Vector2:
	var clock_hour := fposmod(hour, 24.0)
	var day := 0.0
	if clock_hour >= 8.0 and clock_hour <= 17.0:
		day = 1.0
	elif clock_hour > 5.0 and clock_hour < 8.0:
		day = smoothstep(5.0, 8.0, clock_hour)
	elif clock_hour > 17.0 and clock_hour < 20.5:
		day = 1.0 - smoothstep(17.0, 20.5, clock_hour)
	return Vector2(day, 1.0 - day)


## Event family for one scheduler roll. Rain favours sirens and horns, night
## favours sirens and dogs, and daytime is dominated by traffic and the site.
static func event_for(hour: float, weather: String, roll: float) -> String:
	var raining := weather == "rain" or weather == "storm"
	var night := hour >= 20.0 or hour < 6.0
	if raining:
		if roll < 0.4:
			return "distant_siren"
		if roll < 0.7:
			return "car_horn"
		return "dog_bark"
	if night:
		if roll < 0.45:
			return "distant_siren"
		if roll < 0.7:
			return "dog_bark"
		if roll < 0.9:
			return "car_horn"
		return "construction_clank"
	if roll < 0.45:
		return "car_horn"
	if roll < 0.65:
		return "construction_clank"
	if roll < 0.85:
		return "distant_siren"
	return "dog_bark"


## Seconds between street events for the current time and weather.
static func event_interval(hour: float, weather: String) -> Vector2:
	var raining := weather == "rain" or weather == "storm"
	var night := hour >= 20.0 or hour < 6.0
	if raining:
		return EVENT_INTERVAL_RAIN
	if night:
		return EVENT_INTERVAL_NIGHT
	return EVENT_INTERVAL_DAY


## Current bed gains for the live clock: day, night, rain, construction.
func bed_levels() -> Vector4:
	if world_clock == null:
		return Vector4.ZERO
	var mix := bed_mix(world_clock.hour)
	var duck := 1.0 - 0.28 * clampf(world_clock.rain_intensity, 0.0, 1.0)
	var rain := clampf(world_clock.rain_intensity, 0.0, 1.0)
	return Vector4(mix.x * duck, mix.y * duck, rain, _construction_level())


func rain_bed_volume_db() -> float:
	return _bed_volume(_rain_bed)


func construction_position() -> Vector3:
	return CONSTRUCTION_SITE


func bed_count() -> int:
	var count := 0
	for bed in [_day_bed, _night_bed, _rain_bed, _construction_bed]:
		if bed != null and is_instance_valid(bed):
			count += 1
	return count


func playing_bed_count() -> int:
	var count := 0
	for bed in [_day_bed, _night_bed, _rain_bed, _construction_bed]:
		if bed != null and is_instance_valid(bed) and Sfx.ambient_loop_playing(bed):
			count += 1
	return count


func last_event() -> String:
	return _last_event_name


func event_count() -> int:
	return _event_total


## Plays one named street event. Returns false when the sound is unknown or no
## positional voice was free. Exposed so tests and debug tools can force a cue.
func trigger_event(event_name: String) -> bool:
	var played := false
	match event_name:
		"distant_siren":
			var origin := _event_origin(48.0, EVENT_DISTANCE_MAX)
			played = Sfx.play_at(
				"distant_siren",
				origin,
				-9.0,
				_rng.randf_range(0.94, 1.07),
				150.0,
				22.0,
				"Ambience"
			)
		"car_horn":
			played = Sfx.play_at(
				"car_horn",
				_event_origin(EVENT_DISTANCE_MIN, 42.0),
				-11.0,
				_rng.randf_range(0.92, 1.08),
				80.0,
				10.0,
				"Ambience"
			)
		"dog_bark":
			played = Sfx.play_at(
				"dog_bark",
				_event_origin(12.0, 30.0),
				-13.0,
				_rng.randf_range(0.9, 1.1),
				48.0,
				7.0,
				"Ambience"
			)
		"construction_clank":
			played = Sfx.play_at(
				"construction_clank",
				CONSTRUCTION_SITE + _random_flat_offset(0.0, 7.0),
				-7.0,
				_rng.randf_range(0.92, 1.08),
				CONSTRUCTION_MAX_DISTANCE,
				CONSTRUCTION_UNIT_SIZE,
				"Ambience"
			)
		_:
			push_warning("[AmbientDirector] Unknown event '%s'" % event_name)
			return false
	if played:
		_last_event_name = event_name
		_event_total += 1
		ambient_event.emit(event_name)
	return played


func _update_beds() -> void:
	if world_clock == null:
		return
	var levels := bed_levels()
	_apply_bed(_day_bed, levels.x, DAY_BED_DB)
	_apply_bed(_night_bed, levels.y, NIGHT_BED_DB)
	_apply_bed(_rain_bed, levels.z, RAIN_BED_DB)
	_apply_bed(_construction_bed, levels.w, CONSTRUCTION_BED_DB)


func _apply_bed(bed, weight: float, base_db: float) -> void:
	if bed == null or not is_instance_valid(bed):
		return
	var volume := SILENT_DB
	if weight > 0.002:
		volume = maxf(SILENT_DB, base_db + linear_to_db(weight))
	Sfx.set_ambient_volume(bed, volume)


func _bed_volume(bed) -> float:
	if bed == null or not is_instance_valid(bed):
		return SILENT_DB
	if bed is AudioStreamPlayer:
		return (bed as AudioStreamPlayer).volume_db
	if bed is AudioStreamPlayer3D:
		return (bed as AudioStreamPlayer3D).volume_db
	return SILENT_DB


## The construction bed fades out well before its 3D cutoff so the site never
## pops in at the edge of hearing.
func _construction_level() -> float:
	if player == null or not is_instance_valid(player):
		return 1.0
	var distance := player.global_position.distance_to(CONSTRUCTION_SITE)
	return clampf(1.0 - (distance - 210.0) / 130.0, 0.0, 1.0)


func _update_events(delta: float) -> void:
	_event_timer -= delta
	if _event_timer > 0.0:
		return
	var interval := event_interval(world_clock.hour, world_clock.weather)
	_event_timer = _rng.randf_range(interval.x, interval.y)
	var event_name := event_for(world_clock.hour, world_clock.weather, _rng.randf())
	trigger_event(event_name)


func _event_origin(min_distance: float, max_distance: float) -> Vector3:
	var origin := Vector3.ZERO
	if player != null and is_instance_valid(player):
		origin = player.global_position
	return origin + _random_flat_offset(min_distance, max_distance)


func _random_flat_offset(min_distance: float, max_distance: float) -> Vector3:
	var direction := _rng.randf_range(-PI, PI)
	var distance := _rng.randf_range(min_distance, max_distance)
	return Vector3(cos(direction) * distance, 0.0, sin(direction) * distance)
