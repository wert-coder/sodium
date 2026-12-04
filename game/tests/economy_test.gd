extends Node
## Economy acceptance probe for E4-1 and E4-2.
##
## Exercises the walk-up ammo shop, garage repair quotes and transactions,
## safehouse rest, vehicle condition, the used-car lot, owned-vehicle save
## persistence, prompt precedence, HUD feedback, and firearm-ammo save
## persistence. Run:
##   Godot --headless --path game res://tests/economy_test.tscn
## Exits non-zero on failure so CI can gate on it.

var failures := 0
var scene: Node = null
var player: PlayerController = null
var hud: HUD = null
var ammo_shop: ServicePoint = null
var garage: ServicePoint = null
var car_lot: ServicePoint = null
var safehouse: Safehouse = null
var police: PoliceDirector = null
var vehicle_garage: VehicleGarage = null
var car: Vehicle = null
var purchased_kind := -1
var purchased_cost := 0
var purchase_count := 0
var denied_reason := ""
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
	ammo_shop = scene.get_node_or_null("AmmoShop") as ServicePoint
	garage = scene.get_node_or_null("Garage") as ServicePoint
	car_lot = scene.get_node_or_null("CarLot") as ServicePoint
	safehouse = scene.get_node_or_null("Safehouse") as Safehouse
	police = scene.get_node_or_null("Police") as PoliceDirector
	vehicle_garage = scene.get_node_or_null("VehicleGarage") as VehicleGarage
	if (
		player == null
		or hud == null
		or ammo_shop == null
		or garage == null
		or car_lot == null
		or safehouse == null
		or vehicle_garage == null
	):
		_fail("main scene did not expose player, HUD, services, safehouse, and vehicle garage")
		_finish()
		return

	InputGlyphs.set_device(InputGlyphs.KEYBOARD)
	ammo_shop.purchased.connect(_on_purchased)
	garage.purchased.connect(_on_purchased)
	car_lot.purchased.connect(_on_purchased)
	ammo_shop.interaction_denied.connect(_on_denied)
	garage.interaction_denied.connect(_on_denied)
	car_lot.interaction_denied.connect(_on_denied)
	car = _find_car()

	_check_setup()
	await _check_prompt_precedence()
	await _check_ammo_shop()
	_check_repair_math()
	await _check_garage()
	_check_vehicle_condition()
	await _check_car_lot()
	await _check_vehicle_persistence()
	await _check_safehouse()
	await _check_ammo_persistence()
	await _cleanup()
	_finish()


func _check_setup() -> void:
	_check(ammo_shop.kind == ServicePoint.Kind.AMMO, "the ammo counter is an ammo service")
	_check(garage.kind == ServicePoint.Kind.GARAGE, "the repair bay is a garage service")
	_check(car_lot.kind == ServicePoint.Kind.CAR_LOT, "the used-car sign is a car lot service")
	_check(ammo_shop.is_in_group("service_points"), "the ammo counter joins the service group")
	_check(garage.is_in_group("service_points"), "the garage joins the service group")
	_check(car_lot.is_in_group("service_points"), "the car lot joins the service group")
	_check(car_lot.vehicle_garage == vehicle_garage, "the car lot sells through the vehicle garage")
	_check(vehicle_garage.is_in_group("vehicle_garage"), "the vehicle garage registers for saving")
	_check(ServicePoint.AMMO_PRICE == 80, "an ammo pack costs $80")
	_check(ServicePoint.AMMO_ROUNDS == 24, "an ammo pack holds 24 rounds")
	_check(ServicePoint.MAX_RESERVE == 240, "the shop reserve cap is 240 rounds")
	_check(ServicePoint.REPAIR_BASE == 40, "repairs start at a $40 bench fee")
	_check(is_equal_approx(ServicePoint.REPAIR_RATE, 1.5), "repair cost scales 1.5x missing condition")
	_check(ServicePoint.REPAIR_STEP == 10, "repair quotes round to $10")
	_check(ServicePoint.VEHICLE_PRICE == 600, "the used car costs $600")
	_check(ServicePoint.CAR_LOT_RADIUS == 3.0, "the car lot uses a short walk-up radius")
	_check(VehicleGarage.VEHICLE_ID == "marrow_4door", "the owned car has a stable vehicle id")
	_check(VehicleGarage.DISPLAY_NAME == "Marrow 4-door", "the owned car has a display name")
	_check(not vehicle_garage.owned, "a new game starts without an owned car")
	_check(vehicle_garage.owned_car == null, "the vehicle garage starts empty")
	_check(
		vehicle_garage.spawn_position.distance_to(car_lot.global_position) > ServicePoint.CAR_LOT_RADIUS,
		"the purchased car appears outside the purchase radius"
	)
	_check(car != null, "a drivable car is available for the garage pass")
	var sign_label: Label3D = null
	for child in safehouse.get_children():
		if child is Label3D:
			sign_label = child
			break
	_check(
		sign_label != null and sign_label.text.contains("rest"),
		"the safehouse sign advertises rest"
	)
	_check(player.firearm != null, "the player carries the pistol economy")
	_check(player.firearm.reserve == FirearmController.STARTING_RESERVE, "the pistol starts with its reserve")


