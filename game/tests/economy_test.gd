extends Node
## Economy acceptance probe for E4-1 through E4-5 and E5-4.
##
## Exercises the paused shop panel, ammo boxes and quantities, garage repair
## quotes and transactions, safehouse rest, vehicle condition, the used-car
## lot, owned-vehicle save persistence, courier runs, car theft, intimidation,
## prompt precedence, HUD feedback, and firearm-ammo save persistence. Run:
##   Godot --headless --path game res://tests/economy_test.tscn
## Exits non-zero on failure so CI can gate on it.

const CarScene := preload("res://scenes/vehicles/car.tscn")

var failures := 0
var check_count := 0
var scene: Node = null
var player: PlayerController = null
var hud: HUD = null
var ammo_shop: ServicePoint = null
var garage: ServicePoint = null
var service_driveway: ServiceDriveway = null
var car_lot: ServicePoint = null
var shop_menu: ShopMenu = null
var pause_menu: PauseMenu = null
var job_log: JobLog = null
var safehouse: Safehouse = null
var police: PoliceDirector = null
var vehicle_garage: VehicleGarage = null
var delivery_job: DeliveryJob = null
var theft_job: TheftJob = null
var intimidation_job: IntimidationJob = null
var contact_book: ContactBook = null
var car: Vehicle = null
var purchased_kind := -1
var purchased_cost := 0
var purchase_count := 0
var denied_reason := ""
var denial_count := 0
var delivered_payout := 0
var delivered_count := 0
var expired_count := 0
var stolen_payout := 0
var stolen_count := 0
var theft_expired_count := 0
var alarm_count := 0
var collected_payout := 0
var collected_count := 0
var intimidation_expired_count := 0
var intimidation_failed_count := 0
var intimidation_failed_reason := ""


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
	service_driveway = scene.get_node_or_null("ServiceDriveway") as ServiceDriveway
	car_lot = scene.get_node_or_null("CarLot") as ServicePoint
	shop_menu = scene.get_node_or_null("ShopMenu") as ShopMenu
	pause_menu = scene.get_node_or_null("PauseMenu") as PauseMenu
	job_log = scene.get_node_or_null("JobLog") as JobLog
	safehouse = scene.get_node_or_null("Safehouse") as Safehouse
	police = scene.get_node_or_null("Police") as PoliceDirector
	vehicle_garage = scene.get_node_or_null("VehicleGarage") as VehicleGarage
	delivery_job = scene.get_node_or_null("CourierBoard") as DeliveryJob
	theft_job = scene.get_node_or_null("ChopShop") as TheftJob
	intimidation_job = scene.get_node_or_null("ShakedownBoard") as IntimidationJob
	contact_book = scene.get_node_or_null("ContactBook") as ContactBook
	if (
		player == null
		or hud == null
		or ammo_shop == null
		or garage == null
		or service_driveway == null
		or car_lot == null
		or shop_menu == null
		or pause_menu == null
		or job_log == null
		or safehouse == null
		or vehicle_garage == null
		or delivery_job == null
		or theft_job == null
		or intimidation_job == null
		or contact_book == null
	):
		_fail("main scene did not expose player, HUD, services, safehouse, vehicles, courier board, chop shop, shakedown board, and contacts")
		_finish()
		return

	InputGlyphs.set_device(InputGlyphs.KEYBOARD)
	ammo_shop.purchased.connect(_on_purchased)
	garage.purchased.connect(_on_purchased)
	car_lot.purchased.connect(_on_purchased)
	ammo_shop.interaction_denied.connect(_on_denied)
	garage.interaction_denied.connect(_on_denied)
	car_lot.interaction_denied.connect(_on_denied)
	delivery_job.interaction_denied.connect(_on_denied)
	delivery_job.delivered.connect(_on_delivered)
	delivery_job.run_expired.connect(_on_run_expired)
	theft_job.interaction_denied.connect(_on_denied)
	theft_job.delivered.connect(_on_stolen)
	theft_job.run_expired.connect(_on_theft_expired)
	theft_job.alarm_triggered.connect(_on_alarm)
	intimidation_job.interaction_denied.connect(_on_denied)
	intimidation_job.collected.connect(_on_collected)
	intimidation_job.run_expired.connect(_on_intimidation_expired)
	intimidation_job.run_failed.connect(_on_intimidation_failed)
	car = _find_car()

	_check_setup()
	await _check_prompt_precedence()
	await _check_ammo_shop()
	_check_repair_math()
	await _check_garage()
	_check_vehicle_condition()
	await _check_world_crash_damage()
	await _check_car_lot()
	await _check_owned_presentation()
	await _check_vehicle_persistence()
	await _check_delivery_job()
	await _check_delivery_persistence()
	await _check_theft_job()
	await _check_theft_persistence()
	await _check_intimidation_job()
	await _check_intimidation_persistence()
	await _check_contact_persistence()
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
	_check(
		service_driveway.is_in_group("service_driveways"),
		"the plaza has a marked service driveway"
	)
	_check(
		service_driveway.global_position.distance_to(garage.global_position) < 20.0,
		"the service driveway leads to the garage"
	)
	_check(
		ServiceDriveway.RISE >= SidewalkGraph.SIDEWALK_Y,
		"the driveway covers the raised sidewalk curb"
	)
	_check(car_lot.is_in_group("service_points"), "the car lot joins the service group")
	_check(shop_menu.is_in_group("shop_menu"), "the shop panel joins its input group")
	_check(not shop_menu.is_open(), "the shop panel starts closed")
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
	_check(delivery_job.is_in_group("delivery_job"), "the courier board registers for saving")
	_check(DeliveryJob.PAYOUT == 200, "a courier run pays $200")
	_check(is_equal_approx(DeliveryJob.TIME_LIMIT, 180.0), "a courier run allows three minutes")
	_check(DeliveryJob.BOARD_RADIUS == 3.0, "the courier board uses a walk-up radius")
	_check(DeliveryJob.DROP_RADIUS == 3.0, "the courier drop uses a walk-up radius")
	_check(DeliveryJob.DESTINATIONS.size() >= 5, "the courier board offers varied drop points")
	_check(delivery_job.destination_position() == Vector3.ZERO, "an idle board has no drop position")
	_check(delivery_job.get_active_marker().is_empty(), "an idle board exposes no map marker")
	var city := get_tree().get_first_node_in_group("city") as CityGenerator
	_check(city != null, "the city is available to validate courier drops")
	var clear_drops := true
	var distant_drops := true
	for destination in DeliveryJob.DESTINATIONS:
		var point: Vector3 = (destination as Dictionary)["position"]
		if city != null and city.is_inside_building(point):
			clear_drops = false
		if point.distance_to(delivery_job.global_position) < DeliveryJob.DROP_RADIUS * 4.0:
			distant_drops = false
	_check(clear_drops, "every courier drop sits outside a building")
	_check(distant_drops, "every courier drop is a real trip from the board")
	_check(theft_job.is_in_group("theft_job"), "the chop shop registers for saving")
	_check(TheftJob.PAYOUT == 350, "a theft job pays $350")
	_check(is_equal_approx(TheftJob.TIME_LIMIT, 240.0), "a theft job allows four minutes")
	_check(TheftJob.BOARD_RADIUS == 3.0, "the chop shop uses a walk-up radius")
	_check(TheftJob.DROP_RADIUS == 7.0, "the lock-up accepts a car-sized turn-in zone")
	_check(is_equal_approx(TheftJob.ALARM_HEAT, 25.0), "a car alarm reports 25 heat")
	_check(TheftJob.TARGET_NAME == "Vulture GT", "the theft target has a display name")
	_check(TheftJob.TARGET_SPAWNS.size() >= 5, "the chop shop varies target spawns")
	_check(theft_job.target_car == null, "an idle chop shop has no target car")
	_check(theft_job.target_position() == Vector3.ZERO, "an idle chop shop exposes no target position")
	_check(theft_job.get_active_marker().is_empty(), "an idle chop shop exposes no map marker")
	_check(city != null and not city.is_inside_building(theft_job.global_position), "the lock-up sits outside a building")
	var clear_targets := true
	var distant_targets := true
	for spawn in TheftJob.TARGET_SPAWNS:
		var point: Vector3 = (spawn as Dictionary)["position"]
		if city != null and city.is_inside_building(point):
			clear_targets = false
		if point.distance_to(theft_job.global_position) < TheftJob.DROP_RADIUS * 2.0:
			distant_targets = false
	_check(clear_targets, "every theft target sits on a clear road")
	_check(distant_targets, "every theft target is a real trip from the lock-up")
	_check(intimidation_job.is_in_group("intimidation_job"), "the shakedown board registers for saving")
	_check(IntimidationJob.PAYOUT == 300, "a shakedown pays $300")
	_check(is_equal_approx(IntimidationJob.TIME_LIMIT, 150.0), "a shakedown allows two and a half minutes")
	_check(IntimidationJob.BOARD_RADIUS == 3.0, "the shakedown board uses a walk-up radius")
	_check(IntimidationJob.PRESSURE_RADIUS == 5.0, "a debtor must be held at close range")
	_check(is_equal_approx(IntimidationJob.PRESSURE_TIME, 3.0), "a shakedown needs three seconds of pressure")
	_check(is_equal_approx(IntimidationJob.HEAT, 20.0), "a completed shakedown reports 20 heat")
	_check(IntimidationJob.VICTIM_NAME == "Debtor", "the shakedown target has a display name")
	_check(IntimidationJob.VICTIM_SPOTS.size() >= 5, "the board varies debtor spots")
	_check(intimidation_job.target == null, "an idle shakedown board has no debtor")
	_check(intimidation_job.target_position() == Vector3.ZERO, "an idle shakedown exposes no target position")
	_check(intimidation_job.get_active_marker().is_empty(), "an idle shakedown exposes no map marker")
	_check(
		city != null and not city.is_inside_building(intimidation_job.global_position),
		"the shakedown board sits outside a building"
	)
	var clear_victims := true
	var distant_victims := true
	var on_sidewalk := true
	for spot in IntimidationJob.VICTIM_SPOTS:
		var point: Vector3 = (spot as Dictionary)["position"]
		if city != null and city.is_inside_building(point):
			clear_victims = false
		if point.distance_to(intimidation_job.global_position) < 30.0:
			distant_victims = false
		if city != null and city.sidewalk_graph != null:
			var surface := city.sidewalk_graph.sidewalk_height(point)
			if not is_equal_approx(surface, SidewalkGraph.SIDEWALK_Y):
				on_sidewalk = false
	_check(clear_victims, "every debtor spot sits outside a building")
	_check(distant_victims, "every debtor spot is a real trip from the board")
	_check(on_sidewalk, "every debtor spot sits on a raised sidewalk slab")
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
	hud.set_objective("Mission objective")
	hud.set_objective_override("Courier run")
	_check(
		hud.objective_label.text == "Courier run",
		"a side-job objective overrides the mission objective"
	)
	hud.set_objective_override("")
	_check(
		hud.objective_label.text == "Mission objective",
		"clearing the objective override restores the mission objective"
	)
	hud.set_prompt_override("Courier prompt", delivery_job)
	hud.set_prompt_override("Theft prompt", theft_job)
	_check(
		hud.prompt_label.text == "Theft prompt",
		"the newest job prompt wins"
	)
	hud.set_prompt_override("", theft_job)
	_check(
		hud.prompt_label.text == "Courier prompt",
		"clearing one job prompt restores the other"
	)
	hud.set_prompt_override("", delivery_job)
	_check(
		hud.prompt_label.text == "E — Mission prompt",
		"clearing both job prompts restores the base prompt"
	)
	hud.set_objective_override("Courier run", delivery_job)
	hud.set_objective_override("Theft run", theft_job)
	hud.set_objective_override("Shakedown run", intimidation_job)
	_check(
		hud.objective_label.text == "Shakedown run",
		"the newest job objective wins"
	)
	hud.set_objective_override("", intimidation_job)
	_check(
		hud.objective_label.text == "Theft run",
		"clearing the shakedown objective restores the theft objective"
	)
	hud.set_objective_override("", theft_job)
	_check(
		hud.objective_label.text == "Courier run",
		"clearing one job objective restores the other"
	)
	hud.set_objective_override("", delivery_job)
	_check(
		hud.objective_label.text == "Mission objective",
		"clearing all job objectives restores the mission objective"
	)
	hud.set_prompt_override("Courier prompt", delivery_job)
	hud.set_prompt_override("Theft prompt", theft_job)
	hud.set_prompt_override("Shakedown prompt", intimidation_job)
	_check(
		hud.prompt_label.text == "Shakedown prompt",
		"the newest shakedown prompt wins"
	)
	hud.set_prompt_override("", intimidation_job)
	_check(
		hud.prompt_label.text == "Theft prompt",
		"clearing the shakedown prompt restores the theft prompt"
	)
	hud.set_prompt_override("", theft_job)
	hud.set_prompt_override("", delivery_job)
	hud.set_objective("")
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

	var rows := ammo_shop.offers()
	_check(rows.size() == 1, "the ammo counter offers one row")
	_check(rows[0]["id"] == "ammo", "the row is the 24-round box")
	_check(rows[0]["max_count"] == 6, "the box count is capped by cash and reserve room")
	_check(ammo_shop.has_purchasable_offer(), "a stocked counter has something to sell")
	_check(ammo_shop.refusal_reason().is_empty(), "a stocked counter has no refusal")

	purchase_count = 0
	_send_interact()
	await _wait_frames(2)
	_check(shop_menu.is_open(), "the ammo counter opens the shop panel")
	_check(shop_menu.offer_button("ammo") != null, "the panel lists the ammo box")
	_check(shop_menu.offer_button("ammo").text.contains("$80"), "the panel names the box price")
	_check(not shop_menu.offer_button("ammo").disabled, "an affordable box is enabled")
	_check(purchase_count == 0, "opening the panel does not charge the player")

	# The shop owns the paused UI: neither the pause menu nor the contract
	# desk may stack on top of it, and the shop may not stack on them.
	pause_menu.toggle()
	_check(not pause_menu.is_open(), "the pause menu does not open over the shop")
	_check(shop_menu.is_open() and get_tree().paused, "the shop keeps the paused input")
	job_log.open()
	_check(not job_log.is_open(), "the contract desk does not open over the shop")

	_check(shop_menu.max_quantity() == 6, "the panel caps boxes to cash and reserve room")
	shop_menu.set_quantity(3)
	_check(shop_menu.quantity() == 3, "the panel takes a box count")
	_check(shop_menu.offer_button("ammo").text.contains("×3"), "the row shows the chosen count")
	_check(shop_menu.offer_button("ammo").text.contains("$240"), "the row quotes the total")
	shop_menu.set_quantity(1)

	_check(not shop_menu.activate_offer("bogus"), "an unknown row is refused")
	_check(purchase_count == 0, "an unknown row costs nothing")
	_check(
		get_viewport().gui_get_focus_owner() == shop_menu.offer_button("ammo"),
		"the first enabled row takes focus"
	)
	_send_action("interact")
	await _wait_frames(2)
	_check(purchase_count == 1, "the ammo sale emits the purchased signal")
	_check(purchased_kind == ServicePoint.Kind.AMMO, "the sale reports the ammo service")
	_check(purchased_cost == ServicePoint.AMMO_PRICE, "the sale reports the pack price")
	_check(player.firearm.reserve == 72, "the sale adds 24 reserve rounds")
	_check(GameState.money == 420, "the sale removes exactly $80")
	_check(hud.ammo_label.text == "12 / 72", "the HUD shows the new reserve")
	_check(hud.toast_label.text == "Bought 24 rounds — $80", "the sale shows its toast")
	_check(shop_menu.is_open(), "the panel stays open while more boxes fit")
	_send_action("release_mouse")
	await _wait_frames(1)
	_check(not shop_menu.is_open(), "leaving the counter closes the panel")
	_check(not get_tree().paused, "closing the shop resumes the world")
	_check(not pause_menu.is_open(), "closing the shop does not open the pause menu")

	# The reverse direction: a paused menu owns input, so a service cannot
	# raise its panel underneath it.
	pause_menu.open()
	await _wait_frames(1)
	_check(pause_menu.is_open(), "the pause menu opens normally")
	shop_menu.open(ammo_shop)
	_check(not shop_menu.is_open(), "the shop does not open over the pause menu")
	pause_menu.close()
	await _wait_frames(1)
	_check(not pause_menu.is_open(), "the pause menu closes")

	# A wallet below the pack price is refused before any state changes.
	GameState.set_money(79)
	_send_interact()
	await _wait_frames(2)
	_check(player.firearm.reserve == 72, "an unaffordable ammo sale leaves the reserve alone")
	_check(GameState.money == 79, "an unaffordable ammo sale costs nothing")
	_check(denial_count == 1, "the refused ammo sale emits the denial signal")
	_check(denied_reason.contains("Need $80"), "the refusal names the missing cash")
	_check(hud.toast_label.text.contains("Need $80"), "the refusal toast explains the cost")
	_check(not shop_menu.is_open(), "an unaffordable visit stays out of the panel")
	_check(
		ammo_shop.refusal_reason().contains("Need $80"),
		"the ammo service reports the missing cash"
	)

	# Whole packs only: 12 free slots cannot take a 24-round pack.
	player.firearm.debug_set_ammo(12, ServicePoint.MAX_RESERVE - 12)
	GameState.set_money(500)
	await _wait_frames(2)
	_check(not ammo_shop.can_sell_ammo(), "a reserve without room for a full pack refuses the sale")
	_check(hud.prompt_label.text == "Ammo reserve nearly full", "a near-full reserve says so")
	_check(
		ammo_shop.refusal_reason() == "Ammo reserve nearly full",
		"the near-full counter explains the pack rule"
	)
	_send_interact()
	await _wait_frames(2)
	_check(
		player.firearm.reserve == ServicePoint.MAX_RESERVE - 12,
		"a near-full reserve does not receive a partial pack"
	)
	_check(GameState.money == 500, "a near-full reserve does not charge for a partial pack")
	_check(not shop_menu.is_open(), "a near-full reserve does not open the panel")

	# Exactly one pack of room is still a valid sale and hits the cap.
	player.firearm.debug_set_ammo(
		12,
		ServicePoint.MAX_RESERVE - ServicePoint.AMMO_ROUNDS
	)
	await _wait_frames(2)
	_check(ammo_shop.can_sell_ammo(), "a reserve with exactly one pack of room can buy")
	_check(ammo_shop.offers()[0]["max_count"] == 1, "one free pack caps the box count at one")
	_send_interact()
	await _wait_frames(2)
	_check(shop_menu.is_open(), "the last pack opens the panel")
	_check(shop_menu.max_quantity() == 1, "the panel shows the single-box cap")
	shop_menu.set_quantity(4)
	_check(shop_menu.quantity() == 1, "the panel clamps the box count to the cap")
	_check(shop_menu.activate_offer("ammo"), "the panel commits the last pack")
	await _wait_frames(2)
	_check(player.firearm.reserve == ServicePoint.MAX_RESERVE, "the last pack fills the reserve")
	_check(GameState.money == 420, "the last pack charges the normal price")
	_check(not shop_menu.is_open(), "a filled reserve closes the panel")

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

	# Drive in from the west road over the marked service driveway. The old
	# version teleported the car into the bay, which hid the fact that the
	# plaza curb had no vehicle entrance.
	await _drive_into_garage()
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
	_check(garage.offers()[0]["id"] == "repair", "a damaged car offers a repair row")
	_check(garage.offers()[0]["price"] == 80, "the repair row quotes the same price")
	purchase_count = 0
	_send_interact()
	await _wait_frames(2)
	_check(shop_menu.is_open(), "the repair bay opens the shop panel")
	_check(shop_menu.offer_button("repair") != null, "the panel lists the repair")
	_check(
		shop_menu.offer_button("repair").text.contains("Condition 50%")
		and shop_menu.offer_button("repair").text.contains("$80"),
		"the repair row shows condition and price"
	)
	_check(purchase_count == 0, "opening the bay does not charge the player")
	_check(shop_menu.activate_offer("repair"), "the panel commits the repair")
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


