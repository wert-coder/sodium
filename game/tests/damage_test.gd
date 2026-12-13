extends Node
## Vehicle damage acceptance probe for E4-8.
##
## Exercises the pure wear curves (power, top speed, brakes, steering pull,
## smoke, stall), the live stall/restart loop and bonnet smoke, HUD engine
## states, the generated stall/restart audio, directional repair, owned-car
## wreck recovery at the bay, and damage persistence through a save. Run:
##   Godot --headless --path game res://tests/damage_test.tscn
## Exits non-zero on failure so CI can gate on it.

const CarScene := preload("res://scenes/vehicles/car.tscn")

var failures := 0
var scene: Node = null
var player: PlayerController = null
var hud: HUD = null
var garage: ServicePoint = null
var vehicle_garage: VehicleGarage = null
var car: Car = null
var purchased_kind := -1
var purchased_cost := 0
var purchase_count := 0
var denial_count := 0


func _ready() -> void:
	SaveManager.use_test_storage()
	SaveManager.autosave_enabled = false
	var packed := load("res://scenes/main.tscn") as PackedScene
	scene = packed.instantiate()
	add_child(scene)
	await _wait_physics(20)

	player = get_tree().get_first_node_in_group("player") as PlayerController
	hud = scene.get_node_or_null("HUD") as HUD
	garage = scene.get_node_or_null("Garage") as ServicePoint
	vehicle_garage = scene.get_node_or_null("VehicleGarage") as VehicleGarage
	if player == null or hud == null or garage == null or vehicle_garage == null:
		_fail("main scene did not expose the player, HUD, garage, and vehicle garage")
		_finish()
		return

	InputGlyphs.set_device(InputGlyphs.KEYBOARD)
	garage.purchased.connect(_on_purchased)
	garage.interaction_denied.connect(_on_denied)

	_check_model()
	_check_dynamics_scaling()
	_check_audio_assets()
	await _check_live_wear()
	await _check_owned_recovery()
	await _check_damage_save()

	_finish()