func _check_prompt_precedence() -> void:
	if player.in_vehicle:
		player.exit_vehicle()
	hud.set_prompt("{interact} — Mission prompt")
	_check(hud.prompt_label.text == "E — Mission prompt", "the base prompt renders normally")
	hud.set_prompt_override("{interact} — Service prompt")
	_check(
		hud.prompt_label.text == "E — Service prompt",
		"a service prompt overrides the base prompt"
	)
	hud.set_prompt_override("")
	_check(
		hud.prompt_label.text == "E — Mission prompt",
		"clearing the override restores the base prompt"
	)
	player.global_position = ammo_shop.global_position + Vector3(0.0, 0.2, 1.0)
	await _wait_frames(3)
	_check(ammo_shop.is_player_in_range(), "the player enters the ammo counter radius")
	_check(
		hud.prompt_label.text.contains("Buy 24 rounds"),
		"the ammo prompt takes over in range"
	)
	player.global_position = ammo_shop.global_position + Vector3(5.0, 0.2, 0.0)
	await _wait_frames(3)
	_check(not ammo_shop.is_player_in_range(), "leaving the counter clears its range")
	_check(
		not hud.prompt_label.text.contains("Buy 24 rounds"),
		"leaving the counter clears its prompt"
	)
	hud.set_prompt("")


