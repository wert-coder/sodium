class_name ServicePoint
extends Node3D
## Walk-up economy service: an ammo counter, a garage repair bay, or a used-car
## lot.
##
## The player buys with the normal interact action while inside the radius.
## The service owns its price, prompt, and transaction; it never writes save
## data or reaches into the HUD's layout. All purchases are deliberately
## instant in the slice; a full shop menu can replace the prompt later.

signal purchased(kind: int, cost: int)
signal interaction_denied(reason: String)

enum Kind { AMMO, GARAGE, CAR_LOT }

const AMMO_PRICE := 80
const AMMO_ROUNDS := 24
const MAX_RESERVE := 240
const AMMO_RADIUS := 3.0
const GARAGE_RADIUS := 4.5
const CAR_LOT_RADIUS := 3.0
const VEHICLE_PRICE := 600
const REPAIR_BASE := 40
const REPAIR_RATE := 1.5
const REPAIR_STEP := 10
const REPAINT_PRICE := 80

const AMMO_COLOR := Color("#F5C451")
const GARAGE_COLOR := Color("#7CC7FF")
const CAR_LOT_COLOR := Color("#E0A458")

var kind := Kind.AMMO
var player: PlayerController = null
var hud: HUD = null
var vehicle_garage: VehicleGarage = null
## Paused shop panel shared by every walk-up service. Main wires it in; a
## standalone service (tests, tools) falls back to the old one-action purchase.
var shop_menu = null

var _inside := false
var _last_prompt := ""


func _ready() -> void:
	add_to_group("service_points")
	_build_visuals()
	set_process(true)


func setup(
	player_ref: PlayerController,
	hud_ref: HUD,
	garage_ref: VehicleGarage = null,
	menu_ref = null
) -> void:
	player = player_ref
	hud = hud_ref
	vehicle_garage = garage_ref
	shop_menu = menu_ref
	_refresh_prompt(true)


func _process(_delta: float) -> void:
	if player == null or hud == null:
		return
	var inside := _player_in_range()
	if inside != _inside:
		_inside = inside
		_refresh_prompt(true)
	elif inside:
		_refresh_prompt(false)


func _unhandled_input(event: InputEvent) -> void:
	if not _inside or player == null or player.dead:
		return
	if not event.is_action_pressed("interact"):
		return
	_open_shop()
	get_viewport().set_input_as_handled()


func _player_in_range() -> bool:
	if player == null or player.dead:
		return false
	var radius := AMMO_RADIUS
	match kind:
		Kind.GARAGE:
			radius = GARAGE_RADIUS
		Kind.CAR_LOT:
			radius = CAR_LOT_RADIUS
	return player.global_position.distance_to(global_position) <= radius


## Last idle-frame range state. The HUD uses the same set for its prompt.
func is_player_in_range() -> bool:
	return _inside


func _refresh_prompt(force: bool) -> void:
	if hud == null:
		return
	var text := "" if not _inside else _prompt_text()
	if not force and text == _last_prompt:
		return
	_last_prompt = text
	hud.set_prompt_override(text, self)


## Rounds the reserve can still hold. Packs are sold whole, so a reserve with
## fewer than [constant AMMO_ROUNDS] free slots is treated as full.
func ammo_room() -> int:
	if player == null or player.firearm == null:
		return 0
	return maxi(0, MAX_RESERVE - player.firearm.reserve)


func can_sell_ammo() -> bool:
	return ammo_room() >= AMMO_ROUNDS


func _ammo_full_reason() -> String:
	return "Ammo reserve full" if ammo_room() <= 0 else "Ammo reserve nearly full"


func _prompt_text() -> String:
	if kind == Kind.CAR_LOT:
		if vehicle_garage == null:
			return ""
		if vehicle_garage.owned:
			return "Owned car — %s" % vehicle_garage.owned_display_name()
		if player != null and player.in_vehicle:
			return "Used car lot — step out to buy"
		return "{interact} — Buy used car ($%d)" % VehicleClass.price_for(
			VehicleClass.DEFAULT_ID
		)

	if kind == Kind.AMMO:
		if player == null or player.firearm == null:
			return ""
		if not can_sell_ammo():
			return _ammo_full_reason()
		return "{interact} — Buy %d rounds ($%d)" % [AMMO_ROUNDS, AMMO_PRICE]

	if player == null:
		return ""
	if not player.in_vehicle:
		if _owned_recovery_available():
			return "{interact} — Recover %s ($%d)" % [
				vehicle_garage.owned_display_name(), VehicleGarage.RECOVERY_COST
			]
		return "Garage — drive a vehicle in"
	if not is_instance_valid(player.current_car):
		return "Garage — drive a vehicle in"
	var car := player.current_car
	if car.destroyed:
		return "Wreck — recover it from the garage"
	if not car.needs_repair():
		if vehicle_garage != null and car == vehicle_garage.owned_car:
			return "{interact} — Repaint (%s) $%d" % [
				vehicle_garage.paint_name(), REPAINT_PRICE
			]
		return "Vehicle in good condition"
	return "{interact} — Repair (%d%%) $%d" % [int(round(car.condition)), repair_cost(car)]


