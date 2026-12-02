extends Node3D
## Cover-query and cover-AI acceptance probe for E3-4.
##
## Builds a controlled low/high-cover arena, checks query direction and body
## clearance, drives a CoverAgent into and out of cover, exercises the no-cover
## fallback, then boots the real main scene and verifies the safehouse cover
## drill is wired to the pistol. Run:
##   Godot --headless --path game res://tests/cover_test.tscn
## Exits non-zero on failure so CI can gate on it.

var failures := 0
var threat: Node3D = null
var shield_threat: Node3D = null
var agent: CoverAgent = null
var low_barrier: CoverBarrier = null
var high_barrier: CoverBarrier = null
var selected_count := 0
var reached_count := 0
var home_count := 0


func _ready() -> void:
	SaveManager.use_test_storage()
	SaveManager.autosave_enabled = false
	_build_arena()
	await _wait_physics(4)
	await _check_query()
	await _check_agent()
	await _check_no_cover()
	await _check_main_wiring()
	_finish()


func _build_arena() -> void:
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	ground.collision_layer = 1
	ground.collision_mask = 0
	var ground_collision := CollisionShape3D.new()
	ground_collision.position.y = -0.2
	var ground_shape := BoxShape3D.new()
	ground_shape.size = Vector3(40.0, 0.4, 40.0)
	ground_collision.shape = ground_shape
	ground.add_child(ground_collision)
	add_child(ground)

	low_barrier = CoverBarrier.new()
	low_barrier.name = "LowBarrier"
	low_barrier.size = Vector3(4.2, 1.05, 0.55)
	low_barrier.position = Vector3(0.0, 0.0, 0.0)
	add_child(low_barrier)

	high_barrier = CoverBarrier.new()
	high_barrier.name = "HighBarrier"
	high_barrier.size = Vector3(2.6, 2.2, 0.6)
	high_barrier.position = Vector3(8.0, 0.0, 0.0)
	add_child(high_barrier)

	threat = Node3D.new()
	threat.name = "Threat"
	threat.position = Vector3(0.0, 0.0, -5.0)
	add_child(threat)

	agent = CoverAgent.new()
	agent.name = "Agent"
	agent.position = Vector3(0.0, 0.05, 3.0)
	add_child(agent)
	agent.cover_selected.connect(_on_cover_selected)
	agent.cover_reached.connect(_on_cover_reached)
	agent.home_reached.connect(_on_home_reached)

	shield_threat = Node3D.new()
	shield_threat.name = "NorthThreat"
	shield_threat.position = Vector3(0.0, 0.0, 8.0)
	add_child(shield_threat)


func _check_query() -> void:
	var space := get_world_3d().direct_space_state
	var origin := Vector3(0.0, 0.05, 3.0)
	var threat_eye := Vector3(0.0, 1.4, -5.0)

	var points := CoverQuery.find_points(space, origin, threat_eye)
	_check(not points.is_empty(), "query finds cover behind the low barrier")
	if not points.is_empty():
		_check(not points[0].high, "low barrier is classified as low cover")
		_check(points[0].threat_distance >= CoverQuery.THREAT_TOO_CLOSE, "cover keeps a threat buffer")
		_check(
			CoverQuery.is_protected(space, threat_eye, points[0].position, points[0].high),
			"best point still blocks the threat sight line"
		)
		_check(
			points[0].position.distance_to(origin) <= CoverQuery.RING_RADII[-1] + 0.1,
			"cover point stays inside the query ring"
		)
	var sorted_ok := _is_sorted(points)
	_check(sorted_ok, "cover points are sorted by score")

	_check(points.size() <= CoverQuery.MAX_RESULTS, "query respects the result cap")
	var separated := true
	for i in points.size():
		for j in range(i + 1, points.size()):
			if points[i].position.distance_to(points[j].position) < CoverQuery.MIN_SEPARATION:
				separated = false
	_check(separated, "query removes duplicate points")

	var high_eye := Vector3(8.0, 1.4, -5.0)
	var high_points := CoverQuery.find_points(space, Vector3(8.0, 0.05, 3.0), high_eye)
	_check(not high_points.is_empty(), "query finds cover behind the high barrier")
	if not high_points.is_empty():
		_check(high_points[0].high, "high barrier is classified as high cover")
		_check(
			CoverQuery.is_protected(space, high_eye, high_points[0].position, high_points[0].high),
			"high cover blocks the crouch sight line"
		)

	var exposed := CoverQuery.find_points(space, origin, Vector3(0.0, 1.4, 8.0))
	_check(exposed.is_empty(), "query returns no cover when the barrier is behind the actor")

	var too_close := CoverQuery.find_points(space, origin, Vector3(0.0, 1.4, 4.0))
	_check(too_close.is_empty(), "query rejects a threat inside the buffer")

	var start := Time.get_ticks_usec()
	for _iteration in 4:
		CoverQuery.find_points(space, origin, threat_eye)
	var query_usec := (Time.get_ticks_usec() - start) / 4
	print("[COVER] query avg %.3f ms" % (query_usec / 1000.0))
	_check(query_usec < 4000, "cover query stays under a 4 ms budget")
	await _wait_physics(2)