func _check_ammo_shop() -> void:
	GameState.set_money(500)
	player.firearm.debug_set_ammo(12, 48)
	player.global_position = ammo_shop.global_position + Vector3(0.0, 0.2, 1.0)
	await _wait_frames(3)
	_check(ammo_shop.can_sell_ammo(), "a partly filled reserve can buy a pack")
	_check(ammo_shop.ammo_room() == 192, "the reserve reports 192 rounds of room")
	_check(hud.prompt_label.text.contains("$80"), "the ammo prompt names the price")

	purchase_count = 0
	_send_interact()
	await _wait_frames(2)
	_check(purchase_count == 1, "the ammo sale emits the purchased signal")
	_check(purchased_kind == ServicePoint.Kind.AMMO, "the sale reports the ammo service")
	_check(purchased_cost == ServicePoint.AMMO_PRICE, "the sale reports the pack price")
	_check(player.firearm.reserve == 72, "the sale adds 24 reserve rounds")
	_check(GameState.money == 420, "the sale removes exactly $80")
	_check(hud.ammo_label.text == "12 / 72", "the HUD shows the new reserve")
	_check(hud.toast_label.text == "Bought 24 rounds — $80", "the sale shows its toast")

	# A wallet below the pack price is refused before any state changes.
	GameState.set_money(79)
	_send_interact()
	await _wait_frames(2)
	_check(player.firearm.reserve == 72, "an unaffordable ammo sale leaves the reserve alone")
	_check(GameState.money == 79, "an unaffordable ammo sale costs nothing")
	_check(denial_count == 1, "the refused ammo sale emits the denial signal")
	_check(denied_reason.contains("Need $80"), "the refusal names the missing cash")
	_check(hud.toast_label.text.contains("Need $80"), "the refusal toast explains the cost")

	# Whole packs only: 12 free slots cannot take a 24-round pack.
	player.firearm.debug_set_ammo(12, ServicePoint.MAX_RESERVE - 12)
	GameState.set_money(500)
	await _wait_frames(2)
	_check(not ammo_shop.can_sell_ammo(), "a reserve without room for a full pack refuses the sale")
	_check(hud.prompt_label.text == "Ammo reserve nearly full", "a near-full reserve says so")
	_send_interact()
	await _wait_frames(2)
	_check(
		player.firearm.reserve == ServicePoint.MAX_RESERVE - 12,
		"a near-full reserve does not receive a partial pack"
	)
	_check(GameState.money == 500, "a near-full reserve does not charge for a partial pack")

	# Exactly one pack of room is still a valid sale and hits the cap.
	player.firearm.debug_set_ammo(
		12,
		ServicePoint.MAX_RESERVE - ServicePoint.AMMO_ROUNDS
	)
	await _wait_frames(2)
	_check(ammo_shop.can_sell_ammo(), "a reserve with exactly one pack of room can buy")
	_send_interact()
	await _wait_frames(2)
	_check(player.firearm.reserve == ServicePoint.MAX_RESERVE, "the last pack fills the reserve")
	_check(GameState.money == 420, "the last pack charges the normal price")

	await _wait_frames(2)
	_check(hud.prompt_label.text == "Ammo reserve full", "a full reserve reports full")
	_send_interact()
	await _wait_frames(2)
	_check(player.firearm.reserve == ServicePoint.MAX_RESERVE, "a full reserve cannot buy more")
	_check(GameState.money == 420, "a full reserve does not charge the player")


func _check_repair_math() -> void:
	if car == null:
		return
	car.condition = Vehicle.MAX_CONDITION
	_check(ServicePoint.repair_cost(car) == 0, "a clean car has no repair cost")
	car.condition = 99.0
	_check(
		ServicePoint.repair_cost(car) == ServicePoint.REPAIR_BASE,
		"light damage pays the $40 minimum"
	)
	car.condition = 50.0
	_check(ServicePoint.repair_cost(car) == 80, "half condition quotes $80")
	car.condition = 0.0
	_check(ServicePoint.repair_cost(car) == 150, "a wreck quotes the maximum scaled fee")
	_check(ServicePoint.repair_cost(null) == 0, "a missing car has no repair quote")
	car.repair_vehicle()