## Shop menu rows for the current state. The menu renders this list and never
## inspects the player or garage itself, so prices and refusal rules stay in
## one place. A disabled primary row carries the reason the service is closed.
func offers() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	match kind:
		Kind.AMMO:
			rows.append(_ammo_offer())
		Kind.GARAGE:
			rows.append_array(_garage_offers())
		Kind.CAR_LOT:
			rows.append_array(_car_lot_offers())
	return rows


func menu_title() -> String:
	match kind:
		Kind.GARAGE:
			return "REPAIR BAY"
		Kind.CAR_LOT:
			return "USED CAR LOT"
		_:
			return "AMMO COUNTER"


## A walk-up with no action available still explains itself through the old
## toast instead of opening a panel with every button disabled.
func has_purchasable_offer() -> bool:
	for row in offers():
		if bool(row.get("enabled", false)):
			return true
	return false


func refusal_reason() -> String:
	for row in offers():
		if bool(row.get("enabled", false)):
			return ""
		var reason := String(row.get("reason", ""))
		if not reason.is_empty():
			return reason
		var title := String(row.get("title", ""))
		if not title.is_empty():
			return title
	return "Nothing to buy"


## Runs the action behind a menu row. The menu calls this after its own
## enabled check; the transaction revalidates so a stale panel or a direct
## test call cannot buy something the current state no longer offers.
func commit_offer(id: String, count := 1) -> bool:
	match kind:
		Kind.AMMO:
			return id == "ammo" and _buy_ammo(count)
		Kind.GARAGE:
			match id:
				"repair":
					return _repair_vehicle()
				"repaint":
					return _repaint_vehicle()
				"recover":
					return _recover_owned_vehicle()
		Kind.CAR_LOT:
			if id == "buy":
				return _buy_vehicle(VehicleClass.DEFAULT_ID)
			if id.begins_with("buy_"):
				var class_id := id.substr(4)
				if (
					class_id != VehicleClass.DEFAULT_ID
					and VehicleClass.purchasable(class_id)
				):
					return _buy_vehicle(class_id)
			return false
	return false


## Map glyph kind for CityMap, which stays decoupled from the service enum.
func map_kind() -> String:
	match kind:
		Kind.GARAGE:
			return "garage"
		Kind.CAR_LOT:
			return "lot"
		_:
			return "ammo"


func _open_shop() -> void:
	if not has_purchasable_offer():
		var reason := refusal_reason()
		if not reason.is_empty():
			_deny(reason)
		return
	if shop_menu != null:
		shop_menu.open(self)
		return
	# Standalone services keep the old one-action path so tools and probes
	# still work without the UI layer.
	for row in offers():
		if bool(row.get("enabled", false)):
			commit_offer(String(row["id"]), 1)
			return


func _ammo_offer() -> Dictionary:
	var reserve := 0
	if player != null and player.firearm != null:
		reserve = player.firearm.reserve
	var room := ammo_room()
	var max_packs := mini(
		int(room / AMMO_ROUNDS),
		int(GameState.money / AMMO_PRICE)
	)
	var reason := ""
	if room <= 0:
		reason = "Ammo reserve full"
	elif room < AMMO_ROUNDS:
		reason = "Ammo reserve nearly full"
	elif GameState.money < AMMO_PRICE:
		reason = "Need $%d for %d rounds" % [AMMO_PRICE, AMMO_ROUNDS]
	return {
		"id": "ammo",
		"title": "24-round box",
		"detail": "Reserve %d / %d" % [reserve, MAX_RESERVE],
		"price": AMMO_PRICE,
		"unit": AMMO_ROUNDS,
		"max_count": maxi(1, max_packs),
		"enabled": reason.is_empty(),
		"reason": reason,
	}