func _check_model() -> void:
	_check(VehicleDamage.ZONES.size() == 4, "four body panels carry damage")
	_check(
		is_equal_approx(VehicleDamage.damage_for(0.0), VehicleDamage.MIN_DAMAGE),
		"a light tap takes the minimum damage"
	)
	_check(
		is_equal_approx(VehicleDamage.damage_for(999.0), VehicleDamage.MAX_DAMAGE),
		"a huge impact caps at the maximum damage"
	)
	_check(
		VehicleDamage.damage_for(20.0) > VehicleDamage.damage_for(10.0),
		"damage grows with closing speed"
	)
	_check(VehicleDamage.zone_for(Vector3(0.1, 0.6, -2.0)) == "front", "the nose maps to front")
	_check(VehicleDamage.zone_for(Vector3(0.1, 0.6, 2.0)) == "rear", "the boot maps to rear")
	_check(VehicleDamage.zone_for(Vector3(-1.2, 0.6, 0.0)) == "left", "the left flank maps to left")
	_check(VehicleDamage.zone_for(Vector3(1.2, 0.6, 0.0)) == "right", "the right flank maps to right")
	_check(
		VehicleDamage.zone_for(Vector3(-0.9, 0.6, -2.2)) == "front",
		"a front-left corner uses the panel it struck"
	)
	_check(
		is_equal_approx(VehicleDamage.accumulate(90.0, 40.0), 100.0),
		"panel damage caps at 100"
	)
	_check(
		is_equal_approx(VehicleDamage.severity(50.0), 0.5),
		"severity is the panel fraction"
	)
	_check(
		VehicleDamage.patch_scale(100.0) > VehicleDamage.patch_scale(0.0),
		"a wrecked panel shows a larger dent"
	)

	# Engine wear curves.
	_check(is_equal_approx(VehicleDamage.engine_power(100.0), 1.0), "a healthy car makes full power")
	_check(
		is_equal_approx(VehicleDamage.engine_power(VehicleDamage.FULL_POWER_CONDITION), 1.0),
		"power stays full down to the wear threshold"
	)
	_check(
		is_equal_approx(VehicleDamage.engine_power(0.0), VehicleDamage.POWER_FLOOR),
		"a dead engine keeps the limp-home power floor"
	)
	var last_power := 0.0
	var power_monotonic := true
	for condition in [0.0, 10.0, 25.0, 40.0, 62.0, 100.0]:
		var value := VehicleDamage.engine_power(condition)
		if value < last_power - 0.001:
			power_monotonic = false
		last_power = value
	_check(power_monotonic, "power does not recover as condition falls")
	_check(
		VehicleDamage.engine_power(30.0) > VehicleDamage.POWER_FLOOR,
		"a 30% car still has more than the floor"
	)

	_check(
		is_equal_approx(VehicleDamage.top_speed_scale(100.0), 1.0),
		"top speed is untouched while healthy"
	)
	_check(
		is_equal_approx(VehicleDamage.top_speed_scale(0.0), VehicleDamage.TOP_SPEED_FLOOR),
		"top speed bottoms out at its floor"
	)
	_check(
		VehicleDamage.top_speed_scale(30.0) > VehicleDamage.top_speed_scale(10.0),
		"top speed falls with condition"
	)
	_check(
		is_equal_approx(VehicleDamage.brake_scale(100.0), 1.0),
		"service brakes are untouched while healthy"
	)
	_check(
		is_equal_approx(VehicleDamage.brake_scale(0.0), VehicleDamage.BRAKE_FLOOR),
		"brakes bottom out at their floor"
	)
	_check(
		VehicleDamage.brake_scale(0.0) > VehicleDamage.POWER_FLOOR,
		"brakes resist damage better than the engine"
	)

	var straight := {"front": 0.0, "rear": 0.0, "left": 0.0, "right": 0.0}
	_check(is_zero_approx(VehicleDamage.steer_pull(straight)), "a straight body tracks straight")
	_check(
		VehicleDamage.steer_pull({"left": 100.0, "right": 0.0}) > 0.0,
		"a bent left corner pulls left"
	)
	_check(
		VehicleDamage.steer_pull({"left": 0.0, "right": 100.0}) < 0.0,
		"a bent right corner pulls right"
	)
	_check(
		is_zero_approx(VehicleDamage.steer_pull({"left": 50.0, "right": 50.0})),
		"matched corner damage cancels the pull"
	)
	_check(
		is_equal_approx(
			absf(VehicleDamage.steer_pull({"left": 500.0, "right": 0.0})),
			VehicleDamage.STEER_PULL_LIMIT
		),
		"steering pull is capped"
	)

	_check(
		is_zero_approx(VehicleDamage.smoke_level(VehicleDamage.SMOKE_CONDITION)),
		"no smoke at the smoke threshold"
	)
	_check(
		VehicleDamage.smoke_level(VehicleDamage.SMOKE_CONDITION - 1.0) > 0.0,
		"steam starts just below the threshold"
	)
	_check(
		VehicleDamage.smoke_level(0.0) > 0.9,
		"a barely running car pours smoke"
	)
	_check(
		VehicleDamage.smoke_level(0.0) > VehicleDamage.smoke_level(30.0),
		"smoke thickens as condition falls"
	)
	_check(
		not VehicleDamage.is_heavy_smoke(VehicleDamage.HEAVY_SMOKE_CONDITION + 1.0),
		"smoke is light above the heavy band"
	)
	_check(
		VehicleDamage.is_heavy_smoke(VehicleDamage.HEAVY_SMOKE_CONDITION),
		"the heavy band starts at its threshold"
	)

	_check(
		VehicleDamage.should_stall(VehicleDamage.STALL_CONDITION, VehicleDamage.STALL_MIN_DAMAGE, 0.0),
		"a hard hit at the stall band cuts the engine"
	)
	_check(
		not VehicleDamage.should_stall(VehicleDamage.STALL_CONDITION + 1.0, 20.0, 0.0),
		"a healthier car does not stall"
	)
	_check(
		not VehicleDamage.should_stall(VehicleDamage.STALL_CONDITION, VehicleDamage.STALL_MIN_DAMAGE - 1.0, 0.0),
		"a light tap does not stall"
	)
	_check(
		not VehicleDamage.should_stall(VehicleDamage.STALL_CONDITION, 20.0, 1.0),
		"the stall cooldown blocks a second cut"
	)
	_check(
		not VehicleDamage.should_stall(0.0, 20.0, 0.0),
		"an already wrecked car never stalls"
	)

	var performance := VehicleDamage.performance_for(31.0, {"left": 80.0, "right": 10.0})
	for key in ["power", "top_speed", "brakes", "steer_pull", "smoke", "heavy_smoke", "stall_risk"]:
		_check(performance.has(key), "the performance contract carries %s" % key)
	_check(
		bool(VehicleDamage.performance_for(26.0, {"left": 80.0, "right": 10.0})["stall_risk"]),
		"the stall-risk band starts at 26%"
	)
	_check(
		not bool(VehicleDamage.performance_for(31.0, {"left": 80.0, "right": 10.0})["stall_risk"]),
		"31% is above the stall-risk band"
	)
	_check(float(performance["steer_pull"]) > 0.0, "the performance contract carries the panel pull")
	_check(
		not VehicleDamage.performance_for(100.0, straight)["stall_risk"],
		"a healthy car reports no stall risk"
	)


