class_name CameraRig
extends Node3D
## Third-person orbit camera that shoulders into a first-person view when the
## pistol is drawn. Yaw lives on this node, pitch on the SpringArm3D.
## Sensitivity, invert-Y, and FOV come from the CameraSettings autoload.

const MIN_PITCH := -1.2
## Third person used to stop at 23 degrees of upward look, which made the sky
## and the upper storeys unreachable. The spring arm shortens against the
## street, so 63 degrees still frames the city instead of diving through it.
const MAX_PITCH := 1.10
const FP_MIN_PITCH := -1.35
const FP_MAX_PITCH := 1.35
const FOOT_DISTANCE := 5.5
## Second person is a close over-the-shoulder chase: near enough to read the
## body and the pistol, far enough that the camera still shows the street.
const SHOULDER_DISTANCE := 2.45
const SHOULDER_HEIGHT := 1.36
const DRIVE_DISTANCE := 8.0
const BASE_SENSITIVITY := 0.0025
const AIM_SENSITIVITY_SCALE := 0.62
const STICK_YAW_SPEED := 2.8
const STICK_PITCH_SPEED := 2.0
const VIEW_BLEND_TIME := 0.20
const FP_EYE_OFFSET := -0.30
const AIM_FOV := 55.0
const FOV_RESPONSE := 14.0
const SPRINT_FOV_BOOST := 4.0
const TURN_LEAN_LIMIT := 0.038
const STRAFE_LEAN_LIMIT := 0.020
const LEAN_RESPONSE := 7.0
## Doorway tuck: pull the chase camera in and down a touch while the body
## crosses a shop/office threshold, so the lintel and reveal cannot clip it.
const DOORWAY_PULL := 0.75
const DOORWAY_DROP := 0.10
## Driving feel: a speed-scaled FOV stretch, a slightly longer chase arm, and a
## short decaying shake on impacts. All three are cosmetic; none change vehicle
## physics or steering.
const DRIVE_FOV_BOOST := 10.0
const DRIVE_ARM_STRETCH := 1.6
const IMPACT_SHAKE_DECAY := 2.1
const IMPACT_SHAKE_MAX := 0.85
## A slight over-the-shoulder offset while aiming, plus a flatter base pitch,
## keeps the body clear of the crosshair without pushing the normal chase view
## off-centre.
const SHOULDER_OFFSET := 0.58
const BASE_PITCH := -0.16

## View modes match the save format: 0 = third, 1 = first (the historical
## override value), and 2 = the closer shoulder view added for QC.
enum View { THIRD, FIRST, SHOULDER }

@onready var spring_arm: SpringArm3D = $SpringArm3D
@onready var camera: Camera3D = $SpringArm3D/CameraOffset/Camera3D

var pitch := BASE_PITCH
var _recoil_pitch := 0.0
var _recoil_yaw := 0.0
var _base_fov := 70.0
var _fov := 70.0
var _view_mode := View.THIRD
var _aiming := false
var _driving := false
signal view_changed(mode: int)

var _view_blend := 0.0
var _shoulder_blend := 0.0
var _sprint_blend := 0.0
## -1 keeps the weapon-driven automatic view, 0/1/2 force a view. The explicit
## override is what the V key cycles.
var _view_override := -1
## Last automatic request from the weapon. Clearing the explicit override
## returns here instead of stranding the camera in the old forced mode.
var _auto_mode := View.THIRD
var _crouch := 0.0
var _seated := 0.0
var _doorway := 0.0
var _landing_offset := 0.0
var _base_height := 1.95
var _strafe_input := 0.0
var _strafe_lean := 0.0
var _turn_lean := 0.0
var _previous_yaw := 0.0
var _drive_speed := 0.0
var _drive_slip := 0.0
var _impact_shake := 0.0
var _shake_phase := 0.0
var _reduce_motion := false