func _garage_offers() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if player == null:
		return rows
	if not player.in_vehicle:
		if not _owned_recovery_available():
			rows.append(_idle_offer("Drive a vehicle into the bay"))
			return rows
		var cost := VehicleGarage.RECOVERY_COST
		rows.append({
			"id": "recover",
			"title": "Recover %s" % vehicle_garage.owned_display_name(),
			"detail": "Wrecked · returns to the lot",
			"price": cost,
			"unit": 1,
			"max_count": 1,
			"enabled": GameState.money >= cost,
			"reason": "" if GameState.money >= cost else "Need $%d for recovery" % cost,
		})
		return rows
	if not is_instance_valid(player.current_car):
		rows.append(_idle_offer("Drive a vehicle into the bay"))
		return rows
	var car := player.current_car
	if car.destroyed:
		rows.append(_idle_offer("That car is a burnt shell"))
		return rows
	if car.needs_repair():
		var cost := repair_cost(car)
		rows.append({
			"id": "repair",
			"title": "Repair vehicle",
			"detail": "Condition %d%%" % int(round(car.condition)),
			"price": cost,
			"unit": 1,
			"max_count": 1,
			"enabled": GameState.money >= cost,
			"reason": "" if GameState.money >= cost else "Need $%d for repairs" % cost,
		})
		return rows
	if vehicle_garage != null and car == vehicle_garage.owned_car:
		rows.append({
			"id": "repaint",
			"title": "Repaint vehicle",
			"detail": "Current paint %s" % vehicle_garage.paint_name(),
			"price": REPAINT_PRICE,
			"unit": 1,
			"max_count": 1,
			"enabled": GameState.money >= REPAINT_PRICE,
			"reason": (
				"" if GameState.money >= REPAINT_PRICE
				else "Need $%d for paint" % REPAINT_PRICE
			),
		})
		return rows
	rows.append(_idle_offer("Vehicle in good condition"))
	return rows


func _car_lot_offers() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if vehicle_garage == null:
		rows.append(_idle_offer("The lot is closed"))
		return rows
	if vehicle_garage.owned:
		rows.append({
			"id": "owned",
			"title": "%s — owned" % vehicle_garage.owned_display_name(),
			"detail": "Paint %s · condition %d%%" % [
				vehicle_garage.paint_name(),
				int(round(vehicle_garage.current_condition())),
			],
			"price": 0,
			"unit": 1,
			"max_count": 1,
			"enabled": false,
			"reason": "You already own the car",
		})
		return rows
	if player != null and player.in_vehicle:
		rows.append(_idle_offer("Step out to buy the car"))
		return rows
	for class_id in VehicleClass.ORDER:
		if not VehicleClass.purchasable(class_id):
			continue
		var price := VehicleClass.price_for(class_id)
		var name := VehicleClass.name_for(class_id)
		var reason := ""
		if GameState.money < price:
			reason = "Need $%d for the %s" % [price, name]
		rows.append({
			"id": "buy" if class_id == VehicleClass.DEFAULT_ID else "buy_" + class_id,
			"title": "Buy %s" % name,
			"detail": "%s · %d%% condition" % [
				VehicleClass.category_for(class_id),
				int(round(Vehicle.MAX_CONDITION)),
			],
			"price": price,
			"unit": 1,
			"max_count": 1,
			"enabled": reason.is_empty(),
			"reason": reason,
		})
	return rows


func _idle_offer(text: String) -> Dictionary:
	return {
		"id": "idle",
		"title": text,
		"detail": "",
		"price": 0,
		"unit": 1,
		"max_count": 1,
		"enabled": false,
		"reason": text,
	}


## Cost scales with missing condition and rounds to $10 so the prompt stays
## readable. A full repair is always worth roughly one mission payout.
static func repair_cost(car: Vehicle) -> int:
	if car == null or not car.needs_repair():
		return 0
	var missing := Vehicle.MAX_CONDITION - car.condition
	var raw := maxf(float(REPAIR_BASE), missing * REPAIR_RATE)
	return int(ceil(raw / float(REPAIR_STEP))) * REPAIR_STEP


func _buy_ammo(count := 1) -> bool:
	if player == null or player.firearm == null:
		return false
	count = maxi(1, count)
	var rounds := count * AMMO_ROUNDS
	var cost := count * AMMO_PRICE
	if ammo_room() < rounds:
		_deny(_ammo_full_reason())
		return false
	if GameState.money < cost:
		_deny("Need $%d for %d rounds" % [cost, rounds])
		return false
	GameState.set_money(GameState.money - cost)
	player.firearm.add_reserve(rounds)
	Sfx.play("cash", -6.0, 0.96)
	GameState.show_toast("Bought %d rounds — $%d" % [rounds, cost])
	purchased.emit(kind, cost)
	return true


func _buy_vehicle(class_id := VehicleClass.DEFAULT_ID) -> bool:
	if vehicle_garage == null:
		return false
	class_id = VehicleClass.resolve(class_id)
	if not VehicleClass.purchasable(class_id):
		_deny("That car is unavailable")
		return false
	if player == null or player.dead:
		return false
	if vehicle_garage.owned:
		_deny("You already own the car")
		return false
	if player.in_vehicle:
		_deny("Step out to buy the car")
		return false
	var price := VehicleClass.price_for(class_id)
	var name := VehicleClass.name_for(class_id)
	if GameState.money < price:
		_deny("Need $%d for the %s" % [price, name])
		return false
	GameState.set_money(GameState.money - price)
	if vehicle_garage.purchase(class_id) == null:
		GameState.set_money(GameState.money + price)
		_deny("The car is unavailable")
		return false
	Sfx.play("cash", -6.0, 0.92)
	if class_id == VehicleClass.DEFAULT_ID:
		GameState.show_toast("Bought used car — $%d" % price)
	else:
		GameState.show_toast("Bought %s — $%d" % [name, price])
	purchased.emit(kind, price)
	return true


