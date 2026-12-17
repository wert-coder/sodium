extends Node3D
## Acceptance probe for the E6-2 vehicle classes.
##
## Checks the class registry, pure handling constants, procedural body kits and
## driven rigs for every class, the garage and car lot multi-class purchase and
## save contracts, class-aware HUD naming, door geometry, theft payout scaling,
## and the ambient traffic / drivable class mix. Boots the real main scene so
## every integration check exercises the same wiring the game uses. Run:
##   Godot --headless --path game res://tests/vehicle_class_test.tscn
## Exits non-zero on failure.

const CarScene := preload("res://scenes/vehicles/car.tscn")

## Exact published prices. Keep in sync with [VehicleClass.CLASSES] so a
## careless price edit fails loudly instead of drifting from the design doc.
const EXPECTED_PRICES := {
	"sedan": 600,
	"coupe": 3200,
	"muscle": 4500,
	"van": 2400,
	"bike": 900,
}
const EXPECTED_NAMES := {
	"sedan": "Marrow 4-door",
	"coupe": "Vesper GT",
	"muscle": "Rook V8",
	"van": "Hauler",
	"bike": "Wasp",
}

var failures := 0
var check_count := 0
var main: Node = null
var player: PlayerController = null
var hud: HUD = null
var clock: WorldClock = null
var city: CityGenerator = null
var vehicle_garage: VehicleGarage = null
var theft_job: TheftJob = null
var car_lot: ServicePoint = null
var shop_menu: ShopMenu = null
var purchased_count := 0
var purchased_kind := -1
var purchased_cost := 0


func _ready() -> void:
	SaveManager.use_test_storage()
	SaveManager.autosave_enabled = false
	var packed := load("res://scenes/main.tscn") as PackedScene
	main = packed.instantiate()
	add_child(main)
	await _wait_physics(30)

	player = main.get("player") as PlayerController
	hud = main.get("hud") as HUD
	clock = main.get_node_or_null("WorldClock") as WorldClock
	city = main.get("city") as CityGenerator
	vehicle_garage = main.get("vehicle_garage") as VehicleGarage
	theft_job = main.get("theft_job") as TheftJob
	car_lot = main.get_node_or_null("CarLot") as ServicePoint
	shop_menu = main.get("shop_menu") as ShopMenu
	_check(player != null, "the main scene exposes the player")
	_check(hud != null, "the main scene exposes the HUD")
	_check(vehicle_garage != null, "the main scene owns a vehicle garage")
	_check(theft_job != null, "the main scene owns the theft job")
	_check(car_lot != null, "the main scene owns the car lot")
	_check(shop_menu != null, "the main scene exposes the shop menu")
	if player == null or hud == null or vehicle_garage == null or car_lot == null:
		_finish()
		return
	if clock != null:
		clock.time_scale = 0.0
		clock.set_weather("clear", true)
		clock.set_hour(12.0, true)
	if car_lot.purchased.is_connected(_on_purchased) == false:
		car_lot.purchased.connect(_on_purchased)
	vehicle_garage.load_save_data({})
	await _wait_physics(2)

	_check_class_registry()
	_check_layouts()
	_check_dynamics_scaling()
	await _check_car_classes()
	await _check_hud_class_name()
	_check_traffic_mix()
	_check_drivable_mix()
	_check_door_geometry()
	await _check_garage_classes()
	await _check_car_lot_rows()
	_check_theft_payout()
	_finish()


