extends Node
## Melee acceptance probe for E3-1.
##
## Exercises punch combo timing, range and facing rules, single-hit
## registration, block and guard break, grab and throw, defeat/reset, input
## spam, pause mid-swing, hand animation, civilian targets, and carjacking. Run:
##   Godot --headless --path game res://tests/melee_test.tscn
## Exits non-zero on failure so CI can gate on it.

const SWING_FRAMES := 26
const MAX_STRIKE_USEC := 2000

var failures := 0
var scene: Node = null
var player: PlayerController = null
var dummy: TrainingDummy = null
var hud: HUD = null
var animator: PunchAnimator = null
var max_strike_usec := 0
var _civilian: Pedestrian = null
var _parked_civilians: Array[Pedestrian] = []


func _ready() -> void:
	SaveManager.use_test_storage()
	var packed := load("res://scenes/main.tscn") as PackedScene
	scene = packed.instantiate()
	add_child(scene)
	await _wait_physics(20)

	player = get_tree().get_first_node_in_group("player") as PlayerController
	for node in get_tree().get_nodes_in_group("melee_targets"):
		if node is TrainingDummy:
			dummy = node
			break
	hud = scene.get_node_or_null("HUD") as HUD
	animator = player.get_node_or_null("PunchAnimator") as PunchAnimator
	if player == null or dummy == null or hud == null or player.melee == null:
		_fail("main scene did not expose player, melee, dummy, and HUD")
		_finish()
		return
	if animator == null:
		_fail("player did not expose the punch animator")
		_finish()
		return
	# This probe is about the melee model, not the police response. Freeze the
	# director and its officers so a patrol cannot walk into the duel or return
	# fire while the dummy checks run.
	var police := scene.get_node_or_null("Police") as PoliceDirector
	if police != null:
		police.set_process(false)
		for officer in police.officers:
			officer.set_physics_process(false)
			# Keep a parked patrol from stealing a punch aimed at the dummy or
			# a civilian. The police suite covers their combat contract.
			officer.remove_from_group("melee_targets")
			officer.collision_layer = 0
			officer.collision_mask = 0

	_park_civilians()
	_check_bindings()
	_check_arc_rule()
	await _check_punch_and_combo()
	await _check_range_and_facing()
	await _check_block_and_guard_break()
	await _check_grab_and_throw()
	await _check_defeat_and_reset()
	await _check_spam_and_pause()
	await _check_punch_animation()
	await _check_civilian_combat()
	await _check_carjacking()
	await _check_vehicle_guard()
	_check_audio_hooks()
	await _cleanup()
	_finish()


func _check_bindings() -> void:
	var setup := get_node_or_null("/root/InputSetup")
	_check(setup != null, "input setup autoload exists")
	if setup == null:
		return
	_check(setup.has_mouse_binding("attack"), "attack is bound to a mouse button")
	_check(setup.has_mouse_binding("block"), "block is bound to a mouse button")
	_check(setup.has_gamepad_binding("attack"), "attack has a gamepad binding")
	_check(setup.has_gamepad_binding("block"), "block has a gamepad binding")
	_check(setup.has_gamepad_binding("grab"), "grab has a gamepad binding")
	_check(setup.has_keyboard_binding("grab"), "grab has a keyboard binding")
	_check(_has_joy_button("attack", JOY_BUTTON_RIGHT_SHOULDER), "attack is RB / R1")
	_check(_has_joy_button("block", JOY_BUTTON_LEFT_SHOULDER), "block is LB / L1")
	_check(_has_joy_button("interact", JOY_BUTTON_X), "interact stays on X / Square")
	_check(_has_joy_button("enter_vehicle", JOY_BUTTON_Y), "vehicle stays on Y / Triangle")
	_check(not _has_joy_button("attack", JOY_BUTTON_X), "attack does not steal interact")
	_check(not _has_joy_button("attack", JOY_BUTTON_Y), "attack does not steal vehicle")


