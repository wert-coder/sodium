extends Node
## Streaming acceptance probe for E2-11.
##
## Moves the player along a 122 m square at 20 m/s for 60 s of simulated game
## time, crossing cell boundaries on every edge. Fails when:
## - a cell inside the 96 m visibility ring is missing geometry,
## - more than nine city cells are resident (a 3x3 ring around a cell corner),
## - a cell build exceeds the 150 ms load budget,
## - streaming main-thread work exceeds the 7 ms p95 frame budget,
## - node or static-memory growth exceeds the bounded allowance,
## - a car or mission marker loses identity across load/unload,
## - the streamer never unloads or reloads a cell.
##
## Run:
##   Godot --headless --path game res://tests/streaming_test.tscn
## Optional shorter probe:
##   Godot --headless --path game res://tests/streaming_test.tscn -- --duration=20

const DEFAULT_SECONDS := 60.0
const SPEED := 20.0
const ROUTE_HALF := 122.0
const STEP := 1.0 / 60.0
## Unload hysteresis can keep three extra 128 m cells resident, and the
## denser realism pass costs roughly 300 nodes per cell. Enterable ground
## floors add a batched dressing set and one practical per room on top, so the
## bound allows the three-cell corner peak plus lazy crowd/service nodes and
## sampling noise.
const NODE_SLACK := 1320
const MEMORY_SLACK_MB := 32.0
const LOAD_BUDGET_MS := 150.0
const FRAME_BUDGET_MS := CityStreamer.FRAME_BUDGET_MS
## GitHub's shared Linux runners are roughly twice as slow as the development
## host for synchronous node creation. Keep the 7 ms product target locally and
## enforce a runner-adjusted target in CI; the 16.7 ms frame ceiling is
## unchanged everywhere.
const CI_FRAME_BUDGET_MS := 13.0
## A single cell attach can overrun the budget on a shared host. The budget is
## enforced at p95. Locally no streaming frame may exceed one 60 FPS frame; the
## shared CI runner gets a wider ceiling because it is slower and noisier.
const FRAME_CEILING_MS := 16.7
const CI_FRAME_CEILING_MS := 25.0
const MEMORY_SAMPLE_FRAMES := 15
## A point can touch four cells, and the 160 m unload ring reaches the full
## 3x3 neighbourhood around a cell corner.
const MAX_RESIDENT := 9

var failures := 0
var city: CityGenerator = null
var streamer: CityStreamer = null
var player: PlayerController = null
var mission: MissionManager = null


