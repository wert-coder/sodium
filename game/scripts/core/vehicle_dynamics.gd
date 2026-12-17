class_name VehicleDynamics
extends RefCounted
## Pure planar vehicle model for the drivable sedan.
##
## It replaces the old scalar "speed moves toward a target" loop with a
## bicycle model: front and rear slip angles, load-sensitive lateral forces,
## a friction circle, longitudinal weight transfer, speed-sensitive steering,
## and a handbrake that drops rear grip. Car/Vehicle turns the resulting
## forward and lateral speeds into a CharacterBody3D velocity and collision
## slide, which keeps the chassis stable on curbs, walls, and other cars.
##
## The helper is deliberately node-free so shift points, braking distance,
## understeer, and handbrake balance can be asserted at 60 Hz without a scene.

const G := 9.81
const MASS := 1350.0
const WHEELBASE := 2.83
const CG_TO_FRONT := 1.30
const CG_TO_REAR := 1.53
const CG_HEIGHT := 0.50
const TRACK_WIDTH := 1.59
const YAW_INERTIA := 1850.0
const MAX_STEER := 0.78
const MIN_STEER := 0.18
const STEER_RATE := 5.0
const STEER_RETURN_RATE := 6.5
const FRONT_CORNERING := 8.2
const REAR_CORNERING := 9.4
## The sedan runs a grippy street tyre. The old 0.98 g ceiling made a 14 m
## city intersection impossible above walking pace and read as understeer.
## 1.65 g plus a small front grip bias gives the keyboard a clear turn-in
## without turning every corner into a powerslide; the slip model still breaks
## the rear loose under a handbrake or in rain.
const DRY_MU := 1.65
## A mild stagger keeps the front axle biting as the rear approaches its limit,
## so a full-lock city turn rotates instead of washing wide. The rear still has
## enough grip to stay planted at speed, and the handbrake deliberately
## overrides the balance.
const FRONT_GRIP_BIAS := 1.10
const REAR_GRIP_BIAS := 0.97
const WET_MU := 0.95
const WET_BRAKE_FLOOR := 0.78
const HANDBRAKE_REAR_MU := 0.55
const MAX_BRAKE_FORCE := 30000.0
const HANDBRAKE_FORCE := 6000.0
const AERO_DRAG := 0.32
const ROLLING_RESISTANCE := 170.0
const YAW_DAMPING := 0.52
const MAX_YAW_RATE := 2.7
const REVERSE_TOP_SPEED := 7.0
const LOW_SPEED_BLEND := 11.0
const LOW_SPEED_BLEND_STRENGTH := 0.72
## At full steering input, cap drive to this share of the rear tyres' friction
## circle so first gear cannot spend the whole circle and leave nothing for
## cornering. The cap is deliberately low: keyboard throttle is binary, and a
## held-throttle city turn should tighten instead of accelerating wide. It keys
## off the input rather than the speed-reduced steer angle, otherwise the car
## accelerates through the corner, shrinks its own lock, and washes wide again.
const STEER_DRIVE_FLOOR := 0.20
## Keyboard steering can hold full lock through a corner; once the rear axle
## is well past its peak slip angle, stability control damps the yaw instead
## of letting the car spin. The handbrake bypasses it deliberately.
const ESC_SLIP_START := 0.14
const ESC_SLIP_FULL := 0.35
const ESC_YAW_ACCEL := 6.0
const SUSPENSION_REST := 0.16
const SUSPENSION_TRAVEL := 0.14
const SPRING_RATE := 26000.0
const DAMPER_RATE := 2400.0

var forward_speed := 0.0
var lateral_speed := 0.0
var yaw_rate := 0.0
var steer_angle := 0.0
var front_load := 0.0
var rear_load := 0.0
var static_front_load := 0.0
var static_rear_load := 0.0
var longitudinal_accel := 0.0
var lateral_accel := 0.0
var slip_front := 0.0
var slip_rear := 0.0
var handbrake_active := false
var grounded := true


func _init() -> void:
	reset(0.0)