func _check_dynamics_scaling() -> void:
	var healthy_drive := Drivetrain.new()
	var healthy := VehicleDynamics.new()
	var worn_drive := Drivetrain.new()
	var worn := VehicleDynamics.new()
	for _index in 60:
		healthy.step(1.0 / 60.0, healthy_drive, 1.0, 0.0, 0.0, false, 0.0, Vehicle.TOP_SPEED)
		worn.step(
			1.0 / 60.0,
			worn_drive,
			1.0,
			0.0,
			0.0,
			false,
			0.0,
			Vehicle.TOP_SPEED * VehicleDamage.top_speed_scale(20.0),
			VehicleDamage.engine_power(20.0),
			VehicleDamage.brake_scale(20.0)
		)
	_check(
		worn.forward_speed < healthy.forward_speed,
		"a worn engine accelerates slower than a healthy one"
	)
	_check(worn.forward_speed > 0.0, "the worn engine still accelerates")

	var full_brake := VehicleDynamics.new()
	var weak_brake := VehicleDynamics.new()
	full_brake.forward_speed = 20.0
	weak_brake.forward_speed = 20.0
	var full_drive := Drivetrain.new()
	var weak_drive := Drivetrain.new()
	for _index in 30:
		full_brake.step(1.0 / 60.0, full_drive, 0.0, 1.0, 0.0, false, 0.0, Vehicle.TOP_SPEED)
		weak_brake.step(
			1.0 / 60.0,
			weak_drive,
			0.0,
			1.0,
			0.0,
			false,
			0.0,
			Vehicle.TOP_SPEED,
			1.0,
			VehicleDamage.brake_scale(0.0)
		)
	_check(
		weak_brake.forward_speed > full_brake.forward_speed,
		"worn brakes leave the car moving faster"
	)


func _check_audio_assets() -> void:
	_check(Sfx.SOUND_PATHS.has("engine_stall"), "the stall one-shot is registered")
	_check(Sfx.SOUND_PATHS.has("engine_restart"), "the restart one-shot is registered")
	_check(
		Sfx.is_stream_audible(Sfx.SOUND_PATHS["engine_stall"]),
		"the stall one-shot carries audio"
	)
	_check(
		Sfx.is_stream_audible(Sfx.SOUND_PATHS["engine_restart"]),
		"the restart one-shot carries audio"
	)


