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

const AMMO_COLOR := Color("#F5C451")
const GARAGE_COLOR := Color("#7CC7FF")
const CAR_LOT_COLOR := Color("#E0A458")

var kind := Kind.AMMO
var player: PlayerController = null
var hud: HUD = null
var vehicle_garage: VehicleGarage = null

var _inside := false
var _last_prompt := ""


func _ready() -> void:
	add_to_group("service_points")
	_build_visuals()
	set_process(true)


func setup(
	player_ref: PlayerController,
	hud_ref: HUD,
	garage_ref: VehicleGarage = null
) -> void:
	player = player_ref
	hud = hud_ref
	vehicle_garage = garage_ref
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
	match kind:
		Kind.AMMO:
			_buy_ammo()
		Kind.GARAGE:
			_repair_vehicle()
		Kind.CAR_LOT:
			_buy_vehicle()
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
			return "Owned car — %s" % VehicleGarage.DISPLAY_NAME
		if player != null and player.in_vehicle:
			return "Used car lot — step out to buy"
		return "{interact} — Buy used car ($%d)" % VEHICLE_PRICE

	if kind == Kind.AMMO:
		if player == null or player.firearm == null:
			return ""
		if not can_sell_ammo():
			return _ammo_full_reason()
		return "{interact} — Buy %d rounds ($%d)" % [AMMO_ROUNDS, AMMO_PRICE]

	if player == null or not player.in_vehicle or not is_instance_valid(player.current_car):
		return "Garage — drive a vehicle in"
	var car := player.current_car
	if not car.needs_repair():
		return "Vehicle in good condition"
	return "{interact} — Repair (%d%%) $%d" % [int(round(car.condition)), repair_cost(car)]


## Cost scales with missing condition and rounds to $10 so the prompt stays
## readable. A full repair is always worth roughly one mission payout.
static func repair_cost(car: Vehicle) -> int:
	if car == null or not car.needs_repair():
		return 0
	var missing := Vehicle.MAX_CONDITION - car.condition
	var raw := maxf(float(REPAIR_BASE), missing * REPAIR_RATE)
	return int(ceil(raw / float(REPAIR_STEP))) * REPAIR_STEP


func _buy_ammo() -> bool:
	if player == null or player.firearm == null:
		return false
	if not can_sell_ammo():
		_deny(_ammo_full_reason())
		return false
	if GameState.money < AMMO_PRICE:
		_deny("Need $%d for %d rounds" % [AMMO_PRICE, AMMO_ROUNDS])
		return false
	GameState.set_money(GameState.money - AMMO_PRICE)
	player.firearm.add_reserve(AMMO_ROUNDS)
	Sfx.play("cash", -6.0, 0.96)
	GameState.show_toast("Bought %d rounds — $%d" % [AMMO_ROUNDS, AMMO_PRICE])
	purchased.emit(kind, AMMO_PRICE)
	return true


func _buy_vehicle() -> bool:
	if vehicle_garage == null:
		return false
	if player == null or player.dead:
		return false
	if vehicle_garage.owned:
		_deny("You already own the car")
		return false
	if player.in_vehicle:
		_deny("Step out to buy the car")
		return false
	if GameState.money < VEHICLE_PRICE:
		_deny("Need $%d for the car" % VEHICLE_PRICE)
		return false
	GameState.set_money(GameState.money - VEHICLE_PRICE)
	if vehicle_garage.purchase() == null:
		GameState.set_money(GameState.money + VEHICLE_PRICE)
		_deny("The car is unavailable")
		return false
	Sfx.play("cash", -6.0, 0.92)
	GameState.show_toast("Bought used car — $%d" % VEHICLE_PRICE)
	purchased.emit(kind, VEHICLE_PRICE)
	return true


func _repair_vehicle() -> bool:
	if player == null or not player.in_vehicle or not is_instance_valid(player.current_car):
		_deny("Drive a vehicle into the garage")
		return false
	var car := player.current_car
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


func _build_ammo_counter(color: Color) -> void:
	var material := _emissive_material(color, 0.45)
	_add_box("Counter", Vector3(3.0, 1.0, 1.2), Vector3(0.0, 0.5, 0.0), material)
	_add_box("CounterTop", Vector3(3.3, 0.12, 1.45), Vector3(0.0, 1.06, 0.0), material)
	_add_box("Post", Vector3(0.12, 2.4, 0.12), Vector3(-1.3, 1.2, 0.45), material)
	_add_box("Sign", Vector3(2.8, 0.8, 0.12), Vector3(0.0, 2.25, 0.45), material)
	_add_label("AMMO\n24 rounds — $%d" % AMMO_PRICE, color, Vector3(0.0, 2.9, 0.45))
	_add_light(color)


func _build_garage(color: Color) -> void:
	var pad_material := _emissive_material(color, 0.22)
	var frame_material := _emissive_material(color, 0.8)
	_add_box("Pad", Vector3(5.4, 0.04, 5.4), Vector3(0.0, 0.02, 0.0), pad_material)
	_add_box("WestPost", Vector3(0.16, 2.6, 0.16), Vector3(-2.6, 1.3, -2.6), frame_material)
	_add_box("EastPost", Vector3(0.16, 2.6, 0.16), Vector3(2.6, 1.3, -2.6), frame_material)
	_add_box("Header", Vector3(5.4, 0.16, 0.16), Vector3(0.0, 2.6, -2.6), frame_material)
	_add_label("GARAGE\nvehicle repair", color, Vector3(0.0, 3.0, -2.6))
	_add_light(color)


func _build_car_lot(color: Color) -> void:
	var pad_material := _emissive_material(color, 0.18)
	var frame_material := _emissive_material(color, 0.65)
	# The flat pad and stall lines sit just above the plaza paving.
	_add_box("LotPad", Vector3(5.0, 0.02, 6.4), Vector3(0.0, 0.005, -3.8), pad_material)
	_add_box("StallLineWest", Vector3(0.08, 0.03, 6.0), Vector3(-2.3, 0.015, -3.8), frame_material)
	_add_box("StallLineEast", Vector3(0.08, 0.03, 6.0), Vector3(2.3, 0.015, -3.8), frame_material)
	_add_box("WestPost", Vector3(0.12, 2.3, 0.12), Vector3(-1.5, 1.15, 0.0), frame_material)
	_add_box("EastPost", Vector3(0.12, 2.3, 0.12), Vector3(1.5, 1.15, 0.0), frame_material)
	_add_box("Header", Vector3(3.2, 0.14, 0.14), Vector3(0.0, 2.3, 0.0), frame_material)
	_add_label(
		"USED CARS\n%s — $%d" % [VehicleGarage.DISPLAY_NAME, VEHICLE_PRICE],
		color,
		Vector3(0.0, 2.75, 0.0)
	)
	_add_light(color)


func _emissive_material(color: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color.darkened(0.65)
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	return material


func _add_box(
	box_name: String,
	size: Vector3,
	position: Vector3,
	material: StandardMaterial3D
) -> void:
	var mesh := MeshInstance3D.new()
	mesh.name = box_name
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.position = position
	mesh.material_override = material
	add_child(mesh)


func _add_label(text: String, color: Color, position: Vector3) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 40
	label.pixel_size = 0.005
	label.outline_size = 8
	label.modulate = color
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = position
	add_child(label)


func _add_light(color: Color) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 0.65
	light.omni_range = 6.0
	light.position.y = 2.2
	add_child(light)