func reset(initial_speed: float = 0.0) -> void:
	forward_speed = initial_speed
	lateral_speed = 0.0
	yaw_rate = 0.0
	steer_angle = 0.0
	longitudinal_accel = 0.0
	lateral_accel = 0.0
	slip_front = 0.0
	slip_rear = 0.0
	handbrake_active = false
	static_front_load = MASS * G * CG_TO_REAR / WHEELBASE
	static_rear_load = MASS * G * CG_TO_FRONT / WHEELBASE
	front_load = static_front_load
	rear_load = static_rear_load


static func max_steer_for(speed: float) -> float:
	var ratio := clampf(absf(speed) / 28.0, 0.0, 1.0)
	return lerpf(MAX_STEER, MIN_STEER, pow(ratio, 0.7))


## Front/rear normal load with longitudinal weight transfer. Braking (negative
## acceleration) loads the nose; throttle loads the rear.
static func axle_loads(longitudinal_accel_value: float) -> Vector2:
	var total := MASS * G
	var transfer := MASS * longitudinal_accel_value * CG_HEIGHT / WHEELBASE
	var front := clampf(
		total * CG_TO_REAR / WHEELBASE - transfer, 0.0, total
	)
	var rear := clampf(
		total * CG_TO_FRONT / WHEELBASE + transfer, 0.0, total
	)
	return Vector2(front, rear)


## Lateral load transfer reduces total axle grip as the body rolls onto the
## outside wheel. The factor stays above 0.85 so a hard corner still bites.
static func lateral_grip_factor(lateral_accel_value: float, mu: float) -> float:
	var limit := maxf(mu * G, 0.1)
	return clampf(1.0 - 0.10 * absf(lateral_accel_value) / limit, 0.85, 1.0)


static func compression_for(
	ray_distance: float,
	rest_distance: float = SUSPENSION_REST
) -> float:
	return clampf(rest_distance - ray_distance, -SUSPENSION_TRAVEL, SUSPENSION_TRAVEL)


static func suspension_force(compression: float, compression_rate: float) -> float:
	var spring := SPRING_RATE * compression
	var damper := DAMPER_RATE * compression_rate
	var bump_stop := 0.0
	if compression > SUSPENSION_TRAVEL * 0.75:
		bump_stop = (compression - SUSPENSION_TRAVEL * 0.75) * 90000.0
	return maxf(0.0, spring + damper + bump_stop)


## Slip angle for an unsteered axle in body-left coordinates. Positive
## `axle_distance` is toward the nose; the denominator uses the unsigned
## rolling speed so the result keeps its sign in reverse.
static func slip_angle(
	lateral: float,
	yaw_rate_value: float,
	axle_distance: float,
	speed: float
) -> float:
	return atan2(
		lateral + yaw_rate_value * axle_distance,
		maxf(absf(speed), 0.5)
	)