func _check_garage() -> void:
	if car == null:
		return
	if player.in_vehicle:
		player.exit_vehicle()
	car.repair_vehicle()
	player.global_position = garage.global_position + Vector3(0.0, 0.2, 1.0)
	await _wait_frames(3)
	_check(garage.is_player_in_range(), "the player enters the garage radius on foot")
	_check(
		hud.prompt_label.text == "Garage — drive a vehicle in",
		"the garage asks for a vehicle on foot"
	)
	var money_before := 500
	GameState.set_money(money_before)
	_send_interact()
	await _wait_frames(2)
	_check(GameState.money == money_before, "an on-foot garage visit costs nothing")
	_check(denied_reason.contains("Drive a vehicle"), "the garage refusal asks for a vehicle")

	# Park the car in the bay and enter it.
	car.global_position = garage.global_position + Vector3(0.0, 0.0, 1.0)
	car.rotation = Vector3.ZERO
	car.speed = 0.0
	player.enter_vehicle(car)
	await _wait_frames(3)
	_check(player.in_vehicle, "the player drives the car into the garage")
	_check(hud.prompt_label.text == "Vehicle in good condition", "a clean car needs no repair")
	_send_interact()
	await _wait_frames(2)
	_check(GameState.money == money_before, "a clean car is not charged")

	# A half-damaged car pays the scaled quote and leaves repaired.
	car.condition = 50.0
	GameState.set_money(500)
	await _wait_frames(2)
	_check(hud.prompt_label.text.contains("Repair (50%)"), "the garage prompt shows condition")
	_check(hud.prompt_label.text.contains("$80"), "the garage prompt shows the quote")
	purchase_count = 0
	_send_interact()
	await _wait_frames(2)
	_check(purchase_count == 1, "the repair emits the purchased signal")
	_check(purchased_kind == ServicePoint.Kind.GARAGE, "the repair reports the garage service")
	_check(purchased_cost == 80, "the repair reports the quoted price")
	_check(is_equal_approx(car.condition, Vehicle.MAX_CONDITION), "the garage restores full condition")
	_check(GameState.money == 420, "the garage removes exactly the quote")
	_check(hud.toast_label.text == "Vehicle repaired — $80", "the repair shows its toast")

	# A wallet below the quote changes nothing.
	car.condition = 50.0
	GameState.set_money(19)
	await _wait_frames(2)
	_send_interact()
	await _wait_frames(2)
	_check(is_equal_approx(car.condition, 50.0), "an unaffordable repair leaves the damage")
	_check(GameState.money == 19, "an unaffordable repair costs nothing")
	_check(denied_reason.contains("Need $80 for repairs"), "the repair refusal names the price")

	player.exit_vehicle()
	await _wait_frames(2)
	_check(not player.in_vehicle, "the player leaves the repaired car")
	car.repair_vehicle()


func _check_vehicle_condition() -> void:
	if car == null:
		return
	car.repair_vehicle()
	var damage := car.apply_crash_damage(20.0)
	_check(is_equal_approx(damage, 24.0), "impact damage scales at 1.2 per m/s")
	_check(is_equal_approx(car.condition, 76.0), "a 20 m/s crash removes 24 condition")
	_check(car.needs_repair(), "a crashed car needs the garage")
	_check(is_equal_approx(car.condition_ratio(), 0.76), "condition ratio reports the damage")

	var light := car.apply_crash_damage(1.0)
	_check(is_equal_approx(light, 4.0), "light contact is clamped to four damage")
	var heavy := car.apply_crash_damage(100.0)
	_check(is_equal_approx(heavy, 28.0), "heavy impacts are capped at 28 damage")
	car.condition = 0.0
	car.apply_crash_damage(30.0)
	_check(is_equal_approx(car.condition, 0.0), "condition never drops below zero")

	car.repair_vehicle()
	_check(is_equal_approx(car.condition, Vehicle.MAX_CONDITION), "repair restores full condition")
	_check(not car.needs_repair(), "a repaired car no longer needs service")
	_check(is_equal_approx(car.condition_ratio(), 1.0), "a repaired car reports full condition")