## Real approach path: start on the west road, drive east over the service
## driveway, and stop as soon as the garage prompt is in range. Ambient traffic
## is collision-muted for the run so a passing car cannot make this flaky, then
## its layers are restored.
func _drive_into_garage(target: Car = null) -> void:
	var subject: Car = target if target != null else car
	if subject == null or garage == null or player == null:
		return
	if player.in_vehicle:
		player.exit_vehicle()
	var muted: Array[Dictionary] = []
	for node in get_tree().get_nodes_in_group("traffic"):
		var other := node as Vehicle
		if other == null or other == subject:
			continue
		muted.append({"vehicle": other, "layer": other.collision_layer})
		other.collision_layer = 0

	subject.global_position = Vector3(-27.0, 0.2, 45.0)
	subject.rotation.y = -PI * 0.5
	subject.speed = 0.0
	subject.velocity = Vector3.ZERO
	subject.repair_vehicle()
	player.global_position = subject.global_position + Vector3.UP * 0.9
	player.enter_vehicle(subject)
	Input.action_press("accelerate")
	var reached := false
	for _frame in 180:
		await get_tree().physics_frame
		if garage.is_player_in_range():
			reached = true
			break
	Input.action_release("accelerate")
	# The car is stopped at the pump, not merely reported stopped: the
	# drivetrain keeps its own speed and would roll on through the checks.
	subject.halt()
	await _wait_physics(8)

	if subject == car:
		_check(reached, "the car drives from the west road into the garage radius")
		_check(
			subject.global_position.x > -18.0,
			"the car crosses the plaza curb through the service driveway"
		)
		_check(
			subject.global_position.y > SidewalkGraph.SIDEWALK_Y - 0.03,
			"the car ends on the raised plaza surface"
		)
		_check(
			is_equal_approx(subject.condition, Vehicle.MAX_CONDITION),
			"the marked driveway does not count as a crash"
		)
	for entry in muted:
		var other := entry["vehicle"] as Vehicle
		if is_instance_valid(other):
			other.collision_layer = int(entry["layer"])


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