## Advance one 60 Hz-style step. `top_speed` is the dry/wet-adjusted ceiling
## from Vehicle so the governor and the HUD agree. `power_scale` and
## `brake_scale` default to a healthy car; E4-8 feeds the current damage
## performance here so the pure handling model stays the single place that
## converts engine output into tyre forces.
func step(
	delta: float,
	drivetrain: Drivetrain,
	throttle: float,
	brake: float,
	steer_input: float,
	handbrake: bool,
	wetness: float,
	top_speed: float,
	power_scale := 1.0,
	brake_scale := 1.0,
	grip_scale := 1.0,
	steer_scale := 1.0
) -> void:
	delta = clampf(delta, 0.0, 0.05)
	throttle = clampf(throttle, 0.0, 1.0)
	brake = clampf(brake, 0.0, 1.0)
	wetness = clampf(wetness, 0.0, 1.0)
	power_scale = clampf(power_scale, 0.0, 1.0)
	brake_scale = clampf(brake_scale, 0.0, 1.0)
	grip_scale = clampf(grip_scale, 0.2, 2.0)
	steer_scale = clampf(steer_scale, 0.2, 2.0)
	handbrake_active = handbrake

	var speed_abs := absf(forward_speed)
	var target_steer := (
		clampf(steer_input, -1.0, 1.0)
		* max_steer_for(speed_abs)
		* steer_scale
	)
	var steer_rate := (
		STEER_RATE if absf(target_steer) > absf(steer_angle) else STEER_RETURN_RATE
	)
	steer_angle = move_toward(steer_angle, target_steer, steer_rate * delta)

	drivetrain.update(delta, throttle, brake, forward_speed, handbrake)
	var drive := drivetrain.wheel_force * power_scale
	if top_speed > 0.1:
		if forward_speed > top_speed - 1.5:
			drive *= clampf((top_speed - forward_speed) / 1.5, 0.0, 1.0)
		if forward_speed < -REVERSE_TOP_SPEED + 0.8:
			drive *= clampf(
				(REVERSE_TOP_SPEED + forward_speed) / 0.8, 0.0, 1.0
			)

	var mu := lerpf(DRY_MU, WET_MU, wetness) * grip_scale
	var loads := axle_loads(longitudinal_accel)
	front_load = loads.x
	rear_load = loads.y

	var speed_sign := signf(forward_speed)
	var brake_demand := 0.0
	if brake > 0.0 and forward_speed > 0.25:
		brake_demand = brake
	elif throttle > 0.0 and forward_speed < -0.25:
		brake_demand = throttle
	if drivetrain.reversing and forward_speed > -0.25:
		brake_demand = 0.0
	var service_brake := (
		brake_demand * MAX_BRAKE_FORCE * lerpf(1.0, WET_BRAKE_FLOOR, wetness)
		* brake_scale
	)
	var handbrake_force := HANDBRAKE_FORCE if handbrake else 0.0
	var engine_brake := 0.0
	if drivetrain.shift_timer <= 0.0 and throttle < 0.05 and speed_abs > 0.5:
		engine_brake = drivetrain.engine_brake_force()

	var grip := lateral_grip_factor(lateral_accel, mu)
	var front_cap := mu * front_load * grip * FRONT_GRIP_BIAS
	var rear_cap := mu * rear_load * grip * REAR_GRIP_BIAS
	if handbrake:
		rear_cap *= HANDBRAKE_REAR_MU
	# Keyboard steering asks for full lock, and first/second gear can saturate
	# the rear tyres on their own. Reserve lateral capacity as lock rises so a
	# held throttle carves the corner instead of turning every turn into a
	# powerslide; the handbrake still asks for the slide deliberately.
	if not handbrake:
		var steer_ratio := clampf(absf(steer_input), 0.0, 1.0)
		var drive_cap := rear_cap * lerpf(1.0, STEER_DRIVE_FLOOR, steer_ratio)
		drive = clampf(drive, -drive_cap, drive_cap)

	var front_long := -speed_sign * (service_brake * 0.62 + engine_brake * 0.5)
	var rear_long := (
		drive - speed_sign * (service_brake * 0.38 + handbrake_force)
		- speed_sign * engine_brake * 0.5
	)
	front_long = clampf(front_long, -front_cap, front_cap)
	rear_long = clampf(rear_long, -rear_cap, rear_cap)

	# Resolve each axle's velocity in its own wheel frame. The old formulation
	# measured slip against |speed| and then flipped the force and the yaw
	# moment for reverse, which double-corrected the sign and made a reversing
	# car steer the wrong way above the low-speed blend. Projecting the axle
	# velocity onto the steered wheel gives a slip angle whose sign is already
	# correct in both directions, so no direction flip is needed.
	var front_wheel_long := (
		forward_speed * cos(steer_angle)
		+ (lateral_speed + yaw_rate * CG_TO_FRONT) * sin(steer_angle)
	)
	var front_wheel_lat := (
		-forward_speed * sin(steer_angle)
		+ (lateral_speed + yaw_rate * CG_TO_FRONT) * cos(steer_angle)
	)
	var rear_wheel_lat := lateral_speed - yaw_rate * CG_TO_REAR
	slip_front = atan2(front_wheel_lat, maxf(absf(front_wheel_long), 0.5))
	slip_rear = atan2(rear_wheel_lat, maxf(absf(forward_speed), 0.5))
	var front_lat_cap := sqrt(maxf(front_cap * front_cap - front_long * front_long, 0.0))
	var rear_lat_cap := sqrt(maxf(rear_cap * rear_cap - rear_long * rear_long, 0.0))
	var front_left := clampf(
		-FRONT_CORNERING * slip_front * front_load,
		-front_lat_cap,
		front_lat_cap
	)
	var rear_left := clampf(
		-REAR_CORNERING * slip_rear * rear_load,
		-rear_lat_cap,
		rear_lat_cap
	)

	var yaw_accel := (
		CG_TO_FRONT * front_left - CG_TO_REAR * rear_left
	) / YAW_INERTIA
	if not handbrake and speed_abs > 2.0:
		var rear_excess := clampf(
			(absf(slip_rear) - ESC_SLIP_START) / (ESC_SLIP_FULL - ESC_SLIP_START),
			0.0,
			1.0
		)
		yaw_accel -= signf(yaw_rate) * ESC_YAW_ACCEL * rear_excess
	yaw_rate += yaw_accel * delta
	yaw_rate *= 1.0 - clampf(YAW_DAMPING * delta, 0.0, 0.5)
	yaw_rate = clampf(yaw_rate, -MAX_YAW_RATE, MAX_YAW_RATE)

	# Blend toward the kinematic bicycle yaw at parking speed. Above about
	# 20 km/h the tyre model owns the response; below it the car must not
	# snap or spin on a curb while the player is parking.
	var kinematic := forward_speed * tan(steer_angle) / WHEELBASE
	var blend := (
		clampf(1.0 - speed_abs / LOW_SPEED_BLEND, 0.0, 1.0)
		* LOW_SPEED_BLEND_STRENGTH
	)
	yaw_rate = lerpf(yaw_rate, kinematic, blend)

	var drag := speed_sign * (ROLLING_RESISTANCE + AERO_DRAG * forward_speed * forward_speed)
	var total_long := front_long + rear_long - drag
	# A steered tyre's lateral force is perpendicular to the wheel, not the
	# body. At full lock that tilts a large part of the cornering force into
	# the direction of travel, so a held-throttle corner scrubs speed instead
	# of carrying it through the bend. Without this term the car maintained
	# 50 km/h through a 90-degree turn and ran wide no matter how much drive
	# the cap removed.
	total_long -= front_left * sin(steer_angle)
	var total_lat := front_left * cos(steer_angle) + rear_left
	longitudinal_accel = total_long / MASS
	lateral_accel = total_lat / MASS

	forward_speed += (longitudinal_accel + yaw_rate * lateral_speed) * delta
	lateral_speed += (lateral_accel - yaw_rate * forward_speed) * delta
	# Yaw coupling and a downhill slope can push the body past the governor
	# even when the drivetrain has already cut torque. Hold the signed speed
	# inside the same ceiling the HUD and drivetrain advertise.
	forward_speed = clampf(forward_speed, -REVERSE_TOP_SPEED, maxf(top_speed, 0.0))

	var total_speed := sqrt(forward_speed * forward_speed + lateral_speed * lateral_speed)
	var lateral_limit := maxf(2.5, absf(forward_speed) * 0.45 + 1.5)
	lateral_speed = clampf(lateral_speed, -lateral_limit, lateral_limit)
	if total_speed < 0.35 and throttle < 0.05 and brake < 0.05:
		forward_speed = move_toward(forward_speed, 0.0, 2.5 * delta)
		lateral_speed = move_toward(lateral_speed, 0.0, 3.5 * delta)
		yaw_rate = move_toward(yaw_rate, 0.0, 3.0 * delta)


## Called by the controller with the velocity the collision solver actually
## produced. Sliding along a wall then feeds back into the tyre model instead
## of letting the pure state drive through geometry.
func sync_from_velocity(velocity_forward: float, velocity_left: float) -> void:
	forward_speed = velocity_forward
	lateral_speed = velocity_left


func speed_kmh() -> float:
	return absf(forward_speed) * 3.6


func total_slip() -> float:
	return absf(slip_front) + absf(slip_rear)


func is_sliding() -> bool:
	return absf(lateral_speed) > 1.2 or absf(slip_rear) > 0.18