func _check_agent() -> void:
	selected_count = 0
	reached_count = 0
	home_count = 0
	agent.alert(threat, 5.0)
	_check(agent.threat == threat, "alert stores the threat")
	await _wait_physics(2)
	_check(agent.state != CoverAgent.State.IDLE, "alert starts the cover search")

	await _wait_physics(45)
	_check(agent.is_in_cover(), "agent reaches cover")
	_check(agent.cover_point != null, "agent keeps the chosen cover point")
	_check(not agent.cover_point.high, "agent chose the low barrier")
	_check(agent.is_crouched(), "agent crouches behind low cover")
	_check(agent.covers_reached >= 1, "agent counts the cover arrival")
	_check(selected_count >= 1, "cover_selected fires")
	_check(reached_count == 1, "cover_reached fires once")
	_check(
		agent.global_position.distance_to(agent.cover_point.position) < 0.5,
		"agent stands on the cover point"
	)
	_check(agent.query_count >= 1, "agent query counter advances")
	_check(
		CoverQuery.is_protected(
			get_world_3d().direct_space_state,
			threat.global_position + Vector3.UP * CoverAgent.THREAT_EYE_HEIGHT,
			agent.cover_point.position,
			agent.cover_point.high
		),
		"agent cover still blocks the threat"
	)

	agent.clear_threat()
	_check(agent.threat == null, "clear_threat drops the threat")
	_check(agent.state == CoverAgent.State.RETURN, "clear_threat starts the return")
	await _wait_physics(90)
	_check(agent.state == CoverAgent.State.IDLE, "agent returns to idle")
	_check(agent.global_position.distance_to(agent.home_position) < 0.1, "agent returns home")
	_check(not agent.is_crouched(), "agent stands back up at home")
	_check(home_count == 1, "home_reached fires once")
	await _wait_physics(2)


func _check_no_cover() -> void:
	var open_agent := CoverAgent.new()
	open_agent.name = "OpenAgent"
	open_agent.position = Vector3(0.0, 0.05, 12.0)
	add_child(open_agent)
	await _wait_physics(3)

	var space := get_world_3d().direct_space_state
	var open_points := CoverQuery.find_points(
		space,
		Vector3(0.0, 0.05, 12.0),
		Vector3(0.0, 1.4, 20.0)
	)
	_check(open_points.is_empty(), "open ground exposes the agent")

	open_agent.alert(shield_threat, 5.0)
	await _wait_physics(12)
	_check(open_agent.state == CoverAgent.State.PINNED, "agent pins down with no cover")
	_check(open_agent.cover_point == null, "pinned agent has no cover point")
	_check(open_agent.is_crouched(), "pinned agent crouches")

	open_agent.clear_threat()
	_check(open_agent.state == CoverAgent.State.RETURN, "pinned agent returns when cleared")
	_check(open_agent.cover_point == null, "returning agent clears its cover point")
	open_agent.queue_free()
	await _wait_physics(3)


func _check_main_wiring() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main_scene := packed.instantiate()
	add_child(main_scene)
	await _wait_physics(20)

	var drill := main_scene.get_node_or_null("CoverDrill") as CoverDrill
	var main_player := get_tree().get_first_node_in_group("player") as PlayerController
	_check(drill != null, "main scene builds the cover drill")
	_check(main_player != null, "main scene builds the player")
	if drill == null or main_player == null:
		main_scene.queue_free()
		return

	_check(drill.trainee != null, "cover drill builds a trainee")
	_check(drill.barriers.size() == 2, "cover drill builds two barriers")
	_check(drill.barriers[0].is_high() == false, "drill has a low barrier")
	_check(drill.barriers[1].is_high(), "drill has a high barrier")
	_check(drill.player == main_player, "cover drill binds the player")
	_check(drill.trainee.threat == null, "trainee starts relaxed")

	main_player.firearm.shot_fired.emit(false, false)
	await _wait_physics(2)
	_check(drill.trainee.threat == main_player, "firing alerts the cover trainee")
	_check(drill.trainee.state != CoverAgent.State.IDLE, "alerted trainee starts moving")

	main_scene.queue_free()
	await _wait_physics(6)


func _is_sorted(points: Array[CoverQuery.CoverPoint]) -> bool:
	for index in range(1, points.size()):
		if points[index - 1].score < points[index].score:
			return false
	return true


func _wait_physics(count: int) -> void:
	for index in count:
		await get_tree().physics_frame


func _on_cover_selected() -> void:
	selected_count += 1


func _on_cover_reached() -> void:
	reached_count += 1


func _on_home_reached() -> void:
	home_count += 1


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
		print("[COVER] All checks passed.")
		get_tree().quit(0)
	else:
		push_error("[COVER] %d check(s) failed." % failures)
		get_tree().quit(1)
