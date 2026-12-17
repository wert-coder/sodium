class_name VehicleGarage
extends Node3D
## Owns the player's purchased vehicle and its persisted state.
##
## The slice sells one used sedan from the lot beside the repair bay. Ownership,
## paint, and condition are saved; the car itself always returns to the lot on
## load so persistence never depends on an arbitrary street position. The repair
## bay still works on whichever vehicle the player is driving.

const VEHICLE_ID := "marrow_4door"
const DISPLAY_NAME := "Marrow 4-door"
const PLATE := "SOD 250"
const DEFAULT_COLOR := Color("#B25B3E")
const PAINT_NAMES := ["Copper", "Graphite", "Teal", "Ivory", "Gold", "Midnight"]
const PAINT_COLORS := [
	Color("#B25B3E"),
	Color("#3A3F45"),
	Color("#2E6F6B"),
	Color("#D8D2C4"),
	Color("#C79A3B"),
	Color("#2C3B57"),
]
const MAX_CONDITION := 100.0
## A wrecked owned car cannot be driven into the bay. Recovery pays the maximum
## repair quote ($150) and returns the car to the lot in clean condition.
const RECOVERY_COST := 150
const CarScene := preload("res://scenes/vehicles/car.tscn")

var owned := false
## Class of the owned car. Legacy saves that only carry `marrow_4door` load as
## the sedan, and every class shares the same lot spawn and recovery rules.
var owned_class := VehicleClass.DEFAULT_ID
var spawn_position := Vector3.ZERO
var spawn_yaw := 0.0
var stored_condition := MAX_CONDITION
var stored_zone_damage := {
	"front": 0.0,
	"rear": 0.0,
	"left": 0.0,
	"right": 0.0,
}
## True when the owned car was destroyed. The shell stays in the world until it
## is recovered at the bay or a save is loaded, and no new car spawns while the
## wreck is waiting.
var wrecked := false
var body_color := DEFAULT_COLOR
var paint_index := 0
var owned_car: Car = null


func _ready() -> void:
	add_to_group("vehicle_garage")


## Sets the lot spot where a purchased or loaded car appears.
func setup(spawn_point: Vector3, yaw := 0.0) -> void:
	spawn_position = spawn_point
	spawn_yaw = yaw


## Completes a purchase. The service point has already collected payment and
## rolls the money back if this returns null. The no-argument call keeps the
## original sedan contract used by older saves and tests.
func purchase(class_id := VehicleClass.DEFAULT_ID) -> Car:
	if owned:
		return owned_car
	owned = true
	owned_class = VehicleClass.resolve(class_id)
	wrecked = false
	stored_condition = MAX_CONDITION
	_clear_stored_damage()
	body_color = DEFAULT_COLOR
	paint_index = 0
	var car := spawn_owned_car()
	if car == null:
		owned = false
	return car


func owned_vehicle_id() -> String:
	return VehicleClass.vehicle_id_for(owned_class)


func owned_display_name() -> String:
	return VehicleClass.name_for(owned_class)


## Spawns the owned car when it is not already in the world. The car is set up
## before it enters the tree so its paint and condition are right on frame one.
func spawn_owned_car() -> Car:
	if not owned or wrecked:
		return null
	if is_instance_valid(owned_car):
		return owned_car
	var car := CarScene.instantiate() as Car
	if car == null:
		return null
	car.name = "OwnedCar"
	car.vehicle_class = owned_class
	car.body_color = body_color
	car.condition = stored_condition
	car.plate_text = PLATE
	car.add_to_group("owned_car")
	add_child(car)
	car.restore_damage_state(stored_condition, stored_zone_damage)
	car.global_position = spawn_position
	car.rotation.y = spawn_yaw
	car.wrecked.connect(_on_owned_wrecked)
	owned_car = car
	return car


## Cycles the owned car through the garage palette and applies the paint
## immediately. Returns the new paint name for the service toast.
func repaint() -> String:
	paint_index = (paint_index + 1) % PAINT_COLORS.size()
	body_color = PAINT_COLORS[paint_index]
	if is_instance_valid(owned_car):
		owned_car.set_body_color(body_color)
	return paint_name()


func paint_name() -> String:
	return PAINT_NAMES[clampi(paint_index, 0, PAINT_NAMES.size() - 1)]


## Removes the owned car from the world while keeping its condition for the
## next spawn. Removing before queue_free updates the group and map immediately.
func despawn_owned_car() -> void:
	if not is_instance_valid(owned_car):
		owned_car = null
		return
	stored_condition = owned_car.condition
	stored_zone_damage = owned_car.directional_damage()
	if owned_car.destroyed:
		wrecked = true
	remove_child(owned_car)
	owned_car.queue_free()
	owned_car = null


