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
const CarScene := preload("res://scenes/vehicles/car.tscn")

var owned := false
var spawn_position := Vector3.ZERO
var spawn_yaw := 0.0
var stored_condition := MAX_CONDITION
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
## rolls the money back if this returns null.
func purchase() -> Car:
	if owned:
		return owned_car
	owned = true
	stored_condition = MAX_CONDITION
	body_color = DEFAULT_COLOR
	paint_index = 0
	var car := spawn_owned_car()
	if car == null:
		owned = false
	return car


## Spawns the owned car when it is not already in the world. The car is set up
## before it enters the tree so its paint and condition are right on frame one.
func spawn_owned_car() -> Car:
	if not owned:
		return null
	if is_instance_valid(owned_car):
		return owned_car
	var car := CarScene.instantiate() as Car
	if car == null:
		return null
	car.name = "OwnedCar"
	car.body_color = body_color
	car.condition = stored_condition
	car.plate_text = PLATE
	car.add_to_group("owned_car")
	add_child(car)
	car.global_position = spawn_position
	car.rotation.y = spawn_yaw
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
	remove_child(owned_car)
	owned_car.queue_free()
	owned_car = null


func current_condition() -> float:
	if is_instance_valid(owned_car):
		stored_condition = owned_car.condition
	return stored_condition


func get_save_data() -> Dictionary:
	return {
		"owned": owned,
		"vehicle_id": VEHICLE_ID,
		"condition": current_condition(),
		"color": [body_color.r, body_color.g, body_color.b],
		"paint_index": paint_index,
		"plate": PLATE,
	}


func load_save_data(data: Dictionary) -> void:
	despawn_owned_car()
	owned = bool(data.get("owned", false))
	stored_condition = clampf(
		float(data.get("condition", MAX_CONDITION)),
		0.0,
		MAX_CONDITION
	)
	body_color = _read_color(data.get("color", []))
	paint_index = _read_paint_index(data.get("paint_index", -1))
	if paint_index >= 0:
		body_color = PAINT_COLORS[paint_index]
	if owned:
		spawn_owned_car()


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