func _check_arc_rule() -> void:
	var origin := Vector3.ZERO
	var forward := Vector3.FORWARD
	_check(
		MeleeController.target_in_arc(origin, forward, Vector3(0, 0, -1.5), 2.0),
		"arc accepts a target ahead and in range"
	)
	_check(
		not MeleeController.target_in_arc(origin, forward, Vector3(0, 0, -3.0), 2.0),
		"arc rejects a target beyond range"
	)
	_check(
		not MeleeController.target_in_arc(origin, forward, Vector3(0, 0, 1.5), 2.0),
		"arc rejects a target behind"
	)
	_check(
		not MeleeController.target_in_arc(origin, forward, Vector3(2.5, 0, -0.5), 2.0),
		"arc rejects a target outside the facing cone"
	)


func _check_punch_and_combo() -> void:
	await _reset_duel(100.0)
	var start_health := dummy.health
	var start_hits := player.melee.hits_landed
	_check(player.melee.try_attack(), "punch starts on the first input")
	await _wait_physics(SWING_FRAMES)
	_track_strike_time()
	_check(dummy.health == start_health - 12.0, "first punch deals 12 damage")
	_check(dummy.hit_count == 1, "hits register once per swing")
	_check(player.melee.hits_landed == start_hits + 1, "hit counter increments once")
	_check(hud.target_panel.visible, "HUD shows the target health strip")
	_check(hud.target_name_label.text == "Training Dummy", "HUD names the target")
	_check(hud.stamina_bar.value < 100.0, "punch spends stamina")

	await _reset_duel(100.0)
	_check(player.melee.try_attack(), "combo hit 1 starts")
	await _wait_physics(SWING_FRAMES)
	_check(player.melee.try_attack(), "combo hit 2 starts")
	await _wait_physics(SWING_FRAMES)
	_check(player.melee.try_attack(), "combo hit 3 starts")
	await _wait_physics(SWING_FRAMES + 12)
	_track_strike_time()
	_check(dummy.hit_count == 3, "three-hit combo lands three hits")
	_check(player.melee.combo_index == 2, "third hit is the finisher")
	_check(dummy.health == 18.0, "combo deals 12 + 12 + 18 damage")

	await _reset_duel(100.0)
	_check(player.melee.try_attack(), "buffered combo starts")
	await _wait_physics(12)
	_check(player.melee.try_attack(), "second input buffers during recovery")
	await _wait_physics(40)
	_track_strike_time()
	_check(dummy.hit_count == 2, "buffered input chains a second hit")
	_check(player.melee.combo_index == 1, "buffered input advances the combo")


func _check_range_and_facing() -> void:
	await _reset_duel(100.0)
	player.teleport_to(dummy.global_position + Vector3(0, 0.25, 4.0))
	player.camera_rig.rotation.y = 0.0
	player.visual.rotation.y = 0.0
	await _wait_physics(2)
	var hits := player.melee.hits_landed
	_check(player.melee.try_attack(), "out-of-range punch still plays")
	await _wait_physics(SWING_FRAMES)
	_check(dummy.health == 60.0 and player.melee.hits_landed == hits, "out-of-range punch misses")

	await _reset_duel(100.0)
	player.teleport_to(dummy.global_position + Vector3(0, 0.25, -1.6))
	player.camera_rig.rotation.y = 0.0
	player.visual.rotation.y = 0.0
	await _wait_physics(2)
	hits = player.melee.hits_landed
	_check(player.melee.try_attack(), "away-facing punch still plays")
	await _wait_physics(SWING_FRAMES)
	_check(dummy.health == 60.0 and player.melee.hits_landed == hits, "away-facing punch misses")