func _check_class_registry() -> void:
	_check(VehicleClass.DEFAULT_ID == "sedan", "the default class is the sedan")
	_check(
		VehicleClass.ORDER == ["sedan", "coupe", "muscle", "van", "bike"],
		"the class order lists sedan first followed by the four new kits"
	)
	_check(VehicleClass.ORDER.size() == 5, "five drivable classes are registered")
	for class_id: String in VehicleClass.ORDER:
		_check(
			VehicleClass.CLASSES.has(class_id),
			"the class table carries %s" % class_id
		)
		_check(
			VehicleClass.name_for(class_id) == String(EXPECTED_NAMES[class_id]),
			"%s has its published name" % class_id
		)
		_check(
			VehicleClass.price_for(class_id) == int(EXPECTED_PRICES[class_id]),
			"%s has its published price" % class_id
		)
		_check(
			not VehicleClass.category_for(class_id).is_empty(),
			"%s has a category label" % class_id
		)
		_check(
			VehicleClass.style_for(class_id) == class_id,
			"%s maps to its own body style" % class_id
		)
		_check(
			not VehicleClass.vehicle_id_for(class_id).is_empty(),
			"%s has a stable save vehicle id" % class_id
		)
		_check(
			VehicleClass.top_speed_for(class_id) > 0.0
			and VehicleClass.power_for(class_id) > 0.0
			and VehicleClass.brakes_for(class_id) > 0.0
			and VehicleClass.grip_for(class_id) > 0.0
			and VehicleClass.steer_for(class_id) > 0.0
			and VehicleClass.damage_taken_for(class_id) > 0.0,
			"%s has positive handling and damage multipliers" % class_id
		)
		_check(
			VehicleClass.purchasable(class_id),
			"%s is sold at the car lot" % class_id
		)
		_check(
			VehicleClass.class_for_vehicle_id(VehicleClass.vehicle_id_for(class_id))
			== class_id,
			"%s round-trips through its save vehicle id" % class_id
		)
	_check(VehicleClass.resolve("") == "sedan", "an empty class id falls back to the sedan")
	_check(
		VehicleClass.resolve("spaceship") == "sedan",
		"an unknown class id falls back to the sedan"
	)
	_check(
		VehicleClass.name_for("spaceship") == VehicleGarage.DISPLAY_NAME,
		"an unknown class resolves every helper to the sedan"
	)
	_check(
		VehicleClass.price_for("spaceship") == ServicePoint.VEHICLE_PRICE,
		"an unknown class price resolves to the sedan price"
	)
	_check(
		VehicleClass.class_for_vehicle_id("unknown_id") == "sedan",
		"an unknown save vehicle id resolves to the sedan"
	)
	_check(not VehicleClass.purchasable("spaceship"), "unknown classes are not purchasable")
	_check(VehicleClass.is_two_wheeler("bike"), "the motorbike is a two-wheeler")
	_check(
		not VehicleClass.is_two_wheeler("sedan")
		and not VehicleClass.is_two_wheeler("coupe")
		and not VehicleClass.is_two_wheeler("muscle")
		and not VehicleClass.is_two_wheeler("van"),
		"cars are not two-wheelers"
	)
	_check(
		VehicleClass.damage_taken_for("bike") > VehicleClass.damage_taken_for("sedan"),
		"the exposed bike takes more damage than the sedan"
	)
	_check(
		VehicleClass.damage_taken_for("van") < VehicleClass.damage_taken_for("sedan"),
		"the heavy van shrugs off damage the sedan takes"
	)
	_check(
		VehicleClass.damage_taken_for("coupe") > VehicleClass.damage_taken_for("sedan"),
		"the light coupe is more fragile than the sedan"
	)

	var base := TheftJob.PAYOUT
	_check(base == 350, "the published theft base payout stays $350")
	_check(
		VehicleClass.payout_for("sedan", base) == base,
		"the sedan theft payout stays the base $350"
	)
	_check(
		VehicleClass.payout_for("coupe", base) == 490,
		"a coupe hand-over pays $490"
	)
	_check(
		VehicleClass.payout_for("muscle", base) == 530,
		"a muscle car hand-over pays $530"
	)
	_check(
		VehicleClass.payout_for("van", base) == 440,
		"a van hand-over pays $440"
	)
	_check(
		VehicleClass.payout_for("bike", base) == 410,
		"a bike hand-over pays $410"
	)
	_check(
		VehicleClass.payout_for("spaceship", base) == base,
		"an unknown theft class pays the base amount"
	)