func _ready() -> void:
	spring_arm.rotation.x = pitch
	spring_arm.spring_length = FOOT_DISTANCE
	_base_fov = CameraSettings.get_fov()
	_fov = _base_fov
	camera.fov = _base_fov
	_reduce_motion = AccessibilitySettings.is_reduce_motion()
	CameraSettings.changed.connect(_on_camera_setting_changed)
	AccessibilitySettings.changed.connect(_on_accessibility_changed)
	_apply_camera_settings()


func _process(delta: float) -> void:
	if camera == null:
		return
	_update_view(delta)
	_landing_offset = move_toward(_landing_offset, 0.0, delta * 0.55)
	_shake_phase += delta * 47.0
	_impact_shake = move_toward(_impact_shake, 0.0, delta * IMPACT_SHAKE_DECAY)
	if _reduce_motion:
		_impact_shake = 0.0
	if absf(_recoil_pitch) > 0.0001 or absf(_recoil_yaw) > 0.0001:
		_recoil_pitch = move_toward(_recoil_pitch, 0.0, delta * 0.22)
		_recoil_yaw = move_toward(_recoil_yaw, 0.0, delta * 0.12)

	# Camera lean is the readable part of body weight: the horizon banks into a
	# turn and into a strafe, then settles. First person gets a reduced roll so
	# aiming stays comfortable. Impacts add a fast, decaying shake on top.
	var yaw_delta := wrapf(rotation.y - _previous_yaw, -PI, PI)
	_previous_yaw = rotation.y
	var yaw_speed := yaw_delta / maxf(delta, 0.0001)
	var turn_target := clampf(-yaw_speed * 0.010, -TURN_LEAN_LIMIT, TURN_LEAN_LIMIT)
	_turn_lean = lerpf(_turn_lean, turn_target, 1.0 - exp(-LEAN_RESPONSE * delta))
	var strafe_target := clampf(_strafe_input * STRAFE_LEAN_LIMIT, -STRAFE_LEAN_LIMIT, STRAFE_LEAN_LIMIT)
	_strafe_lean = lerpf(_strafe_lean, strafe_target, 1.0 - exp(-LEAN_RESPONSE * delta))
	var view_scale := lerpf(1.0, 0.42, _view_blend)
	# Reduced motion keeps aiming recoil but drops impact shake, body lean,
	# and the driving slip roll that can trigger motion sickness.
	var motion_scale := 0.0 if _reduce_motion else 1.0
	var shake := _impact_shake * motion_scale
	camera.rotation = Vector3(
		_recoil_pitch + sin(_shake_phase * 1.7) * 0.020 * shake,
		_recoil_yaw + sin(_shake_phase * 1.3) * 0.016 * shake,
		(_turn_lean + _strafe_lean) * view_scale * motion_scale
		+ sin(_shake_phase * 0.9) * 0.018 * shake
		+ sin(_shake_phase * 0.6) * _drive_slip * 0.012 * motion_scale
	)


