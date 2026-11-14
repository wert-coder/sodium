class_name CameraRig
extends Node3D
## Third-person orbit camera. Yaw lives on this node, pitch on the SpringArm3D.

const MIN_PITCH := -1.2
const MAX_PITCH := 0.4
const FOOT_DISTANCE := 5.5
const DRIVE_DISTANCE := 7.5
const SENSITIVITY := 0.0025

@onready var spring_arm: SpringArm3D = $SpringArm3D

var pitch := -0.22


func _ready() -> void:
	spring_arm.rotation.x = pitch
	spring_arm.spring_length = FOOT_DISTANCE


## Called by the player while the mouse is captured.
func apply_look(relative: Vector2) -> void:
	rotate_y(-relative.x * SENSITIVITY)
	pitch = clampf(pitch - relative.y * SENSITIVITY, MIN_PITCH, MAX_PITCH)
	spring_arm.rotation.x = pitch


## Pull the camera back a little while driving.
func set_driving(driving: bool) -> void:
	var target_length := DRIVE_DISTANCE if driving else FOOT_DISTANCE
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(spring_arm, "spring_length", target_length, 0.25)