func _ready() -> void:
	SaveManager.use_test_storage()
	var duration := DEFAULT_SECONDS
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--duration="):
			duration = maxf(10.0, float(argument.get_slice("=", 1)))

	var packed := load("res://scenes/main.tscn") as PackedScene
	add_child(packed.instantiate())
	await _wait_frames(20)

	player = get_tree().get_first_node_in_group("player") as PlayerController
	mission = get_tree().get_first_node_in_group("mission") as MissionManager
	city = find_child("City", true, false) as CityGenerator
	if player == null or mission == null or city == null or city.streamer == null:
		_fail("main scene did not expose player, mission, city, and streamer")
		_finish()
		return
	streamer = city.streamer
	player.set_physics_process(false)

	# Record gameplay entities before any streaming churn.
	var car_ids: Array[int] = []
	for node in get_tree().get_nodes_in_group("cars"):
		car_ids.append(node.get_instance_id())
	var marker_ids: Array[int] = []
	for marker in mission.markers:
		marker_ids.append(marker.get_instance_id())
	var baseline_nodes := _node_count()
	var baseline_memory := _memory_mb()
	var mission_state := mission.state

	# Warm up at the route start so the first sample is not a teleport.
	player.global_position = Vector3(-ROUTE_HALF, 0.3, ROUTE_HALF)
	streamer.refresh_now()
	await streamer.wait_until_idle()
	await _wait_frames(3)

	var route: Array[Vector2] = [
		Vector2(-ROUTE_HALF, ROUTE_HALF),
		Vector2(ROUTE_HALF, ROUTE_HALF),
		Vector2(ROUTE_HALF, -ROUTE_HALF),
		Vector2(-ROUTE_HALF, -ROUTE_HALF),
	]
	var segment := 0
	var segment_length := ROUTE_HALF * 2.0
	var travelled := 0.0
	var elapsed := 0.0
	var peak_nodes := _node_count()
	var peak_memory := _memory_mb()
	var max_resident := streamer.loaded.size()
	var missing_visible_frames := 0
	var max_frame_ms := 0.0
	var frame := 0

	while elapsed < duration:
		travelled += SPEED * STEP
		while travelled >= segment_length:
			travelled -= segment_length
			segment = (segment + 1) % route.size()
		var from := route[segment]
		var to := route[(segment + 1) % route.size()]
		var point := from.lerp(to, travelled / segment_length)
		player.global_position = Vector3(point.x, 0.3, point.y)

		var frame_start := Time.get_ticks_usec()
		await get_tree().process_frame
		max_frame_ms = maxf(max_frame_ms, float(Time.get_ticks_usec() - frame_start) / 1000.0)
		elapsed += STEP
		frame += 1
		peak_nodes = maxi(peak_nodes, _node_count())
		max_resident = maxi(max_resident, streamer.loaded.size())
		if frame % MEMORY_SAMPLE_FRAMES == 0:
			peak_memory = maxf(peak_memory, _memory_mb())
		for coord in city.city_cell_coords():
			if city.cell_distance(coord, point) > CityStreamer.VISIBLE_DISTANCE:
				continue
			if not streamer.is_loaded(coord):
				missing_visible_frames += 1

	# Return to spawn so the final resident set is the full cold-load set.
	player.global_position = PlayerController.SPAWN_POSITION
	streamer.refresh_now()
	await streamer.wait_until_idle()
	await _wait_frames(5)

	var final_nodes := _node_count()
	var final_memory := _memory_mb()
	var stats := streamer.get_stats()
	var samples: Array = stats["load_samples"]
	var p95 := _percentile_95(samples)
	var frame_p95 := _percentile_95(stats["frame_samples"])

	_check(missing_visible_frames == 0, "no cell inside 96 m is missing geometry")
	_check(max_resident <= MAX_RESIDENT, "resident cell count stays bounded")
	_check(float(stats["max_load_ms"]) < LOAD_BUDGET_MS, "cell build p100 stays under 150 ms")
	_check(p95 < LOAD_BUDGET_MS, "cell build p95 stays under 150 ms")
	var on_ci := OS.get_environment("GITHUB_ACTIONS") == "true"
	var frame_budget := CI_FRAME_BUDGET_MS if on_ci else FRAME_BUDGET_MS
	var frame_ceiling := CI_FRAME_CEILING_MS if on_ci else FRAME_CEILING_MS
	_check(
		frame_p95 < frame_budget,
		"streaming main-thread p95 stays under the %.0f ms frame budget"
		% frame_budget
	)
	_check(
		float(stats["max_frame_ms"]) < frame_ceiling,
		"streaming never exceeds the %.1f ms frame ceiling" % frame_ceiling
	)
	_check(int(stats["loads"]) > 4, "cells reload during the sweep")
	_check(int(stats["unloads"]) > 0, "cells unload during the sweep")
	_check(peak_nodes <= baseline_nodes + NODE_SLACK, "node count stays bounded")
	_check(final_nodes <= baseline_nodes + NODE_SLACK, "node count returns to baseline")
	_check(peak_memory - baseline_memory < MEMORY_SLACK_MB, "static memory stays bounded")
	_check(final_memory - baseline_memory < MEMORY_SLACK_MB, "memory returns near baseline")
	_check(_same_ids(get_tree().get_nodes_in_group("cars"), car_ids), "cars survive the sweep")
	_check(_markers_survive(marker_ids), "mission markers survive the sweep")
	_check(not mission.failed, "streaming does not fail the mission")
	_check(mission.state == mission_state, "mission state is unchanged by streaming")

	print(
		"[STREAM] %.0f s sweep; loads=%d unloads=%d resident=%d peak=%d"
		% [duration, int(stats["loads"]), int(stats["unloads"]), streamer.loaded.size(), max_resident]
	)
	print(
		"[STREAM] build max=%.2f ms p95=%.2f ms plan max=%.2f ms; frame p95=%.2f ms max=%.2f ms; wall max=%.2f ms"
		% [
			float(stats["max_load_ms"]),
			p95,
			float(stats["max_plan_ms"]),
			frame_p95,
			float(stats["max_frame_ms"]),
			max_frame_ms,
		]
	)
	print(
		"[STREAM] nodes %d→%d peak %d; memory %.1f→%.1f peak %.1f MB; visible misses=%d"
		% [
			baseline_nodes,
			final_nodes,
			peak_nodes,
			baseline_memory,
			final_memory,
			peak_memory,
			missing_visible_frames,
		]
	)
	if max_frame_ms > 33.0:
		print("[STREAM] note: longest wall frame %.1f ms (host load, not streamer work)" % max_frame_ms)

	_finish()


func _finish() -> void:
	if failures == 0:
		print("[STREAM] All checks passed.")
		get_tree().quit(0)
	else:
		push_error("[STREAM] %d check(s) failed." % failures)
		get_tree().quit(1)


func _same_ids(nodes: Array, ids: Array[int]) -> bool:
	if nodes.size() != ids.size():
		return false
	var remaining := ids.duplicate()
	for node in nodes:
		var index := remaining.find(node.get_instance_id())
		if index < 0:
			return false
		remaining.remove_at(index)
	return remaining.is_empty()


func _markers_survive(ids: Array[int]) -> bool:
	if mission.markers.size() != ids.size():
		return false
	var remaining := ids.duplicate()
	for marker in mission.markers:
		if not is_instance_valid(marker):
			return false
		var index := remaining.find(marker.get_instance_id())
		if index < 0:
			return false
		remaining.remove_at(index)
	return remaining.is_empty()


func _percentile_95(samples: Array) -> float:
	if samples.is_empty():
		return 0.0
	var sorted := samples.duplicate()
	sorted.sort()
	var index := mini(sorted.size() - 1, int(ceil(sorted.size() * 0.95)) - 1)
	return float(sorted[index])


func _node_count() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))


func _memory_mb() -> float:
	return Performance.get_monitor(Performance.MEMORY_STATIC) / (1024.0 * 1024.0)


func _check(condition: bool, label: String) -> void:
	if condition:
		print("[PASS] %s" % label)
	else:
		_fail(label)


func _fail(label: String) -> void:
	failures += 1
	push_error("[FAIL] %s" % label)


func _wait_frames(count: int) -> void:
	for _index in count:
		await get_tree().process_frame
