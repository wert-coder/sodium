extends Node
## Ambient event acceptance probe for E4-6.
##
## Exercises the street race, the mugging, and the roadside breakdown against
## the live city: deterministic scheduling, road/sidewalk placement, scripted
## car motion, the mugging reward, cleanup, and the transient (unsaved) event
## state. Run:
##   Godot --headless --path game res://tests/ambient_test.tscn
## Exits non-zero on failure so CI can gate on it.

var failures := 0
var scene: Node = null
var events: AmbientEvents = null
var player: PlayerController = null
var city: CityGenerator = null


func _ready() -> void:
	SaveManager.use_test_storage()
	SaveManager.autosave_enabled = false
	var packed := load("res://scenes/main.tscn") as PackedScene
	scene = packed.instantiate()
	add_child(scene)
	await _wait_physics(20)

	player = get_tree().get_first_node_in_group("player") as PlayerController
	city = get_tree().get_first_node_in_group("city") as CityGenerator
	events = get_tree().get_first_node_in_group("ambient_events") as AmbientEvents
	_check(events != null, "main scene wires the ambient event director")
	if events == null or player == null or city == null:
		_finish()
		return

	_check_schedule()
	await _check_race()
	await _check_mugging_interrupt()
	await _check_mugging_reward()
	await _check_breakdown()
	await _check_single_event()
	await _check_load_dismisses()

	_finish()


func _check_schedule() -> void:
	_check(
		AmbientEvents.choose_kind(12.0, "clear", 0.0) == AmbientEvents.KIND_RACE,
		"daytime rolls open with a street race"
	)
	_check(
		AmbientEvents.choose_kind(12.0, "clear", 0.35) == AmbientEvents.KIND_MUGGING,
		"daytime rolls favour a mugging"
	)
	_check(
		AmbientEvents.choose_kind(12.0, "clear", 0.9) == AmbientEvents.KIND_BREAKDOWN,
		"daytime rolls can put a car at the kerb"
	)
	_check(
		AmbientEvents.choose_kind(22.0, "clear", 0.2) == AmbientEvents.KIND_RACE,
		"night rolls favour the street race"
	)
	_check(
		AmbientEvents.choose_kind(22.0, "clear", 0.6) == AmbientEvents.KIND_MUGGING,
		"night can still stage a mugging"
	)
	_check(
		AmbientEvents.choose_kind(12.0, "rain", 0.9) == AmbientEvents.KIND_BREAKDOWN,
		"rain sends more cars to the kerb"
	)
	var day_span := AmbientEvents.event_interval(12.0, "clear")
	var night_span := AmbientEvents.event_interval(22.0, "clear")
	var rain_span := AmbientEvents.event_interval(12.0, "rain")
	_check(night_span.x > day_span.x, "night scenes are spaced further apart")
	_check(rain_span.x < day_span.x, "rain brings street scenes more often")


func _check_race() -> void:
	_check(
		events.start_event(AmbientEvents.KIND_RACE, player.global_position),
		"a street race stages near the player"
	)
	_check(events.active_kind() == AmbientEvents.KIND_RACE, "the race is the live event")
	_check(events.active_actor_count() == 2, "the race spawns two cars")
	var racers := events.racers()
	_check(racers.size() == 2, "both race cars are exposed to the suite")
	if racers.size() == 2:
		_check(
			racers[0].route_end.is_equal_approx(racers[1].route_end),
			"both cars share a finish line"
		)
		var saved := player.global_position
		player.global_position = racers[0].global_position + Vector3(0.0, 0.2, 1.0)
		player.try_enter_vehicle()
		_check(not player.in_vehicle, "the player cannot take over a race car")
		player.global_position = saved
	_check(events.event_origin().distance_to(player.global_position) > 10.0, "the race starts away from the player")
	_check(
		not events.start_event(AmbientEvents.KIND_MUGGING),
		"a second event cannot start while one is live"
	)

	events.advance_for_test(AmbientEvents.RACE_STAGE_TIME + 0.2)
	_check(events.active_phase() == "run", "the race launches after the stage beat")
	var lead := racers[0] if racers.size() > 0 else null
	if lead != null and is_instance_valid(lead):
		_check(lead.launched, "the lead car is launched")
		await _wait_physics(60)
		_check(lead.distance_travelled() > 3.0, "the lead car drives down its lane")
	events.advance_for_test(AmbientEvents.RACE_MAX_TIME + 1.0)
	_check(not events.is_active(), "the race resolves without the player")
	_check(events.last_outcome != "", "the race records an outcome")
	await _wait_frames(2)
	_check(events.active_actor_count() == 0, "race cars are cleaned up")