func _check_live_wear() -> void:
	car = _spawn_car(PlayerController.SPAWN_POSITION + Vector3(6.0, 0.1, 6.0))
	player.teleport_to(car.global_position + Vector3(3.0, 0.0, 0.0))
	await _wait_physics(2)
	player.enter_vehicle(car)
	await _wait_physics(5)
	_check(player.in_vehicle, "the player takes the wear probe car")
	_check(Sfx.engine_running(), "the healthy engine loop is running")

	var damage := car.apply_crash_damage(20.0, "front")
	_check(damage > 0.0, "a crash removes condition")
	_check(car.condition < Vehicle.MAX_CONDITION, "the body loses condition")
	_check(car.zone_damage_for("front") > 0.0, "the struck panel records damage")
	_check(car.worst_damage_zone() == "front", "the nose is the worst panel")
	_check(
		car.damage_performance()["power"] == 1.0,
		"light damage above the wear band keeps full power"
	)

	# Damage down through the smoke band and confirm the physical plume.
	car.condition = 52.0
	car.apply_hit_damage(12.0, Vector3(0.0, 0.6, -2.0))
	_check(car.condition < VehicleDamage.SMOKE_CONDITION, "the car enters the smoke band")
	var smoke := car.engine_smoke_node()
	_check(smoke != null and is_instance_valid(smoke), "a hard hit builds the bonnet smoke node")
	if smoke != null:
		_check(smoke.level() > 0.0, "the smoke node tracks the condition level")
		_check(smoke.is_emitting(), "the bonnet is emitting while the car is driven")
		_check(smoke.particle_ratio() > 0.3, "the plume uses more than the minimum particles")
	_check(float(car.damage_performance()["power"]) < 1.0, "the engine loses power in the smoke band")
	player._refresh_vehicle_condition()
	_check(
		hud.vehicle_condition_label.text.contains("STEAMING"),
		"the HUD names the steaming engine"
	)

	# A hard hit at low condition cuts the engine.
	car.condition = 24.0
	car.apply_hit_damage(10.0, Vector3(0.0, 0.6, -2.0))
	_check(car.condition > 0.0, "the stall probe survives the hit")
	_check(car.engine_stalled, "a hard hit at low condition stalls the engine")
	_check(not Sfx.engine_running(), "the stalled engine loop is silenced")
	_check(hud.vehicle_condition_label.text.contains("STALLED"), "the HUD names the stall")
	_check(car.stall_cooldown > 0.0, "the stall starts its cooldown")

	var stall_hint := false
	for entry in GameState.notifications:
		if str(entry).contains("stalled"):
			stall_hint = true
	_check(stall_hint, "the stall posts a self-resolving notice")

	await _wait_physics(170)
	_check(not car.engine_stalled, "the engine restarts itself")
	_check(Sfx.engine_running(), "the restarted engine loop is audible")
	_check(
		not hud.vehicle_condition_label.text.contains("STALLED"),
		"the HUD clears the stall after the restart"
	)

	# The cooldown keeps a second hit from cutting the engine again immediately.
	car.condition = 24.0
	car.apply_hit_damage(10.0, Vector3(0.0, 0.6, -2.0))
	_check(car.condition > 0.0 and not car.engine_stalled, "the restart cooldown blocks a repeat stall")

	car.repair_vehicle()
	_check(is_equal_approx(car.condition, Vehicle.MAX_CONDITION), "the garage repair restores condition")
	_check(not car.engine_stalled and car.stall_cooldown <= 0.0, "repair clears the stall state")
	_check(car.engine_smoke_level() <= 0.0, "repair clears the smoke level")
	if car.engine_smoke_node() != null:
		_check(not car.engine_smoke_node().is_emitting(), "repair stops the plume")
	_check(is_equal_approx(float(car.damage_performance()["power"]), 1.0), "repair restores full power")
	_check(car.directional_damage()["front"] == 0.0, "repair clears panel damage")

	player.exit_vehicle()
	await _wait_physics(3)

	# A destroyed car cannot keep a stalled engine or a plume.
	car.condition = 20.0
	car.engine_stalled = true
	car.take_firearm_hit(500.0, Vector3.FORWARD, car.global_position + Vector3.UP)
	_check(car.destroyed, "the wear probe explodes into a wreck")
	_check(not car.engine_stalled, "a wreck clears the stall state")
	if car.engine_smoke_node() != null:
		_check(not car.engine_smoke_node().is_emitting(), "a wreck stops the bonnet plume")
	car.queue_free()
	await _wait_physics(3)