func _check_block_and_guard_break() -> void:
	await _reset_duel(100.0)
	var front := player.global_position + Vector3(0, 0, -1.5)
	Input.action_press("block")
	await _wait_physics(2)
	_check(player.melee.is_blocking(), "holding block enters the guard state")
	_check(player.melee.movement_scale() < 1.0, "blocking slows movement")
	var stamina_before := player.melee.stamina
	var damage := player.take_melee_hit(20.0, front, Vector3.ZERO)
	_check(damage == 3.0, "front block absorbs 85% of a melee hit")
	_check(player.health == 97.0, "blocked hit removes only chip damage")
	_check(player.melee.stamina < stamina_before, "blocking a hit spends stamina")
	_check(not player.melee.is_staggered(), "a healthy guard does not stagger")
	Input.action_release("block")
	await _wait_physics(2)

	await _reset_duel(100.0)
	front = player.global_position + Vector3(0, 0, -1.5)
	var back := player.global_position + Vector3(0, 0, 1.5)
	Input.action_press("block")
	await _wait_physics(2)
	damage = player.take_melee_hit(20.0, back, Vector3.ZERO)
	_check(damage == 20.0, "block does not protect the back")
	_check(player.health == 80.0, "unblocked melee hit removes full health")
	Input.action_release("block")
	await _wait_physics(2)

	await _reset_duel(100.0)
	front = player.global_position + Vector3(0, 0, -1.5)
	player.melee.debug_set_stamina(5.0)
	Input.action_press("block")
	await _wait_physics(2)
	var breaks_before := player.melee.guard_breaks
	damage = player.take_melee_hit(20.0, front, Vector3.ZERO)
	_check(damage == 20.0, "guard break lets the full hit through")
	_check(player.melee.is_staggered(), "guard break staggers the player")
	_check(player.melee.guard_breaks == breaks_before + 1, "guard break counter increments")
	Input.action_release("block")
	await _wait_physics(45)
	_check(not player.melee.is_staggered(), "stagger recovers automatically")
	_check(player.melee.phase == MeleeController.Phase.IDLE, "player is idle after stagger")


func _check_grab_and_throw() -> void:
	await _reset_duel(100.0)
	var stamina_before := player.melee.stamina
	_check(player.melee.try_grab(), "grab picks up a light target in front")
	_check(player.melee.is_holding(), "controller reports a held target")
	_check(dummy.is_grabbed(), "dummy reports being grabbed")
	_check(player.melee.grabs_started == 1, "grab counter increments")
	await _wait_physics(6)
	var hold_distance := player.global_position.distance_to(dummy.global_position)
	_check(hold_distance > 0.6 and hold_distance < 2.2, "held target follows the player")
	_check(dummy.global_position.y > 0.2, "held target is lifted off the ground")

	_check(player.melee.try_attack(), "attack throws the held target")
	_check(not player.melee.is_holding(), "throw clears the held target")
	_check(dummy.is_thrown(), "thrown target enters the airborne state")
	_check(player.melee.throws_made == 1, "throw counter increments")
	_check(player.melee.stamina < stamina_before - 20.0, "grab and throw spend stamina")
	await _wait_physics(80)
	_track_strike_time()
	_check(not dummy.is_thrown(), "thrown dummy eventually lands")
	_check(dummy.global_position.distance_to(dummy._home_position) > 2.0, "throw moves the dummy")
	_check(dummy.health < 60.0, "landing a throw applies impact damage")

	await _reset_duel(100.0)
	_check(player.melee.try_grab(), "second grab succeeds")
	_check(player.melee.try_grab(), "grab again drops the held target")
	_check(not player.melee.is_holding() and not dummy.is_grabbed(), "drop clears the grabbed state")


func _check_defeat_and_reset() -> void:
	await _reset_duel(100.0)
	var attempts := 0
	while not dummy.is_defeated() and attempts < 8:
		attempts += 1
		player.melee.try_attack()
		await _wait_physics(SWING_FRAMES)
		_track_strike_time()
	_check(dummy.is_defeated(), "player can defeat the training dummy")
	_check(dummy.health == 0.0, "defeated dummy has zero health")
	_check(dummy.defeats == 1, "defeat counter increments once")
	_check(dummy.collision_layer == 0, "defeated dummy stops blocking movement")
	_check(not dummy.take_melee_hit(12.0, Vector3.ZERO, Vector3.ZERO), "defeated dummy ignores hits")

	dummy.reset_dummy()
	await _wait_physics(2)
	_check(not dummy.is_defeated(), "reset clears defeat")
	_check(dummy.health == 60.0, "reset restores dummy health")
	_check(
		dummy.global_position.distance_to(dummy._home_position) < 0.1,
		"reset returns the dummy to its mark"
	)