func _check_car_lot() -> void:
	if player.in_vehicle:
		player.exit_vehicle()
	player.restore_health()
	vehicle_garage.load_save_data({})
	GameState.set_money(1000)
	player.global_position = car_lot.global_position + Vector3(0.0, 0.2, 1.0)
	await _wait_frames(3)
	_check(car_lot.is_player_in_range(), "the player enters the car lot radius")
	_check(
		hud.prompt_label.text.contains("Buy used car") and hud.prompt_label.text.contains("$600"),
		"the lot prompt names the car and its price"
	)
	_check(not vehicle_garage.owned, "the used car starts unowned")
	_check(vehicle_garage.owned_car == null, "the unowned lot starts empty")

	# A wallet below the price changes nothing.
	GameState.set_money(599)
	purchase_count = 0
	denial_count = 0
	_send_interact()
	await _wait_frames(2)
	_check(not vehicle_garage.owned, "an unaffordable car purchase leaves ownership alone")
	_check(vehicle_garage.owned_car == null, "an unaffordable car purchase spawns no car")
	_check(GameState.money == 599, "an unaffordable car purchase costs nothing")
	_check(denial_count == 1, "the refused car purchase emits the denial signal")
	_check(denied_reason.contains("Need $600"), "the car refusal names the price")
	_check(hud.toast_label.text.contains("Need $600"), "the car refusal toast explains the cost")

	# A driver must step out before buying a second vehicle.
	GameState.set_money(1000)
	var parked := _find_car()
	var parked_position := parked.global_position
	var parked_rotation := parked.rotation
	parked.global_position = car_lot.global_position + Vector3(0.0, 0.0, 2.0)
	parked.rotation = Vector3.ZERO
	parked.speed = 0.0
	player.enter_vehicle(parked)
	await _wait_frames(3)
	_check(car_lot.is_player_in_range(), "the lot still detects a driver in range")
	_check(
		hud.prompt_label.text == "Used car lot — step out to buy",
		"the lot asks a driver to step out"
	)
	denial_count = 0
	_send_interact()
	await _wait_frames(2)
	_check(not vehicle_garage.owned, "a driver cannot buy the car")
	_check(denial_count == 1, "the driving refusal emits the denial signal")
	_check(denied_reason.contains("Step out"), "the driving refusal explains the step")
	player.exit_vehicle()
	await _wait_physics(2)
	# Move the car only after the player is clear, then let the physics server
	# apply the teleport before placing the player back in the lot. Otherwise a
	# stale car collision can carry the player to the garage with the car.
	parked.global_position = parked_position
	parked.rotation = parked_rotation
	await _wait_physics(3)
	player.global_position = car_lot.global_position + Vector3(0.0, 0.2, 1.0)
	await _wait_physics(2)
	await _wait_frames(3)

	# A successful purchase charges once, spawns the car, and refuses a repeat.
	purchase_count = 0
	_send_interact()
	await _wait_frames(2)
	_check(purchase_count == 1, "the car sale emits the purchased signal")
	_check(purchased_kind == ServicePoint.Kind.CAR_LOT, "the sale reports the car lot service")
	_check(purchased_cost == ServicePoint.VEHICLE_PRICE, "the sale reports the car price")
	_check(vehicle_garage.owned, "the purchase records ownership")
	_check(GameState.money == 400, "the car sale removes exactly $600")
	_check(hud.toast_label.text == "Bought used car — $600", "the car sale shows its toast")
	var owned := vehicle_garage.owned_car
	_check(owned != null and is_instance_valid(owned), "the purchase spawns the owned car")
	if owned != null:
		_check(owned.is_in_group("cars"), "the owned car is drivable and map-visible")
		_check(
			owned.global_position.distance_to(vehicle_garage.spawn_position) < 0.1,
			"the owned car appears in the lot"
		)
		_check(
			is_equal_approx(owned.condition, Vehicle.MAX_CONDITION),
			"the owned car starts at full condition"
		)
		_check(
			owned.body_color == VehicleGarage.DEFAULT_COLOR,
			"the owned car uses its lot paint"
		)
	await _wait_frames(2)
	_check(
		hud.prompt_label.text == "Owned car — Marrow 4-door",
		"the lot reports the owned car"
	)
	_send_interact()
	await _wait_frames(2)
	_check(GameState.money == 400, "a second car purchase costs nothing")
	_check(denied_reason.contains("already own"), "the repeat refusal says the car is owned")