## A clean owned car gets the paint bay; any other clean car has nothing to
## sell. Damage always takes priority so a wreck cannot be repainted instead of
## repaired.
func _owned_recovery_available() -> bool:
	return (
		vehicle_garage != null
		and vehicle_garage.owned
		and vehicle_garage.needs_recovery()
	)


## A wrecked owned car cannot be driven into the bay. The player reports it on
## foot, pays the maximum repair quote, and it reappears clean in the lot.
func _recover_owned_vehicle() -> bool:
	if vehicle_garage == null or not vehicle_garage.needs_recovery():
		_deny("No wrecked car to recover")
		return false
	var cost := VehicleGarage.RECOVERY_COST
	if GameState.money < cost:
		_deny("Need $%d for recovery" % cost)
		return false
	GameState.set_money(GameState.money - cost)
	if vehicle_garage.recover() == null:
		GameState.set_money(GameState.money + cost)
		_deny("The car is unavailable")
		return false
	Sfx.play("ui_confirm", -7.0, 0.92)
	GameState.show_toast(
		"Recovered %s — $%d" % [vehicle_garage.owned_display_name(), cost]
	)
	purchased.emit(kind, cost)
	return true


func _repaint_vehicle() -> bool:
	if vehicle_garage == null or not vehicle_garage.owned:
		_deny("Only your own car can be repainted")
		return false
	if GameState.money < REPAINT_PRICE:
		_deny("Need $%d for paint" % REPAINT_PRICE)
		return false
	GameState.set_money(GameState.money - REPAINT_PRICE)
	var paint := vehicle_garage.repaint()
	Sfx.play("cash", -7.0, 0.98)
	GameState.show_toast("Repainted %s — $%d" % [paint.to_lower(), REPAINT_PRICE])
	purchased.emit(kind, REPAINT_PRICE)
	return true


func _repair_vehicle() -> bool:
	if player == null or not player.in_vehicle or not is_instance_valid(player.current_car):
		_deny("Drive a vehicle into the garage")
		return false
	var car := player.current_car
	if car.destroyed:
		_deny("That car is a burnt shell")
		return false
	var cost := repair_cost(car)
	if cost <= 0:
		_deny("Vehicle in good condition")
		return false
	if GameState.money < cost:
		_deny("Need $%d for repairs" % cost)
		return false
	GameState.set_money(GameState.money - cost)
	car.repair_vehicle()
	Sfx.play("ui_confirm", -7.0, 0.94)
	GameState.show_toast("Vehicle repaired — $%d" % cost)
	purchased.emit(kind, cost)
	return true


func _deny(reason: String) -> void:
	Sfx.play("error", -9.0)
	GameState.show_toast(reason)
	interaction_denied.emit(reason)


func _build_visuals() -> void:
	if kind == Kind.GARAGE:
		_build_garage(GARAGE_COLOR)
	elif kind == Kind.CAR_LOT:
		_build_car_lot(CAR_LOT_COLOR)
	else:
		_build_ammo_counter(AMMO_COLOR)
	# Every piece is static and shares a handful of palette materials, so the
	# whole service point collapses to one surface per material and shadow mode.
	MeshBatch.batch_by_material(self, "ServiceBatch")


## All three service points are diegetic now: a sidewalk ammo kiosk, an open
## repair canopy with tools and oil-stained concrete, and a used-car lot with
## painted stalls and lit signage. The purchase logic above is untouched.