func _check_spam_and_pause() -> void:
	await _reset_duel(100.0)
	for index in 15:
		player.melee.try_attack()
	await _wait_physics(120)
	_check(player.melee.phase == MeleeController.Phase.IDLE, "attack spam settles back to idle")
	_check(not player.melee.is_holding(), "attack spam never creates a held target")
	_check(player.melee.try_attack(), "player can attack again after spam")
	await _wait_physics(SWING_FRAMES)
	_check(player.melee.phase == MeleeController.Phase.IDLE, "clean attack after spam returns to idle")

	await _reset_duel(100.0)
	player.melee.try_attack()
	await _wait_physics(3)
	var phase_before := player.melee.phase
	get_tree().paused = true
	for index in 5:
		await get_tree().process_frame
	var phase_paused := player.melee.phase
	get_tree().paused = false
	await _wait_physics(60)
	_check(phase_before == phase_paused, "pause freezes the swing window")
	_check(player.melee.phase == MeleeController.Phase.IDLE, "swing completes after unpause")
	_check(not player.melee.is_staggered(), "pause does not strand the player")


## The rig is procedural, so prove the shoulder pivots and arm stretch actually
## track the melee phases instead of only checking the state machine.
func _check_punch_animation() -> void:
	await _reset_duel(100.0)
	var rest_right := animator.right_rotation()
	_check(player.melee.try_attack(), "animation punch starts")
	await _wait_physics(4)
	_check(
		animator.right_rotation().x < rest_right.x - 0.2,
		"wind-up pulls the right fist back"
	)
	_check(animator.left_extension() < 1.05, "wind-up leaves the off hand in guard")
	await _wait_physics(5)
	_check(animator.right_extension() > 1.25, "active window extends the right arm")
	_check(animator.right_rotation().x > 0.5, "active window drives the fist forward")
	await _wait_physics(30)
	_check(
		absf(animator.right_extension() - 1.0) < 0.08,
		"fist returns to rest after the punch"
	)

	await _reset_duel(100.0)
	_check(player.melee.try_attack(), "first combo punch starts for alternation")
	await _wait_physics(SWING_FRAMES)
	_check(player.melee.try_attack(), "second combo punch starts for alternation")
	await _wait_physics(8)
	_check(animator.left_extension() > 1.25, "second combo punch extends the left arm")
	_check(
		animator.left_extension() > animator.right_extension() + 0.15,
		"combo visibly alternates arms"
	)
	await _wait_physics(SWING_FRAMES)

	await _reset_duel(100.0)
	Input.action_press("block")
	await _wait_physics(10)
	_check(animator.left_rotation().x > 1.0, "block raises the left fist")
	_check(animator.right_rotation().x > 1.0, "block raises the right fist")
	Input.action_release("block")
	await _wait_physics(20)
	_check(not player.melee.is_blocking(), "releasing block lowers the guard")


## Pedestrians are a melee target contract implementation, not a special case in
## the controller. Cover the shared contract: every walker, punch, grab, and
## knockout.
func _check_civilian_combat() -> void:
	var pedestrians := get_tree().get_nodes_in_group("pedestrians")
	_check(pedestrians.size() >= 14, "city populates the road with pedestrians")
	var all_targets := true
	var all_contract := true
	for node in pedestrians:
		if not node.is_in_group("melee_targets"):
			all_targets = false
		for method in [
			"take_melee_hit", "melee_health", "melee_max_health",
			"melee_display_name", "melee_target_radius", "is_grabbable",
			"begin_grab", "release_from_grab",
		]:
			if not node.has_method(method):
				all_contract = false
	_check(all_targets, "every pedestrian joins the melee target group")
	_check(all_contract, "every pedestrian implements the melee target contract")
	if _civilian == null:
		_fail("no pedestrian was available for combat")
		return

	var spot := Vector3(18.0, 0.2, 36.0)
	_civilian.debug_reset_at(spot)
	_civilian.set_physics_process(false)
	player.teleport_to(spot + Vector3(0.0, 0.25, 1.7))
	player.camera_rig.rotation.y = 0.0
	player.visual.rotation.y = 0.0
	player.melee.reset_state()
	await _wait_physics(3)

	var health_before := _civilian.health
	_check(player.melee.try_attack(), "punch starts against a pedestrian")
	await _wait_physics(SWING_FRAMES)
	_track_strike_time()
	_check(_civilian.health == health_before - 12.0, "pedestrian takes punch damage")
	_check(_civilian.hit_count == 1, "pedestrian records a single hit")
	_check(_civilian.state == Pedestrian.State.FLEE, "hit pedestrian reacts and flees")
	_check(hud.target_name_label.text == "Civilian", "HUD names the pedestrian target")

	_civilian.debug_reset_at(spot)
	player.melee.reset_state()
	player.teleport_to(spot + Vector3(0.0, 0.25, 1.7))
	await _wait_physics(3)
	_check(player.melee.try_grab(), "pedestrian can be grabbed")
	_check(_civilian.state == Pedestrian.State.GRABBED, "pedestrian enters the grabbed state")
	_check(player.melee.try_grab(), "grab again drops the pedestrian")
	_check(_civilian.state == Pedestrian.State.FLEE, "dropped pedestrian flees")
	_check(not player.melee.is_holding(), "drop clears the held pedestrian")

	_civilian.debug_reset_at(spot)
	player.melee.reset_state()
	player.teleport_to(spot + Vector3(0.0, 0.25, 1.7))
	await _wait_physics(3)
	for index in 3:
		player.melee.try_attack()
		await _wait_physics(SWING_FRAMES)
		_track_strike_time()
	_check(_civilian.state == Pedestrian.State.DEFEATED, "pedestrian can be knocked out")
	_check(_civilian.health == 0.0, "knocked out pedestrian has zero health")
	_check(_civilian.collision_layer == 0, "knocked out pedestrian stops blocking")
	_check(_civilian.defeats == 1, "pedestrian defeat counter increments once")
	_civilian.set("_respawn_time", 0.05)
	_civilian.set_physics_process(true)
	await _wait_physics(12)
	_check(_civilian.health == Pedestrian.MAX_HEALTH, "pedestrian recovers after going down")
	_check(_civilian.state != Pedestrian.State.DEFEATED, "pedestrian returns to the street")
	_civilian.set_physics_process(false)


