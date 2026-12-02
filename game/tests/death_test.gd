extends Node
## Death, respawn, and medical-bill acceptance probe for E3-3.
##
## Exercises lethal and non-lethal damage, the death hold, HUD feedback, the
## 10% capped cash penalty, safehouse respawn, post-respawn invulnerability,
## mission failure/retry, and the save snapshot taken during a death. Run:
##   Godot --headless --path game res://tests/death_test.tscn
## Exits non-zero on failure so CI can gate on it.

var failures := 0
var scene: Node = null
var player: PlayerController = null
var mission: MissionManager = null
var hud: HUD = null
var penalty: DeathPenalty = null
var died_count := 0
var respawn_count := 0
var _traffic: Array[Node] = []


func _ready() -> void:
	SaveManager.use_test_storage()
	SaveManager.autosave_enabled = false
	var packed := load("res://scenes/main.tscn") as PackedScene
	scene = packed.instantiate()
	add_child(scene)
	await _wait_physics(20)

	player = get_tree().get_first_node_in_group("player") as PlayerController
	mission = scene.get_node_or_null("Mission") as MissionManager
	hud = scene.get_node_or_null("HUD") as HUD
	penalty = scene.get_node_or_null("DeathPenalty") as DeathPenalty
	if player == null or mission == null or hud == null or penalty == null:
		_fail("main scene did not expose player, mission, HUD, and death penalty")
		_finish()
		return

	player.died.connect(_on_died)
	player.respawned.connect(_on_respawned)
	_park_traffic()
	await _check_setup()
	await _check_damage_sources()
	await _check_death_state()
	await _check_delayed_respawn()
	await _check_penalty_bounds()
	await _check_mission_death_retry()
	_check_safe_save_snapshot()
	await _check_death_overlay()
	await _cleanup()
	_finish()


func _check_setup() -> void:
	_check(not player.dead, "player starts alive")
	_check(player.health == PlayerController.MAX_HEALTH, "player starts at full health")
	_check(hud.death_overlay != null, "HUD builds a death overlay")
	_check(not hud.death_overlay.visible, "death overlay starts hidden")
	_check(penalty != null, "main scene wires the death penalty service")
	_check(
		hud.death_overlay.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"death overlay never captures input"
	)
	_check(
		PlayerController.DEATH_DELAY > 0.5 and PlayerController.DEATH_DELAY <= 5.0,
		"respawn stays inside the five-second failure budget"
	)
	_check(
		is_equal_approx(DeathPenalty.CASH_RATE, 0.1),
		"medical bill is ten percent of cash"
	)
	_check(DeathPenalty.CASH_CAP == 500, "medical bill is capped at $500")
	_check(
		PlayerController.RESPAWN_POSITION.distance_to(Vector3(3.0, 0.2, 36.0)) < 0.01,
		"respawn point sits on the safehouse sidewalk"
	)
	GameState.set_money(250)
	_check(penalty.preview_bill() == 25, "a $250 wallet owes a $25 bill")
	await _wait_physics(2)


func _check_damage_sources() -> void:
	GameState.set_money(750)
	player.restore_health()
	player.teleport_to(PlayerController.RESPAWN_POSITION)
	await _wait_physics(3)

	var front := player.global_position + Vector3(0.0, 0.0, -1.5)
	var dealt := player.take_melee_hit(20.0, front)
	_check(dealt == 20.0, "melee removes the full unblocked damage")
	_check(player.health == 80.0, "melee health drops to 80")
	_check(not player.dead, "non-lethal melee does not kill")
	_check(not hud.death_overlay.visible, "non-lethal damage leaves the overlay hidden")

	player.hit_by_vehicle(Vector3.ZERO, 10.0)
	_check(player.health == 70.0, "traffic removes its impact damage")
	player.hit_by_vehicle(Vector3.ZERO, 10.0)
	_check(player.health == 70.0, "traffic hit cooldown blocks a second immediate hit")
	player.restore_health()
	_check(player.health == PlayerController.MAX_HEALTH, "restore_health refills the bar")
	await _wait_physics(2)