func _check_layouts() -> void:
	var styles := ["sedan", "coupe", "muscle", "van", "bike"]
	for style: String in styles:
		_check(
			VehicleBody.LAYOUTS.has(style),
			"the body layout table carries %s" % style
		)
		var spec := VehicleBody.layout(style)
		var collision := spec.get("collision", Vector3.ZERO) as Vector3
		_check(
			collision.x > 0.3 and collision.y > 0.5 and collision.z > 1.5,
			"%s has a drivable collision box" % style
		)
		var wheels := spec.get("wheels", []) as Array
		var expected_wheels := 2 if style == "bike" else 4
		_check(
			wheels.size() == expected_wheels,
			"%s declares %d wheel pivots" % [style, expected_wheels]
		)
		var labels: Array[String] = []
		var positive_positions := true
		for wheel in wheels:
			var entry := wheel as Dictionary
			labels.append(String(entry.get("label", "")))
			if not entry.has("x") or not entry.has("z"):
				positive_positions = false
		var unique_labels := {}
		for label in labels:
			unique_labels[label] = true
		_check(
			labels.size() == expected_wheels
			and unique_labels.size() == labels.size()
			and positive_positions,
			"%s wheel pivots carry unique labels and positions" % style
		)
		var expected_two: bool = style == "bike"
		_check(
			bool(spec.get("two_wheeler", false)) == expected_two,
			"%s flags its two-wheeler layout correctly" % style
		)
		_check(
			float(spec.get("ride_height", 0.0)) > 0.0,
			"%s declares an entry ride height" % style
		)
		_check(
			float(spec.get("door_width", 0.0)) > 0.0,
			"%s declares a door width" % style
		)
		_check(
			float(spec.get("lean_gain", 0.0)) > 0.0
			and float(spec.get("roll_limit", 0.0)) > 0.0,
			"%s declares body lean limits" % style
		)
		var headlights := spec.get("headlights", []) as Array
		var taillights := spec.get("taillights", []) as Array
		_check(
			headlights.size() >= 1 and taillights.size() >= 1,
			"%s mounts at least one headlight and taillight" % style
		)
	_check(VehicleBody.layout("spaceship") == VehicleBody.layout("sedan"),
		"an unknown body style falls back to the sedan layout")

	var sedan := VehicleBody.layout("sedan")
	_check(
		(sedan["collision"] as Vector3).is_equal_approx(Vector3(2.0, 1.35, 4.7)),
		"the sedan keeps its original 2.0 x 1.35 x 4.7 collision box"
	)
	_check(
		is_equal_approx(float(sedan["collision_y"]), 0.675),
		"the sedan keeps its original collision centre"
	)
	_check(
		is_equal_approx(float(sedan["wheel_radius"]), 0.334),
		"the sedan keeps its original wheel radius"
	)
	_check(
		(sedan["headlights"] as Array).size() == 2
		and (sedan["taillights"] as Array).size() == 2,
		"the sedan keeps its two-lamp clusters"
	)
	_check(
		(VehicleBody.layout("van")["collision"] as Vector3).z
		> (sedan["collision"] as Vector3).z,
		"the van's collision box is longer than the sedan's"
	)
	_check(
		(VehicleBody.layout("bike")["collision"] as Vector3).x
		< (sedan["collision"] as Vector3).x,
		"the bike's collision box is narrower than the sedan's"
	)
	_check(
		float(VehicleBody.layout("van")["door_width"]) > float(sedan["door_width"]),
		"the van's door sits wider than the sedan's"
	)
	_check(
		float(VehicleBody.layout("bike")["door_width"]) < float(sedan["door_width"]),
		"the bike's door width is narrower than the sedan's"
	)


func _check_dynamics_scaling() -> void:
	var sedan_dry := Vehicle.top_speed_for(0.0)
	var probe := Vehicle.new()
	probe.set_vehicle_class("sedan")
	_check(
		is_equal_approx(probe.effective_top_speed(0.0), sedan_dry),
		"the sedan keeps the exact legacy dry top speed"
	)
	_check(
		is_equal_approx(probe.effective_top_speed(1.0), Vehicle.top_speed_for(1.0)),
		"the sedan keeps the exact legacy wet top speed"
	)
	_check(
		is_equal_approx(probe.effective_top_speed(0.0), probe.effective_top_speed(0.0)),
		"effective top speed is deterministic"
	)
	probe.free()

	var speeds := {}
	for class_id: String in VehicleClass.ORDER:
		var car := Vehicle.new()
		car.set_vehicle_class(class_id)
		speeds[class_id] = car.effective_top_speed(0.0)
		var wet := car.effective_top_speed(1.0)
		_check(
			wet < car.effective_top_speed(0.0),
			"%s loses top speed on a wet road" % class_id
		)
		_check(
			car.vehicle_name() == String(EXPECTED_NAMES[class_id]),
			"%s reports its display name from the base vehicle" % class_id
		)
		_check(
			car.is_two_wheeler() == (class_id == "bike"),
			"%s reports its two-wheeler flag from the base vehicle" % class_id
		)
		car.free()
	_check(speeds["coupe"] > speeds["sedan"], "the coupe is faster than the sedan")
	_check(speeds["van"] < speeds["sedan"], "the van is slower than the sedan")
	_check(speeds["bike"] > speeds["sedan"], "the bike is faster than the sedan")
	_check(
		speeds["muscle"] > speeds["sedan"] and speeds["muscle"] < speeds["coupe"],
		"the muscle car sits between the sedan and coupe top speeds"
	)

	# Pure dynamics: the new grip/steer scales must change the steering target
	# and the tyre friction without breaking the legacy default call.
	var neutral := VehicleDynamics.new()
	var drivetrain := Drivetrain.new()
	neutral.step(0.016, drivetrain, 1.0, 0.0, 1.0, false, 0.0, 30.0)
	_check(
		absf(neutral.steer_angle) > 0.0,
		"the legacy six-argument-optional step still steers"
	)
	var quick := VehicleDynamics.new()
	var quick_drivetrain := Drivetrain.new()
	var slow := VehicleDynamics.new()
	var slow_drivetrain := Drivetrain.new()
	for step in 30:
		quick.step(0.016, quick_drivetrain, 1.0, 0.0, 1.0, false, 0.0, 30.0, 1.0, 1.0, 1.0, 1.3)
		slow.step(0.016, slow_drivetrain, 1.0, 0.0, 1.0, false, 0.0, 30.0, 1.0, 1.0, 1.0, 0.7)
	_check(
		absf(quick.steer_angle) > absf(slow.steer_angle),
		"a higher steer scale turns the wheels further over the same input"
	)
	var grippy := VehicleDynamics.new()
	grippy.step(0.016, Drivetrain.new(), 1.0, 0.0, 0.8, false, 0.0, 30.0, 1.0, 1.0, 1.2, 1.0)
	var loose := VehicleDynamics.new()
	loose.step(0.016, Drivetrain.new(), 1.0, 0.0, 0.8, false, 0.0, 30.0, 1.0, 1.0, 0.6, 1.0)
	_check(
		absf(grippy.lateral_speed) <= absf(loose.lateral_speed) + 0.0001,
		"a higher grip scale holds more lateral speed through a corner"
	)