func _build_ammo_counter(_color: Color) -> void:
	var concrete := _material(Color("#6F6A5F"), 0.94, 0.0)
	var brick := _material(Color("#463A32"), 0.9, 0.0)
	var paint := _material(Color("#28362F"), 0.52, 0.32)
	var steel := _material(Color("#3B4247"), 0.44, 0.62)
	var wood := _material(Color("#68482C"), 0.74, 0.0)
	var canvas := _material(Color("#314A3C"), 0.95, 0.0)
	var brass := _material(Color("#B99344"), 0.34, 0.72)
	var crate := _material(Color("#4A4A32"), 0.86, 0.0)
	var glass := _glass_material()
	var sign_panel := _material(Color("#1C2721"), 0.55, 0.38)
	var warm := _emissive_material(Color("#FFC983"), 2.2)
	var screen := _emissive_material(Color("#8FE3B4"), 0.9)

	_add_box("Pad", Vector3(4.1, 0.07, 1.85), Vector3(0, 0.035, 0), concrete)
	_add_box("BackWall", Vector3(3.9, 2.6, 0.18), Vector3(0, 1.37, 0.78), brick)
	_add_box("SideWallWest", Vector3(0.18, 2.6, 1.55), Vector3(-1.86, 1.37, -0.02), brick)
	_add_box("SideWallEast", Vector3(0.18, 2.6, 1.55), Vector3(1.86, 1.37, -0.02), brick)
	_add_box("Roof", Vector3(4.15, 0.14, 1.95), Vector3(0, 2.7, 0), steel)
	_add_box("Fascia", Vector3(4.15, 0.44, 0.09), Vector3(0, 2.48, -0.94), paint)
	_add_box("CounterBase", Vector3(3.2, 0.92, 0.5), Vector3(0, 0.5, -0.58), paint)
	_add_box("CounterTop", Vector3(3.36, 0.07, 0.62), Vector3(0, 0.985, -0.58), wood)
	_add_box("CounterKick", Vector3(3.22, 0.12, 0.06), Vector3(0, 0.12, -0.84), steel)

	# Glass display case with cartridge boxes inside.
	_add_box("DisplayBase", Vector3(2.0, 0.08, 0.34), Vector3(0, 1.06, -0.58), wood)
	_add_box("DisplayGlass", Vector3(2.0, 0.5, 0.34), Vector3(0, 1.3, -0.58), glass, false)
	for index in 4:
		_add_box(
			"AmmoBox%d" % index,
			Vector3(0.24, 0.16, 0.2),
			Vector3(-0.72 + index * 0.42, 1.17, -0.58),
			brass if index % 2 == 0 else crate
		)

	# Back shelves and stock.
	for row in 3:
		_add_box(
			"Shelf%d" % row,
			Vector3(3.4, 0.05, 0.26),
			Vector3(0, 1.42 + row * 0.44, 0.55),
			steel
		)
		for column in 6:
			_add_box(
				"Stock%d_%d" % [row, column],
				Vector3(0.3, 0.2, 0.2),
				Vector3(-1.25 + column * 0.5, 1.54 + row * 0.44, 0.55),
				crate if (row + column) % 3 else brass
			)

	# Register and card reader.
	_add_box("Register", Vector3(0.42, 0.26, 0.32), Vector3(1.2, 1.14, -0.52), steel)
	_add_box("RegisterScreen", Vector3(0.24, 0.14, 0.02), Vector3(1.2, 1.21, -0.69), screen)

	# Canvas awning, hanging sign, and warm bulbs over the counter.
	var awning := BoxMesh.new()
	awning.size = Vector3(3.5, 0.05, 1.0)
	_add_mesh_instance(
		"Awning",
		awning,
		Vector3(0, 2.16, -1.34),
		canvas,
		Vector3(-0.27, 0, 0)
	)
	_add_box("SignBoard", Vector3(2.9, 0.62, 0.08), Vector3(0, 2.47, -1.0), sign_panel)
	_add_label("AMMO", Color("#F5D79A"), Vector3(0, 2.47, -1.05), PI, 64)
	_add_box("PriceBoard", Vector3(2.3, 0.34, 0.06), Vector3(0, 2.06, -1.0), sign_panel)
	_add_label("24 ROUNDS  ·  $80", Color("#E9C879"), Vector3(0, 2.065, -1.04), PI, 28)
	for index in 3:
		_add_sphere(
			"StringLight%d" % index,
			0.055,
			Vector3(-1.0 + index, 2.02, -1.2),
			warm,
			8,
			4,
			false
		)
	_add_light(Color("#FFC983"), 1.1, 4.5, Vector3(0, 1.85, -0.9))

	# The kiosk's west wall faces the road and service driveway. A lit poster
	# and a blade sign keep that approach from reading as a featureless black
	# box while the counter still faces the plaza to the north.
	_add_box("WestPoster", Vector3(0.05, 0.82, 1.18), Vector3(-1.97, 1.72, -0.12), sign_panel)
	_add_label(
		"AMMO\n24 ROUNDS  ·  $80",
		Color("#F5D79A"),
		Vector3(-2.01, 1.72, -0.12),
		-PI * 0.5,
		26
	)
	_add_box("WestLightStrip", Vector3(0.05, 0.06, 1.28), Vector3(-1.98, 2.2, -0.12), warm, false)
	_add_box("WestBladePost", Vector3(0.07, 2.2, 0.07), Vector3(-2.28, 1.1, -1.22), steel)
	_add_collision_box(Vector3(0.07, 2.2, 0.07), Vector3(-2.28, 1.1, -1.22))
	_add_box("WestBlade", Vector3(0.05, 0.56, 1.0), Vector3(-2.28, 2.15, -1.22), sign_panel)
	_add_label("AMMO", Color("#F5D79A"), Vector3(-2.32, 2.15, -1.22), -PI * 0.5, 34)
	_add_label("AMMO", Color("#F5D79A"), Vector3(-2.24, 2.15, -1.22), PI * 0.5, 34)

	# Side crates and a bench give the kiosk an occupied footprint.
	_add_box("CrateLarge", Vector3(0.48, 0.52, 0.5), Vector3(2.2, 0.26, 0.3), crate)
	_add_box("CrateSmall", Vector3(0.42, 0.34, 0.4), Vector3(2.2, 0.69, 0.28), wood)
	_add_box("Stool", Vector3(0.36, 0.06, 0.36), Vector3(1.15, 0.56, -1.3), wood)
	_add_box("StoolLeg", Vector3(0.07, 0.54, 0.07), Vector3(1.15, 0.28, -1.3), steel)

	_add_collision_box(Vector3(3.9, 2.6, 0.18), Vector3(0, 1.37, 0.78))
	_add_collision_box(Vector3(0.18, 2.6, 1.55), Vector3(-1.86, 1.37, -0.02))
	_add_collision_box(Vector3(0.18, 2.6, 1.55), Vector3(1.86, 1.37, -0.02))
	_add_collision_box(Vector3(3.36, 0.99, 0.62), Vector3(0, 0.5, -0.58))