func _check_death_state() -> void:
	GameState.set_money(750)
	player.restore_health()
	player.teleport_to(Vector3(18.0, 0.2, 72.0))
	await _wait_physics(3)

	var started := mission.start_mission("res://data/missions/first_job.json")
	_check(started, "First Job starts for the death check")
	var death_position := player.global_position
	var markers_before := mission.markers.size()
	var deaths_before := died_count

	player.health = 10.0
	player.take_melee_hit(25.0, player.global_position + Vector3(0.0, 0.0, -1.5))
	_check(player.dead, "lethal damage enters the death state")
	_check(player.health == 0.0, "death floors health at zero")
	_check(died_count == deaths_before + 1, "death emits once")
	_check(mission.failed, "death fails the active mission")
	_check(mission.failure_reason.contains("knocked out"), "mission failure names the knockout")
	_check(hud.death_overlay.visible, "death fades in the HUD overlay")
	_check(hud.death_title_label.text == "KNOCKED OUT", "death overlay names the knockout")
	_check(hud.death_detail_label.text.contains("75"), "overlay previews the $75 medical bill")
	_check(penalty.pending_bill == 75, "the bill stays pending during the hold")
	_check(GameState.money == 750, "the medical bill is charged on respawn, not on death")
	_check(not mission.retry_mission(), "retry is blocked during the death hold")
	_check(
		player.take_melee_hit(10.0, player.global_position + Vector3(0.0, 0.0, -1.5)) == 0.0,
		"a dead player ignores further melee damage"
	)
	player.hit_by_vehicle(Vector3.ZERO, 20.0)
	_check(player.health == 0.0, "a dead player ignores traffic damage")
	_check(
		player.global_position.distance_to(death_position) < 0.05,
		"the death hold keeps the body in place"
	)
	_check(mission.markers.size() == markers_before, "death does not duplicate markers")
	await _wait_physics(5)


func _check_delayed_respawn() -> void:
	var wait_frames := int(ceil(
		PlayerController.DEATH_DELAY * Engine.physics_ticks_per_second
	)) + 8
	await _wait_physics(wait_frames)
	_check(not player.dead, "the death timer wakes the player")
	_check(player.health == PlayerController.MAX_HEALTH, "respawn restores full health")
	_check(respawn_count == 1, "respawn emits once")
	_check(penalty.last_bill == 75, "the service records the $75 bill")
	_check(penalty.pending_bill == 0, "the bill clears after it is charged")
	_check(penalty.total_paid == 75, "the service tracks the total paid")
	_check(GameState.money == 675, "respawn deducts the medical bill")
	_check(
		player.global_position.distance_to(PlayerController.RESPAWN_POSITION) < 0.1,
		"respawn moves the player to the safehouse sidewalk"
	)
	_check(player.collision_layer == 2, "respawn restores the player collision layer")
	_check(
		player.collision_mask == PlayerController.ON_FOOT_MASK,
		"respawn restores the on-foot collision mask"
	)
	_check(mission.failed, "respawn leaves the mission failed until retry")
	_check(hud.toast_label.text.contains("medical bill"), "respawn toasts the medical bill")

	player.hit_by_vehicle(Vector3.ZERO, 20.0)
	_check(
		player.health == PlayerController.MAX_HEALTH,
		"post-respawn invulnerability blocks traffic damage"
	)

	await _wait_physics(int(ceil(
		PlayerController.RESPAWN_INVULNERABILITY * Engine.physics_ticks_per_second
	)) + 5)
	player.hit_by_vehicle(Vector3.ZERO, 20.0)
	_check(
		player.health == PlayerController.MAX_HEALTH - 20.0,
		"invulnerability expires after the grace period"
	)
	_check(not hud.death_overlay.visible, "death overlay clears after respawn")
	player.restore_health()
	await _wait_physics(2)


func _check_penalty_bounds() -> void:
	GameState.set_money(10000)
	player.restore_health()
	player.teleport_to(Vector3(18.0, 0.2, 72.0))
	await _wait_physics(2)
	player.health = 5.0
	player.take_melee_hit(10.0, player.global_position + Vector3(0.0, 0.0, -1.5))
	_check(player.dead, "a large wallet still dies")
	player.respawn()
	_check(GameState.money == 9500, "the medical bill is capped at $500")
	_check(penalty.last_bill == 500, "the capped bill is reported")

	GameState.set_money(0)
	player.health = 5.0
	player.take_melee_hit(10.0, player.global_position + Vector3(0.0, 0.0, -1.5))
	player.respawn()
	_check(GameState.money == 0, "an empty wallet pays nothing")
	_check(penalty.last_bill == 0, "a zero bill is reported")
	_check(not player.dead, "direct respawn clears the death state")
	await _wait_physics(2)