func _check_car_classes() -> void:
	var base := player.global_position + Vector3(9.0, 0.12, 9.0)
	for class_id: String in VehicleClass.ORDER:
		var car := CarScene.instantiate() as Car
		_check(car != null, "%s car scene instantiates" % class_id)
		if car == null:
			continue
		var layout := VehicleBody.layout(class_id)
		car.name = "Probe" + class_id.capitalize()
		car.vehicle_class = class_id
		car.body_color = Color(0.35, 0.42, 0.5)
		car.position = base
		car.rotation.y = 0.0
		add_child(car)
		await _wait_physics(3)

		_check(car.style_name() == class_id, "%s car resolves its style" % class_id)
		_check(
			car.vehicle_name() == String(EXPECTED_NAMES[class_id]),
			"%s car reports its display name" % class_id
		)
		_check(
			car.vehicle_category() == VehicleClass.category_for(class_id),
			"%s car reports its category" % class_id
		)
		var collision := car.get_node_or_null("Collision") as CollisionShape3D
		var box: BoxShape3D = collision.shape as BoxShape3D if collision != null else null
		_check(
			box != null and box.size.is_equal_approx(layout["collision"] as Vector3),
			"%s car collision matches its class layout" % class_id
		)
		_check(
			collision != null
			and is_equal_approx(collision.position.y, float(layout["collision_y"])),
			"%s car collision sits at its class centre height" % class_id
		)

		var visual := car.get_node_or_null("Visual") as Node3D
		_check(visual != null, "%s car carries a visual root" % class_id)
		var parked_name: String = (
			"ParkedSedan"
			if class_id == "sedan"
			else "Parked" + str(class_id).capitalize()
		)
		var parked := visual.get_node_or_null(parked_name) as Node3D
		_check(parked != null, "%s car builds its parked model" % class_id)
		_check(
			parked != null and parked.find_child("Paint", true, false) != null,
			"%s parked model has a paint mesh" % class_id
		)
		_check(
			parked != null and parked.find_child("Rider", true, false) == null,
			"%s parked model carries no rider" % class_id
		)
		if class_id == "sedan":
			_check(
				(parked != null and parked.find_child("Glass", true, false) != null),
				"the sedan parked model keeps its baked glass"
			)
		else:
			_check(
				parked != null
				and parked.find_child("Headlight", true, false) != null
				and parked.find_child("Taillight", true, false) != null,
				"%s parked model carries both lamp meshes" % class_id
			)

		# The driven rig swaps in the detailed model and four/two live pivots.
		player.global_position = base + Vector3(2.0, 0.2, 0.0)
		player.enter_vehicle(car)
		await _wait_physics(24)
		_check(car.detail_rig_ready(), "%s car builds its driven rig" % class_id)
		var expected_rigs := 2 if class_id == "bike" else 4
		_check(
			car.wheel_rig_count() == expected_rigs,
			"%s car rigs %d wheel pivots" % [class_id, expected_rigs]
		)
		_check(
			car.suspension_contact_count() >= (1 if class_id == "bike" else 2),
			"%s car suspension rays find the road" % class_id
		)
		_check(
			car.wheel_compressions().size() == expected_rigs,
			"%s car reports a compression for every wheel" % class_id
		)
		_check(car.headlight_energy() > 0.0, "%s car headlights stay lit" % class_id)
		_check(car.taillight_energy() > 0.0, "%s car taillights stay lit" % class_id)
		_check(
			(car.find_child("Fork", true, false) != null) == (class_id == "bike"),
			"%s car %s a turning fork" % [class_id, "has" if class_id == "bike" else "has no"]
		)
		_check(
			(car.find_child("Rider", true, false) != null) == (class_id == "bike"),
			"%s driven model %s a rider" % [class_id, "has" if class_id == "bike" else "has no"]
		)
		_check(
			car.detail_model_name() == (
				"DrivenSedan"
				if class_id == "sedan"
				else "Driven" + class_id.capitalize()
			),
			"%s driven model uses its class node name" % class_id
		)
		player.exit_vehicle()
		await _wait_physics(4)
		car.queue_free()
		await _wait_physics(3)


