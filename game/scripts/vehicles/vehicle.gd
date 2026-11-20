class_name Vehicle
extends CharacterBody3D
## Shared arcade driving for parked cars and stolen traffic.
##
## Subclasses own their visuals, collision layers, and AI. The base class owns
## the player-driven loop: throttle, steering, gravity, and engine audio. A
## vehicle only reads input while `driver` is true, so ambient traffic can share
## the same body without accidentally responding to the player.

const TOP_SPEED := 22.0
const ACCELERATION := 12.0
const BRAKE_FORCE := 25.0
const TURN_SPEED := 1.8

var driver := false
var speed := 0.0
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)


## Called by the player controller after it has moved the camera into the car.
## Traffic overrides this to leave the AI graph and eject its driver.
func set_driver(value: bool) -> void:
	if driver == value:
		return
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
	_drive(delta)


## Player-driven arcade physics. Kept here so a parked car and a stolen traffic
## car cannot drift apart in feel or handling.
func _drive(delta: float) -> void:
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
