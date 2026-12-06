class_name CityStreamer
extends Node
## Streams 128 m city cells around the player.
##
## Cell plans are generated on WorkerThreadPool threads; node creation happens
## on the main thread, at most one cell per frame and only while the streaming
## frame budget has room. A cell is attached only after it is fully built, so
## no partial geometry is ever visible.
##
## Loading uses the distance from the player to the cell's AABB. The 40 m gap
## between the load and unload distances is hysteresis: a cell near a boundary
## cannot thrash while the player walks back and forth across it.

const CELL_SIZE := 128.0
## Geometry must already be resident before the 96 m visibility threshold.
const VISIBLE_DISTANCE := 96.0
## Load before geometry can be seen: the nearest edge of a requested cell is
## 120 m out, leaving 24 m of lead time before the 96 m visibility threshold.
const LOAD_DISTANCE := 120.0
## Unload 40 m beyond the load distance. Hysteresis prevents thrash, while the
## far diagonal cell still evicts at a city corner (169.7 m from the corner).
const UNLOAD_DISTANCE := 160.0
const FRAME_BUDGET_MS := 7.0
const SCAN_INTERVAL := 0.2
const MAX_LOADS_PER_FRAME := 1
const MAX_LOAD_SAMPLES := 512
## Plan a few cells ahead, not the whole load ring. Nine concurrent plans
## saturate the worker pool and steal memory bandwidth from the attach frame;
## the 24 m load lead still gives the throttled queue seconds of slack.
const MAX_ACTIVE_PLANS := 3

const CityCellClass := preload("res://scripts/world/city_cell.gd")

signal cell_loaded(coord: Vector2i)
signal cell_unloaded(coord: Vector2i)


class CellRequest extends RefCounted:
	var coord := Vector2i.ZERO
	var plan: CityCellPlan = null
	var plan_ms := 0.0
	var done := false
	var task_id := -1
	var mutex := Mutex.new()


var city: CityGenerator = null
var target: Node3D = null
var loaded: Dictionary = {}

var stats := {
	"loads": 0,
	"unloads": 0,
	"dropped": 0,
	"last_load_ms": 0.0,
	"max_load_ms": 0.0,
	"last_plan_ms": 0.0,
	"max_plan_ms": 0.0,
	"last_frame_ms": 0.0,
	"max_frame_ms": 0.0,
	"frame_samples": [],
	"cold_load_ms": 0.0,
	"max_resident": 0,
	"load_samples": [],
	"memory_high_water": 0,
}

var _requests: Dictionary = {}
var _queue: Array[Vector2i] = []
var _scan_cooldown := 0.0
var _last_cell := Vector2i(999999, 999999)
var _active_plans := 0


func setup(city_ref: CityGenerator, target_ref: Node3D) -> void:
	city = city_ref
	target = target_ref


func _exit_tree() -> void:
	# A worker must not outlive the streamer or the city it reads.
	for request in _requests.values():
		if request.task_id >= 0:
			WorkerThreadPool.wait_for_task_completion(request.task_id)
			request.task_id = -1
	_requests.clear()
	_queue.clear()


func _process(delta: float) -> void:
	if city == null or not is_instance_valid(target):
		return
	_scan_cooldown -= delta
	var current := city.cell_coord_at(target.global_position)
	if current != _last_cell or _scan_cooldown <= 0.0:
		_last_cell = current
		_scan_cooldown = SCAN_INTERVAL
		refresh_now()
	_pump()


## Recomputes the desired cell set immediately. Called every scan interval and
## directly by fast travel and tests.
func refresh_now() -> void:
	if city == null or not is_instance_valid(target):
		return
	var point := _target_xz()
	for coord in loaded.keys():
		if city.cell_distance(coord, point) > UNLOAD_DISTANCE:
			_unload_cell(coord)

	var wanted: Array[Dictionary] = []
	for coord in city.city_cell_coords():
		if loaded.has(coord) or _requests.has(coord):
			continue
		var distance := city.cell_distance(coord, point)
		if distance <= LOAD_DISTANCE:
			wanted.append({"coord": coord, "distance": distance})
	wanted.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			return float(a["distance"]) < float(b["distance"])
	)
	for entry in wanted:
		_request_cell(entry["coord"])