func _check_hud_class_name() -> void:
	var car := CarScene.instantiate() as Car
	car.vehicle_class = "coupe"
	car.position = player.global_position + Vector3(9.0, 0.12, 9.0)
	car.rotation.y = 0.0
	add_child(car)
	await _wait_physics(3)
	player.enter_vehicle(car)
	await _wait_physics(6)
	_check(
		hud.vehicle_condition_label.visible
		and hud.vehicle_condition_label.text.contains("VESPER GT")
		and hud.vehicle_condition_label.text.contains("BODY 100%"),
		"the driving HUD names the coupe class beside its condition"
	)
	player.exit_vehicle()
	await _wait_physics(4)
	_check(
		not hud.vehicle_condition_label.visible,
		"the class name strip hides after leaving the coupe"
	)
	car.queue_free()
	await _wait_physics(3)


func _check_traffic_mix() -> void:
	_check(city != null, "the city is available for the traffic class check")
	if city == null:
		return
	_check(
		CityGenerator.TRAFFIC_COUNT == 48,
		"the ambient traffic fleet stays at 48 cars"
	)
	var counts := {}
	for index in 20:
		var class_id := CityGenerator.traffic_class_for(index)
		counts[class_id] = int(counts.get(class_id, 0)) + 1
		_check(
			VehicleClass.CLASSES.has(class_id),
			"traffic slot %d picks a registered class" % index
		)
	_check(int(counts.get("sedan", 0)) == 13, "the traffic mix is mostly sedans")
	_check(int(counts.get("coupe", 0)) == 3, "the traffic mix carries three coupes")
	_check(int(counts.get("muscle", 0)) == 1, "the traffic mix carries one muscle car")
	_check(int(counts.get("van", 0)) == 2, "the traffic mix carries two vans")
	_check(int(counts.get("bike", 0)) == 1, "the traffic mix carries one bike")

	_check(
		city.traffic_cars.size() == CityGenerator.TRAFFIC_COUNT,
		"the city spawned its full traffic fleet"
	)
	var seen := {"sedan": 0, "coupe": 0, "muscle": 0, "van": 0, "bike": 0}
	var classes_match := true
	var collisions_match := true
	var bike_rider_ok := true
	var cars_have_no_rider := true
	for index in city.traffic_cars.size():
		var car := city.traffic_cars[index] as TrafficCar
		if car == null:
			collisions_match = false
			continue
		var expected := CityGenerator.traffic_class_for(index)
		if car.vehicle_class != expected:
			classes_match = false
		seen[car.vehicle_class] = int(seen.get(car.vehicle_class, 0)) + 1
		var layout := VehicleBody.layout(VehicleClass.style_for(car.vehicle_class))
		var box := _collision_box_of(car)
		if box == null or not box.size.is_equal_approx(layout["collision"] as Vector3):
			collisions_match = false
		var visual := car.get_node_or_null("Visual") as Node3D
		if VehicleClass.style_for(car.vehicle_class) == "sedan":
			if visual == null or visual.get_node_or_null("Sedan") == null:
				collisions_match = false
		else:
			var body: Node = visual.get_node_or_null("Body") if visual != null else null
			if body == null:
				collisions_match = false
			if car.vehicle_class == "bike":
				if body == null or body.get_node_or_null("Rider") == null:
					bike_rider_ok = false
			elif body != null and body.get_node_or_null("Rider") != null:
				cars_have_no_rider = false
	_check(classes_match, "every traffic car carries its scheduled class")
	_check(collisions_match, "every traffic car matches its class collision and body")
	_check(
		int(seen["sedan"]) > 0
		and int(seen["coupe"]) > 0
		and int(seen["muscle"]) > 0
		and int(seen["van"]) > 0
		and int(seen["bike"]) > 0,
		"the ambient fleet contains every vehicle class"
	)
	_check(bike_rider_ok, "the ambient bike carries a rider")
	_check(cars_have_no_rider, "ambient cars carry no bike rider")