## Any ambient traffic car can be taken. The AI must leave the car, the driver
## must leave the seat as a hittable pedestrian, and the stolen car must stay
## drivable after the player exits.
func _check_carjacking() -> void:
	var traffic := get_tree().get_nodes_in_group("traffic")
	_check(not traffic.is_empty(), "ambient traffic is available to steal")
	if traffic.is_empty():
		return
	var car := traffic[0] as TrafficCar
	if car == null:
		_fail("ambient traffic is not a TrafficCar")
		return
	_check(car.sidewalk_graph != null, "traffic car knows the sidewalk graph")

	var pedestrian_ids: Dictionary = {}
	for node in get_tree().get_nodes_in_group("pedestrians"):
		pedestrian_ids[node.get_instance_id()] = true

	player.teleport_to(car.global_position + Vector3(0.0, 0.3, 3.0))
	await _wait_physics(2)
	player.enter_vehicle(car)
	await _wait_physics(2)
	_check(player.in_vehicle and player.current_car == car, "player enters ambient traffic")
	_check(car.driver, "stolen traffic car accepts the player")
	_check(car.carjacked, "traffic car records the carjacking")
	_check(not car.is_in_group("traffic"), "stolen traffic leaves the AI group")
	_check(car.is_in_group("cars"), "stolen traffic joins the drivable group")
	_check(car.collision_layer == 4, "stolen traffic becomes a drivable collision body")
	var sensor := car.get_node_or_null("ForwardSensor") as RayCast3D
	_check(sensor != null and not sensor.enabled, "stolen traffic releases its forward sensor")
	_check(car.speed <= 6.01, "carjacking caps inherited speed for control")

	var ejected: Pedestrian = null
	for node in get_tree().get_nodes_in_group("pedestrians"):
		if not pedestrian_ids.has(node.get_instance_id()):
			ejected = node as Pedestrian
			break
	_check(ejected != null, "carjacking ejects the driver as a pedestrian")
	if ejected != null:
		_check(ejected.is_in_group("melee_targets"), "ejected driver is a melee target")
		_check(ejected.state == Pedestrian.State.FLEE, "ejected driver runs from the car")

	Input.action_press("accelerate", 1.0)
	await _wait_physics(45)
	Input.action_release("accelerate")
	_check(car.speed > 2.0, "stolen traffic car accelerates under player input")

	player.exit_vehicle()
	await _wait_physics(2)
	_check(not car.driver and not player.in_vehicle, "player leaves the stolen car")
	_check(car.is_in_group("cars"), "stolen car is still available after exit")
	player.enter_vehicle(car)
	await _wait_physics(2)
	_check(car.driver, "stolen car can be entered again")
	_check(not car.consume_carjack_notice(), "re-entry does not repeat the carjack notice")
	player.exit_vehicle()
	await _wait_physics(2)

	if ejected != null:
		ejected.debug_reset_at(Vector3(18.0, 0.2, 36.0))
		ejected.set_physics_process(false)
		player.teleport_to(Vector3(18.0, 0.25, 37.7))
		player.camera_rig.rotation.y = 0.0
		player.visual.rotation.y = 0.0
		player.melee.reset_state()
		await _wait_physics(3)
		var ejected_health := ejected.health
		_check(player.melee.try_attack(), "punch starts against the ejected driver")
		await _wait_physics(SWING_FRAMES)
		_track_strike_time()
		_check(
			ejected.health == ejected_health - 12.0,
			"ejected driver takes punch damage"
		)