func _check_owned_recovery() -> void:
	vehicle_garage.load_save_data({})
	GameState.set_money(1000)
	var owned := vehicle_garage.purchase()
	_check(owned != null and is_instance_valid(owned), "the garage sells the recovery probe car")
	if owned == null:
		return
	_check(not vehicle_garage.needs_recovery(), "a healthy owned car needs no recovery")

	player.teleport_to(PlayerController.SPAWN_POSITION)
	player.restore_health()
	await _wait_physics(2)
	owned.take_firearm_hit(500.0, Vector3.FORWARD, owned.global_position + Vector3.UP)
	_check(owned.destroyed, "the owned car explodes")
	_check(vehicle_garage.wrecked, "the garage records the owned car as wrecked")
	_check(vehicle_garage.needs_recovery(), "the wreck needs recovery")
	_check(vehicle_garage.spawn_owned_car() == null, "no fresh car spawns while a wreck waits")
	_check(hud.toast_label.text.contains("recover"), "the wreck posts a recovery notice")

	player.global_position = garage.global_position + Vector3(0.0, 0.2, 1.0)
	GameState.set_money(500)
	await _wait_physics(3)
	await _wait_frames(3)
	_check(garage.is_player_in_range(), "the player reports the wreck on foot")
	_check(
		hud.prompt_label.text.contains("Recover") and hud.prompt_label.text.contains("150"),
		"the garage prompt offers a $150 recovery"
	)

	purchase_count = 0
	_send_interact()
	await _wait_frames(3)
	_check(purchase_count == 1, "the recovery completes the service transaction")
	_check(purchased_kind == ServicePoint.Kind.GARAGE, "the recovery reports the garage service")
	_check(purchased_cost == VehicleGarage.RECOVERY_COST, "the recovery charges the maximum quote")
	_check(GameState.money == 350, "the recovery removes exactly $150")
	_check(hud.toast_label.text.contains("Recovered"), "the recovery confirms with a toast")
	_check(not vehicle_garage.wrecked, "the garage clears the wreck flag")
	_check(not vehicle_garage.needs_recovery(), "the recovered car needs no further recovery")
	var recovered := vehicle_garage.owned_car
	_check(recovered != null and is_instance_valid(recovered), "the recovery spawns a car")
	if recovered != null:
		_check(recovered != owned, "the recovery replaces the burnt shell")
		_check(
			is_equal_approx(recovered.condition, Vehicle.MAX_CONDITION),
			"the recovered car arrives clean"
		)
		_check(recovered.directional_damage()["front"] == 0.0, "the recovered car has straight panels")
		_check(
			recovered.global_position.distance_to(vehicle_garage.spawn_position) < 0.1,
			"the recovered car waits in the lot"
		)
	_check(not is_instance_valid(owned) or owned.is_queued_for_deletion(), "the old shell is gone")
	var owned_cars := 0
	for child in vehicle_garage.get_children():
		if child is Car:
			owned_cars += 1
	_check(owned_cars == 1, "the garage keeps exactly one owned car")

	# A healthy owned car cannot be "recovered" again, and the prompt falls back.
	await _wait_frames(3)
	_check(
		hud.prompt_label.text == "Garage — drive a vehicle in",
		"the garage returns to its drive-in prompt"
	)


