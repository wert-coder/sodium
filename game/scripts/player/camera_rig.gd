class_name CameraRig
extends Node3D
## Third-person orbit camera that shoulders into a first-person view when the
## pistol is drawn. Yaw lives on this node, pitch on the SpringArm3D.
## Sensitivity, invert-Y, and FOV come from the CameraSettings autoload.

const MIN_PITCH := -1.2
const MAX_PITCH := 0.4
const FP_MIN_PITCH := -1.35
const FP_MAX_PITCH := 1.35
const FOOT_DISTANCE := 5.5
const DRIVE_DISTANCE := 7.5
const BASE_SENSITIVITY := 0.0025
const AIM_SENSITIVITY_SCALE := 0.62
const STICK_YAW_SPEED := 2.8
const STICK_PITCH_SPEED := 2.0
const VIEW_BLEND_TIME := 0.13
const FP_EYE_OFFSET := -0.30
const AIM_FOV := 55.0
const FOV_RESPONSE := 14.0
const SPRINT_FOV_BOOST := 4.0

@onready var spring_arm: SpringArm3D = $SpringArm3D
@onready var camera: Camera3D = $SpringArm3D/Camera3D

var pitch := -0.22
var _recoil_pitch := 0.0
var _recoil_yaw := 0.0
var _base_fov := 70.0
var _fov := 70.0
var _first_person := false
var _aiming := false
var _driving := false
var _view_blend := 0.0
var _sprint_blend := 0.0


func _ready() -> void:
	spring_arm.rotation.x = pitch
	spring_arm.spring_length = FOOT_DISTANCE
	_base_fov = CameraSettings.get_fov()
	_fov = _base_fov
	camera.fov = _base_fov
	CameraSettings.changed.connect(_on_camera_setting_changed)
	_apply_camera_settings()


func _process(delta: float) -> void:
	if camera == null:
		return
	_update_view(delta)
	if absf(_recoil_pitch) > 0.0001 or absf(_recoil_yaw) > 0.0001:
		_recoil_pitch = move_toward(_recoil_pitch, 0.0, delta * 0.22)
		_recoil_yaw = move_toward(_recoil_yaw, 0.0, delta * 0.12)
		camera.rotation.x = _recoil_pitch
		camera.rotation.y = _recoil_yaw
	elif camera.rotation != Vector3.ZERO:
		camera.rotation = Vector3.ZERO


## Blends the spring arm and camera between the third-person trail and a
## first-person eye view. Driving always keeps the chase camera.
func _update_view(delta: float) -> void:
	var target := 1.0 if _first_person and not _driving else 0.0
	_view_blend = move_toward(_view_blend, target, delta / VIEW_BLEND_TIME)
	var distance := DRIVE_DISTANCE if _driving else FOOT_DISTANCE
	spring_arm.spring_length = lerpf(distance, 0.0, _view_blend)
	camera.position.y = FP_EYE_OFFSET * _view_blend
	var want_fov := _base_fov
	if _aiming:
		want_fov = minf(_base_fov, AIM_FOV)
	else:
		want_fov += SPRINT_FOV_BOOST * _sprint_blend
	_fov = lerpf(_fov, want_fov, 1.0 - exp(-FOV_RESPONSE * delta))
	camera.fov = _fov


## True while the camera is requested to sit at the player's eye. Driving
## temporarily overrides the request so the chase camera stays readable.
func is_first_person() -> bool:
	return _first_person and not _driving


## 0–1 blend used by the firearm controller to swap the world gun for the
## first-person viewmodel only after the camera has moved in.
func view_blend() -> float:
	return _view_blend


## Kept for the firearm/tests that predate the full first-person mode.
func ads_progress() -> float:
	return _view_blend


func is_aiming() -> bool:
	return _aiming


## Precision multiplier applied to look input while the pistol is aimed.
func aim_sensitivity_scale() -> float:
	return AIM_SENSITIVITY_SCALE if _aiming else 1.0


func set_first_person(value: bool) -> void:
	_first_person = value


func set_aiming(value: bool) -> void:
	_aiming = value


## Short camera kick for firearm feedback; it decays independently of the
## player's look pitch so the reticle settles back where it started.
func add_recoil(pitch_kick: float, yaw_kick: float) -> void:
	_recoil_pitch = clampf(_recoil_pitch + pitch_kick, -0.06, 0.06)
	_recoil_yaw = clampf(_recoil_yaw + yaw_kick, -0.04, 0.04)
	if camera != null:
		camera.rotation.x = _recoil_pitch
		camera.rotation.y = _recoil_yaw


## Called by the player while the mouse is captured.
func apply_look(relative: Vector2) -> void:
	var sensitivity := BASE_SENSITIVITY * CameraSettings.get_mouse_sensitivity()
	if _aiming:
		sensitivity *= AIM_SENSITIVITY_SCALE
	rotate_y(-relative.x * sensitivity)
	var pitch_delta := relative.y * sensitivity
	if CameraSettings.is_inverted_y():
		pitch_delta = -pitch_delta
	var limits := _pitch_limits()
	pitch = clampf(pitch - pitch_delta, limits.x, limits.y)
	spring_arm.rotation.x = pitch


## Right-stick look. `relative` is the deadzoned stick vector per frame, so the
## angular speed is scaled by delta and by the shared sensitivity setting.
func apply_stick_look(relative: Vector2, delta: float) -> void:
	var sensitivity := CameraSettings.get_mouse_sensitivity()
	if _aiming:
		sensitivity *= AIM_SENSITIVITY_SCALE
	rotate_y(-relative.x * STICK_YAW_SPEED * sensitivity * delta)
	var pitch_delta := relative.y * STICK_PITCH_SPEED * sensitivity * delta
	if CameraSettings.is_inverted_y():
		pitch_delta = -pitch_delta
	var limits := _pitch_limits()
	pitch = clampf(pitch - pitch_delta, limits.x, limits.y)
	spring_arm.rotation.x = pitch


## First person needs a symmetric look range; the third-person orbit keeps its
## shallow arc so the camera does not dive under the street.
func _pitch_limits() -> Vector2:
	if is_first_person():
		return Vector2(FP_MIN_PITCH, FP_MAX_PITCH)
	return Vector2(MIN_PITCH, MAX_PITCH)


## Pulls the camera back while driving. Aim has priority when both are active.
func set_driving(driving: bool) -> void:
	_driving = driving


## 0–1 sprint blend used for a subtle FOV widening at top speed.
func set_sprint_blend(value: float) -> void:
	_sprint_blend = clampf(value, 0.0, 1.0)


func _on_camera_setting_changed(key: String, _value: Variant) -> void:
	if key == "fov":
		_apply_camera_settings()


func _apply_camera_settings() -> void:
	_base_fov = CameraSettings.get_fov()
	if camera == null:
		return
	_fov = minf(_base_fov, AIM_FOV) if _aiming else _base_fov
	camera.fov = _fov