## Static geometry used to be ignored by the crash check, so only car-to-car
## hits removed condition. Drive a fresh car into a wall in an isolated physics
## pocket and prove the same damage path now applies to buildings and curbs.
func _check_world_crash_damage() -> void:
	var world := Node3D.new()
	world.name = "WorldCrashFixture"
	world.position = Vector3(500.0, 0.0, 500.0)
	add_child(world)
	_add_test_static_box(world, Vector3(0.0, -0.1, 0.0), Vector3(60.0, 0.2, 30.0))
	_add_test_static_box(world, Vector3(6.0, 1.5, 0.0), Vector3(0.4, 3.0, 30.0))
	var test_car := CarScene.instantiate() as Car
	if test_car == null:
		world.queue_free()
		return
	world.add_child(test_car)
	test_car.position = Vector3(-2.0, 0.2, 0.0)
	test_car.rotation.y = -PI * 0.5
	test_car.condition = Vehicle.MAX_CONDITION
	test_car.crashes = 0
	test_car.set_driver(true)
	Input.action_press("accelerate")
	# The grounded drivetrain needs a longer run-up than the old arcade
	# acceleration: the car must reach the wall above the 5 m/s crash gate.
	await _wait_physics(150)
	Input.action_release("accelerate")
	test_car.speed = 0.0
	test_car.velocity = Vector3.ZERO
	await _wait_physics(4)
	_check(test_car.condition < Vehicle.MAX_CONDITION, "a wall impact removes vehicle condition")
	_check(test_car.crashes >= 1, "a wall impact counts as a crash")
	test_car.set_driver(false)
	test_car.queue_free()
	world.queue_free()
	await _wait_physics(2)