func _check_damage_save() -> void:
	var owned := vehicle_garage.owned_car
	if owned == null:
		_fail("the save check needs the recovered car")
		return

	# Directional damage round-trips alongside condition.
	owned.apply_hit_damage(9.0, Vector3(-0.9, 0.6, 0.0))
	owned.apply_hit_damage(6.0, Vector3(0.0, 0.6, -2.0))
	owned.apply_hit_damage(30.0, Vector3(0.0, 0.6, 2.0))
	var saved_condition := owned.condition
	var saved_left := owned.zone_damage_for("left")
	var saved_front := owned.zone_damage_for("front")
	var saved_rear := owned.zone_damage_for("rear")
	_check(saved_left > 0.0 and saved_front > 0.0, "the probe car carries damage on two panels")
	_check(saved_condition < VehicleDamage.FULL_POWER_CONDITION, "the saved car is inside the wear band")
	_check(SaveManager.save_game(2), "a damaged owned car writes slot 2")
	var saved: Dictionary = SaveManager._read_json_file(SaveManager.get_slot_path(2))
	var garage_data: Dictionary = saved.get("garage", {})
	_check(garage_data.has("damage"), "the save carries a damage block")
	var damage_block: Dictionary = garage_data.get("damage", {})
	_check(
		is_equal_approx(float(damage_block.get("left", 0.0)), saved_left),
		"the save records left panel damage"
	)
	_check(
		is_equal_approx(float(damage_block.get("front", 0.0)), saved_front),
		"the save records front panel damage"
	)
	_check(
		is_equal_approx(float(damage_block.get("rear", 0.0)), saved_rear),
		"the save records rear panel damage"
	)
	_check(not bool(garage_data.get("wrecked", true)), "a drivable car saves as not wrecked")

	vehicle_garage.load_save_data({})
	_check(vehicle_garage.owned_car == null, "the live garage clears before the load")
	_check(SaveManager.load_game(2), "the damaged owned car loads")
	await _wait_frames(3)
	owned = vehicle_garage.owned_car
	_check(owned != null and is_instance_valid(owned), "loading respawns the damaged car")
	if owned != null:
		_check(
			is_equal_approx(owned.condition, saved_condition),
			"loading restores condition"
		)
		_check(
			is_equal_approx(owned.zone_damage_for("left"), saved_left),
			"loading restores left panel damage"
		)
		_check(
			is_equal_approx(owned.zone_damage_for("front"), saved_front),
			"loading restores front panel damage"
		)
		_check(
			is_equal_approx(owned.zone_damage_for("rear"), saved_rear),
			"loading restores rear panel damage"
		)
		_check(owned.damage_patch_count() >= 3, "loaded damage rebuilds the dents")
		_check(
			float(owned.damage_performance()["power"]) < 1.0,
			"the loaded wear matches the saved condition"
		)

	# A wrecked owned car survives a save as "waiting for recovery" instead of
	# spawning an undrivable shell at the lot.
	vehicle_garage.load_save_data({})
	GameState.set_money(1000)
	owned = vehicle_garage.purchase()
	if owned == null:
		_fail("the wreck-save check needs a purchased car")
		return
	owned.condition = 1.0
	owned.apply_hit_damage(5.0, Vector3(0.0, 0.6, 2.3))
	_check(owned.destroyed and vehicle_garage.wrecked, "the saved wreck is destroyed")
	_check(SaveManager.save_game(3), "a wrecked owned car writes slot 3")
	var wreck_save: Dictionary = SaveManager._read_json_file(SaveManager.get_slot_path(3))
	var wreck_block: Dictionary = wreck_save.get("garage", {})
	_check(bool(wreck_block.get("wrecked", false)), "the save records the wreck")
	_check(
		is_equal_approx(float(wreck_block.get("condition", -1.0)), 0.0),
		"a wreck saves at zero condition"
	)

	vehicle_garage.load_save_data({})
	_check(SaveManager.load_game(3), "the wrecked-car save loads")
	await _wait_frames(3)
	_check(vehicle_garage.owned, "the wreck save keeps ownership")
	_check(vehicle_garage.wrecked, "the wreck save restores the wreck flag")
	_check(vehicle_garage.owned_car == null, "the wreck save does not spawn a shell at the lot")
	_check(vehicle_garage.needs_recovery(), "the loaded wreck waits for recovery")
	_check(vehicle_garage.recover() != null, "a loaded wreck can be recovered")
	_check(not vehicle_garage.wrecked, "recovery after loading clears the wreck")
	_check(
		is_equal_approx(vehicle_garage.owned_car.condition, Vehicle.MAX_CONDITION),
		"recovery after loading restores full condition"
	)

	vehicle_garage.load_save_data({})


func _spawn_car(position: Vector3) -> Car:
	var spawned := CarScene.instantiate() as Car
	scene.add_child(spawned)
	spawned.global_position = position
	return spawned


func _send_interact() -> void:
	var event := InputEventAction.new()
	event.action = "interact"
	event.pressed = true
	get_viewport().push_input(event)


func _on_purchased(kind: int, cost: int) -> void:
	purchased_kind = kind
	purchased_cost = cost
	purchase_count += 1


func _on_denied(_reason: String) -> void:
	denial_count += 1


func _wait_physics(count: int) -> void:
	for _index in count:
		await get_tree().physics_frame


func _wait_frames(count: int) -> void:
	for _index in count:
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
		print("[DAMAGE] All checks passed.")
		get_tree().quit(0)
	else:
		push_error("[DAMAGE] %d check(s) failed." % failures)
		get_tree().quit(1)