func current_condition() -> float:
	if is_instance_valid(owned_car):
		stored_condition = owned_car.condition
	return stored_condition


func current_zone_damage() -> Dictionary:
	if is_instance_valid(owned_car):
		stored_zone_damage = owned_car.directional_damage()
	return stored_zone_damage.duplicate()


## True when the owned car cannot be driven into the bay: destroyed in place,
## or already towed away after a save/load. The garage can always recover it.
func needs_recovery() -> bool:
	if not owned:
		return false
	if wrecked:
		return true
	return (
		is_instance_valid(owned_car)
		and (owned_car.destroyed or owned_car.condition <= 0.0)
	)


## Returns a wrecked owned car to the lot in clean condition. The caller owns
## the payment; this only swaps the shell for a repaired car.
func recover() -> Car:
	if not owned:
		return null
	despawn_owned_car()
	wrecked = false
	stored_condition = MAX_CONDITION
	_clear_stored_damage()
	return spawn_owned_car()


func _on_owned_wrecked() -> void:
	if not is_instance_valid(owned_car):
		return
	wrecked = true
	stored_condition = 0.0
	stored_zone_damage = owned_car.directional_damage()
	GameState.show_toast("%s wrecked — recover at the garage" % owned_display_name())


func _clear_stored_damage() -> void:
	for zone in stored_zone_damage.keys():
		stored_zone_damage[zone] = 0.0


func get_save_data() -> Dictionary:
	return {
		"owned": owned,
		"vehicle_id": owned_vehicle_id(),
		"class": owned_class,
		"condition": current_condition(),
		"damage": current_zone_damage(),
		"wrecked": wrecked,
		"color": [body_color.r, body_color.g, body_color.b],
		"paint_index": paint_index,
		"plate": PLATE,
	}


func load_save_data(data: Dictionary) -> void:
	despawn_owned_car()
	owned = bool(data.get("owned", false))
	owned_class = _read_class(data)
	stored_condition = clampf(
		float(data.get("condition", MAX_CONDITION)),
		0.0,
		MAX_CONDITION
	)
	stored_zone_damage = _read_zone_damage(data.get("damage", {}))
	wrecked = bool(data.get("wrecked", stored_condition <= 0.0))
	if wrecked:
		stored_condition = 0.0
	body_color = _read_color(data.get("color", []))
	paint_index = _read_paint_index(data.get("paint_index", -1))
	if paint_index >= 0:
		body_color = PAINT_COLORS[paint_index]
	if owned and not wrecked:
		spawn_owned_car()


func _read_class(data: Dictionary) -> String:
	var saved_class := str(data.get("class", ""))
	if VehicleClass.CLASSES.has(saved_class):
		return saved_class
	var saved_id := str(data.get("vehicle_id", ""))
	if not saved_id.is_empty():
		return VehicleClass.class_for_vehicle_id(saved_id)
	return VehicleClass.DEFAULT_ID


func _read_zone_damage(value: Variant) -> Dictionary:
	var zones := {
		"front": 0.0,
		"rear": 0.0,
		"left": 0.0,
		"right": 0.0,
	}
	if typeof(value) != TYPE_DICTIONARY:
		return zones
	var saved := value as Dictionary
	for zone in zones.keys():
		var raw: Variant = saved.get(zone, 0.0)
		if typeof(raw) == TYPE_INT or typeof(raw) == TYPE_FLOAT:
			zones[zone] = clampf(float(raw), 0.0, 100.0)
	return zones


func _read_paint_index(value: Variant) -> int:
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		var index := int(value)
		if index >= 0 and index < PAINT_COLORS.size():
			return index
		return 0
	# Older saves only carry RGB; snap the nearest palette entry so the next
	# repaint starts from a named colour instead of an arbitrary offset.
	var best := 0
	var best_distance := INF
	for index in PAINT_COLORS.size():
		var target: Color = PAINT_COLORS[index]
		var dr := body_color.r - target.r
		var dg := body_color.g - target.g
		var db := body_color.b - target.b
		var distance := dr * dr + dg * dg + db * db
		if distance < best_distance:
			best_distance = distance
			best = index
	return best


func _read_color(value: Variant) -> Color:
	if typeof(value) != TYPE_ARRAY:
		return DEFAULT_COLOR
	var channels := value as Array
	if channels.size() < 3:
		return DEFAULT_COLOR
	return Color(
		clampf(float(channels[0]), 0.0, 1.0),
		clampf(float(channels[1]), 0.0, 1.0),
		clampf(float(channels[2]), 0.0, 1.0)
	)