func _check_mission_death_retry() -> void:
	GameState.set_money(750)
	player.restore_health()
	player.teleport_to(Vector3(18.0, 0.2, 72.0))
	await _wait_physics(2)
	_check(
		mission.start_mission("res://data/missions/first_job.json"),
		"First Job restarts for the retry check"
	)
	var checkpoint := mission.checkpoint_position
	var markers_before := mission.markers.size()

	player.health = 5.0
	player.take_melee_hit(10.0, player.global_position + Vector3(0.0, 0.0, -1.5))
	_check(player.dead, "the retry check reaches the death state")
	_check(mission.failed, "the retry check fails the mission")
	player.respawn()
	_check(GameState.money == 675, "the retry check charges the bill")
	_check(mission.retry_mission(), "retry works after the respawn")
	_check(not mission.failed, "retry clears the failure")
	_check(mission.state == "pickup", "retry restores the active step")
	_check(
		player.global_position.distance_to(checkpoint) < 0.3,
		"retry returns to the checkpoint"
	)
	_check(player.health == PlayerController.MAX_HEALTH, "retry restores full health")
	_check(mission.markers.size() == markers_before, "retry does not duplicate markers")
	_check(not mission.retry_mission(), "a second retry does nothing")
	_check(GameState.money == 675, "retry never charges the bill twice")
	await _wait_physics(2)


func _check_safe_save_snapshot() -> void:
	GameState.set_money(500)
	player.restore_health()
	var live := player.get_save_data()
	_check(live["health"] == PlayerController.MAX_HEALTH, "a live save records full health")
	var live_position: Array = live["position"]
	_check(
		Vector3(live_position[0], live_position[1], live_position[2]).distance_to(
			player.global_position
		) < 0.1,
		"a live save records the current position"
	)

	player.health = 5.0
	player.take_melee_hit(10.0, player.global_position + Vector3(0.0, 0.0, -1.5))
	var dead_save := player.get_save_data()
	_check(dead_save["health"] == PlayerController.MAX_HEALTH, "a save during death records full health")
	var dead_position: Array = dead_save["position"]
	_check(
		Vector3(dead_position[0], dead_position[1], dead_position[2]).distance_to(
			PlayerController.RESPAWN_POSITION
		) < 0.1,
		"a save during death records the safehouse respawn"
	)
	player.respawn()


func _check_death_overlay() -> void:
	hud.show_death("TEST TITLE", "TEST DETAIL")
	_check(hud.death_overlay.visible, "the overlay can be shown directly")
	_check(hud.death_title_label.text == "TEST TITLE", "the overlay takes a title")
	_check(hud.death_detail_label.text == "TEST DETAIL", "the overlay takes a detail line")
	await _wait_physics(32)
	_check(hud.death_overlay.modulate.a > 0.9, "the overlay fades fully in")
	hud.hide_death()
	await _wait_physics(32)
	_check(not hud.death_overlay.visible, "the overlay fades out and hides")


func _park_traffic() -> void:
	for node in get_tree().get_nodes_in_group("traffic"):
		if node is Node:
			node.set_physics_process(false)
			_traffic.append(node)


func _cleanup() -> void:
	if player.dead:
		player.respawn()
	player.restore_health()
	GameState.set_money(GameState.STARTING_MONEY)
	for node in _traffic:
		if is_instance_valid(node):
			node.set_physics_process(true)
	await _wait_physics(3)


func _on_died() -> void:
	died_count += 1


func _on_respawned() -> void:
	respawn_count += 1


func _wait_physics(count: int) -> void:
	for index in count:
		await get_tree().physics_frame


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
		print("[DEATH] All checks passed.")
		get_tree().quit(0)
	else:
		push_error("[DEATH] %d check(s) failed." % failures)
		get_tree().quit(1)