func _check_drivable_mix() -> void:
	var seen := {}
	var count := 0
	for node in get_tree().get_nodes_in_group("cars"):
		var car := node as Car
		if car == null or city == null or not city.is_ancestor_of(car):
			continue
		count += 1
		seen[car.vehicle_class] = int(seen.get(car.vehicle_class, 0)) + 1
	_check(count >= 8, "the city still spawns eight drivable street cars")
	_check(
		int(seen.get("sedan", 0)) >= 1
		and int(seen.get("coupe", 0)) >= 1
		and int(seen.get("muscle", 0)) >= 1
		and int(seen.get("van", 0)) >= 1
		and int(seen.get("bike", 0)) >= 1,
		"drivable street cars cover every vehicle class"
	)


func _check_door_geometry() -> void:
	var origin := Vector3.ZERO
	_check(
		VehicleTransition.seat_point(origin).is_equal_approx(
			origin + Vector3.UP * VehicleTransition.SEAT_HEIGHT
		),
		"the default seat point keeps the sedan ride height"
	)
	_check(
		VehicleTransition.seat_point(origin, 1.04).is_equal_approx(
			origin + Vector3.UP * 1.04
		),
		"a class ride height lifts the seat point"
	)
	var default_door := VehicleTransition.door_point(origin, Vector3.RIGHT, 1.0)
	_check(
		is_equal_approx(default_door.x, VehicleTransition.HALF_WIDTH + VehicleTransition.DOOR_GAP),
		"the default door point keeps the sedan half width"
	)
	var wide_door := VehicleTransition.door_point(origin, Vector3.RIGHT, 1.0, 1.16)
	_check(
		is_equal_approx(wide_door.x, 1.16 + VehicleTransition.DOOR_GAP),
		"a wide class door point steps further from the body"
	)
	_check(
		VehicleTransition.exit_offset(1.16) > VehicleTransition.exit_offset(1.05),
		"a wide class exit offset clears a wider body"
	)
	_check(
		is_equal_approx(VehicleTransition.exit_offset(), VehicleTransition.HALF_WIDTH + VehicleTransition.EXIT_GAP),
		"the default exit offset stays the sedan contract"
	)


func _check_garage_classes() -> void:
	vehicle_garage.load_save_data({})
	await _wait_physics(2)
	_check(not vehicle_garage.owned, "the garage starts unowned")
	_check(
		vehicle_garage.owned_vehicle_id() == VehicleGarage.VEHICLE_ID,
		"the unowned garage reports the legacy sedan vehicle id"
	)
	_check(
		vehicle_garage.owned_display_name() == VehicleGarage.DISPLAY_NAME,
		"the unowned garage reports the legacy sedan display name"
	)

	var fallback := vehicle_garage.purchase("spaceship")
	_check(
		fallback != null and fallback.vehicle_class == "sedan",
		"purchasing an unknown class resolves to the sedan"
	)
	_check(vehicle_garage.owned_class == "sedan", "the garage records the sedan fallback")
	_check(
		vehicle_garage.purchase() == fallback,
		"a no-argument purchase keeps returning the owned car"
	)
	vehicle_garage.load_save_data({})

	var coupe := vehicle_garage.purchase("coupe")
	_check(coupe != null and is_instance_valid(coupe), "buying a coupe spawns its car")
	_check(vehicle_garage.owned_class == "coupe", "the garage records the coupe class")
	_check(coupe != null and coupe.vehicle_class == "coupe", "the owned car carries the coupe class")
	_check(
		vehicle_garage.owned_vehicle_id() == "vesper_gt",
		"the coupe reports its stable save vehicle id"
	)
	_check(
		vehicle_garage.owned_display_name() == "Vesper GT",
		"the coupe reports its display name"
	)
	_check(
		coupe != null and coupe.name == "OwnedCar" and coupe.is_in_group("owned_car"),
		"the owned coupe keeps the garage node contract"
	)
	_check(
		coupe != null and coupe.plate_text == VehicleGarage.PLATE,
		"the owned coupe gets a registration plate"
	)
	var saved := vehicle_garage.get_save_data()
	_check(bool(saved.get("owned", false)), "the coupe save records ownership")
	_check(str(saved.get("class", "")) == "coupe", "the coupe save records its class")
	_check(
		str(saved.get("vehicle_id", "")) == "vesper_gt",
		"the coupe save records its class vehicle id"
	)

	# Legacy saves: the old save only knew vehicle ids, and older versions only
	# knew the sedan id. Both must load as the sedan.
	vehicle_garage.load_save_data({
		"owned": true,
		"vehicle_id": "marrow_4door",
		"condition": 75.0,
	})
	await _wait_physics(2)
	_check(vehicle_garage.owned_class == "sedan", "a legacy marrow_4door save loads as a sedan")
	_check(
		vehicle_garage.owned_car != null and vehicle_garage.owned_car.vehicle_class == "sedan",
		"the legacy save spawns a sedan"
	)
	_check(
		vehicle_garage.owned_car != null
		and is_equal_approx(vehicle_garage.owned_car.condition, 75.0),
		"the legacy save keeps its saved condition"
	)

	vehicle_garage.load_save_data({"owned": true, "vehicle_id": "rook_v8"})
	await _wait_physics(2)
	_check(vehicle_garage.owned_class == "muscle", "a saved vehicle id maps back to the muscle class")
	_check(
		vehicle_garage.owned_display_name() == "Rook V8",
		"the muscle save spawns the Rook V8"
	)

	vehicle_garage.load_save_data({"owned": true, "class": "van"})
	await _wait_physics(2)
	_check(vehicle_garage.owned_class == "van", "a saved class restores the van")
	_check(
		vehicle_garage.owned_car != null and vehicle_garage.owned_car.vehicle_class == "van",
		"the restored van spawns as a van"
	)
	_check(
		vehicle_garage.owned_vehicle_id() == "hauler",
		"the restored van reports the Hauler vehicle id"
	)

	vehicle_garage.load_save_data({"owned": true, "class": "ufo", "vehicle_id": "ufo"})
	await _wait_physics(2)
	_check(vehicle_garage.owned_class == "sedan", "unknown saved class and id fall back to the sedan")
	_check(
		vehicle_garage.owned_car != null and vehicle_garage.owned_car.vehicle_class == "sedan",
		"the unknown-class save spawns a sedan"
	)

	# A respawn keeps the owned class.
	vehicle_garage.load_save_data({"owned": true, "class": "bike"})
	await _wait_physics(2)
	vehicle_garage.despawn_owned_car()
	_check(vehicle_garage.owned_car == null, "despawning clears the owned car")
	var respawned := vehicle_garage.spawn_owned_car()
	_check(
		respawned != null and respawned.vehicle_class == "bike",
		"respawning keeps the owned bike class"
	)
	_check(
		vehicle_garage.owned_display_name() == "Wasp",
		"the owned bike reports the Wasp display name"
	)

	vehicle_garage.load_save_data({})
	await _wait_physics(2)
	_check(
		not vehicle_garage.owned and vehicle_garage.owned_car == null,
		"an empty save restores an unowned garage"
	)
	_check(
		vehicle_garage.owned_class == "sedan",
		"emptying the garage resets the owned class to the sedan"
	)