func _build_garage(_color: Color) -> void:
	var concrete := _material(Color("#66655E"), 0.93, 0.0)
	var steel := _material(Color("#3E474C"), 0.42, 0.66)
	var dark := _material(Color("#22282B"), 0.66, 0.45)
	var wood := _material(Color("#5C452F"), 0.82, 0.0)
	var tire := _material(Color("#17191A"), 0.92, 0.0)
	var rust := _material(Color("#6E3B26"), 0.78, 0.25)
	var oil := _material(Color("#131517"), 0.28, 0.15)
	var accent := _material(Color("#3E7FA6"), 0.45, 0.5)
	var red := _material(Color("#7A2E27"), 0.55, 0.35)
	var lamp := _emissive_material(Color("#FFF0D2"), 3.0)

	_add_box("BayPad", Vector3(5.9, 0.05, 5.9), Vector3(0, 0.025, 0), concrete)
	_add_cylinder("OilStainA", 0.62, 0.006, Vector3(-0.8, 0.054, 0.9), oil, 16)
	_add_cylinder("OilStainB", 0.38, 0.006, Vector3(0.7, 0.054, -0.6), oil, 14)

	for x: float in [-2.55, 2.55]:
		for z: float in [-2.55, 2.55]:
			_add_box(
				"Post%.0f_%.0f" % [x, z],
				Vector3(0.17, 3.0, 0.17),
				Vector3(x, 1.5, z),
				steel
			)
			_add_collision_box(Vector3(0.17, 3.0, 0.17), Vector3(x, 1.5, z))

	_add_box("Canopy", Vector3(5.7, 0.18, 5.7), Vector3(0, 3.1, 0), dark)
	for side in 4:
		var position := Vector3.ZERO
		var size := Vector3.ZERO
		match side:
			0:
				position = Vector3(0, 2.92, -2.85)
				size = Vector3(5.7, 0.34, 0.1)
			1:
				position = Vector3(0, 2.92, 2.85)
				size = Vector3(5.7, 0.34, 0.1)
			2:
				position = Vector3(-2.85, 2.92, 0)
				size = Vector3(0.1, 0.34, 5.5)
			_:
				position = Vector3(2.85, 2.92, 0)
				size = Vector3(0.1, 0.34, 5.5)
		_add_box("Fascia%d" % side, size, position, steel)

	_add_box("AccentNorth", Vector3(5.7, 0.06, 0.12), Vector3(0, 2.73, -2.9), accent)
	_add_box("AccentWest", Vector3(0.12, 0.06, 5.5), Vector3(-2.9, 2.73, 0), accent)

	# Lit signage on the two approaches: the service driveway arrives from the
	# west, while the plaza walkway arrives from the north.
	_add_box("SignNorth", Vector3(2.9, 0.58, 0.08), Vector3(0, 2.5, -2.92), dark)
	_add_label("GARAGE", Color("#CFE8F4"), Vector3(0, 2.5, -2.97), PI, 58)
	_add_box("SignSouth", Vector3(2.9, 0.58, 0.08), Vector3(0, 2.5, 2.92), dark)
	_add_label("GARAGE", Color("#CFE8F4"), Vector3(0, 2.5, 2.97), 0.0, 58)
	_add_box("SignWest", Vector3(0.08, 0.58, 2.6), Vector3(-2.92, 2.5, -0.7), dark)
	_add_label("REPAIR", Color("#CFE8F4"), Vector3(-2.97, 2.5, -0.7), -PI * 0.5, 52)

	for index in 3:
		_add_box(
			"BayLight%d" % index,
			Vector3(1.25, 0.05, 0.22),
			Vector3(-1.5 + index * 1.5, 2.98, 0),
			lamp,
			false
		)
	_add_light(Color("#FFF0D2"), 1.7, 7.5, Vector3(0, 2.72, 0))

	# East work wall: bench, chest, vice, tools.
	_add_box("Workbench", Vector3(0.55, 0.84, 1.9), Vector3(2.3, 0.45, 0.8), dark)
	_add_box("Worktop", Vector3(0.66, 0.06, 2.0), Vector3(2.3, 0.9, 0.8), steel)
	_add_box("Vice", Vector3(0.22, 0.24, 0.2), Vector3(2.28, 1.04, 1.35), rust)
	_add_box("ToolChest", Vector3(0.52, 1.0, 0.78), Vector3(2.28, 0.5, -0.55), red)
	for drawer in 3:
		_add_box(
			"Drawer%d" % drawer,
			Vector3(0.02, 0.012, 0.62),
			Vector3(2.01, 0.28 + drawer * 0.23, -0.55),
			steel
		)
	_add_box("ToolTray", Vector3(0.4, 0.05, 0.3), Vector3(2.3, 1.16, 0.4), steel)

	# Tire stack and oil drum in the south-east corner.
	for index in 3:
		_add_torus(
			"Tire%d" % index,
			0.17,
			0.34,
			Vector3(2.15, 0.33 + index * 0.28, 2.05),
			tire
		)
	_add_cylinder("OilDrum", 0.3, 0.9, Vector3(-2.15, 0.47, 2.1), rust, 14)
	for band in [-0.28, 0.28]:
		_add_cylinder(
			"DrumRim%.0f" % band,
			0.305,
			0.05,
			Vector3(-2.15, 0.47 + band, 2.1),
			steel,
			14
		)

	# A pegboard with hanging tools and a coiled hose.
	_add_box("Pegboard", Vector3(0.04, 1.2, 1.5), Vector3(2.58, 1.9, 0.8), wood)
	for tool in 3:
		_add_box(
			"PegTool%d" % tool,
			Vector3(0.05, 0.34, 0.08),
			Vector3(2.55, 2.2 - tool * 0.18, 0.3 + tool * 0.42),
			steel
		)

	_add_collision_box(Vector3(0.66, 0.98, 2.0), Vector3(2.3, 0.49, 0.8))
	_add_collision_box(Vector3(0.52, 1.0, 0.78), Vector3(2.28, 0.5, -0.55))


