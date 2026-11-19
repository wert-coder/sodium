class_name Car
extends CharacterBody3D
## Arcade vehicle: scalar speed, speed-sensitive steering, gravity for ground contact.
## Only reads input while a driver is set; ambient traffic uses its own script.

const TOP_SPEED := 22.0
const ACCELERATION := 12.0
const BRAKE_FORCE := 25.0
const TURN_SPEED := 1.8

@export var body_color := Color(0.62, 0.14, 0.16)

var driver := false
var speed := 0.0
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)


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


func set_driver(value: bool) -> void:
	driver = value
	if driver:
		Sfx.start_engine()
	else:
		Sfx.stop_engine()
		speed = 0.0
		velocity = Vector3.ZERO


func _physics_process(delta: float) -> void:
	if not driver:
		return

	var throttle := Input.get_action_strength("accelerate") - Input.get_action_strength("brake_reverse")
	var steer := Input.get_action_strength("move_left") - Input.get_action_strength("move_right")

	var target_speed := throttle * TOP_SPEED
	var rate := ACCELERATION if absf(target_speed) > 0.1 else BRAKE_FORCE
	speed = move_toward(speed, target_speed, rate * delta)

	if absf(speed) > 0.1:
		var speed_factor := clampf(absf(speed) / 6.0, 0.0, 1.0)
		var reverse_sign := 1.0 if speed > 0.0 else -1.0
		rotation.y += steer * TURN_SPEED * speed_factor * reverse_sign * delta

	var forward := -global_transform.basis.z
	velocity.x = forward.x * speed
	velocity.z = forward.z * speed
	velocity.y -= gravity * delta
	move_and_slide()
	Sfx.update_engine(clampf(absf(speed) / TOP_SPEED, 0.0, 1.0))


func _exit_tree() -> void:
	if driver:
		Sfx.stop_engine()