## Synchronous cold load around the current target. Used once at startup so
## the first rendered frame already contains the city.
func load_initial() -> void:
	if city == null or not is_instance_valid(target):
		return
	var started := Time.get_ticks_usec()
	var point := _target_xz()
	var count := 0
	for coord in city.city_cell_coords():
		if city.cell_distance(coord, point) > LOAD_DISTANCE:
			continue
		if loaded.has(coord):
			continue
		var plan_started := Time.get_ticks_usec()
		var plan := city.plan_cell(coord)
		var plan_ms := _elapsed_ms(plan_started)
		_attach_cell(coord, plan, plan_ms)
		count += 1
	stats["cold_load_ms"] = _elapsed_ms(started)
	print(
		"[Stream] cold load %d cells in %.2f ms"
		% [count, float(stats["cold_load_ms"])]
	)


## Test/teleport helper: waits until no plans or loads are outstanding.
func wait_until_idle(max_frames := 240) -> bool:
	for _frame in max_frames:
		if is_idle():
			return true
		await get_tree().process_frame
	return is_idle()


func is_idle() -> bool:
	return _queue.is_empty() and _requests.is_empty()


func is_loaded(coord: Vector2i) -> bool:
	return loaded.has(coord)


func is_pending(coord: Vector2i) -> bool:
	return _requests.has(coord) or _queue.has(coord)


func loaded_coords() -> Array:
	return loaded.keys()


## Clears the frame-duration history. Tests call this after the initial
## cold-load warmup so first-touch shader/geometry costs do not skew the
## steady-state streaming gate.
func reset_frame_samples() -> void:
	(stats["frame_samples"] as Array).clear()
	stats["max_frame_ms"] = 0.0
	stats["last_frame_ms"] = 0.0


func get_stats() -> Dictionary:
	var result := stats.duplicate()
	result["resident"] = loaded.size()
	result["pending"] = _requests.size()
	result["queued"] = _queue.size()
	return result


func _request_cell(coord: Vector2i) -> void:
	if _requests.has(coord):
		return
	var request := CellRequest.new()
	request.coord = coord
	_requests[coord] = request
	_queue.append(coord)
	_start_plans()


## Starts worker plans up to the concurrency cap. Requests stay in the queue
## until their plan is consumed, so idle detection is unchanged.
func _start_plans() -> void:
	for coord in _queue:
		if _active_plans >= MAX_ACTIVE_PLANS:
			break
		var request: CellRequest = _requests.get(coord)
		if request == null or request.task_id >= 0:
			continue
		request.task_id = WorkerThreadPool.add_task(
			_plan_task.bind(request), false, "City cell plan %d,%d" % [coord.x, coord.y]
		)
		_active_plans += 1


## Runs on a worker thread. Only reads the immutable block data built at
## startup; no nodes or rendering resources are created here.
func _plan_task(request: CellRequest) -> void:
	var started := Time.get_ticks_usec()
	var plan := city.plan_cell(request.coord)
	var plan_ms := _elapsed_ms(started)
	request.mutex.lock()
	request.plan = plan
	request.plan_ms = plan_ms
	request.done = true
	request.mutex.unlock()