func _build_car_lot(_color: Color) -> void:
	var asphalt := _material(Color("#2E3032"), 0.86, 0.0)
	var paint := _material(Color("#D8D3C2"), 0.72, 0.0)
	var steel := _material(Color("#3A4247"), 0.46, 0.6)
	var dark := _material(Color("#20262A"), 0.58, 0.4)
	var sign_panel := _material(Color("#2A231C"), 0.55, 0.25)
	var warm := _emissive_material(Color("#FFD9A0"), 2.0)
	var trim := _material(Color("#8A6B3C"), 0.45, 0.55)

	# The pad replaces the bright lot glow with worn asphalt and painted stalls.
	_add_box("LotPad", Vector3(4.5, 0.04, 6.0), Vector3(0.35, 0.02, -3.9), asphalt)
	# One marked bay wide enough for the sedan. Two 1.35 m lines made the car
	# look like it was parked on top of the paint.
	for side: float in [-1.0, 1.0]:
		_add_box(
			"StallLine%.0f" % side,
			Vector3(0.07, 0.008, 5.4),
			Vector3(side * 1.25, 0.045, -3.9),
			paint
		)
	_add_box("StallFront", Vector3(2.57, 0.008, 0.07), Vector3(0, 0.045, -6.55), paint)

	# Twin-post lit sign at the south edge of the lot. The header sits above the
	# car roofline so the vehicle and the sign do not fight for the same pixels.
	for side: float in [-1.0, 1.0]:
		_add_box(
			"SignPost%.0f" % side,
			Vector3(0.16, 2.8, 0.16),
			Vector3(side * 1.75, 1.4, 0.35),
			steel
		)
		_add_collision_box(Vector3(0.16, 2.8, 0.16), Vector3(side * 1.75, 1.4, 0.35))
		_add_sphere(
			"LotLamp%.0f" % side,
			0.13,
			Vector3(side * 1.75, 2.94, 0.35),
			warm,
			10,
			5,
			false
		)
	_add_box("SignHeader", Vector3(3.7, 0.86, 0.12), Vector3(0, 2.35, 0.35), sign_panel)
	_add_box("SignTrim", Vector3(3.8, 0.05, 0.14), Vector3(0, 2.8, 0.35), trim)
	_add_box("SignTrimLow", Vector3(3.8, 0.05, 0.14), Vector3(0, 1.9, 0.35), trim)
	_add_label(
		"USED CARS\nFrom $%d" % VEHICLE_PRICE,
		Color("#E8D6AE"),
		Vector3(0, 2.35, 0.28),
		PI,
		42
	)
	_add_label(
		"USED CARS\nFrom $%d" % VEHICLE_PRICE,
		Color("#E8D6AE"),
		Vector3(0, 2.35, 0.42),
		0.0,
		42
	)
	_add_light(Color("#FFD9A0"), 0.9, 5.5, Vector3(0, 2.5, -0.4))

	# A blade sign on the west edge faces the service driveway, so the lot is
	# identifiable on the approach and not only from the plaza.
	_add_box("BladePost", Vector3(0.09, 2.3, 0.09), Vector3(-2.25, 1.15, -1.0), steel)
	_add_collision_box(Vector3(0.09, 2.3, 0.09), Vector3(-2.25, 1.15, -1.0))
	_add_box("BladePanel", Vector3(0.08, 0.62, 1.9), Vector3(-2.25, 2.18, -1.0), sign_panel)
	_add_label(
		"USED CARS  ›",
		Color("#E8D6AE"),
		Vector3(-2.30, 2.18, -1.0),
		-PI * 0.5,
		34
	)
	_add_label(
		"USED CARS  ›",
		Color("#E8D6AE"),
		Vector3(-2.20, 2.18, -1.0),
		PI * 0.5,
		34
	)

	# Low rail around the two side edges; no collision so a bought car can pull
	# out naturally, but it frames the lot from the plaza.
	for side: float in [-1.0, 1.0]:
		for post in 3:
			_add_box(
				"RailPost%.0f_%d" % [side, post],
				Vector3(0.08, 0.72, 0.08),
				Vector3(side * 1.95 + 0.35, 0.36, -6.4 + post * 1.5),
				steel
			)
		_add_box(
			"Rail%.0f" % side,
			Vector3(0.06, 0.06, 4.3),
			Vector3(side * 1.95 + 0.35, 0.62, -3.9),
			steel
		)

	# A small price placard and wheel chock at the front stall.
	_add_box("PriceBoard", Vector3(1.0, 0.56, 0.05), Vector3(-2.45, 0.4, -5.9), sign_panel)
	_add_box("PricePost", Vector3(0.07, 0.7, 0.07), Vector3(-2.45, 0.35, -5.9), steel)
	_add_label(
		"$%d" % VEHICLE_PRICE,
		Color("#E8D6AE"),
		Vector3(-2.45, 0.42, -5.86),
		0.0,
		36
	)
	_add_box("Chock", Vector3(0.5, 0.12, 0.16), Vector3(-0.6, 0.08, -6.1), dark)


