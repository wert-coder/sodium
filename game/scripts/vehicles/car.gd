class_name Car
extends Vehicle
## Parked arcade vehicle. Driving behaviour lives in [Vehicle]; this script only
## applies the paint colour and registers the car for enter/exit lookup.

@export var body_color := Color(0.62, 0.14, 0.16)


func _ready() -> void:
	add_to_group("cars")
	collision_layer = 4
	collision_mask = 15
	_apply_paint()


func _apply_paint() -> void:
	var body := get_node_or_null("Visual/Body") as MeshInstance3D
	if body == null:
		return
	var material := StandardMaterial3D.new()
	material.albedo_color = body_color
	material.metallic = 0.35
	material.roughness = 0.35
	body.material_override = material