func _check_car_lot_rows() -> void:
	if player.in_vehicle:
		player.exit_vehicle()
		await _wait_physics(3)
	vehicle_garage.load_save_data({})
	await _wait_physics(2)
	GameState.set_money(10000)
	player.global_position = car_lot.global_position + Vector3(0.0, 0.2, 1.0)
	await _wait_physics(3)

	var rows := car_lot.offers()
	_check(rows.size() == 5, "the lot lists all five vehicle classes")
	var expected_ids := ["buy", "buy_coupe", "buy_muscle", "buy_van", "buy_bike"]
	var ids_match := rows.size() == expected_ids.size()
	for index in mini(rows.size(), expected_ids.size()):
		if String(rows[index].get("id", "")) != expected_ids[index]:
			ids_match = false
	_check(ids_match, "the sedan row stays first and each class has a buy_ id")
	if not rows.is_empty():
		var sedan_row := rows[0]
		_check(
			String(sedan_row.get("id", "")) == "buy"
			and int(sedan_row.get("price", 0)) == ServicePoint.VEHICLE_PRICE,
			"the first lot row keeps the legacy buy id and $600 price"
		)
		_check(
			String(sedan_row.get("title", "")).contains("Marrow 4-door"),
			"the first lot row names the Marrow 4-door"
		)
		_check(
			String(sedan_row.get("detail", "")).contains("Sedan"),
			"the sedan row shows its class category"
		)
		_check(bool(sedan_row.get("enabled", false)), "the sedan row is enabled with enough cash")
	for index in range(1, rows.size()):
		var row := rows[index]
		var class_id := String(row.get("id", "")).substr(4)
		_check(
			int(row.get("price", 0)) == VehicleClass.price_for(class_id),
			"the %s lot row quotes the class price" % class_id
		)
		_check(
			String(row.get("title", "")).contains(VehicleClass.name_for(class_id)),
			"the %s lot row names the class" % class_id
		)
		_check(
			String(row.get("detail", "")).contains(VehicleClass.category_for(class_id)),
			"the %s lot row shows the class category" % class_id
		)

	# A low wallet disables the rows it cannot afford without hiding them.
	GameState.set_money(600)
	var poor_rows := car_lot.offers()
	_check(
		poor_rows.size() == 5 and bool(poor_rows[0].get("enabled", false)),
		"$600 still affords the sedan"
	)
	_check(
		not bool(poor_rows[1].get("enabled", true))
		and String(poor_rows[1].get("reason", "")).contains("$3200"),
		"the coupe row explains the $3200 shortfall"
	)
	_check(
		not bool(poor_rows[4].get("enabled", true))
		and String(poor_rows[4].get("reason", "")).contains("$900"),
		"the bike row explains the $900 shortfall"
	)
	_check(
		String(poor_rows[1].get("reason", "")).contains("Vesper GT"),
		"the coupe refusal names the car"
	)

	GameState.set_money(10000)
	purchased_count = 0
	purchased_kind = -1
	purchased_cost = 0
	shop_menu.open(car_lot)
	await _wait_frames(2)
	_check(shop_menu.is_open(), "the lot opens the shop panel")
	_check(
		shop_menu.offer_button("buy_coupe") != null
		and shop_menu.offer_button("buy_coupe").text.contains("VESPER GT")
		and shop_menu.offer_button("buy_coupe").text.contains("$3200"),
		"the panel renders the coupe row with its name and price"
	)
	_check(
		shop_menu.offer_button("buy") != null
		and shop_menu.offer_button("buy").text.contains("MARROW 4-DOOR")
		and shop_menu.offer_button("buy").text.contains("$600"),
		"the panel keeps the sedan row contract"
	)
	_check(shop_menu.activate_offer("buy_coupe"), "the panel commits the coupe purchase")
	await _wait_frames(2)
	_check(not shop_menu.is_open(), "buying the coupe closes the panel")
	_check(purchased_count == 1, "the coupe sale emits the purchased signal")
	_check(purchased_kind == ServicePoint.Kind.CAR_LOT, "the coupe sale reports the car lot")
	_check(purchased_cost == 3200, "the coupe sale reports the class price")
	_check(GameState.money == 6800, "the coupe sale removes exactly $3200")
	_check(vehicle_garage.owned, "the coupe purchase records ownership")
	_check(vehicle_garage.owned_class == "coupe", "the coupe purchase records the class")
	_check(
		vehicle_garage.owned_car != null
		and vehicle_garage.owned_car.vehicle_class == "coupe",
		"the coupe purchase spawns a coupe"
	)
	_check(
		hud.toast_label.text.contains("Vesper GT") and hud.toast_label.text.contains("$3200"),
		"the coupe sale toast names the car and price"
	)

	# Buying a class through commit_offer directly also works.
	vehicle_garage.load_save_data({})
	await _wait_physics(2)
	GameState.set_money(1000)
	_check(
		not car_lot.commit_offer("buy_spaceship"),
		"an unknown class row id is refused"
	)
	_check(not vehicle_garage.owned, "the refused class row buys nothing")
	_check(car_lot.commit_offer("buy_bike"), "a bike purchase commits through its class row")
	_check(vehicle_garage.owned_class == "bike", "the bike purchase records the bike class")
	_check(GameState.money == 100, "the bike sale removes exactly $900")
	_check(
		hud.toast_label.text.contains("Wasp") and hud.toast_label.text.contains("$900"),
		"the bike sale toast names the Wasp and its price"
	)
	_check(
		not car_lot.commit_offer("buy_coupe"),
		"a second purchase is refused while a car is owned"
	)

	# Reset for the rest of the suite.
	vehicle_garage.load_save_data({})
	GameState.set_money(0)
	await _wait_physics(2)