func _material(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material


func _glass_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.55, 0.68, 0.7, 0.22)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 0.08
	material.metallic = 0.25
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func _emissive_material(color: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color.darkened(0.7)
	material.roughness = 0.6
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	return material


func _add_box(
	box_name: String,
	size: Vector3,
	position: Vector3,
	material: Material,
	cast_shadow := true
) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.name = box_name
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.position = position
	mesh.material_override = material
	mesh.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if cast_shadow
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	add_child(mesh)
	return mesh


func _add_mesh_instance(
	mesh_name: String,
	mesh_resource: Mesh,
	position: Vector3,
	material: Material,
	rotation := Vector3.ZERO,
	cast_shadow := true
) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.name = mesh_name
	mesh.mesh = mesh_resource
	mesh.position = position
	mesh.rotation = rotation
	mesh.material_override = material
	mesh.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if cast_shadow
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	add_child(mesh)
	return mesh


func _add_cylinder(
	mesh_name: String,
	radius: float,
	height: float,
	position: Vector3,
	material: Material,
	segments := 12,
	rotation := Vector3.ZERO
) -> MeshInstance3D:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = height
	cylinder.radial_segments = segments
	return _add_mesh_instance(mesh_name, cylinder, position, material, rotation)


func _add_torus(
	mesh_name: String,
	inner_radius: float,
	outer_radius: float,
	position: Vector3,
	material: Material
) -> MeshInstance3D:
	var torus := TorusMesh.new()
	torus.inner_radius = inner_radius
	torus.outer_radius = outer_radius
	torus.rings = 14
	torus.ring_segments = 8
	return _add_mesh_instance(mesh_name, torus, position, material)


func _add_sphere(
	mesh_name: String,
	radius: float,
	position: Vector3,
	material: Material,
	segments := 10,
	rings := 5,
	cast_shadow := true
) -> MeshInstance3D:
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = segments
	sphere.rings = rings
	return _add_mesh_instance(
		mesh_name,
		sphere,
		position,
		material,
		Vector3.ZERO,
		cast_shadow
	)


func _add_collision_box(size: Vector3, position: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = position
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	add_child(body)


func _add_label(
	text: String,
	color: Color,
	position: Vector3,
	yaw := 0.0,
	font_size := 40
) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = font_size
	label.pixel_size = 0.005
	label.outline_size = 12
	label.outline_modulate = Color(0.03, 0.03, 0.03, 0.9)
	label.modulate = color
	label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	label.double_sided = false
	label.rotation.y = yaw
	label.position = position
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(label)


func _add_light(color: Color, energy: float, range_value: float, position: Vector3) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = range_value
	light.omni_attenuation = 1.15
	light.shadow_enabled = false
	light.position = position
	add_child(light)
