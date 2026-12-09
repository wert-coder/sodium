class_name Drivetrain
extends RefCounted
## Pure engine and automatic gearbox for the drivable sedan.
##
## The helper owns no nodes and reads no input. VehicleDynamics feeds it the
## current forward speed and pedal demands, and the controller reads back a
## wheel force in newtons. Keeping the gearbox pure makes shift points, reverse
## engagement, and torque delivery testable without a physics world.

const GEAR_COUNT := 5
const GEAR_RATIOS := [3.45, 2.08, 1.42, 1.05, 0.82]
const REVERSE_RATIO := 3.15
const FINAL_DRIVE := 3.73
const WHEEL_RADIUS := 0.334
const IDLE_RPM := 780.0
const REDLINE_RPM := 6400.0
const SHIFT_UP_RPM := 5200.0
const SHIFT_DOWN_RPM := 1650.0
const SHIFT_TIME := 0.26
const MAX_TORQUE := 390.0
const PEAK_TORQUE_RPM := 3600.0
const DRIVELINE_EFFICIENCY := 0.9
const ENGINE_BRAKE_TORQUE := 70.0
const REVERSE_TOP_SPEED := 7.0
const MAX_REVERSE_FORCE := 7000.0

var gear := 1
var rpm := IDLE_RPM
var shift_timer := 0.0
var wheel_force := 0.0
var reversing := false
var upshifts := 0
var downshifts := 0
var throttle := 0.0
var last_shift := 0


## Torque curve with a soft idle, a broad plateau, and a redline fall-off.
## Values are newtons-metres at the flywheel.
static func torque_at(engine_rpm: float) -> float:
	var rpm_value := clampf(engine_rpm, IDLE_RPM, REDLINE_RPM)
	if rpm_value <= PEAK_TORQUE_RPM:
		var rise := inverse_lerp(IDLE_RPM, PEAK_TORQUE_RPM, rpm_value)
		return MAX_TORQUE * lerpf(0.72, 1.0, rise)
	var fall := inverse_lerp(PEAK_TORQUE_RPM, REDLINE_RPM, rpm_value)
	return MAX_TORQUE * lerpf(1.0, 0.62, fall)


static func ratio_for(gear_index: int) -> float:
	if gear_index == -1:
		return REVERSE_RATIO
	return float(GEAR_RATIOS[clampi(gear_index - 1, 0, GEAR_COUNT - 1)])


static func wheel_rpm_for(forward_speed: float) -> float:
	return absf(forward_speed) / (TAU * WHEEL_RADIUS) * 60.0


static func rpm_for(forward_speed: float, gear_index: int) -> float:
	return clampf(
		wheel_rpm_for(forward_speed) * ratio_for(gear_index) * FINAL_DRIVE,
		IDLE_RPM,
		REDLINE_RPM
	)


func reset(initial_speed: float = 0.0) -> void:
	reversing = initial_speed < -0.1
	gear = 1
	if not reversing:
		# Pick the gear that puts the current road speed in the usable band,
		# so a carjacked traffic car does not start in first at 40 km/h.
		for index in range(2, GEAR_COUNT + 1):
			if rpm_for(initial_speed, index) >= SHIFT_DOWN_RPM:
				gear = index
			else:
				break
	rpm = rpm_for(initial_speed, gear if not reversing else -1)
	shift_timer = 0.0
	wheel_force = 0.0
	upshifts = 0
	downshifts = 0
	last_shift = 0


## Called once per physics frame. `brake_in` doubles as the reverse pedal:
## while the car is still rolling forward it brakes, and once stopped it
## engages the reverse gear. The return value is a signed wheel force where
## positive pushes the car along its forward axis (-Z).
func update(
	delta: float,
	throttle_in: float,
	brake_in: float,
	forward_speed: float,
	_handbrake: bool
) -> void:
	throttle = clampf(throttle_in, 0.0, 1.0)
	var brake := clampf(brake_in, 0.0, 1.0)
	shift_timer = maxf(0.0, shift_timer - delta)
	wheel_force = 0.0

	if not reversing:
		if brake > 0.08 and forward_speed < 0.35 and throttle < 0.08:
			reversing = true
			gear = 1
			shift_timer = 0.12
			last_shift = 0
	elif throttle > 0.08 and forward_speed > -0.35 and brake < 0.08:
		reversing = false
		gear = 1
		shift_timer = SHIFT_TIME
		last_shift = 0

	if reversing:
		rpm = rpm_for(forward_speed, -1)
		if forward_speed <= -REVERSE_TOP_SPEED:
			return
		var demand := brake
		var force := (
			torque_at(rpm) * demand * REVERSE_RATIO * FINAL_DRIVE
			* DRIVELINE_EFFICIENCY / WHEEL_RADIUS
		)
		wheel_force = -minf(force, MAX_REVERSE_FORCE)
		return

	_update_gearbox(forward_speed)
	rpm = rpm_for(forward_speed, gear)
	if shift_timer <= 0.0:
		wheel_force = (
			torque_at(rpm) * throttle * ratio_for(gear) * FINAL_DRIVE
			* DRIVELINE_EFFICIENCY / WHEEL_RADIUS
		)


## Coasting drag at the wheels. It is small next to the service brake, but it
## is what makes a lifted throttle settle instead of coasting forever.
func engine_brake_force() -> float:
	if reversing or shift_timer > 0.0:
		return 0.0
	var ratio := ratio_for(gear)
	return ENGINE_BRAKE_TORQUE * clampf(rpm / REDLINE_RPM, 0.0, 1.0) * ratio \
		* FINAL_DRIVE * DRIVELINE_EFFICIENCY / WHEEL_RADIUS


func current_ratio() -> float:
	return ratio_for(-1 if reversing else gear)


func is_shifting() -> bool:
	return shift_timer > 0.0


func _update_gearbox(forward_speed: float) -> void:
	if forward_speed < 0.5:
		if gear > 1:
			gear = 1
			last_shift = 0
		return
	if shift_timer > 0.0:
		return
	var target_rpm := rpm_for(forward_speed, gear)
	if target_rpm >= SHIFT_UP_RPM and gear < GEAR_COUNT and throttle > 0.15:
		gear += 1
		shift_timer = SHIFT_TIME
		upshifts += 1
		last_shift = 1
	elif target_rpm <= SHIFT_DOWN_RPM and gear > 1:
		gear -= 1
		shift_timer = SHIFT_TIME * 0.7
		downshifts += 1
		last_shift = -1