## Blends the spring arm and camera between the third-person trail, the close
## shoulder view, and a first-person eye view. Driving always keeps the chase
## camera.
func _update_view(delta: float) -> void:
	var target := 1.0 if _view_mode == View.FIRST and not _driving else 0.0
	var shoulder_target := (
		1.0 if _view_mode == View.SHOULDER and not _driving else 0.0
	)
	_view_blend = move_toward(_view_blend, target, delta / VIEW_BLEND_TIME)
	_shoulder_blend = move_toward(
		_shoulder_blend, shoulder_target, delta / VIEW_BLEND_TIME
	)
	var distance := DRIVE_DISTANCE if _driving else FOOT_DISTANCE
	distance = lerpf(distance, SHOULDER_DISTANCE, _shoulder_blend)
	distance -= DOORWAY_PULL * _doorway
	if _driving:
		distance += DRIVE_ARM_STRETCH * _drive_speed
	distance = lerpf(distance, 3.1, _seated)
	spring_arm.spring_length = lerpf(distance, 0.0, _view_blend)
	var base_height := lerpf(_base_height, SHOULDER_HEIGHT, _shoulder_blend)
	position.y = (
		lerpf(base_height, 1.30, _crouch)
		- 0.46 * _seated
		- DOORWAY_DROP * _doorway
	)
	var shake := 0.0 if _reduce_motion else _impact_shake
	# SpringArm3D owns the direct child's position, so the eye/shoulder offsets
	# live on CameraOffset. The normal chase view stays centred; the shoulder
	# shift is used by second person and by a third-person aim.
	var aim_shift := SHOULDER_OFFSET if _aiming else 0.0
	var lateral := maxf(SHOULDER_OFFSET * _shoulder_blend, aim_shift)
	camera.position = Vector3(
		lateral * (1.0 - _view_blend)
		+ sin(_shake_phase * 1.9) * 0.045 * shake,
		FP_EYE_OFFSET * _view_blend - _landing_offset
		+ sin(_shake_phase * 2.3) * 0.035 * shake,
		0.0
	)
	var want_fov := _base_fov
	if _aiming:
		want_fov = minf(_base_fov, AIM_FOV)
	elif _driving:
		want_fov += drive_fov_boost(_drive_speed)
	else:
		want_fov += SPRINT_FOV_BOOST * _sprint_blend
	_fov = lerpf(_fov, want_fov, 1.0 - exp(-FOV_RESPONSE * delta))
	camera.fov = _fov


## Bench rest lowers the chase camera and shortens the arm without touching
## the crouch or first-person state. Blended so standing up never snaps.
func set_seated(value: float) -> void:
	_seated = clampf(value, 0.0, 1.0)


## Doorway tuck blend, 0 outdoors and 1 at a shop/office threshold.
func set_doorway(value: float) -> void:
	_doorway = clampf(value, 0.0, 1.0)


func doorway_blend() -> float:
	return _doorway


## True while the camera is requested to sit at the player's eye. Driving
## temporarily overrides the request so the chase camera stays readable.
func is_first_person() -> bool:
	return _view_mode == View.FIRST and not _driving


## True while the close over-the-shoulder view is selected.
func is_shoulder() -> bool:
	return _view_mode == View.SHOULDER and not _driving


## Current requested view, including the driving override.
func view_mode() -> int:
	if _driving:
		return View.THIRD
	return _view_mode


## 0–1 blend used by the firearm controller to swap the world gun for the
## first-person viewmodel only after the camera has moved in.
func view_blend() -> float:
	return _view_blend


## 0–1 blend for the close shoulder camera.
func shoulder_blend() -> float:
	return _shoulder_blend


## Kept for the firearm/tests that predate the full first-person mode.
func ads_progress() -> float:
	return _view_blend


func is_aiming() -> bool:
	return _aiming


## Precision multiplier applied to look input while the pistol is aimed.
func aim_sensitivity_scale() -> float:
	return AIM_SENSITIVITY_SCALE if _aiming else 1.0


## Automatic switches come from the weapon state. They are ignored once the
## player has chosen a view with V, so drawing a pistol never yanks the camera
## out of a deliberate third-person or shoulder stance.
func set_first_person(value: bool) -> void:
	_auto_mode = View.FIRST if value else View.THIRD
	if _view_override != -1:
		return
	_set_view_mode(_auto_mode)


## Cycles third → shoulder → first → third and returns the new mode.
func toggle_view() -> int:
	var next := View.THIRD
	match _view_mode:
		View.THIRD:
			next = View.SHOULDER
		View.SHOULDER:
			next = View.FIRST
		_:
			next = View.THIRD
	set_explicit_view_mode(next)
	return _view_mode


func set_explicit_view(value: bool) -> void:
	set_explicit_view_mode(View.FIRST if value else View.THIRD)


func set_explicit_view_mode(mode: int) -> void:
	var next := clampi(mode, View.THIRD, View.SHOULDER)
	_view_override = next
	_set_view_mode(next)


func clear_view_override() -> void:
	_view_override = -1
	_set_view_mode(_auto_mode)