func _check_vehicle_persistence() -> void:
	var owned := vehicle_garage.owned_car
	if owned == null:
		_fail("the persistence check needs a purchased car")
		return
	owned.condition = 42.5
	GameState.set_money(400)
	if player.in_vehicle:
		player.exit_vehicle()
	player.global_position = PlayerController.SPAWN_POSITION
	await _wait_frames(2)
	_check(SaveManager.save_game(1), "a save with an owned car writes slot 1")
	var saved: Dictionary = SaveManager._read_json_file(SaveManager.get_slot_path(1))
	var garage_data: Dictionary = saved.get("garage", {})
	_check(bool(garage_data.get("owned", false)), "the save records car ownership")
	_check(
		str(garage_data.get("vehicle_id", "")) == VehicleGarage.VEHICLE_ID,
		"the save records the vehicle id"
	)
	_check(
		is_equal_approx(float(garage_data.get("condition", 0.0)), 42.5),
		"the save records car condition"
	)
	var color_data: Array = garage_data.get("color", [])
	_check(color_data.size() == 3, "the save records the car paint")

	# Empty the live garage, as a fresh session would, then load the save.
	vehicle_garage.load_save_data({})
	GameState.set_money(0)
	_check(not vehicle_garage.owned, "an empty garage block clears ownership")
	_check(vehicle_garage.owned_car == null, "an empty garage block removes the car")
	_check(SaveManager.load_game(1), "the owned-car save loads")
	await _wait_frames(2)
	_check(vehicle_garage.owned, "loading restores ownership")
	owned = vehicle_garage.owned_car
	_check(owned != null and is_instance_valid(owned), "loading respawns the owned car")
	if owned != null:
		_check(is_equal_approx(owned.condition, 42.5), "loading restores car condition")
		_check(
			owned.global_position.distance_to(vehicle_garage.spawn_position) < 0.1,
			"loading returns the car to the lot"
		)
		_check(
			owned.body_color == VehicleGarage.DEFAULT_COLOR,
			"loading restores the car paint"
		)
	_check(GameState.money == 400, "loading restores cash after the car purchase")
	_check(not player.in_vehicle, "loading an owned-car save leaves the player on foot")

	# A repaired condition persists too.
	owned = vehicle_garage.owned_car
	owned.condition = 51.0
	owned.repair_vehicle()
	_check(SaveManager.save_game(1), "a save after repairing the owned car writes slot 1")
	vehicle_garage.load_save_data({})
	_check(SaveManager.load_game(1), "the repaired-car save loads")
	await _wait_frames(2)
	owned = vehicle_garage.owned_car
	_check(
		owned != null and is_equal_approx(owned.condition, Vehicle.MAX_CONDITION),
		"loading keeps a repaired car at full condition"
	)

	# Saving while driving restores the player on foot and returns the car to
	# the lot, matching the existing driving-save rule.
	owned = vehicle_garage.owned_car
	player.enter_vehicle(owned)
	owned.global_position = Vector3(20.0, 0.05, 20.0)
	owned.rotation = Vector3.ZERO
	owned.speed = 0.0
	await _wait_frames(2)
	_check(player.in_vehicle, "the player drives the owned car before the save")
	_check(SaveManager.save_game(1), "a save while driving the owned car writes slot 1")
	_check(SaveManager.load_game(1), "the owned driving save loads")
	await _wait_frames(3)
	_check(not player.in_vehicle, "loading an owned driving save restores on foot")
	_check(
		is_instance_valid(vehicle_garage.owned_car),
		"the owned car returns after a driving save"
	)
	if is_instance_valid(vehicle_garage.owned_car):
		_check(
			vehicle_garage.owned_car.global_position.distance_to(
				vehicle_garage.spawn_position
			) < 0.1,
			"the owned car is stored at the lot after loading"
		)
		_check(not vehicle_garage.owned_car.driver, "the stored car has no driver")
		_check(vehicle_garage.get_child_count() == 1, "loading spawns exactly one owned car")

	# A save from before E4-2 has no garage block; loading it must leave the
	# lot empty instead of keeping the car from the live session.
	var legacy: Dictionary = SaveManager._read_json_file(SaveManager.get_slot_path(1))
	legacy.erase("garage")
	_check(
		SaveManager._write_slot(1, legacy),
		"an older save without a garage block writes slot 1"
	)
	_check(SaveManager.load_game(1), "the older save loads")
	await _wait_frames(2)
	_check(not vehicle_garage.owned, "an older save leaves the car unowned")
	_check(vehicle_garage.owned_car == null, "an older save leaves the lot empty")


