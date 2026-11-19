class_name CameraRig
extends Node3D
## Third-person orbit camera. Yaw lives on this node, pitch on the SpringArm3D.
## Sensitivity, invert-Y, and FOV come from the CameraSettings autoload.

const MIN_PITCH := -1.2
const MAX_PITCH := 0.4
const FOOT_DISTANCE := 5.5
const DRIVE_DISTANCE := 7.5
const BASE_SENSITIVITY := 0.0025
const STICK_YAW_SPEED := 2.8
const STICK_PITCH_SPEED := 2.0

@onready var spring_arm: SpringArm3D = $SpringArm3D
@onready var camera: Camera3D = $SpringArm3D/Camera3D

var pitch := -0.22


func _ready() -> void:
	spring_arm.rotation.x = pitch
	spring_arm.spring_length = FOOT_DISTANCE
	CameraSettings.changed.connect(_on_camera_setting_changed)
	_apply_camera_settings()


## Called by the player while the mouse is captured.
func apply_look(relative: Vector2) -> void:
	var sensitivity := BASE_SENSITIVITY * CameraSettings.get_mouse_sensitivity()
	rotate_y(-relative.x * sensitivity)
	var pitch_delta := relative.y * sensitivity
	if CameraSettings.is_inverted_y():
		pitch_delta = -pitch_delta
	pitch = clampf(pitch - pitch_delta, MIN_PITCH, MAX_PITCH)
	spring_arm.rotation.x = pitch


## Right-stick look. `relative` is the deadzoned stick vector per frame, so the
## angular speed is scaled by delta and by the shared sensitivity setting.
func apply_stick_look(relative: Vector2, delta: float) -> void:
	var sensitivity := CameraSettings.get_mouse_sensitivity()
	rotate_y(-relative.x * STICK_YAW_SPEED * sensitivity * delta)
	var pitch_delta := relative.y * STICK_PITCH_SPEED * sensitivity * delta
	if CameraSettings.is_inverted_y():
		pitch_delta = -pitch_delta
	pitch = clampf(pitch - pitch_delta, MIN_PITCH, MAX_PITCH)
	spring_arm.rotation.x = pitch


## Pull the camera back a little while driving.
func set_driving(driving: bool) -> void:
	var target_length := DRIVE_DISTANCE if driving else FOOT_DISTANCE
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(spring_arm, "spring_length", target_length, 0.25)


func _on_camera_setting_changed(key: String, _value: Variant) -> void:
	if key == "fov":
		_apply_camera_settings()


func _apply_camera_settings() -> void:
	if camera != null:
		camera.fov = CameraSettings.get_fov()