func _check_theft_payout() -> void:
	_check(theft_job != null, "the chop shop is available for the payout check")
	if theft_job == null:
		return
	_check(theft_job.target_class == "sedan", "the default theft target is still the sedan")
	_check(theft_job.payout() == TheftJob.PAYOUT, "the default theft pays the published $350")
	_check(
		theft_job.get_job_entry().get("reward") == TheftJob.PAYOUT,
		"the job log shows the sedan payout"
	)
	theft_job.target_class = "muscle"
	_check(theft_job.payout() == 530, "a muscle-class theft scales the payout to $530")
	_check(
		theft_job.get_job_entry().get("reward") == 530,
		"the job log shows the muscle-class payout"
	)
	theft_job.target_class = "sedan"
	_check(theft_job.payout() == TheftJob.PAYOUT, "restoring the sedan target restores $350")


func _collision_box_of(node: Node) -> BoxShape3D:
	for child in node.get_children():
		var collision := child as CollisionShape3D
		if collision != null:
			return collision.shape as BoxShape3D
	return null


func _on_purchased(kind: int, cost: int) -> void:
	purchased_count += 1
	purchased_kind = kind
	purchased_cost = cost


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
		print("[VEHCLASS] %d checks passed." % check_count)
		get_tree().quit(0)
	else:
		push_error("[VEHCLASS] %d check(s) failed." % failures)
		get_tree().quit(1)