func _pump() -> void:
	if _queue.is_empty():
		return
	var started := Time.get_ticks_usec()
	var loaded_now := 0
	while loaded_now < MAX_LOADS_PER_FRAME and not _queue.is_empty():
		var index := _first_ready_index()
		if index < 0:
			break
		var coord: Vector2i = _queue[index]
		_queue.remove_at(index)
		var request: CellRequest = _requests[coord]
		_requests.erase(coord)
		request.mutex.lock()
		var plan := request.plan
		var plan_ms := request.plan_ms
		request.plan = null
		request.done = false
		request.mutex.unlock()
		if request.task_id >= 0:
			# Releases the worker task handle; returns immediately because the
			# request is only queued for attachment after it reports done.
			WorkerThreadPool.wait_for_task_completion(request.task_id)
			request.task_id = -1
			_active_plans = maxi(0, _active_plans - 1)
		if plan == null:
			continue
		# A request can finish after the player has moved on. Drop it when it
		# is no longer inside the load ring instead of attaching stale geometry.
		if city.cell_distance(coord, _target_xz()) > LOAD_DISTANCE:
			stats["dropped"] += 1
			continue
		_attach_cell(coord, plan, plan_ms)
		loaded_now += 1
		if _elapsed_ms(started) >= FRAME_BUDGET_MS:
			break
	# Refill the plan pipeline after the attach, so a new worker task never
	# starts competing for memory while this frame is building a cell.
	_start_plans()
	stats["last_frame_ms"] = _elapsed_ms(started)
	stats["max_frame_ms"] = maxf(float(stats["max_frame_ms"]), float(stats["last_frame_ms"]))
	var frame_samples: Array = stats["frame_samples"]
	frame_samples.append(float(stats["last_frame_ms"]))
	if frame_samples.size() > MAX_LOAD_SAMPLES:
		frame_samples.pop_front()


func _first_ready_index() -> int:
	for index in _queue.size():
		var request: CellRequest = _requests[_queue[index]]
		var done := false
		request.mutex.lock()
		done = request.done
		request.mutex.unlock()
		if done:
			return index
	return -1


func _attach_cell(coord: Vector2i, plan: CityCellPlan, plan_ms: float) -> void:
	var started := Time.get_ticks_usec()
	var cell := CityCellClass.new()
	cell.setup(
		coord,
		city.cell_rect(coord),
		city.get_materials(),
		city.get_building_materials()
	)
	cell.build(plan)
	city.cells.add_child(cell)
	loaded[coord] = cell

	var elapsed := _elapsed_ms(started)
	var samples: Array = stats["load_samples"]
	samples.append(elapsed)
	if samples.size() > MAX_LOAD_SAMPLES:
		samples.remove_at(0)
	stats["loads"] = int(stats["loads"]) + 1
	stats["last_load_ms"] = elapsed
	stats["last_plan_ms"] = plan_ms
	stats["max_load_ms"] = maxf(float(stats["max_load_ms"]), elapsed)
	stats["max_plan_ms"] = maxf(float(stats["max_plan_ms"]), plan_ms)
	stats["max_resident"] = maxi(int(stats["max_resident"]), loaded.size())
	_sample_memory()
	cell_loaded.emit(coord)
	print(
		"[Stream] +cell (%d,%d) build %.2f ms plan %.2f ms; resident %d"
		% [coord.x, coord.y, elapsed, plan_ms, loaded.size()]
	)


func _unload_cell(coord: Vector2i) -> void:
	var cell: CityCell = loaded[coord]
	loaded.erase(coord)
	var started := Time.get_ticks_usec()
	city.cells.remove_child(cell)
	cell.queue_free()
	stats["unloads"] = int(stats["unloads"]) + 1
	cell_unloaded.emit(coord)
	print(
		"[Stream] -cell (%d,%d) in %.2f ms; resident %d"
		% [coord.x, coord.y, _elapsed_ms(started), loaded.size()]
	)


func _target_xz() -> Vector2:
	return Vector2(target.global_position.x, target.global_position.z)


func _sample_memory() -> void:
	var used := int(Performance.get_monitor(Performance.MEMORY_STATIC))
	stats["memory_high_water"] = maxi(int(stats["memory_high_water"]), used)


static func _elapsed_ms(started_usec: int) -> float:
	return float(Time.get_ticks_usec() - started_usec) / 1000.0