func _check_safehouse() -> void:
	if player.in_vehicle:
		player.exit_vehicle()
	player.restore_health()
	player.health = 33.0
	hud.set_health(player.health)
	var heat_before := 0.0
	if police != null:
		police.clear_heat()
		police.heat[police.current_district] = 55.0
		heat_before = police.total_heat()
	_check(heat_before > 0.0, "the safehouse check starts with heat")
	player.global_position = safehouse.global_position + Vector3(0.0, 0.2, 0.0)
	await _wait_physics(5)
	await _wait_frames(2)
	_check(is_equal_approx(player.health, PlayerController.MAX_HEALTH), "the safehouse restores health")
	_check(is_equal_approx(hud.health_bar.value, PlayerController.MAX_HEALTH), "the health bar follows the rest")
	if police != null:
		_check(police.total_heat() == 0.0, "the safehouse clears police heat")
	_check(
		hud.toast_label.text == "Safehouse — rested, heat cleared",
		"the rest summary covers health and heat"
	)

	# A second visit at full health still works and does not double-heal.
	player.global_position = safehouse.global_position + Vector3(6.0, 0.2, 0.0)
	await _wait_physics(3)
	player.global_position = safehouse.global_position + Vector3(0.0, 0.2, 0.0)
	await _wait_physics(5)
	_check(is_equal_approx(player.health, PlayerController.MAX_HEALTH), "a second rest stays at full health")


func _check_ammo_persistence() -> void:
	if player.in_vehicle:
		player.exit_vehicle()
	player.restore_health()
	player.global_position = PlayerController.SPAWN_POSITION
	GameState.set_money(640)
	player.firearm.debug_set_ammo(5, 144)
	await _wait_frames(2)
	_check(SaveManager.save_game(1), "a save with shop ammo writes slot 1")

	GameState.set_money(0)
	player.firearm.debug_set_ammo(12, 0)
	_check(SaveManager.load_game(1), "the ammo save loads")
	await _wait_frames(2)
	_check(player.firearm.magazine == 5, "loading restores the magazine")
	_check(player.firearm.reserve == 144, "loading restores the reserve")
	_check(GameState.money == 640, "loading restores cash alongside ammo")
	_check(hud.ammo_label.text == "5 / 144", "the HUD shows the loaded ammo")

	# Older v2 player blocks have no firearm object and must fall back safely.
	player.firearm.debug_set_ammo(3, 7)
	player.load_save_data({
		"position": [0.0, 0.2, 27.0],
		"rotation_y": 0.0,
		"health": 55.0,
	})
	await _wait_frames(2)
	_check(player.firearm.magazine == FirearmController.MAGAZINE_SIZE, "legacy saves restore the default magazine")
	_check(player.firearm.reserve == FirearmController.STARTING_RESERVE, "legacy saves restore the starting reserve")
	_check(is_equal_approx(player.health, 55.0), "legacy saves still restore health")
	_check(hud.ammo_label.text == "12 / 48", "the HUD follows the legacy ammo fallback")


func _find_car() -> Vehicle:
	for node in get_tree().get_nodes_in_group("cars"):
		var candidate := node as Vehicle
		if candidate != null:
			return candidate
	return null


func _send_interact() -> void:
	var event := InputEventAction.new()
	event.action = "interact"
	event.pressed = true
	get_viewport().push_input(event)


func _on_purchased(kind: int, cost: int) -> void:
	purchased_kind = kind
	purchased_cost = cost
	purchase_count += 1


func _on_denied(reason: String) -> void:
	denied_reason = reason
	denial_count += 1


func _cleanup() -> void:
	if player.in_vehicle:
		player.exit_vehicle()
	if vehicle_garage != null:
		vehicle_garage.load_save_data({})
	if car != null:
		car.repair_vehicle()
	player.restore_health()
	player.teleport_to(PlayerController.SPAWN_POSITION)
	GameState.set_money(GameState.STARTING_MONEY)
	if police != null:
		police.clear_heat()
	Sfx.stop_all()
	await get_tree().create_timer(0.2).timeout
	await _wait_physics(3)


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
		print("[ECONOMY] All checks passed.")
		get_tree().quit(0)
	else:
		push_error("[ECONOMY] %d check(s) failed." % failures)
		get_tree().quit(1)