func _check_mugging_interrupt() -> void:
	var before := player.global_position
	_check(
		events.start_event(AmbientEvents.KIND_MUGGING, player.global_position),
		"a mugging stages on a nearby sidewalk"
	)
	_check(events.active_actor_count() == 2, "the mugging spawns a victim and a mugger")
	var mugger := events.get_node_or_null("Mugger") as Pedestrian
	_check(mugger != null, "the mugger is placed in the scene")
	if mugger != null:
		_check(mugger.is_on_post(), "the mugger holds a staged pose")
		player.global_position = mugger.global_position + Vector3(3.5, 0.0, 0.0)
		events.advance_for_test(0.2)
		_check(events.active_phase() == "flee", "walking up to the mugging scares the mugger off")
		_check(events.last_outcome == "interrupted", "an unarmed interruption records itself")
	events.advance_for_test(AmbientEvents.MUGGING_FLEE_TIME + 0.5)
	_check(not events.is_active(), "the interrupted mugging clears itself")
	await _wait_frames(2)
	player.global_position = before


func _check_mugging_reward() -> void:
	_check(
		events.start_event(AmbientEvents.KIND_MUGGING, player.global_position),
		"a second mugging stages for the reward check"
	)
	var mugger := events.get_node_or_null("Mugger") as Pedestrian
	_check(mugger != null, "the second mugger exists")
	if mugger == null:
		events.dismiss_active()
		return
	var before := GameState.money
	mugger.take_melee_hit(100.0, Vector3.RIGHT * 4.0, mugger.global_position)
	events.advance_for_test(0.2)
	_check(
		GameState.money == before + AmbientEvents.MUGGING_REWARD,
		"stopping the mugger pays the reward once"
	)
	_check(events.last_outcome == "stopped", "the stopped mugging records its outcome")
	events.advance_for_test(AmbientEvents.MUGGING_FLEE_TIME + 0.5)
	events.advance_for_test(0.1)
	_check(
		GameState.money == before + AmbientEvents.MUGGING_REWARD,
		"the reward is never paid twice"
	)
	await _wait_frames(2)


func _check_breakdown() -> void:
	_check(
		events.start_event(AmbientEvents.KIND_BREAKDOWN, player.global_position),
		"a breakdown stages at the kerb"
	)
	_check(events.active_actor_count() == 2, "the breakdown spawns a car and a driver")
	var car := events.get_node_or_null("BrokenDownCar") as AmbientRacer
	_check(car != null, "the broken-down car is a scripted racer")
	_check(events.active_phase() == "wait", "the driver waits beside the car")
	events.advance_for_test(AmbientEvents.BREAKDOWN_WAIT_TIME + 0.2)
	_check(events.active_phase() == "pull_away", "the driver gives up and gets in")
	await _wait_frames(1)
	_check(events.get_node_or_null("BreakdownDriver") == null, "the driver leaves the kerb")
	if car != null:
		_check(car.launched, "the repaired car pulls away")
		await _wait_physics(60)
		_check(car.distance_travelled() > 0.5, "the repaired car actually moves")
	events.dismiss_active()
	await _wait_frames(2)
	_check(not events.is_active(), "the breakdown clears on demand")
	_check(events.active_actor_count() == 0, "the breakdown car is removed")


func _check_single_event() -> void:
	_check(
		not events.start_event("not_a_scene", player.global_position),
		"unknown event names are refused"
	)
	_check(
		events.start_event(AmbientEvents.KIND_RACE, player.global_position),
		"a race can stage after the previous scene"
	)
	_check(
		not events.start_event(AmbientEvents.KIND_BREAKDOWN, player.global_position),
		"only one ambient scene runs at a time"
	)
	events.dismiss_active()
	await _wait_frames(2)
	_check(events.active_actor_count() == 0, "dismissing removes every actor")


func _check_load_dismisses() -> void:
	# The slot is written with no incident running, then a scene is staged and
	# the slot is loaded over it. The restored session must be quiet.
	var saved := SaveManager.save_game(0)
	_check(saved, "the transient-event save writes")
	var staged := false
	for attempt in 4:
		if events.start_event(AmbientEvents.KIND_RACE, player.global_position):
			staged = true
			break
		await _wait_physics(20)
	_check(staged, "an ambient scene is live when the save loads")
	var loaded := SaveManager.load_game(0)
	_check(loaded, "the transient-event save loads")
	await _wait_frames(2)
	_check(not events.is_active(), "loading dismisses the live ambient scene")
	_check(events.active_actor_count() == 0, "loading removes the ambient actors")


func _wait_physics(count: int) -> void:
	for index in count:
		await get_tree().physics_frame


func _wait_frames(count: int) -> void:
	for index in count:
		await get_tree().process_frame


func _check(condition: bool, label: String) -> void:
	if condition:
		print("[PASS] %s" % label)
	else:
		_fail(label)


func _fail(label: String) -> void:
	failures += 1
	push_error("[FAIL] %s" % label)


func _finish() -> void:
	if failures == 0:
		print("[AMBIENT] All checks passed.")
		get_tree().quit(0)
	else:
		push_error("[AMBIENT] %d check(s) failed." % failures)
		get_tree().quit(1)