func has_explicit_view() -> bool:
	return _view_override != -1


func view_override() -> int:
	return _view_override


func forced_first_person() -> bool:
	return _view_override == View.FIRST


static func view_name(mode: int) -> String:
	match clampi(mode, View.THIRD, View.SHOULDER):
		View.FIRST:
			return "FIRST PERSON"
		View.SHOULDER:
			return "SECOND PERSON"
		_:
			return "THIRD PERSON"


func _set_view_mode(mode: int) -> void:
	var next := clampi(mode, View.THIRD, View.SHOULDER)
	if _view_mode == next:
		return
	_view_mode = next
	view_changed.emit(next)


## 0–1 crouch blend. The eye drops with the camera so first person stays at a
## believable height instead of floating above the lowered body.
func set_crouch(value: float) -> void:
	_crouch = clampf(value, 0.0, 1.0)


## Sets the chase/aim pitch directly. Scripted captures and tests use this so
## the stored pitch and the spring arm never disagree (a bare `pitch` write
## leaves the arm at its previous angle).
func set_look_pitch(value: float) -> void:
	var limits := _pitch_limits()
	pitch = clampf(value, limits.x, limits.y)
	spring_arm.rotation.x = pitch


## Short downward camera impulse on a hard landing.
func add_landing_kick(strength: float) -> void:
	_landing_offset = maxf(_landing_offset, clampf(strength, 0.0, 0.18))


## -1–1 strafe input, scaled by actual planar speed. Positive is right.
func set_strafe_lean(amount: float) -> void:
	_strafe_input = clampf(amount, -1.0, 1.0)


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
## Leaving the car clears the speed stretch so the on-foot camera settles back
## to its normal arm and FOV on the next frame.
func set_driving(driving: bool) -> void:
	_driving = driving
	if not driving:
		_drive_speed = 0.0
		_drive_slip = 0.0
	# Driving forces the chase camera, so the HUD label must follow the
	# effective mode rather than the stored on-foot override.
	view_changed.emit(view_mode())


## 0–1 speed and slip state fed by the player while riding. The camera uses it
## for a speed-scaled FOV stretch and a longer chase arm; physics never reads it.
func set_drive_state(speed_ratio: float, slip_ratio := 0.0) -> void:
	_drive_speed = clampf(speed_ratio, 0.0, 1.0)
	_drive_slip = clampf(slip_ratio, 0.0, 1.0)


## Extra FOV in degrees at a given 0–1 speed. Pure so tests can compare the
## speed curve without waiting for the camera spring to settle.
static func drive_fov_boost(speed_ratio: float) -> float:
	return DRIVE_FOV_BOOST * clampf(speed_ratio, 0.0, 1.0)


## Short decaying impact shake. `strength` is the closing speed in m/s; the
## camera never accumulates more than the readable clamp.
func add_impact_shake(strength: float) -> void:
	if _reduce_motion:
		return
	_impact_shake = minf(
		IMPACT_SHAKE_MAX,
		_impact_shake + clampf(strength / 30.0, 0.05, 0.55)
	)


func impact_shake() -> float:
	return 0.0 if _reduce_motion else _impact_shake


func drive_speed() -> float:
	return _drive_speed


func drive_slip() -> float:
	return _drive_slip


## 0–1 sprint blend used for a subtle FOV widening at top speed.
func set_sprint_blend(value: float) -> void:
	_sprint_blend = clampf(value, 0.0, 1.0)


func _on_camera_setting_changed(key: String, _value: Variant) -> void:
	if key == "fov":
		_apply_camera_settings()


func _on_accessibility_changed(key: String, value: Variant) -> void:
	if key != "reduce_motion":
		return
	_reduce_motion = bool(value)
	if _reduce_motion:
		_impact_shake = 0.0


func _apply_camera_settings() -> void:
	_base_fov = CameraSettings.get_fov()
	if camera == null:
		return
	_fov = minf(_base_fov, AIM_FOV) if _aiming else _base_fov
	camera.fov = _fov
