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
const DEFAULT_COLOR := Color("#B25B3E")
const MAX_CONDITION := 100.0
const CarScene := preload("res://scenes/vehicles/car.tscn")

var owned := false
var spawn_position := Vector3.ZERO
var spawn_yaw := 0.0
var stored_condition := MAX_CONDITION
var body_color := DEFAULT_COLOR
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
	add_child(car)
	car.global_position = spawn_position
	car.rotation.y = spawn_yaw
	owned_car = car
	return car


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
	if owned:
		spawn_owned_car()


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