func _add_test_static_box(parent: Node3D, position: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = position
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	parent.add_child(body)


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
	_check(car_lot.offers()[0]["id"] == "buy", "an unowned lot offers the car")
	_check(car_lot.offers()[0]["price"] == 600, "the lot row quotes the car price")
	purchase_count = 0
	_send_interact()
	await _wait_frames(2)
	_check(shop_menu.is_open(), "the used-car lot opens the shop panel")
	_check(shop_menu.offer_button("buy") != null, "the panel lists the car")
	_check(
		shop_menu.offer_button("buy").text.contains("MARROW 4-DOOR")
		and shop_menu.offer_button("buy").text.contains("$600"),
		"the car row names the sedan and its price"
	)
	_check(purchase_count == 0, "opening the lot does not charge the player")
	_check(shop_menu.activate_offer("buy"), "the panel commits the car purchase")
	await _wait_frames(2)
	_check(not shop_menu.is_open(), "buying the car closes the panel")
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
		_check(owned.is_in_group("owned_car"), "the owned car has its own map group")
		_check(owned.plate_text == VehicleGarage.PLATE, "the owned car carries its registration")
		_check(
			owned.find_child("PlateFront", true, false) != null
			and owned.find_child("PlateRear", true, false) != null,
			"the owned car has front and rear plate nodes"
		)
		var plate_label := owned.find_child("PlateText", true, false) as Label3D
		_check(
			plate_label != null and plate_label.text == VehicleGarage.PLATE,
			"the plate label shows the registration"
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
	_check(not shop_menu.is_open(), "an owned lot stays out of the panel")
	_check(
		car_lot.offers()[0]["reason"].contains("already own"),
		"the owned lot reports its refusal reason"
	)


## The owned car is a persistent object, not just a purchase flag: it carries a
## registration plate, its paint is named, and the garage paint bay cycles it.
func _check_owned_presentation() -> void:
	var owned := vehicle_garage.owned_car
	if owned == null:
		_fail("the presentation check needs a purchased car")
		return
	_check(vehicle_garage.paint_name() == "Copper", "the lot car starts in Copper")
	if player.in_vehicle:
		player.exit_vehicle()
	# The owned car starts in its lot stall, so move the paint-bay trigger to
	# it for this check instead of teleporting a live body through the plaza
	# collision. The spatial garage entry is covered by _check_garage().
	var garage_home := garage.global_position
	garage.global_position = owned.global_position
	player.global_position = owned.global_position + Vector3.UP
	player.enter_vehicle(owned)
	GameState.set_money(500)
	await _wait_physics(4)
	await _wait_frames(3)
	_check(garage.is_player_in_range(), "the owned car reaches the paint bay")
	_check(
		hud.prompt_label.text.contains("Repaint (Copper)") and hud.prompt_label.text.contains("$80"),
		"a clean owned car offers a named repaint"
	)
	_check(garage.offers()[0]["id"] == "repaint", "a clean owned car offers the paint bay")
	_check(garage.offers()[0]["price"] == 80, "the paint row quotes its price")
	purchase_count = 0
	_send_interact()
	await _wait_frames(2)
	_check(shop_menu.is_open(), "the paint bay opens the shop panel")
	_check(shop_menu.offer_button("repaint") != null, "the panel lists the repaint")
	_check(
		shop_menu.offer_button("repaint").text.contains("Current paint Copper"),
		"the paint row names the current colour"
	)
	_check(purchase_count == 0, "opening the paint bay does not charge the player")
	_check(shop_menu.activate_offer("repaint"), "the panel commits the repaint")
	await _wait_frames(2)
	_check(purchase_count == 1, "the repaint emits the purchased signal")
	_check(purchased_kind == ServicePoint.Kind.GARAGE, "the repaint reports the garage service")
	_check(purchased_cost == ServicePoint.REPAINT_PRICE, "the repaint reports its price")
	_check(GameState.money == 420, "the repaint removes exactly $80")
	_check(vehicle_garage.paint_name() == "Graphite", "the paint bay advances the palette")
	_check(
		owned.body_color == VehicleGarage.PAINT_COLORS[1],
		"the repaint reaches the live car"
	)
	_check(hud.toast_label.text == "Repainted graphite — $80", "the repaint shows its toast")
	_check(shop_menu.is_open(), "the paint bay stays open for another colour")
	shop_menu.close()
	await _wait_frames(1)
	garage.global_position = garage_home
	player.exit_vehicle()
	await _wait_physics(3)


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
	_check(int(garage_data.get("paint_index", -1)) == 1, "the save records the paint choice")
	_check(
		str(garage_data.get("plate", "")) == VehicleGarage.PLATE,
		"the save records the registration"
	)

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
			owned.body_color == VehicleGarage.PAINT_COLORS[1],
			"loading restores the car paint"
		)
		_check(vehicle_garage.paint_name() == "Graphite", "loading restores the paint name")
		_check(owned.plate_text == VehicleGarage.PLATE, "loading restores the plate")
		_check(owned.is_in_group("owned_car"), "loading restores the owned-car map group")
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


func _check_delivery_job() -> void:
	if player.in_vehicle:
		player.exit_vehicle()
	player.restore_health()
	delivery_job.load_save_data({})
	GameState.set_money(500)
	denial_count = 0
	player.global_position = delivery_job.global_position + Vector3(0.0, 0.2, 1.0)
	await _wait_frames(3)
	_check(delivery_job.is_board_in_range(), "the player enters the courier board radius")
	_check(
		hud.prompt_label.text.contains("Start courier run")
		and hud.prompt_label.text.contains("$200"),
		"the board prompt names the run and its payout"
	)
	_check(not delivery_job.active, "a new session starts with no courier run")

	_send_interact()
	await _wait_frames(3)
	_check(delivery_job.active, "the board starts a courier run")
	_check(delivery_job.completed_runs == 0, "starting a run does not count as a delivery")
	_check(
		delivery_job.time_left > DeliveryJob.TIME_LIMIT - 5.0,
		"a new courier run starts with nearly the full timer"
	)
	_check(
		delivery_job.destination_index >= 0
		and delivery_job.destination_index < DeliveryJob.DESTINATIONS.size(),
		"the run picks a valid drop"
	)
	var first_destination := delivery_job.destination_position()
	_check(
		first_destination != Vector3.ZERO,
		"the active run exposes its drop position"
	)
	var marker := delivery_job.get_active_marker()
	_check(not marker.is_empty(), "the active run exposes a map marker")
	if not marker.is_empty():
		_check(
			(marker["position"] as Vector3).distance_to(first_destination) < 0.01,
			"the courier map marker matches the drop"
		)
		_check(
			(marker["color"] as Color).is_equal_approx(DeliveryJob.DROP_COLOR),
			"the courier map marker uses its own colour"
		)
	var drop_marker := delivery_job.get_node_or_null("DropMarker") as Node3D
	_check(drop_marker != null and drop_marker.visible, "the world drop marker appears")
	if drop_marker != null:
		_check(
			drop_marker.global_position.distance_to(first_destination) < 0.1,
			"the world drop marker sits on the drop"
		)
	_check(
		hud.objective_label.text.contains("Courier run — $200"),
		"the objective names the courier payout"
	)
	_check(
		hud.objective_label.text.contains(delivery_job.destination_name()),
		"the objective names the drop"
	)
	_check(
		hud.objective_label.text.contains(" s left"),
		"the objective shows the run timer"
	)
	_check(
		hud.prompt_label.text == "Courier run — deliver the parcel first",
		"the board warns that the parcel is still held"
	)

	# A second interact at the board neither rerolls the drop nor starts a new run.
	var first_index := delivery_job.destination_index
	denial_count = 0
	_send_interact()
	await _wait_frames(2)
	_check(delivery_job.active, "a repeat board interact keeps the run active")
	_check(
		delivery_job.destination_index == first_index,
		"a repeat board interact does not reroll the drop"
	)
	_check(denial_count == 1, "a repeat board interact emits the denial signal")
	_check(
		denied_reason.contains("Deliver the parcel"),
		"the repeat refusal says the parcel must be delivered"
	)
	_check(GameState.money == 500, "a repeat board interact costs nothing")

	# Interacting away from the drop does nothing.
	player.global_position = first_destination + Vector3(0.0, 0.2, 10.0)
	await _wait_frames(2)
	_check(not delivery_job.is_drop_in_range(), "an off-drop interact is out of range")
	var money_before := GameState.money
	_send_interact()
	await _wait_frames(2)
	_check(delivery_job.active, "an off-drop interact leaves the run active")
	_check(GameState.money == money_before, "an off-drop interact does not pay")

	# Delivering at the marker pays exactly once and closes the run.
	player.global_position = first_destination + Vector3(0.0, 0.2, 0.0)
	await _wait_frames(3)
	_check(delivery_job.is_drop_in_range(), "the player enters the drop radius")
	_check(
		hud.prompt_label.text.contains("Deliver parcel")
		and hud.prompt_label.text.contains("$200"),
		"the drop prompt names the delivery and payout"
	)
	delivered_count = 0
	delivered_payout = 0
	_send_interact()
	await _wait_frames(2)
	_check(not delivery_job.active, "delivering closes the courier run")
	_check(delivered_count == 1, "the delivery emits the delivered signal")
	_check(delivered_payout == DeliveryJob.PAYOUT, "the delivery reports its payout")
	_check(GameState.money == 700, "the courier run pays exactly $200")
	_check(delivery_job.completed_runs == 1, "the board records the completed run")
	_check(delivery_job.get_active_marker().is_empty(), "a finished run clears its map marker")
	_check(drop_marker != null and not drop_marker.visible, "a finished run hides the world marker")
	_check(
		not hud.objective_label.text.contains("Courier run"),
		"a finished run clears the objective override"
	)
	_check(
		hud.toast_label.text.contains("+$200"),
		"the delivery shows its payout toast"
	)
	_send_interact()
	await _wait_frames(2)
	_check(GameState.money == 700, "a repeat drop interact pays nothing")

	# The board immediately offers another run, with a different drop.
	player.global_position = delivery_job.global_position + Vector3(0.0, 0.2, 1.0)
	await _wait_frames(3)
	_check(
		hud.prompt_label.text.contains("Start courier run"),
		"the board offers another run after delivery"
	)
	_send_interact()
	await _wait_frames(3)
	_check(delivery_job.active, "a second courier run starts")
	_check(delivery_job.completed_runs == 1, "a second run keeps the completion count")
	var second_destination := delivery_job.destination_position()
	_check(
		second_destination.distance_to(first_destination) > 1.0,
		"back-to-back runs choose different drops"
	)
	player.global_position = second_destination + Vector3(0.0, 0.2, 0.0)
	await _wait_frames(3)
	_send_interact()
	await _wait_frames(2)
	_check(delivered_count == 2, "the second delivery emits again")
	_check(GameState.money == 900, "the second run pays another $200")
	_check(delivery_job.completed_runs == 2, "the second completion is recorded")

	# An expired run drops the parcel without paying or counting a delivery.
	player.global_position = delivery_job.global_position + Vector3(0.0, 0.2, 1.0)
	await _wait_frames(3)
	_send_interact()
	await _wait_frames(3)
	_check(delivery_job.active, "a third run starts for the timer check")
	delivery_job.time_left = 0.01
	await _wait_frames(4)
	_check(not delivery_job.active, "the courier timer expires the run")
	_check(expired_count == 1, "an expired run emits the expiry signal")
	_check(delivery_job.expired_runs == 1, "the board records the expired run")
	_check(delivery_job.completed_runs == 2, "an expired run does not count as a delivery")
	_check(GameState.money == 900, "an expired run pays nothing")
	_check(
		hud.toast_label.text.contains("expired"),
		"the expiry toast explains the lost run"
	)
	_check(
		not hud.objective_label.text.contains("Courier run"),
		"an expired run clears the objective override"
	)

	# A knockout drops the parcel without pay or a completed-run count.
	player.global_position = delivery_job.global_position + Vector3(0.0, 0.2, 1.0)
	await _wait_frames(3)
	_send_interact()
	await _wait_frames(3)
	_check(delivery_job.active, "a fourth run starts for the knockout check")
	var knockout_completed := delivery_job.completed_runs
	var knockout_money := GameState.money
	delivery_job._on_player_died()
	await _wait_frames(2)
	_check(not delivery_job.active, "a knockout drops the courier run")
	_check(
		delivery_job.completed_runs == knockout_completed,
		"a knockout does not count as a delivery"
	)
	_check(GameState.money == knockout_money, "a knockout pays nothing")
	_check(delivery_job.get_active_marker().is_empty(), "a knockout clears the map marker")
	_check(
		not hud.objective_label.text.contains("Courier run"),
		"a knockout clears the objective override"
	)
	_check(
		hud.toast_label.text.contains("knocked out"),
		"the knockout toast explains the lost parcel"
	)


func _check_delivery_persistence() -> void:
	if player.in_vehicle:
		player.exit_vehicle()
	player.global_position = delivery_job.global_position + Vector3(0.0, 0.2, 1.0)
	await _wait_frames(3)
	_send_interact()
	await _wait_frames(3)
	_check(delivery_job.active, "a run starts for the save check")
	var saved_index := delivery_job.destination_index
	var saved_destination := delivery_job.destination_position()
	var saved_completed := delivery_job.completed_runs
	var saved_expired := delivery_job.expired_runs
	var saved_money := GameState.money
	delivery_job.time_left = 123.5
	_check(SaveManager.save_game(1), "a save during a courier run writes slot 1")
	var saved: Dictionary = SaveManager._read_json_file(SaveManager.get_slot_path(1))
	var delivery_data: Dictionary = saved.get("delivery", {})
	_check(bool(delivery_data.get("active", false)), "the save records the active courier run")
	_check(
		int(delivery_data.get("destination", -1)) == saved_index,
		"the save records the courier drop"
	)
	_check(
		is_equal_approx(float(delivery_data.get("time_left", 0.0)), 123.5),
		"the save records the courier timer"
	)
	_check(
		int(delivery_data.get("completed", 0)) == saved_completed,
		"the save records completed courier runs"
	)
	_check(
		int(delivery_data.get("expired", 0)) == saved_expired,
		"the save records expired courier runs"
	)

	# A fresh session has an idle board, then the save restores the live run.
	delivery_job.load_save_data({})
	_check(not delivery_job.active, "an empty delivery block clears the run")
	_check(delivery_job.get_active_marker().is_empty(), "an empty delivery block hides the drop marker")
	_check(SaveManager.load_game(1), "the courier save loads")
	await _wait_frames(3)
	_check(delivery_job.active, "loading restores the active courier run")
	_check(
		delivery_job.destination_index == saved_index,
		"loading restores the courier drop"
	)
	_check(
		absf(delivery_job.time_left - 123.5) < 0.2,
		"loading restores the courier timer"
	)
	_check(
		delivery_job.completed_runs == saved_completed,
		"loading restores completed courier runs"
	)
	_check(delivery_job.expired_runs == saved_expired, "loading restores expired courier runs")
	_check(GameState.money == saved_money, "loading a courier save does not pay the run early")
	_check(
		delivery_job.destination_position().distance_to(saved_destination) < 0.01,
		"loading keeps the saved drop position"
	)
	var loaded_marker := delivery_job.get_node_or_null("DropMarker") as Node3D
	_check(loaded_marker != null and loaded_marker.visible, "loading shows the saved drop marker")
	_check(
		hud.objective_label.text.contains("Courier run — $200"),
		"loading restores the courier objective"
	)
	_check(not player.in_vehicle, "loading a courier save leaves the player on foot")
	player.global_position = saved_destination + Vector3(0.0, 0.2, 0.0)
	await _wait_frames(3)
	_send_interact()
	await _wait_frames(2)
	_check(GameState.money == saved_money + DeliveryJob.PAYOUT, "the restored run pays on delivery")
	_check(
		delivery_job.completed_runs == saved_completed + 1,
		"the restored run completes once"
	)

	# Older saves have no delivery block and must leave the board idle.
	var legacy: Dictionary = SaveManager._read_json_file(SaveManager.get_slot_path(1))
	legacy.erase("delivery")
	_check(
		SaveManager._write_slot(1, legacy),
		"an older save without a delivery block writes slot 1"
	)
	_check(SaveManager.load_game(1), "the older courier save loads")
	await _wait_frames(2)
	_check(not delivery_job.active, "an older save leaves the courier board idle")
	_check(delivery_job.get_active_marker().is_empty(), "an older save leaves no drop marker")
	_check(
		not hud.objective_label.text.contains("Courier run"),
		"an older save clears the courier objective"
	)

	# A corrupt destination cannot leave an unreachable marker in the world.
	delivery_job.load_save_data({
		"active": true,
		"destination": 999,
		"time_left": 60.0,
		"completed": 4,
	})
	_check(not delivery_job.active, "an invalid courier drop clears the run")
	_check(delivery_job.get_active_marker().is_empty(), "an invalid courier drop exposes no marker")
	delivery_job.load_save_data({})
	player.teleport_to(PlayerController.SPAWN_POSITION)
	await _wait_frames(2)


func _check_theft_job() -> void:
	if player.in_vehicle:
		player.exit_vehicle()
	player.restore_health()
	theft_job.load_save_data({})
	delivery_job.load_save_data({})
	police.clear_heat()
	GameState.set_money(500)
	denial_count = 0
	stolen_count = 0
	stolen_payout = 0
	theft_expired_count = 0
	alarm_count = 0
	player.global_position = theft_job.global_position + Vector3(-1.5, 0.2, 0.0)
	await _wait_frames(3)
	_check(theft_job.is_board_in_range(), "the player enters the chop-shop radius")
	_check(
		hud.prompt_label.text.contains("Start theft job")
		and hud.prompt_label.text.contains("$350"),
		"the chop-shop prompt names the job and payout"
	)
	_check(not theft_job.active, "a new session starts with no theft")

	_send_interact()
	await _wait_frames(3)
	_check(theft_job.active, "the chop shop starts a theft")
	_check(theft_job.completed_runs == 0, "starting a theft does not count as a delivery")
	_check(
		theft_job.time_left > TheftJob.TIME_LIMIT - 5.0,
		"a new theft starts with nearly the full timer"
	)
	_check(
		theft_job.target_index >= 0
		and theft_job.target_index < TheftJob.TARGET_SPAWNS.size(),
		"the theft picks a valid target"
	)
	var first_target := theft_job.target_car
	_check(first_target != null, "the marked car spawns")
	_check(first_target != null and first_target.is_in_group("cars"), "the target is a drivable car")
	_check(
		first_target != null and first_target.global_position.distance_to(theft_job.global_position) > TheftJob.DROP_RADIUS * 2.0,
		"the target spawns away from the lock-up"
	)
	_check(
		first_target != null and is_equal_approx(first_target.condition, Vehicle.MAX_CONDITION),
		"the target starts at full condition"
	)
	var first_position := theft_job.target_position()
	var first_index := theft_job.target_index
	_check(first_position != Vector3.ZERO, "the active theft exposes its target position")
	var marker := theft_job.get_active_marker()
	_check(not marker.is_empty(), "the active theft exposes a map marker")
	if not marker.is_empty():
		_check(
			(marker["position"] as Vector3).distance_to(first_position) < 0.01,
			"the theft map marker matches the target car"
		)
		_check(
			(marker["color"] as Color).is_equal_approx(TheftJob.TARGET_COLOR),
			"the theft map marker uses its own colour"
		)
	var target_marker := theft_job.get_node_or_null("TargetMarker") as Node3D
	_check(target_marker != null and target_marker.visible, "the world target marker appears")
	if target_marker != null:
		_check(
			target_marker.global_position.distance_to(first_position) < 0.1,
			"the world target marker sits on the car"
		)
	_check(
		hud.objective_label.text.contains("Theft — $350")
		and hud.objective_label.text.contains("Steal the Vulture GT"),
		"the objective names the theft and target"
	)
	_check(
		hud.objective_label.text.contains(" s left"),
		"the objective shows the theft timer"
	)
	_check(
		hud.prompt_label.text == "Lock-up — steal the marked car first",
		"the lock-up warns that the car is still out"
	)

	# A second interact at the shutter neither rerolls the target nor starts a
	# new run.
	denial_count = 0
	_send_interact()
	await _wait_frames(2)
	_check(theft_job.active, "a repeat shutter interact keeps the theft active")
	_check(theft_job.target_index == first_index, "a repeat shutter interact does not reroll the target")
	_check(denial_count == 1, "a repeat shutter interact emits the denial signal")
	_check(denied_reason.contains("marked car"), "the repeat refusal says the car is still out")
	_check(GameState.money == 500, "a repeat shutter interact costs nothing")

	# The courier board refuses while a theft is running.
	player.global_position = delivery_job.global_position + Vector3(0.0, 0.2, 1.0)
	await _wait_frames(3)
	denial_count = 0
	_send_interact()
	await _wait_frames(2)
	_check(not delivery_job.active, "the courier board refuses while a theft is active")
	_check(denial_count == 1, "the courier refusal emits a denial")
	_check(denied_reason.contains("theft"), "the courier refusal names the theft")
	player.global_position = theft_job.global_position + Vector3(-1.5, 0.2, 0.0)
	await _wait_frames(3)

	# Entering the marked car trips its alarm and switches the objective to the
	# drive back. The alarm reports heat exactly once per run.
	player.enter_vehicle(first_target)
	await _wait_frames(3)
	_check(player.in_vehicle, "the player enters the marked car")
	_check(theft_job.alarm, "entering the marked car trips the alarm")
	_check(alarm_count == 1, "the alarm emits its signal once")
	_check(police.total_heat() >= TheftJob.ALARM_HEAT - 5.0, "the alarm reports police heat")
	_check(
		hud.toast_label.text.contains("alarm"),
		"the alarm toast warns about the police"
	)
	_check(
		hud.objective_label.text.contains("Deliver the Vulture GT"),
		"the objective switches to the lock-up while driving"
	)
	police.clear_heat()
	await _wait_frames(2)
	_check(police.total_heat() == 0.0, "the alarm does not report a second time")
	_check(alarm_count == 1, "the alarm signal does not repeat")

	# Interacting away from the lock-up does nothing.
	var money_before := GameState.money
	_send_interact()
	await _wait_frames(2)
	_check(theft_job.active, "an off-lock-up interact leaves the theft active")
	_check(GameState.money == money_before, "an off-lock-up interact does not pay")

	# Handing the car over at the lock-up pays exactly once and closes the run.
	first_target.global_position = theft_job.global_position + Vector3(4.0, 0.05, 0.0)
	first_target.rotation = Vector3.ZERO
	first_target.speed = 0.0
	await _wait_physics(4)
	await _wait_frames(3)
	_check(theft_job.is_player_in_lockup(), "the player reaches the lock-up in the car")
	_check(theft_job.is_target_in_lockup(), "the marked car reaches the lock-up")
	_check(theft_job.can_hand_over(), "the lock-up accepts the hand-over")
	_check(
		hud.prompt_label.text.contains("Hand over Vulture GT")
		and hud.prompt_label.text.contains("$350"),
		"the hand-over prompt names the car and payout"
	)
	stolen_count = 0
	stolen_payout = 0
	_send_interact()
	await _wait_frames(3)
	_check(not theft_job.active, "handing over closes the theft")
	_check(not player.in_vehicle, "the hand-over puts the player on foot")
	_check(stolen_count == 1, "the hand-over emits the delivered signal")
	_check(stolen_payout == TheftJob.PAYOUT, "the hand-over reports its payout")
	_check(GameState.money == 850, "the theft pays exactly $350")
	_check(theft_job.completed_runs == 1, "the chop shop records the completed theft")
	_check(theft_job.target_car == null, "the handed-over car leaves the job")
	_check(theft_job.get_node_or_null("TheftTarget") == null, "the handed-over car leaves the scene")
	_check(theft_job.get_active_marker().is_empty(), "a finished theft clears its map marker")
	_check(
		target_marker != null and not target_marker.visible,
		"a finished theft hides the world marker"
	)
	_check(
		not hud.objective_label.text.contains("Theft"),
		"a finished theft clears the objective override"
	)
	_check(
		hud.toast_label.text.contains("$350"),
		"the hand-over toast shows the payout"
	)
	player.global_position = theft_job.global_position + Vector3(-6.0, 0.2, 0.0)
	await _wait_frames(2)
	_send_interact()
	await _wait_frames(2)
	_check(GameState.money == 850, "a repeat hand-over interact pays nothing")

	# The shutter immediately offers another car, at a different curb.
	player.global_position = theft_job.global_position + Vector3(-1.5, 0.2, 0.0)
	await _wait_frames(3)
	_check(
		hud.prompt_label.text.contains("Start theft job"),
		"the chop shop offers another theft after delivery"
	)
	_send_interact()
	await _wait_frames(3)
	_check(theft_job.active, "a second theft starts")
	_check(theft_job.completed_runs == 1, "a second theft keeps the completion count")
	var second_target := theft_job.target_car
	_check(second_target != null, "the second marked car spawns")
	var second_position := theft_job.target_position()
	_check(
		second_position.distance_to(first_position) > 1.0,
		"back-to-back thefts choose different targets"
	)
	player.enter_vehicle(second_target)
	await _wait_frames(3)
	_check(theft_job.alarm, "the second car trips its alarm")
	_check(alarm_count == 2, "the second theft reports its own alarm")
	police.clear_heat()
	second_target.global_position = theft_job.global_position + Vector3(4.5, 0.05, 0.0)
	second_target.rotation = Vector3.ZERO
	second_target.speed = 0.0
	await _wait_physics(4)
	await _wait_frames(3)
	_send_interact()
	await _wait_frames(3)
	_check(stolen_count == 2, "the second hand-over emits again")
	_check(GameState.money == 1200, "the second theft pays another $350")
	_check(theft_job.completed_runs == 2, "the second completion is recorded")

	# An expired theft removes the car without paying or counting a delivery.
	player.global_position = theft_job.global_position + Vector3(-1.5, 0.2, 0.0)
	await _wait_frames(3)
	_send_interact()
	await _wait_frames(3)
	_check(theft_job.active, "a third theft starts for the timer check")
	theft_job.time_left = 0.01
	await _wait_frames(4)
	_check(not theft_job.active, "the theft timer expires the run")
	_check(theft_expired_count == 1, "an expired theft emits the expiry signal")
	_check(theft_job.expired_runs == 1, "the chop shop records the expired theft")
	_check(theft_job.completed_runs == 2, "an expired theft does not count as a delivery")
	_check(GameState.money == 1200, "an expired theft pays nothing")
	_check(theft_job.target_car == null, "an expired theft removes the car")
	_check(
		hud.toast_label.text.contains("window closed"),
		"the expiry toast explains the lost theft"
	)
	_check(
		not hud.objective_label.text.contains("Theft"),
		"an expired theft clears the objective override"
	)

	# A knockout drops the car without pay or a completed-run count.
	player.global_position = theft_job.global_position + Vector3(-1.5, 0.2, 0.0)
	await _wait_frames(3)
	_send_interact()
	await _wait_frames(3)
	_check(theft_job.active, "a fourth theft starts for the knockout check")
	var knockout_completed := theft_job.completed_runs
	var knockout_money := GameState.money
	theft_job._on_player_died()
	await _wait_frames(2)
	_check(not theft_job.active, "a knockout drops the theft")
	_check(theft_job.completed_runs == knockout_completed, "a knockout does not count as a delivery")
	_check(theft_job.expired_runs == 1, "a knockout does not count as an expiry")
	_check(GameState.money == knockout_money, "a knockout pays nothing")
	_check(theft_job.target_car == null, "a knockout removes the car")
	_check(theft_job.get_active_marker().is_empty(), "a knockout clears the map marker")
	_check(
		hud.toast_label.text.contains("knocked out"),
		"the knockout toast explains the lost car"
	)

	# The chop shop refuses while a courier run is active.
	player.global_position = delivery_job.global_position + Vector3(0.0, 0.2, 1.0)
	await _wait_frames(3)
	_check(delivery_job.start_job(), "a courier run starts for the exclusion check")
	player.global_position = theft_job.global_position + Vector3(-1.5, 0.2, 0.0)
	await _wait_frames(3)
	denial_count = 0
	_send_interact()
	await _wait_frames(2)
	_check(not theft_job.active, "the chop shop refuses while a courier run is active")
	_check(denial_count == 1, "the chop-shop refusal emits a denial")
	_check(denied_reason.contains("courier"), "the chop-shop refusal names the courier run")
	delivery_job.load_save_data({})
	theft_job.load_save_data({})
	police.clear_heat()
	player.teleport_to(PlayerController.SPAWN_POSITION)
	await _wait_frames(2)


func _check_theft_persistence() -> void:
	if player.in_vehicle:
		player.exit_vehicle()
	player.restore_health()
	theft_job.load_save_data({})
	delivery_job.load_save_data({})
	police.clear_heat()
	GameState.set_money(800)
	player.global_position = theft_job.global_position + Vector3(-1.5, 0.2, 0.0)
	await _wait_frames(3)
	_send_interact()
	await _wait_frames(3)
	_check(theft_job.active, "a theft starts for the save check")
	var target := theft_job.target_car
	_check(target != null, "the saved theft has a target car")
	var saved_index := theft_job.target_index
	var saved_completed := theft_job.completed_runs
	var saved_expired := theft_job.expired_runs
	var saved_position := Vector3.ZERO
	if target != null:
		player.enter_vehicle(target)
		await _wait_frames(3)
		_check(theft_job.alarm, "the saved theft has tripped its alarm")
		police.clear_heat()
		target.condition = 63.0
		target.global_position = Vector3(27.0, 0.05, 10.0)
		target.rotation.y = 0.35
		target.speed = 0.0
		saved_position = target.global_position
		await _wait_frames(2)
	theft_job.time_left = 150.5
	_check(SaveManager.save_game(1), "a save during a theft writes slot 1")
	var saved: Dictionary = SaveManager._read_json_file(SaveManager.get_slot_path(1))
	var theft_data: Dictionary = saved.get("theft", {})
	_check(bool(theft_data.get("active", false)), "the save records the active theft")
	_check(
		int(theft_data.get("target", -1)) == saved_index,
		"the save records the theft target"
	)
	_check(
		absf(float(theft_data.get("time_left", 0.0)) - 150.5) < 1.0,
		"the save records the theft timer"
	)
	_check(
		int(theft_data.get("completed", 0)) == saved_completed,
		"the save records completed thefts"
	)
	_check(
		int(theft_data.get("expired", 0)) == saved_expired,
		"the save records expired thefts"
	)
	_check(bool(theft_data.get("alarm", false)), "the save records the alarm state")
	_check(
		is_equal_approx(float(theft_data.get("condition", 0.0)), 63.0),
		"the save records the target condition"
	)
	var position_data: Variant = theft_data.get("car_position", [])
	_check(
		typeof(position_data) == TYPE_ARRAY
		and (position_data as Array).size() == 3,
		"the save records the target position"
	)

	# A fresh session has an idle shutter, then the save restores the live car.
	if player.in_vehicle:
		player.exit_vehicle()
	theft_job.load_save_data({})
	_check(not theft_job.active, "an empty theft block clears the run")
	_check(theft_job.target_car == null, "an empty theft block removes the car")
	_check(SaveManager.load_game(1), "the theft save loads")
	await _wait_frames(3)
	_check(theft_job.active, "loading restores the active theft")
	_check(theft_job.target_index == saved_index, "loading restores the theft target")
	_check(
		absf(theft_job.time_left - 150.5) < 1.5,
		"loading restores the theft timer"
	)
	_check(theft_job.alarm, "loading restores the alarm state")
	_check(
		theft_job.completed_runs == saved_completed,
		"loading restores completed thefts"
	)
	_check(theft_job.expired_runs == saved_expired, "loading restores expired thefts")
	_check(not player.in_vehicle, "loading a driving theft save restores on foot")
	var loaded_target := theft_job.target_car
	_check(loaded_target != null, "loading spawns the stolen car")
	if loaded_target != null:
		_check(
			is_equal_approx(loaded_target.condition, 63.0),
			"loading restores the stolen car condition"
		)
		_check(
			loaded_target.global_position.distance_to(saved_position) < 3.5,
			"loading restores the stolen car near its saved position"
		)
		_check(
			theft_job.target_position().distance_to(loaded_target.global_position) < 0.01,
			"the loaded target position matches the car"
		)
	var loaded_marker := theft_job.get_node_or_null("TargetMarker") as Node3D
	_check(
		loaded_marker != null and loaded_marker.visible,
		"loading shows the theft marker"
	)
	_check(
		hud.objective_label.text.contains("Theft — $350"),
		"loading restores the theft objective"
	)
	var loaded_money := GameState.money
	_check(loaded_money == 800, "loading a theft save restores cash without paying")
	if loaded_target != null:
		player.enter_vehicle(loaded_target)
		await _wait_frames(3)
		loaded_target.global_position = theft_job.global_position + Vector3(4.0, 0.05, 0.0)
		loaded_target.rotation = Vector3.ZERO
		loaded_target.speed = 0.0
		# A restored save stands the player beside the car at its saved position.
		# Let the enter glide finish at the lock-up before handing the car over;
		# the hand-over requires the player inside the drop radius.
		await _wait_physics(45)
		_check(
			player.global_position.distance_to(theft_job.global_position) <= TheftJob.DROP_RADIUS,
			"the restored theft reaches the lock-up"
		)
		await _wait_frames(3)
		_send_interact()
		await _wait_frames(3)
		_check(
			GameState.money == loaded_money + TheftJob.PAYOUT,
			"the restored theft pays on hand-over"
		)
		_check(
			theft_job.completed_runs == saved_completed + 1,
			"the restored theft completes once"
		)

	# Older saves have no theft block and must leave the shutter idle.
	var legacy: Dictionary = SaveManager._read_json_file(SaveManager.get_slot_path(1))
	legacy.erase("theft")
	_check(
		SaveManager._write_slot(1, legacy),
		"an older save without a theft block writes slot 1"
	)
	_check(SaveManager.load_game(1), "the older theft save loads")
	await _wait_frames(2)
	_check(not theft_job.active, "an older save leaves the chop shop idle")
	_check(theft_job.target_car == null, "an older save leaves no stolen car")
	_check(theft_job.get_active_marker().is_empty(), "an older save leaves no theft marker")
	_check(
		not hud.objective_label.text.contains("Theft"),
		"an older save clears the theft objective"
	)

	# Corrupt target and timer values cannot leave an unreachable car or marker.
	theft_job.load_save_data({
		"active": true,
		"target": 999,
		"time_left": 60.0,
		"completed": 4,
	})
	_check(not theft_job.active, "an invalid theft target clears the run")
	_check(theft_job.target_car == null, "an invalid theft target spawns no car")
	theft_job.load_save_data({
		"active": true,
		"target": 0,
		"time_left": 0.0,
	})
	_check(not theft_job.active, "a zero theft timer clears the run")
	theft_job.load_save_data({})
	player.teleport_to(PlayerController.SPAWN_POSITION)
	await _wait_frames(2)


func _check_intimidation_job() -> void:
	if player.in_vehicle:
		player.exit_vehicle()
	player.restore_health()
	intimidation_job.load_save_data({})
	delivery_job.load_save_data({})
	theft_job.load_save_data({})
	police.clear_heat()
	GameState.set_money(500)
	denial_count = 0
	collected_count = 0
	collected_payout = 0
	intimidation_expired_count = 0
	intimidation_failed_count = 0
	intimidation_failed_reason = ""
	player.global_position = intimidation_job.global_position + Vector3(1.0, 0.2, 1.0)
	await _wait_frames(3)
	_check(intimidation_job.is_board_in_range(), "the player enters the shakedown board radius")
	_check(
		hud.prompt_label.text.contains("Start shakedown")
		and hud.prompt_label.text.contains("$300"),
		"the shakedown prompt names the job and payout"
	)
	_check(not intimidation_job.active, "a new session starts with no shakedown")

	_send_interact()
	await _wait_frames(3)
	_check(intimidation_job.active, "the shakedown board starts a run")
	_check(intimidation_job.completed_runs == 0, "starting a shakedown does not count as a collection")
	_check(
		intimidation_job.time_left > IntimidationJob.TIME_LIMIT - 5.0,
		"a new shakedown starts with nearly the full timer"
	)
	_check(
		intimidation_job.victim_index >= 0
		and intimidation_job.victim_index < IntimidationJob.VICTIM_SPOTS.size(),
		"the shakedown picks a valid debtor"
	)
	var first_target := intimidation_job.target
	_check(first_target != null, "the debtor spawns")
	_check(first_target != null and first_target.is_in_group("pedestrians"), "the debtor is a pedestrian")
	_check(first_target != null and first_target.is_in_group("melee_targets"), "the debtor can be targeted")
	_check(first_target != null and first_target.display_name == "Debtor", "the debtor has a display name")
	_check(
		first_target != null and not first_target.is_physics_processing(),
		"the debtor holds still for the shakedown"
	)
	_check(
		first_target != null and first_target.state == Pedestrian.State.IDLE,
		"the debtor starts in the idle state"
	)
	var first_index := intimidation_job.victim_index
	var first_spot: Vector3 = (IntimidationJob.VICTIM_SPOTS[first_index] as Dictionary)["position"]
	_check(
		first_target != null and first_target.global_position.distance_to(first_spot) < 0.5,
		"the debtor stands on the chosen sidewalk spot"
	)
	var first_position := intimidation_job.target_position()
	_check(first_position != Vector3.ZERO, "the active shakedown exposes its target position")
	var marker := intimidation_job.get_active_marker()
	_check(not marker.is_empty(), "the active shakedown exposes a map marker")
	if not marker.is_empty():
		_check(
			(marker["position"] as Vector3).distance_to(first_position) < 0.01,
			"the shakedown map marker matches the debtor"
		)
		_check(
			(marker["color"] as Color).is_equal_approx(IntimidationJob.TARGET_COLOR),
			"the shakedown map marker uses its own colour"
		)
	var target_marker := intimidation_job.get_node_or_null("TargetMarker") as Node3D
	_check(target_marker != null and target_marker.visible, "the world debtor marker appears")
	if target_marker != null:
		_check(
			target_marker.global_position.distance_to(first_position) < 0.1,
			"the world debtor marker sits on the debtor"
		)
	_check(
		hud.objective_label.text.contains("Shakedown — $300")
		and hud.objective_label.text.contains("Reach the debtor"),
		"the objective names the shakedown and debtor"
	)
	_check(
		hud.objective_label.text.contains(" s left"),
		"the objective shows the shakedown timer"
	)
	_check(
		hud.prompt_label.text == "Shakedown — the debtor is waiting",
		"the board warns that the debtor is still waiting"
	)

	# A second board interact neither rerolls the debtor nor starts a new run.
	denial_count = 0
	_send_interact()
	await _wait_frames(2)
	_check(intimidation_job.active, "a repeat board interact keeps the shakedown active")
	_check(
		intimidation_job.victim_index == first_index,
		"a repeat board interact does not reroll the debtor"
	)
	_check(denial_count == 1, "a repeat board interact emits the denial signal")
	_check(denied_reason.contains("debtor"), "the repeat refusal says the debtor is waiting")
	_check(GameState.money == 500, "a repeat board interact costs nothing")

	# The courier board and chop shop both refuse while a shakedown is active.
	player.global_position = delivery_job.global_position + Vector3(0.0, 0.2, 1.0)
	await _wait_frames(3)
	denial_count = 0
	_send_interact()
	await _wait_frames(2)
	_check(not delivery_job.active, "the courier board refuses during a shakedown")
	_check(denial_count == 1, "the courier refusal emits a denial")
	_check(denied_reason.contains("shakedown"), "the courier refusal names the shakedown")
	player.global_position = theft_job.global_position + Vector3(-1.5, 0.2, 0.0)
	await _wait_frames(3)
	denial_count = 0
	_send_interact()
	await _wait_frames(2)
	_check(not theft_job.active, "the chop shop refuses during a shakedown")
	_check(denial_count == 1, "the chop-shop refusal emits a denial")
	_check(denied_reason.contains("shakedown"), "the chop-shop refusal names the shakedown")
	player.global_position = first_position + Vector3(0.0, 0.2, 12.0)
	await _wait_frames(3)
	var money_before := GameState.money
	_send_interact()
	await _wait_frames(2)
	_check(intimidation_job.active, "an off-debtor interact leaves the shakedown active")
	_check(GameState.money == money_before, "an off-debtor interact does not pay")

	# Drawing and aiming the pistol builds pressure; lowering it lets courage
	# recover. The prompt and objective expose the percentage.
	player.global_position = first_position + Vector3(0.0, 0.2, 2.0)
	await _wait_frames(3)
	_check(intimidation_job.is_victim_in_range(), "the player reaches the debtor")
	_check(
		hud.prompt_label.text.contains("Draw the pistol"),
		"the close-range prompt tells the player to draw"
	)
	player.firearm.set_armed(true)
	player.firearm.debug_set_ammo(12, 48)
	Input.action_press("block")
	await _wait_physics(8)
	_check(player.firearm.is_aiming(), "the player aims the pistol at the debtor")
	await _wait_physics(30)
	var pressure_before := intimidation_job.pressure
	_check(pressure_before > 0.0, "holding the debtor at gunpoint builds pressure")
	_check(pressure_before < IntimidationJob.PRESSURE_TIME, "pressure does not complete instantly")
	_check(
		hud.prompt_label.text.contains("Hold at gunpoint"),
		"the pressure prompt tracks the hold"
	)
	_check(
		hud.objective_label.text.contains("%"),
		"the objective shows the pressure percentage"
	)
	Input.action_release("block")
	await _wait_physics(12)
	_check(
		intimidation_job.pressure < pressure_before,
		"lowering the pistol lets the debtor recover courage"
	)
	_check(intimidation_job.active, "lowering the pistol does not cancel the shakedown")

	# Finish the hold. The payout lands once, the debtor leaves, and the police
	# are called.
	Input.action_press("block")
	await _wait_physics(5)
	intimidation_job.pressure = IntimidationJob.PRESSURE_TIME - 0.05
	await _wait_physics(6)
	await _wait_frames(3)
	_check(not intimidation_job.active, "a completed hold closes the shakedown")
	_check(collected_count == 1, "the shakedown emits the collected signal")
	_check(collected_payout == IntimidationJob.PAYOUT, "the shakedown reports its payout")
	_check(GameState.money == 800, "the shakedown pays exactly $300")
	_check(intimidation_job.completed_runs == 1, "the board records the completed shakedown")
	_check(intimidation_job.target == null, "the paid debtor leaves the job")
	_check(intimidation_job.get_active_marker().is_empty(), "a finished shakedown clears its map marker")
	_check(
		target_marker != null and not target_marker.visible,
		"a finished shakedown hides the world marker"
	)
	_check(
		not hud.objective_label.text.contains("Shakedown"),
		"a finished shakedown clears the objective override"
	)
	_check(
		hud.toast_label.text.contains("$300")
		and hud.toast_label.text.contains("police"),
		"the payout toast warns that the police were called"
	)
	_check(
		police.total_heat() >= IntimidationJob.HEAT - 1.0,
		"the completed shakedown reports police heat"
	)
	Input.action_release("block")
	player.firearm.set_armed(false)
	player.firearm.debug_clear_aim()
	await _wait_frames(2)
	player.global_position = intimidation_job.global_position + Vector3(1.0, 0.2, 1.0)
	await _wait_frames(3)
	_send_interact()
	await _wait_frames(2)
	_check(GameState.money == 800, "a repeat payout interact pays nothing")

	# Back-to-back runs choose a different debtor.
	_send_interact()
	await _wait_frames(3)
	_check(intimidation_job.active, "a second shakedown starts")
	_check(intimidation_job.completed_runs == 1, "a second shakedown keeps the completion count")
	_check(
		intimidation_job.victim_index != first_index,
		"back-to-back shakedowns choose different debtors"
	)
	var second_target := intimidation_job.target
	_check(second_target != null, "the second debtor spawns")
	if second_target != null:
		player.global_position = second_target.global_position + Vector3(0.0, 0.2, 2.0)
		await _wait_frames(3)
		player.firearm.set_armed(true)
		Input.action_press("block")
		await _wait_physics(5)
		player.firearm.debug_aim_at(second_target.global_position + Vector3(0.0, 1.0, 0.0))
		var failed_before := intimidation_failed_count
		_check(player.firearm.try_fire(), "a shot fires during the shakedown")
		await _wait_frames(3)
		_check(not intimidation_job.active, "a shot fails the shakedown")
		_check(
			intimidation_failed_count == failed_before + 1,
			"a shot emits the failure signal"
		)
		_check(
			intimidation_failed_reason.contains("Shots"),
			"the failure names the shot"
		)
		_check(GameState.money == 800, "a failed shakedown pays nothing")
		_check(intimidation_job.completed_runs == 1, "a failed shakedown does not count as a collection")
		_check(intimidation_job.target == null, "a failed shakedown removes the debtor")
		_check(
			hud.toast_label.text.contains("shots"),
			"the failure toast explains the shot"
		)
		player.firearm.debug_clear_aim()
		Input.action_release("block")
		player.firearm.set_armed(false)
		await _wait_frames(2)

	# The timer fails a run without pay.
	player.global_position = intimidation_job.global_position + Vector3(1.0, 0.2, 1.0)
	await _wait_frames(3)
	_send_interact()
	await _wait_frames(3)
	_check(intimidation_job.active, "a third shakedown starts for the timer check")
	intimidation_job.time_left = 0.01
	await _wait_frames(4)
	_check(not intimidation_job.active, "the shakedown timer expires the run")
	_check(intimidation_expired_count == 1, "an expired shakedown emits the expiry signal")
	_check(intimidation_job.completed_runs == 1, "an expired shakedown does not count as a collection")
	_check(GameState.money == 800, "an expired shakedown pays nothing")
	_check(intimidation_job.target == null, "an expired shakedown removes the debtor")
	_check(
		hud.toast_label.text.contains("debtor walked"),
		"the expiry toast explains the lost debtor"
	)

	# Hurting the debtor fails the run.
	player.global_position = intimidation_job.global_position + Vector3(1.0, 0.2, 1.0)
	await _wait_frames(3)
	_send_interact()
	await _wait_frames(3)
	_check(intimidation_job.active, "a fourth shakedown starts for the violence check")
	var hurt_target := intimidation_job.target
	var hurt_failed_before := intimidation_failed_count
	if hurt_target != null:
		hurt_target.take_melee_hit(5.0, Vector3.FORWARD, hurt_target.global_position)
	await _wait_frames(3)
	_check(not intimidation_job.active, "hurting the debtor fails the shakedown")
	_check(
		intimidation_failed_count == hurt_failed_before + 1,
		"hurting the debtor emits the failure signal"
	)
	_check(GameState.money == 800, "hurting the debtor pays nothing")
	_check(intimidation_job.completed_runs == 1, "hurting the debtor does not count as a collection")
	_check(intimidation_job.target == null, "hurting the debtor removes the mark")

	# A knockout drops the run without pay or a completed-run count.
	player.global_position = intimidation_job.global_position + Vector3(1.0, 0.2, 1.0)
	await _wait_frames(3)
	_send_interact()
	await _wait_frames(3)
	_check(intimidation_job.active, "a fifth shakedown starts for the knockout check")
	var knockout_completed := intimidation_job.completed_runs
	var knockout_failed := intimidation_job.failed_runs
	var knockout_money := GameState.money
	intimidation_job._on_player_died()
	await _wait_frames(2)
	_check(not intimidation_job.active, "a knockout drops the shakedown")
	_check(
		intimidation_job.completed_runs == knockout_completed,
		"a knockout does not count as a collection"
	)
	_check(intimidation_job.failed_runs == knockout_failed, "a knockout does not count as a failed run")
	_check(GameState.money == knockout_money, "a knockout pays nothing")
	_check(intimidation_job.target == null, "a knockout removes the debtor")
	_check(intimidation_job.get_active_marker().is_empty(), "a knockout clears the map marker")
	_check(
		hud.toast_label.text.contains("knocked out"),
		"the knockout toast explains the lost shakedown"
	)

	intimidation_job.load_save_data({})
	player.teleport_to(PlayerController.SPAWN_POSITION)
	await _wait_frames(2)


func _check_intimidation_persistence() -> void:
	if player.in_vehicle:
		player.exit_vehicle()
	player.restore_health()
	intimidation_job.load_save_data({})
	delivery_job.load_save_data({})
	theft_job.load_save_data({})
	police.clear_heat()
	GameState.set_money(700)
	player.global_position = intimidation_job.global_position + Vector3(1.0, 0.2, 1.0)
	await _wait_frames(3)
	_send_interact()
	await _wait_frames(3)
	_check(intimidation_job.active, "a shakedown starts for the save check")
	var saved_index := intimidation_job.victim_index
	var saved_completed := intimidation_job.completed_runs
	var saved_failed := intimidation_job.failed_runs
	intimidation_job.time_left = 95.5
	intimidation_job.pressure = 1.25
	_check(SaveManager.save_game(1), "a save during a shakedown writes slot 1")
	var saved: Dictionary = SaveManager._read_json_file(SaveManager.get_slot_path(1))
	var intimidation_data: Dictionary = saved.get("intimidation", {})
	_check(bool(intimidation_data.get("active", false)), "the save records the active shakedown")
	_check(
		int(intimidation_data.get("victim", -1)) == saved_index,
		"the save records the debtor spot"
	)
	_check(
		is_equal_approx(float(intimidation_data.get("time_left", 0.0)), 95.5),
		"the save records the shakedown timer"
	)
	_check(
		is_equal_approx(float(intimidation_data.get("pressure", 0.0)), 1.25),
		"the save records the shakedown pressure"
	)
	_check(
		int(intimidation_data.get("completed", 0)) == saved_completed,
		"the save records completed shakedowns"
	)
	_check(
		int(intimidation_data.get("failed", 0)) == saved_failed,
		"the save records failed shakedowns"
	)

	# A fresh session has an idle board, then the save restores the live run.
	intimidation_job.load_save_data({})
	_check(not intimidation_job.active, "an empty intimidation block clears the run")
	_check(intimidation_job.target == null, "an empty intimidation block removes the debtor")
	_check(SaveManager.load_game(1), "the shakedown save loads")
	await _wait_frames(3)
	_check(intimidation_job.active, "loading restores the active shakedown")
	_check(intimidation_job.victim_index == saved_index, "loading restores the debtor spot")
	_check(
		absf(intimidation_job.time_left - 95.5) < 1.0,
		"loading restores the shakedown timer"
	)
	_check(
		absf(intimidation_job.pressure - 1.25) < 0.25,
		"loading restores the shakedown pressure"
	)
	_check(
		intimidation_job.completed_runs == saved_completed,
		"loading restores completed shakedowns"
	)
	_check(intimidation_job.failed_runs == saved_failed, "loading restores failed shakedowns")
	_check(not player.in_vehicle, "loading a shakedown save leaves the player on foot")
	var loaded_target := intimidation_job.target
	_check(loaded_target != null, "loading spawns the debtor")
	var loaded_spot: Vector3 = (IntimidationJob.VICTIM_SPOTS[saved_index] as Dictionary)["position"]
	if loaded_target != null:
		_check(
			loaded_target.global_position.distance_to(loaded_spot) < 0.5,
			"the loaded debtor returns to the saved spot"
		)
	var loaded_marker := intimidation_job.get_node_or_null("TargetMarker") as Node3D
	_check(
		loaded_marker != null and loaded_marker.visible,
		"loading shows the shakedown marker"
	)
	_check(
		hud.objective_label.text.contains("Shakedown — $300"),
		"loading restores the shakedown objective"
	)
	var loaded_money := GameState.money
	_check(loaded_money == 700, "loading a shakedown save restores cash without paying")
	if loaded_target != null:
		player.global_position = loaded_target.global_position + Vector3(0.0, 0.2, 2.0)
		await _wait_frames(3)
		player.firearm.set_armed(true)
		Input.action_press("block")
		await _wait_physics(5)
		intimidation_job.pressure = IntimidationJob.PRESSURE_TIME - 0.05
		await _wait_physics(6)
		await _wait_frames(3)
		_check(
			GameState.money == loaded_money + IntimidationJob.PAYOUT,
			"the restored shakedown pays on completion"
		)
		_check(
			intimidation_job.completed_runs == saved_completed + 1,
			"the restored shakedown completes once"
		)
		Input.action_release("block")
		player.firearm.set_armed(false)

	# Older saves have no intimidation block and must leave the board idle.
	var legacy: Dictionary = SaveManager._read_json_file(SaveManager.get_slot_path(1))
	legacy.erase("intimidation")
	_check(
		SaveManager._write_slot(1, legacy),
		"an older save without an intimidation block writes slot 1"
	)
	_check(SaveManager.load_game(1), "the older shakedown save loads")
	await _wait_frames(2)
	_check(not intimidation_job.active, "an older save leaves the shakedown board idle")
	_check(intimidation_job.target == null, "an older save leaves no debtor")
	_check(intimidation_job.get_active_marker().is_empty(), "an older save leaves no shakedown marker")
	_check(
		not hud.objective_label.text.contains("Shakedown"),
		"an older save clears the shakedown objective"
	)

	# Corrupt victim and timer values cannot leave an unreachable debtor.
	intimidation_job.load_save_data({
		"active": true,
		"victim": 999,
		"time_left": 60.0,
		"completed": 4,
	})
	_check(not intimidation_job.active, "an invalid debtor spot clears the run")
	_check(intimidation_job.target == null, "an invalid debtor spot spawns nobody")
	intimidation_job.load_save_data({
		"active": true,
		"victim": 0,
		"time_left": 0.0,
	})
	_check(not intimidation_job.active, "a zero shakedown timer clears the run")
	intimidation_job.load_save_data({
		"active": true,
		"victim": 0,
		"time_left": 60.0,
		"pressure": 99.0,
	})
	_check(intimidation_job.active, "a valid debtor restores the run")
	_check(
		is_equal_approx(intimidation_job.pressure, IntimidationJob.PRESSURE_TIME),
		"loaded pressure clamps to the hold time"
	)
	intimidation_job.load_save_data({})
	player.teleport_to(PlayerController.SPAWN_POSITION)
	await _wait_frames(2)


func _check_contact_persistence() -> void:
	# The job signals ran for real above, so the live book should already hold
	# every delivery, theft, collection, expiry, and failure. The legacy save
	# checks reset the live book to the state captured mid-run, which is why
	# the counts stop at the saved values rather than every scripted outcome.
	_check(
		contact_book.trust("rosa") == 18,
		"courier work leaves Rosa at 18 trust"
	)
	_check(
		contact_book.trust("kade") == 15,
		"theft and shakedown work leave Kade at 15 trust"
	)
	_check(contact_book.completed("rosa") == 2, "Rosa counts the two saved deliveries")
	_check(contact_book.completed("kade") == 3, "Kade counts the saved runs")
	_check(contact_book.failed("rosa") == 1, "Rosa counts the expired parcel")
	_check(contact_book.failed("kade") == 5, "Kade counts the expired or failed runs")
	_check(contact_book.tier("rosa") == "STRANGER", "Rosa is still a stranger")
	_check(contact_book.tier("kade") == "STRANGER", "Kade is still a stranger")
	var tier_notes := 0
	var tier_message := ""
	for entry in GameState.notifications:
		if str(entry.get("category", "")) == GameState.CATEGORY_CONTACT:
			tier_notes += 1
			tier_message = str(entry.get("message", ""))
	_check(tier_notes > 0, "job-driven tier changes enter the notification log")
	_check(tier_message.contains(" is now "), "a tier note names the contact and rank")

	contact_book.adjust("rosa", 10, "Persistence probe")
	contact_book.adjust("kade", 10, "Persistence probe")
	_check(contact_book.trust("rosa") == 28, "the relationship probe sets Rosa's trust")
	_check(contact_book.trust("kade") == 25, "the relationship probe sets Kade's trust")
	_check(SaveManager.save_game(1), "a save with relationship state writes slot 1")
	var saved: Dictionary = SaveManager._read_json_file(SaveManager.get_slot_path(1))
	var contacts_data: Dictionary = saved.get("contacts", {})
	var rosa_data: Dictionary = contacts_data.get("rosa", {})
	var kade_data: Dictionary = contacts_data.get("kade", {})
	_check(int(rosa_data.get("trust", 0)) == 28, "the save records Rosa's trust")
	_check(int(rosa_data.get("completed", 0)) == 2, "the save records Rosa's completed work")
	_check(int(rosa_data.get("failed", 0)) == 1, "the save records Rosa's failure")
	_check(
		str(rosa_data.get("last", "")) == "Persistence probe",
		"the save records Rosa's last change"
	)
	_check(int(kade_data.get("trust", 0)) == 25, "the save records Kade's trust")
	_check(int(kade_data.get("completed", 0)) == 3, "the save records Kade's completed work")
	_check(int(kade_data.get("failed", 0)) == 5, "the save records Kade's failures")

	# A fresh session starts at the authored trust, then the save restores.
	contact_book.load_save_data({})
	_check(contact_book.trust("rosa") == 12, "an empty contacts block resets Rosa")
	_check(contact_book.trust("kade") == 8, "an empty contacts block resets Kade")
	_check(SaveManager.load_game(1), "the relationship save loads")
	await _wait_frames(2)
	_check(contact_book.trust("rosa") == 28, "loading restores Rosa's trust")
	_check(contact_book.trust("kade") == 25, "loading restores Kade's trust")
	_check(contact_book.completed("rosa") == 2, "loading restores Rosa's completed work")
	_check(contact_book.failed("kade") == 5, "loading restores Kade's failures")
	_check(
		str(contact_book.contact("rosa")["last"]) == "Persistence probe",
		"loading restores the last relationship change"
	)

	# Older saves have no contacts block and must not carry live trust over.
	var legacy: Dictionary = SaveManager._read_json_file(SaveManager.get_slot_path(1))
	legacy.erase("contacts")
	_check(
		SaveManager._write_slot(1, legacy),
		"an older save without a contacts block writes slot 1"
	)
	_check(SaveManager.load_game(1), "the older relationship save loads")
	await _wait_frames(2)
	_check(contact_book.trust("rosa") == 12, "an older save restores Rosa's default")
	_check(contact_book.trust("kade") == 8, "an older save restores Kade's default")
	_check(contact_book.completed("rosa") == 0, "an older save clears old work counts")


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
	_send_action("interact")


func _send_action(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	get_viewport().push_input(event)


func _on_purchased(kind: int, cost: int) -> void:
	purchased_kind = kind
	purchased_cost = cost
	purchase_count += 1


func _on_denied(reason: String) -> void:
	denied_reason = reason
	denial_count += 1


func _on_delivered(payout: int) -> void:
	delivered_payout = payout
	delivered_count += 1


func _on_run_expired() -> void:
	expired_count += 1


func _on_stolen(payout: int) -> void:
	stolen_payout = payout
	stolen_count += 1


func _on_theft_expired() -> void:
	theft_expired_count += 1


func _on_alarm() -> void:
	alarm_count += 1


func _on_collected(payout: int) -> void:
	collected_payout = payout
	collected_count += 1


func _on_intimidation_expired() -> void:
	intimidation_expired_count += 1


func _on_intimidation_failed(reason: String) -> void:
	intimidation_failed_reason = reason
	intimidation_failed_count += 1


func _cleanup() -> void:
	if player.in_vehicle:
		player.exit_vehicle()
	if vehicle_garage != null:
		vehicle_garage.load_save_data({})
	if delivery_job != null:
		delivery_job.load_save_data({})
	if theft_job != null:
		theft_job.load_save_data({})
	if intimidation_job != null:
		intimidation_job.load_save_data({})
	Input.action_release("block")
	if player != null and player.firearm != null:
		player.firearm.debug_clear_aim()
		player.firearm.set_armed(false)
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
	check_count += 1
	if condition:
		print("[PASS] %s" % label)
	else:
		_fail(label)


func _fail(label: String) -> void:
	failures += 1
	push_error("[FAIL] %s" % label)


func _finish() -> void:
	if failures == 0:
		print("[ECONOMY] %d checks passed." % check_count)
		get_tree().quit(0)
	else:
		push_error("[ECONOMY] %d check(s) failed." % failures)
		get_tree().quit(1)