func _check_vehicle_guard() -> void:
	var cars := get_tree().get_nodes_in_group("cars")
	_check(not cars.is_empty(), "drivable car exists for the vehicle guard")
	if cars.is_empty():
		return
	var car := cars[0] as Vehicle
	player.enter_vehicle(car)
	await _wait_physics(2)
	_check(not player.melee.try_attack(), "attack is disabled while driving")
	_check(not player.melee.is_attacking(), "driving cannot start a swing")
	player.exit_vehicle()
	await _wait_physics(2)
	_check(player.collision_mask == PlayerController.ON_FOOT_MASK, "exiting a car restores melee target collision")


func _check_audio_hooks() -> void:
	_check(Sfx.play("melee_swing", -40.0), "melee swing sound is registered")
	_check(Sfx.play("melee_hit", -40.0), "melee hit sound is registered")
	_check(Sfx.play("melee_block", -40.0), "melee block sound is registered")
	_check(Sfx.play("melee_grab", -40.0), "melee grab sound is registered")


## Keep every ambient pedestrian parked and still while the deterministic combat
## checks run. One civilian is reused for the contract coverage.
func _park_civilians() -> void:
	var index := 0
	for node in get_tree().get_nodes_in_group("pedestrians"):
		var person := node as Pedestrian
		if person == null:
			continue
		person.debug_reset_at(Vector3(120.0 + index * 1.5, 0.2, 118.0))
		person.set_physics_process(false)
		if _civilian == null:
			_civilian = person
		else:
			_parked_civilians.append(person)
		index += 1


func _reset_duel(stamina: float) -> void:
	dummy.reset_dummy()
	player.restore_health()
	player.health = 100.0
	player.teleport_to(dummy.global_position + Vector3(0, 0.25, 1.7))
	player.camera_rig.rotation.y = 0.0
	player.visual.rotation.y = 0.0
	player.melee.reset_state()
	player.melee.debug_set_stamina(stamina)
	if hud:
		hud.set_health(100.0)
		hud.set_stamina(stamina, MeleeController.MAX_STAMINA)
	await _wait_physics(3)


func _track_strike_time() -> void:
	max_strike_usec = maxi(max_strike_usec, player.melee.last_strike_usec)


func _has_joy_button(action: String, button: int) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadButton and event.button_index == button:
			return true
	return false


func _cleanup() -> void:
	Input.action_release("block")
	Input.action_release("accelerate")
	for person in _parked_civilians:
		if is_instance_valid(person):
			person.set_physics_process(true)
	if _civilian != null and is_instance_valid(_civilian):
		_civilian.set_physics_process(true)
	dummy.reset_dummy()
	player.restore_health()
	player.teleport_to(PlayerController.SPAWN_POSITION)
	await _wait_physics(2)


func _finish() -> void:
	_check(max_strike_usec < MAX_STRIKE_USEC, "strike query stays under 2 ms")
	if failures == 0:
		print(
			"[MELEE] All checks passed; max strike %0.3f ms." % (max_strike_usec / 1000.0)
		)
		get_tree().quit(0)
	else:
		push_error("[MELEE] %d check(s) failed." % failures)
		get_tree().quit(1)


func _wait_physics(count: int) -> void:
	for index in count:
		await get_tree().physics_frame


func _check(condition: bool, label: String) -> void:
	if condition:
		print("[PASS] %s" % label)
	else:
		failures += 1
		push_error("[FAIL] %s" % label)


func _fail(message: String) -> void:
	failures += 1
	push_error("[FAIL] %s" % message)
