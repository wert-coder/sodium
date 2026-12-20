extends Node3D
## Focused acceptance probe for the live world clock, weather, view modes,
## movement state, and injury model.
##
## Boots the real main scene so the checks exercise the same wiring the game
## uses. Run:
##   Godot --headless --path game res://tests/world_test.tscn
## Exits non-zero on failure.

var failures := 0
var check_count := 0
var main: Node = null
var clock: WorldClock = null
var ambience: AmbientDirector = null
var player: PlayerController = null
var hud: HUD = null
var sun: DirectionalLight3D = null
var environment: Environment = null


func _ready() -> void:
	SaveManager.use_test_storage()
	SaveManager.autosave_enabled = false
	var packed := load("res://scenes/main.tscn") as PackedScene
	main = packed.instantiate()
	add_child(main)
	await _wait_physics(30)

	clock = main.get_node_or_null("WorldClock") as WorldClock
	player = main.get("player") as PlayerController
	hud = main.get("hud") as HUD
	ambience = main.get_node_or_null("AmbientDirector") as AmbientDirector
	_check(clock != null, "main scene owns a WorldClock")
	_check(ambience != null, "main scene owns an ambient director")
	_check(player != null, "main scene exposes the player")
	_check(hud != null, "main scene exposes the HUD")
	if clock == null or player == null or hud == null:
		_finish()
		return

	clock.time_scale = 0.0
	sun = main.get_node_or_null("Sun") as DirectionalLight3D
	var world_environment := main.get_node_or_null("WorldEnvironment") as WorldEnvironment
	environment = world_environment.environment if world_environment else null
	_check(sun != null, "environment owns a sun light")
	_check(environment != null, "environment owns fog and tonemapping")

	await _check_clock()
	await _check_weather()
	await _check_ambience()
	await _check_weather_handling()
	_check_traffic_ring()
	await _check_vehicle_dynamics()
	await _check_weather_schedule()
	await _check_pedestrian_activities()
	await _check_pedestrian_trips()
	await _check_street_commerce()
	await _check_street_activity()
	_check_industrial_identity()
	await _check_puddles()
	await _check_view_modes()
	await _check_crouch()
	await _check_sprint_pace()
	await _check_animation_state()
	await _check_foot_grounding()
	await _check_hit_reactions()
	await _check_injury_and_bandage()
	await _check_job_log()
	await _check_contacts()
	await _check_mission_catalog()
	await _check_mission_dialogue()
	await _check_mission_branching()
	await _check_phone()
	await _check_street_furniture()
	await _check_street_props()
	_check_ash_clock()
	_check_kilnworks()
	_check_meridian()
	await _check_vehicle_prompt()
	await _check_vehicle_transition()
	await _check_doorway_camera()
	await _check_interiors()
	await _check_upper_floor()
	await _check_interior_mission()
	await _check_interior_services()
	await _check_vehicle_wreck()
	await _check_scale_metrics()
	await _check_save_round_trip()
	await _check_mission_progression()
	_finish()


## Ambient traffic is streamed like the crowd, so the player's district always
## has a near ring instead of 48 cars spread over the whole grid.
func _check_traffic_ring() -> void:
	var city := main.get("city") as CityGenerator
	_check(city != null, "the city is available for the traffic probe")
	if city == null:
		return
	_check(
		city.traffic_cars.size() == CityGenerator.TRAFFIC_COUNT,
		"the city spawns its full traffic fleet"
	)
	city.refresh_traffic(true)
	var near := 0
	for car in city.traffic_cars:
		if not is_instance_valid(car) or car.driver:
			continue
		if (
			car.global_position.distance_to(player.global_position)
			<= CityGenerator.TRAFFIC_NEAR_RADIUS
		):
			near += 1
	_check(
		near >= CityGenerator.TRAFFIC_NEAR_TARGET - 2,
		"traffic keeps a near ring around the player"
	)
	_check(city.traffic_relocations > 0, "traffic recycles cars into the near ring")


func _check_clock() -> void:
	clock.set_weather("clear", true)
	clock.set_hour(12.0, true)
	await _wait_physics(2)
	var noon_text := clock.time_text()
	var noon_sun := sun.light_energy if sun else 0.0
	_check(noon_text == "12:00", "clock renders noon as 12:00")
	_check(clock.night_factor < 0.05, "noon is treated as full day")
	_check(noon_sun > 0.8, "noon sun is strong")
	_check(clock.window_glow < 0.3, "windows dim during the day")

	clock.set_hour(23.0, true)
	await _wait_physics(2)
	var night_sun := sun.light_energy if sun else 0.0
	_check(clock.phase_name() == "NIGHT", "23:00 is night")
	_check(clock.night_factor > 0.85, "night factor reaches full night")
	_check(night_sun < noon_sun, "sun gives way to weaker moonlight")
	_check(clock.window_glow > 0.8, "windows glow at night")
	var lamps := get_tree().get_nodes_in_group("city_lights")
	var lit_lamps := 0
	for node in lamps:
		var lamp := node as OmniLight3D
		if lamp != null and lamp.visible and lamp.light_energy > 0.01:
			lit_lamps += 1
	_check(not lamps.is_empty(), "streamed cells register street lamps")
	_check(lit_lamps > 0, "street lamps are lit at night")
	var city := main.get("city") as CityGenerator
	var conditions: Dictionary = city.streetlight_condition_counts()
	_check(int(conditions.get("broken", 0)) > 0, "the city plans broken streetlights")
	_check(int(conditions.get("flicker", 0)) > 0, "the city plans flickering streetlights")
	var broken_lamps := 0
	var dark_broken := 0
	for node in lamps:
		var lamp := node as OmniLight3D
		if lamp == null or not bool(lamp.get_meta("broken", false)):
			continue
		broken_lamps += 1
		var fixture := lamp.get_meta("fixture_material") as StandardMaterial3D
		if not lamp.visible and lamp.light_energy == 0.0 \
				and (fixture == null or fixture.emission_energy_multiplier == 0.0):
			dark_broken += 1
	_check(
		broken_lamps == 0 or dark_broken == broken_lamps,
		"broken streetlights stay dark at night"
	)

	clock.set_hour(13.0, true)
	await _wait_physics(2)
	var day_lamps := 0
	for node in lamps:
		var lamp := node as OmniLight3D
		if lamp != null and lamp.visible:
			day_lamps += 1
	_check(day_lamps == 0, "street lamps switch off in daylight")

	clock.time_scale = 60.0
	var before := clock.hour
	clock._advance_time(1.0)
	clock.time_scale = 0.0
	_check(absf(clock.hour - before) > 0.9, "time advances with the game clock")


func _check_weather() -> void:
	clock.set_hour(21.0, true)
	clock.set_weather("clear", true)
	await _wait_physics(2)
	_check(clock.weather == "clear", "clear weather applies")
	_check(clock.rain_intensity < 0.01, "clear weather has no rain")
	var clear_fog := environment.fog_density if environment else 0.0

	clock.set_weather("rain", true)
	await _wait_physics(2)
	await _settle_weather()
	_check(clock.rain_intensity > 0.8, "rain reaches full intensity")
	_check(clock.wetness > 0.7, "rain wets the streets")
	_check(environment.fog_density > clear_fog, "rain thickens the fog")
	var rain := clock.get_node_or_null("RainField") as GPUParticles3D
	_check(rain != null, "rain field is built around the player")
	if rain:
		_check(rain.visible and rain.emitting, "rain particles emit")
	var rain_audio_ok := (
		ambience != null
		and ambience.bed_levels().z > 0.8
		and ambience.rain_bed_volume_db() > -30.0
	)
	_check(rain_audio_ok, "rain audio loops on the ambience bus")
	_check(hud.weather_label.text.contains("RAIN"), "HUD reports rain")

	clock.set_weather("fog", true)
	await _wait_physics(2)
	await _settle_weather()
	_check(environment.fog_density > clear_fog * 1.5, "fog weather is visibly denser")
	_check(hud.weather_label.text.contains("FOG"), "HUD reports fog")

	clock.set_weather("clear", true)
	await _wait_physics(2)


## R9-4: the city layers traffic, night air, rain, and a distant site bed, and
## schedules off-screen sirens, horns, dogs, and clanks around the player.
func _check_ambience() -> void:
	if ambience == null:
		return
	var noon := AmbientDirector.bed_mix(12.0)
	_check(noon.x > 0.99 and noon.y < 0.01, "noon runs the day traffic bed")
	var night := AmbientDirector.bed_mix(1.0)
	_check(night.y > 0.99 and night.x < 0.01, "night runs the quiet night bed")
	var dawn := AmbientDirector.bed_mix(6.5)
	_check(dawn.x > 0.01 and dawn.x < 0.99, "dawn crossfades both beds")
	_check(
		AmbientDirector.event_for(12.0, "clear", 0.1) == "car_horn",
		"daytime events favour traffic"
	)
	_check(
		AmbientDirector.event_for(23.0, "clear", 0.1) == "distant_siren",
		"night events favour sirens"
	)
	_check(
		AmbientDirector.event_for(12.0, "rain", 0.1) == "distant_siren",
		"rain events favour sirens"
	)
	_check(
		AmbientDirector.event_interval(12.0, "clear").x
		< AmbientDirector.event_interval(23.0, "clear").x,
		"night events are sparser than daytime traffic"
	)
	_check(ambience.bed_count() == 4, "day, night, rain, and site beds are built")
	_check(ambience.playing_bed_count() == 4, "every ambient bed loops")
	_check(
		player.global_position.distance_to(ambience.construction_position())
		> 150.0,
		"construction source sits across the district"
	)
	var before := ambience.event_count()
	_check(ambience.trigger_event("dog_bark"), "a street event can be triggered")
	_check(ambience.event_count() == before + 1, "street events are counted")
	_check(ambience.last_event() == "dog_bark", "the last street event is tracked")


## R9-2: wet grip is a pure factor of road wetness, and every car samples the
## live clock rather than carrying its own weather state.
func _check_weather_handling() -> void:
	_check(
		Vehicle.grip_for(0.9) < Vehicle.grip_for(0.0),
		"wet roads reduce available grip"
	)
	_check(
		Vehicle.brake_for(0.9) < Vehicle.brake_for(0.0),
		"wet brakes need a longer distance"
	)
	_check(
		Vehicle.steer_for(0.9) < Vehicle.steer_for(0.0),
		"wet steering is softer"
	)
	_check(
		Vehicle.top_speed_for(0.9) < Vehicle.top_speed_for(0.0),
		"wet top speed is lower"
	)

	var car := get_tree().get_first_node_in_group("traffic") as Vehicle
	_check(car != null, "traffic is available for the wet-grip probe")
	if car == null:
		return
	clock.set_weather("rain", true)
	await _wait_physics(3)
	_check(car.road_wetness > 0.7, "traffic samples the wet road")
	_check(car.is_wet_handling(), "traffic reports wet handling")
	clock.set_weather("clear", true)
	await _wait_physics(3)
	_check(car.road_wetness < 0.1, "traffic dries with the weather")


## R3-2/R3-3/R3-4: pure engine, gearbox, tyre, braking, handbrake, and
## suspension contracts, then a live driven-sedan rig probe.
func _check_vehicle_dynamics() -> void:
	_check(
		Drivetrain.torque_at(Drivetrain.PEAK_TORQUE_RPM)
		> Drivetrain.torque_at(Drivetrain.IDLE_RPM),
		"engine torque peaks above idle"
	)
	_check(
		Drivetrain.torque_at(Drivetrain.PEAK_TORQUE_RPM)
		> Drivetrain.torque_at(Drivetrain.REDLINE_RPM),
		"engine torque falls away at the redline"
	)
	_check(
		Drivetrain.torque_at(Drivetrain.IDLE_RPM) > 0.0,
		"the engine idles with positive torque"
	)
	var ratios_descend := true
	for index in range(1, Drivetrain.GEAR_COUNT):
		if Drivetrain.GEAR_RATIOS[index] >= Drivetrain.GEAR_RATIOS[index - 1]:
			ratios_descend = false
	_check(ratios_descend, "forward gear ratios step down through the box")
	_check(
		VehicleDynamics.max_steer_for(0.0) > VehicleDynamics.max_steer_for(Vehicle.TOP_SPEED),
		"steering lock tightens as speed rises"
	)
	_check(
		VehicleDynamics.max_steer_for(0.0) >= 0.75,
		"low-speed lock is wide enough for a tight turn"
	)
	_check(
		Vehicle.STEP_HEIGHT > CityCell.SIDEWALK_HEIGHT,
		"a driven car can lift its body over a city curb"
	)
	_check(
		VehicleDamage.zone_for(Vector3(0.1, 0.6, -2.2)) == "front"
		and VehicleDamage.zone_for(Vector3(0.1, 0.6, 2.2)) == "rear",
		"impact points classify front and rear panels"
	)
	_check(
		VehicleDamage.zone_for(Vector3(-0.95, 0.6, -1.0)) == "left"
		and VehicleDamage.zone_for(Vector3(0.95, 0.6, -1.0)) == "right",
		"impact points classify left and right panels"
	)
	_check(
		is_equal_approx(VehicleDamage.damage_for(20.0), 24.0)
		and is_equal_approx(VehicleDamage.damage_for(0.1), 4.0)
		and is_equal_approx(VehicleDamage.damage_for(100.0), 28.0),
		"directional damage follows the forgiving speed curve"
	)
	_check(
		is_equal_approx(VehicleDamage.accumulate(90.0, 30.0), 100.0),
		"a panel never accumulates more than 100 damage"
	)
	_check(
		CameraRig.drive_fov_boost(0.0) == 0.0
		and CameraRig.drive_fov_boost(1.0) > CameraRig.drive_fov_boost(0.5)
		and CameraRig.drive_fov_boost(0.5) > 0.0,
		"the driving camera widens with speed"
	)
	var static_front := (
		VehicleDynamics.MASS * VehicleDynamics.G
		* VehicleDynamics.CG_TO_REAR / VehicleDynamics.WHEELBASE
	)
	var static_rear := (
		VehicleDynamics.MASS * VehicleDynamics.G
		* VehicleDynamics.CG_TO_FRONT / VehicleDynamics.WHEELBASE
	)
	_check(
		is_equal_approx(static_front + static_rear, VehicleDynamics.MASS * VehicleDynamics.G),
		"static axle loads carry the whole mass"
	)
	var braking_loads := VehicleDynamics.axle_loads(-6.0)
	_check(
		braking_loads.x > static_front and braking_loads.y < static_rear,
		"braking transfers weight onto the front axle"
	)
	var throttle_loads := VehicleDynamics.axle_loads(4.0)
	_check(
		throttle_loads.y > static_rear,
		"throttle squats the rear axle"
	)
	_check(
		is_equal_approx(VehicleDynamics.compression_for(0.16), 0.0),
		"a suspension ray at rest length has no compression"
	)
	_check(
		VehicleDynamics.compression_for(0.0) > 0.0
		and VehicleDynamics.compression_for(2.0) < 0.0,
		"suspension compression clamps in both directions"
	)
	_check(
		VehicleDynamics.suspension_force(0.06, 0.0)
		> VehicleDynamics.suspension_force(0.02, 0.0),
		"more wheel travel produces more spring force"
	)

	var drive := Drivetrain.new()
	var dyn := VehicleDynamics.new()
	drive.reset()
	dyn.reset()
	var rpm_in_range := true
	var finite_state := true
	for index in 60 * 10:
		dyn.step(1.0 / 60.0, drive, 1.0, 0.0, 0.0, false, 0.0, Vehicle.TOP_SPEED)
		if drive.rpm < Drivetrain.IDLE_RPM - 0.1 or drive.rpm > Drivetrain.REDLINE_RPM + 0.1:
			rpm_in_range = false
		if not (is_finite(dyn.forward_speed) and is_finite(dyn.lateral_speed) and is_finite(dyn.yaw_rate)):
			finite_state = false
	_check(dyn.forward_speed > 15.0, "full throttle accelerates the sedan")
	_check(
		dyn.forward_speed <= Vehicle.TOP_SPEED + 0.5,
		"the top-speed governor holds the street ceiling"
	)
	_check(drive.upshifts >= 2, "the automatic climbs through more than one gear")
	_check(drive.gear >= 3, "the gearbox reaches its tall cruising gear")
	_check(rpm_in_range, "engine speed stays inside idle and redline")
	_check(finite_state, "the chassis state stays finite under full throttle")
	_check(absf(dyn.lateral_speed) < 0.1, "a straight-line launch does not crab sideways")

	# Arcade-sim feel gate: the tuned sedan has to reach city speed quickly
	# enough that a 40 m block does not feel like a runway.
	drive.reset()
	dyn.reset()
	var reach_time := 0.0
	while dyn.forward_speed < 13.9 and reach_time < 6.0:
		dyn.step(1.0 / 60.0, drive, 1.0, 0.0, 0.0, false, 0.0, Vehicle.TOP_SPEED)
		reach_time += 1.0 / 60.0
	_check(reach_time < 4.0, "the sedan reaches 50 km/h in under four seconds")

	_check(
		_vehicle_brake_distance(0.0) < _vehicle_brake_distance(0.9),
		"wet roads lengthen the stopping distance"
	)
	_check(
		_vehicle_brake_distance(0.0) > 4.0,
		"braking from 15 m/s needs real road distance"
	)

	drive.reset()
	dyn.reset()
	for index in 60 * 4:
		dyn.step(1.0 / 60.0, drive, 0.0, 1.0, 0.0, false, 0.0, Vehicle.TOP_SPEED)
	_check(drive.reversing and dyn.forward_speed < -2.0, "holding brake at rest engages reverse")
	for index in 60 * 6:
		dyn.step(1.0 / 60.0, drive, 0.0, 1.0, 0.0, false, 0.0, Vehicle.TOP_SPEED)
	_check(dyn.forward_speed >= -7.2, "reverse is capped at a walking pace")

	drive.reset()
	dyn.reset()
	for index in 60 * 2:
		dyn.step(1.0 / 60.0, drive, 0.0, 1.0, 0.0, false, 0.0, Vehicle.TOP_SPEED)
	var reverse_heading := 0.0
	for index in 30:
		dyn.step(1.0 / 60.0, drive, 0.0, 1.0, 1.0, false, 0.0, Vehicle.TOP_SPEED)
		reverse_heading += dyn.yaw_rate / 60.0
	_check(
		reverse_heading < -0.15,
		"reversing with left lock swings the nose right, not left"
	)
	_check(dyn.forward_speed >= -7.2, "reverse stays capped while steering")

	drive.reset(7.0)
	dyn.reset(7.0)
	var city_heading := 0.0
	for index in 60:
		dyn.step(1.0 / 60.0, drive, 0.0, 0.0, 1.0, false, 0.0, Vehicle.TOP_SPEED)
		city_heading += dyn.yaw_rate / 60.0
	_check(
		city_heading > 0.7,
		"a 25 km/h corner turns into the cross street"
	)

	var normal_turn := _vehicle_turn_result(false)
	var handbrake_turn := _vehicle_turn_result(true)
	_check(
		normal_turn["heading"] > 0.25 and normal_turn["yaw"] > 0.2,
		"steering produces a stable yaw rate"
	)
	_check(
		normal_turn["lateral_accel"] > 1.0,
		"cornering builds real lateral acceleration"
	)
	_check(
		normal_turn["speed"] > 10.0,
		"a normal corner keeps its momentum"
	)
	_check(
		handbrake_turn["heading"] > normal_turn["heading"] * 1.35,
		"the handbrake rotates the car further than grip cornering"
	)
	_check(
		handbrake_turn["lateral"] > normal_turn["lateral"],
		"the handbrake breaks the rear loose into a slide"
	)
	_check(
		handbrake_turn["yaw"] <= VehicleDynamics.MAX_YAW_RATE + 0.01,
		"handbrake yaw stays inside the stability clamp"
	)
	_check(
		absf(normal_turn["slip_front"]) > 0.02,
		"the front tyres carry a readable slip angle in a corner"
	)

	drive.reset(20.0)
	dyn.reset(20.0)
	var high_speed_yaw := 0.0
	for index in 60:
		dyn.step(1.0 / 60.0, drive, 0.3, 0.0, 1.0, false, 0.0, Vehicle.TOP_SPEED)
		high_speed_yaw = maxf(high_speed_yaw, absf(dyn.yaw_rate))
	_check(
		absf(dyn.steer_angle) <= VehicleDynamics.max_steer_for(absf(dyn.forward_speed)) + 0.01,
		"high-speed steering respects the geometry limit"
	)
	# Full lock at 72 km/h now scrubs speed through the front tyres, so the
	# yaw peak is a short turn-in transient rather than a sustained spin. The
	# car is still far inside the 2.7 rad/s stability clamp and slips about
	# 0.20 rad, so a 1.45 rad/s ceiling still catches a real snap.
	_check(
		high_speed_yaw > 0.35 and high_speed_yaw < 1.45,
		"high-speed steering still bites without snapping"
	)

	var throttle_turn := _vehicle_throttle_turn_result(8.3, 1.0)
	var throttle_turn_right := _vehicle_throttle_turn_result(8.3, -1.0)
	# A keyboard player holds throttle through a junction. The car must rotate
	# through most of a right angle instead of accelerating wide, while keeping
	# the rear inside a readable slip angle.
	_check(
		throttle_turn["heading"] > 3.2
		and throttle_turn["lateral"] < 2.2
		and throttle_turn["slip_rear"] < 0.30
		and throttle_turn["speed"] < 12.0,
		"held throttle at 30 km/h turns sharply without washing wide"
	)
	_check(
		throttle_turn_right["heading"] < -3.2
		and throttle_turn_right["lateral"] < 2.2
		and throttle_turn_right["slip_rear"] < 0.30
		and throttle_turn_right["speed"] < 12.0,
		"the same sharp corner is stable to the right"
	)
	var fast_corner := _vehicle_throttle_turn_result(13.9, 1.0)
	# The model starts at the moment steering is applied, with the car centre
	# 2.35 m before the stop line (the bumper is on it). The far curb of a
	# 14 m junction is then 16.35 m ahead. A 50 km/h full-lock turn must keep
	# most of that margin at 85 degrees instead of carrying the nose into the
	# far sidewalk. The sharper tune lets the rear slip to about 0.31 rad
	# before ESC fully damps it; 0.36 still catches a spin.
	_check(
		fast_corner["heading"] > 2.2
		and fast_corner["lateral"] < 2.2
		and fast_corner["slip_rear"] < 0.36
		and fast_corner["speed"] < 16.5
		and fast_corner["dz85"] > -13.0,
		"held throttle at 50 km/h carves through a city junction"
	)
	var faster_corner := _vehicle_throttle_turn_result(16.7, 1.0)
	# At 60 km/h the centre is 15.6 m from the steering point and the body is
	# nearly sideways at 85 degrees, so its half-width is the southward extent.
	# Requiring the centre to stay under 16 m leaves the car on the roadway.
	_check(
		faster_corner["heading"] > 2.2
		and faster_corner["slip_rear"] < 0.36
		and faster_corner["dz85"] > -16.0,
		"held throttle at 60 km/h stays on the roadway"
	)
	var low_speed_turn := _vehicle_throttle_turn_result(5.6, 1.0)
	_check(
		low_speed_turn["heading"] > 0.8
		and low_speed_turn["lateral"] < 3.0
		and low_speed_turn["slip_rear"] < 0.35,
		"full lock at 20 km/h stays out of a spin"
	)

	var probe := (load("res://scenes/vehicles/car.tscn") as PackedScene).instantiate() as Car
	_check(probe != null, "the driven sedan scene instantiates")
	if probe != null:
		add_child(probe)
		probe.global_position = player.global_position + Vector3(9.0, 0.12, 9.0)
		probe.rotation.y = 0.0
		player.enter_vehicle(probe)
		_check(
			hud.hint_label.text.contains("handbrake"),
			"the HUD switches to driving controls on entry"
		)
		_check(
			hud.vehicle_condition_label.visible
			and hud.vehicle_condition_label.text.contains("100"),
			"the HUD shows body condition while driving"
		)
		await _wait_physics(24)
		_check(probe.detail_rig_ready(), "the driven sedan builds its detail rig")
		_check(probe.wheel_rig_count() == 4, "the detail rig has four wheel pivots")
		_check(
			probe.suspension_contact_count() >= 2,
			"suspension rays find the road under the wheels"
		)
		_check(
			probe.wheel_compressions().size() == 4,
			"every wheel reports a compression value"
		)
		_check(
			probe.drivetrain.rpm >= Drivetrain.IDLE_RPM,
			"the driven sedan reports engine speed"
		)
		_check(
			absf(probe.body_pitch()) < 0.2 and absf(probe.body_roll()) < 0.2,
			"body pitch and roll stay inside the suspension limit"
		)
		_check(
			Sfx.tyre_roll_playing() and Sfx.skid_playing(),
			"driving starts the tyre roll and skid loops"
		)
		Sfx.update_tyres(0.5, 0.8, 0.0)
		_check(
			is_equal_approx(Sfx.tyre_roll_level(), 0.5)
			and is_equal_approx(Sfx.skid_level(), 0.8),
			"tyre audio tracks road speed and skid intensity"
		)
		var base_headlight := probe.headlight_energy()
		var impacts: Array = []
		probe.impact_registered.connect(
			func(strength: float, zone: String): impacts.append([strength, zone])
		)
		var condition_before := probe.condition
		var left_damage := probe.apply_impact_damage(
			20.0, Vector3(-0.95, 0.55, -1.2)
		)
		_check(
			is_equal_approx(left_damage, 24.0)
			and is_equal_approx(probe.condition, condition_before - 24.0),
			"a left-side hit removes condition once"
		)
		_check(
			is_equal_approx(probe.zone_damage_for("left"), 24.0)
			and is_equal_approx(probe.zone_damage_for("front"), 0.0),
			"a left-side hit only damages the left panel"
		)
		_check(
			probe.has_damage_patch("left")
			and not probe.has_damage_patch("right")
			and not probe.has_damage_patch("rear"),
			"the left-side hit crumples the left panel"
		)
		_check(
			player.camera_rig.impact_shake() > 0.0,
			"the crash kicks the chase camera"
		)
		_check(
			hud.vehicle_condition_label.text.contains("76")
			and hud.vehicle_condition_label.text.contains("LEFT"),
			"the HUD reports body condition and the struck panel"
		)
		var front_damage := probe.apply_impact_damage(
			8.0, Vector3(0.2, 0.5, -2.2)
		)
		_check(
			is_equal_approx(front_damage, 9.6)
			and is_equal_approx(probe.zone_damage_for("front"), 9.6),
			"a front hit records front-panel damage"
		)
		_check(
			hud.vehicle_condition_label.text.contains("66")
			and hud.vehicle_condition_label.text.contains("FRONT"),
			"the HUD updates after a second hit"
		)
		_check(
			probe.damage_patch_count() == 2,
			"front and left damage produce two panel patches"
		)
		_check(
			probe.headlight_energy() < base_headlight,
			"front damage dims the headlights"
		)
		_check(
			impacts.size() == 2 and String(impacts[1][1]) == "front",
			"the impact signal names the struck zone"
		)
		probe.repair_vehicle()
		_check(
			is_equal_approx(probe.condition, Vehicle.MAX_CONDITION)
			and probe.damage_patch_count() == 0,
			"the garage repair clears directional panel damage"
		)
		_check(
			is_equal_approx(probe.zone_damage_for("left"), 0.0)
			and is_equal_approx(probe.zone_damage_for("front"), 0.0),
			"repair resets every body zone"
		)
		_check(
			is_equal_approx(probe.headlight_energy(), base_headlight),
			"repair restores the headlight output"
		)
		player.exit_vehicle()
		_check(
			hud.hint_label.text.contains("run") and hud.hint_label.text.contains("walk"),
			"the HUD returns to on-foot controls on exit"
		)
		_check(
			not hud.vehicle_condition_label.visible,
			"the body strip hides after leaving the car"
		)
		await _wait_physics(30)
		_check(
			not Sfx.tyre_roll_playing() and not Sfx.skid_playing(),
			"exiting stops the tyre loops"
		)
		probe.queue_free()
		await _wait_physics(2)

	var fx := SkidFx.new()
	fx.name = "SkidFxProbe"
	add_child(fx)
	var contacts: Array[Vector3] = [
		Vector3(0.0, 0.02, 0.0),
		Vector3(1.0, 0.02, 0.0),
	]
	for index in 12:
		fx.update_skid(1.0, contacts, 0.0, 0.1)
	_check(fx.mark_count() > 0, "a skid lays marks on the road")
	_check(fx.smoke_count() > 0, "a hard skid emits tyre smoke")
	fx.reset()
	_check(
		fx.mark_count() == 0 and fx.smoke_count() == 0,
		"skid FX resets its marks and smoke"
	)
	fx.queue_free()
	await _wait_physics(2)


func _vehicle_brake_distance(wetness: float) -> float:
	var drive := Drivetrain.new()
	var dyn := VehicleDynamics.new()
	drive.reset(15.0)
	dyn.reset(15.0)
	var distance := 0.0
	for index in 60 * 8:
		if dyn.forward_speed <= 0.1:
			break
		distance += dyn.forward_speed / 60.0
		dyn.step(1.0 / 60.0, drive, 0.0, 1.0, 0.0, false, wetness, Vehicle.TOP_SPEED)
	return distance


## Holds full throttle and full lock for three seconds. The stability assist
## must keep the car carving instead of letting a keyboard corner spin it.
func _vehicle_throttle_turn_result(speed: float, steer: float) -> Dictionary:
	var drive := Drivetrain.new()
	var dyn := VehicleDynamics.new()
	drive.reset(speed)
	dyn.reset(speed)
	var heading := 0.0
	var yaw := 0.0
	var x := 0.0
	var z := 0.0
	var z85 := INF
	var max_lateral := 0.0
	var max_slip := 0.0
	for index in 180:
		dyn.step(
			1.0 / 60.0, drive, 1.0, 0.0, steer, false, 0.0, Vehicle.TOP_SPEED
		)
		heading += dyn.yaw_rate / 60.0
		var heading_basis := Vector2(-sin(yaw), -cos(yaw))
		var left_basis := Vector2(-cos(yaw), sin(yaw))
		x += (
			heading_basis.x * dyn.forward_speed
			+ left_basis.x * dyn.lateral_speed
		) / 60.0
		z += (
			heading_basis.y * dyn.forward_speed
			+ left_basis.y * dyn.lateral_speed
		) / 60.0
		yaw += dyn.yaw_rate / 60.0
		if is_inf(z85) and absf(heading) >= deg_to_rad(85.0):
			z85 = z
		max_lateral = maxf(max_lateral, absf(dyn.lateral_speed))
		max_slip = maxf(max_slip, absf(dyn.slip_rear))
	return {
		"heading": heading,
		"lateral": max_lateral,
		"slip_rear": max_slip,
		"speed": dyn.forward_speed,
		"dz85": z85,
	}


func _vehicle_turn_result(handbrake: bool) -> Dictionary:
	var drive := Drivetrain.new()
	var dyn := VehicleDynamics.new()
	drive.reset(15.0)
	dyn.reset(15.0)
	var heading := 0.0
	var max_yaw := 0.0
	var max_lateral := 0.0
	var max_lateral_accel := 0.0
	var max_slip := 0.0
	for index in 30:
		dyn.step(1.0 / 60.0, drive, 0.0, 0.0, 1.0, handbrake, 0.0, Vehicle.TOP_SPEED)
		heading += dyn.yaw_rate / 60.0
		max_yaw = maxf(max_yaw, absf(dyn.yaw_rate))
		max_lateral = maxf(max_lateral, absf(dyn.lateral_speed))
		max_lateral_accel = maxf(max_lateral_accel, absf(dyn.lateral_accel))
		max_slip = maxf(max_slip, absf(dyn.slip_front))
	return {
		"heading": absf(heading),
		"yaw": max_yaw,
		"lateral": max_lateral,
		"lateral_accel": max_lateral_accel,
		"slip_front": max_slip,
		"speed": absf(dyn.forward_speed),
	}


## R9-3: rush hour, nightlife, and rain change the street schedule.
func _check_weather_schedule() -> void:
	_check(
		CitySchedule.pedestrian_speed_multiplier(8.0, 0.0)
		> CitySchedule.pedestrian_speed_multiplier(3.0, 0.0),
		"commuters walk faster than the late-night crowd"
	)
	_check(
		CitySchedule.pedestrian_idle_multiplier(3.0, 0.0)
		> CitySchedule.pedestrian_idle_multiplier(8.0, 0.0),
		"nightlife lingers longer than rush hour"
	)
	_check(
		CitySchedule.pedestrian_idle_multiplier(8.0, 0.9)
		< CitySchedule.pedestrian_idle_multiplier(8.0, 0.0) * 0.4,
		"rain strips the loitering out of the street"
	)
	_check(
		CitySchedule.traffic_speed_multiplier(8.0, 0.0)
		> CitySchedule.traffic_speed_multiplier(3.0, 0.0),
		"rush-hour traffic moves faster than night traffic"
	)
	_check(
		CitySchedule.crowd_visible_radius(220.0, 8.0, 0.9)
		< CitySchedule.crowd_visible_radius(220.0, 8.0, 0.0),
		"rain shrinks the visible crowd ring"
	)

	clock.set_weather("clear", true)
	clock.set_hour(8.0, true)
	await _wait_physics(40)
	var walker := get_tree().get_first_node_in_group("pedestrians") as Pedestrian
	_check(walker != null, "a walker is available for the schedule probe")
	if walker != null:
		_check(
			walker.schedule_speed_scale > 1.0,
			"rush-hour walkers hurry"
		)
		_check(
			walker.schedule_idle_scale < 0.9,
			"rush-hour walkers stop loitering"
		)
		clock.set_weather("rain", true)
		await _wait_physics(40)
		_check(
			walker.schedule_idle_scale < 0.35,
			"rain sends the crowd indoors"
		)

	var city := main.get("city") as CityGenerator
	if city != null:
		clock.set_weather("clear", true)
		clock.set_hour(12.0, true)
		city.refresh_crowd()
		var clear_radius := float(city.crowd_stats()["visible_radius"])
		clock.set_weather("rain", true)
		city.refresh_crowd()
		var rain_radius := float(city.crowd_stats()["visible_radius"])
		_check(rain_radius < clear_radius, "the streamed crowd shelters in rain")
		_check(
			String(city.crowd_stats()["phase"]) == "SHELTER",
			"the crowd reports its shelter schedule"
		)
		_check(
			float(city.crowd_stats()["active"]) >= 24.0,
			"rain keeps at least 24 foreground walkers active"
		)

	clock.set_weather("clear", true)
	clock.set_hour(21.0, true)
	await _wait_physics(2)


## R4-14: deterministic secondary idles and the furniture/doorway lookups that
## place them. Pure selection rules are checked first, then a live walker is
## seated on a real bench and given a phone to prove the pose/prop path runs.
func _check_pedestrian_activities() -> void:
	_check(
		PedestrianActivity.roll(1234567) == PedestrianActivity.roll(1234567),
		"secondary idle rolls are deterministic per walker seed"
	)
	_check(
		PedestrianActivity.choose(91, 0.9, false, false, true)
		== PedestrianActivity.Kind.SHELTER,
		"heavy rain overrides the idle roll and sends a walker to shelter"
	)
	_check(
		PedestrianActivity.choose(91, 0.0, false, true, true)
		!= PedestrianActivity.Kind.SHELTER,
		"dry idlers never pick the shelter pose"
	)
	var sit_rolls := 0
	var smoke_rolls := 0
	for seed_value in 60:
		var pick := PedestrianActivity.choose(seed_value, 0.0, false, true, false)
		if pick == PedestrianActivity.Kind.SIT:
			sit_rolls += 1
		if pick == PedestrianActivity.Kind.SMOKE:
			smoke_rolls += 1
	_check(sit_rolls > 0, "some idle rolls choose a bench seat")
	_check(smoke_rolls > 0, "some idle rolls choose a cigarette")
	_check(
		PedestrianActivity.prop_kind(PedestrianActivity.Kind.PHONE) == "phone",
		"the phone activity names its hand prop"
	)
	_check(
		PedestrianActivity.is_seated(PedestrianActivity.Kind.SIT),
		"only the sit activity is seated"
	)
	_check(
		PedestrianActivity.needs_pose(PedestrianActivity.Kind.TALK)
		and not PedestrianActivity.needs_pose(PedestrianActivity.Kind.LOOK),
		"gesture activities request the additive pose layer"
	)

	var city := main.get("city") as CityGenerator
	_check(city != null, "the city is available for the activity probe")
	var walker := get_tree().get_first_node_in_group("pedestrians") as Pedestrian
	_check(walker != null, "a walker is available for the activity probe")
	if city == null or walker == null:
		return
	_check(
		city.activity_benches.size() >= 20,
		"building blocks plan street benches for the crowd"
	)
	_check(
		city.shelter_points.size() == city.enterable_buildings.size(),
		"every enterable doorway provides a rain-shelter point"
	)
	if city.activity_benches.is_empty():
		return
	var bench: Dictionary = city.activity_benches[0]
	var seat: Vector3 = bench["seat"]
	_check(
		not city.nearest_activity_bench(seat).is_empty(),
		"the bench query finds the seat it was built from"
	)
	_check(
		city.nearest_activity_bench(seat + Vector3(60.0, 0.0, 0.0)).is_empty(),
		"the bench query refuses seats outside its reach"
	)

	if not city.enterable_buildings.is_empty():
		var entry: Dictionary = city.enterable_buildings[0]
		var door: Vector3 = entry["door"]
		var shelter := city.nearest_shelter(door)
		_check(
			shelter != Vector3.ZERO and shelter.distance_to(door) < 1.2,
			"the shelter query returns the doorway threshold"
		)
		_check(
			city.nearest_shelter(Vector3(4000.0, 0.0, 4000.0)) == Vector3.ZERO,
			"the shelter query rejects doorways beyond its reach"
		)

	# Seat the live walker and let the blend and visual offset settle.
	walker.debug_reset_at(Vector3(seat.x, 0.12, seat.z))
	walker.debug_activity(PedestrianActivity.Kind.SIT, bench)
	await _wait_physics(36)
	_check(
		walker.activity_name() == "sit",
		"the seated activity reports its label"
	)
	_check(
		walker.activity_blend() > 0.85,
		"the seated pose reaches full blend"
	)
	_check(
		walker.activity_offset().y < -0.25,
		"the seated body folds down onto the bench"
	)

	# A phone pose must raise the hand and spawn the foreground prop.
	var near_node := city.sidewalk_graph.nearest_node(player.global_position)
	var near_point := city.sidewalk_graph.point(near_node)
	walker.debug_reset_at(near_point + Vector3(1.5, 0.0, 0.0))
	walker._set_walker_near(true)
	walker.debug_activity(PedestrianActivity.Kind.PHONE)
	await _wait_physics(24)
	_check(
		walker.activity_name() == "phone",
		"the phone activity reports its label"
	)
	_check(
		walker.activity_blend() > 0.6,
		"the phone pose blends in"
	)
	_check(
		walker.prop_visible("phone"),
		"the foreground walker shows a phone in its hand"
	)

	# Rain must route an idling walker toward a doorway.
	if not city.enterable_buildings.is_empty():
		var entry: Dictionary = city.enterable_buildings[0]
		var door: Vector3 = entry["door"]
		var node := city.sidewalk_graph.nearest_node(door)
		walker.debug_place(node, node)
		walker._schedule_clock = clock
		clock.wetness = 0.9
		var started := walker._try_seek_shelter(5.0)
		_check(started, "rain starts a route to a sheltered doorway")
		_check(
			walker.is_seeking_shelter(),
			"the walker reports that it is heading for cover"
		)
		walker.rescue_to_sidewalk(node)

	clock.set_weather("clear", true)
	clock.wetness = 0.0
	clock.set_hour(21.0, true)
	await _wait_physics(2)


## R8-5: pedestrian trips must end at real places instead of orbiting a kerb.
## The city plans anchors for benches, shop doors, park paths, and plazas; the
## planner must leave the current block and label the trip for debug/tests.
func _check_pedestrian_trips() -> void:
	var city := main.get("city") as CityGenerator
	_check(city != null, "the city is available for the trip probe")
	if city == null or city.sidewalk_graph == null:
		return
	var graph := city.sidewalk_graph
	_check(
		city.activity_errands.size() >= 80,
		"the city plans a broad set of errand anchors"
	)
	var kinds := {}
	var on_own_block := 0
	for raw in city.activity_errands:
		var errand := raw as Dictionary
		kinds[String(errand.get("kind", ""))] = true
		var anchor: Vector3 = errand["point"]
		var node := graph.nearest_node(anchor)
		if node >= 0 and graph.block_of_node(node) == graph.block_of_position(anchor):
			on_own_block += 1
	_check(
		on_own_block == city.activity_errands.size(),
		"every errand routes to a node on its own block"
	)
	_check(
		kinds.has("bench") and kinds.has("shop")
		and kinds.has("park") and kinds.has("plaza")
		and kinds.has("cafe") and kinds.has("vendor"),
		"errands cover benches, shop doors, parks, plazas, cafés, and vendors"
	)

	var walker := get_tree().get_first_node_in_group("pedestrians") as Pedestrian
	_check(walker != null, "a walker is available for the trip probe")
	if walker == null:
		return
	var start := graph.block_node(15, 15, 2)
	var errand := walker.call("_pick_errand", graph.point(start)) as Dictionary
	_check(not errand.is_empty(), "a corner can plan a real errand")
	if not errand.is_empty():
		var anchor: Vector3 = errand["point"]
		_check(
			graph.block_of_position(anchor) != graph.block_of_node(start),
			"errands end on another block"
		)
		_check(
			String(errand.get("label", "")) != "",
			"errands carry a destination label"
		)

	var cross_block := 0
	var labels := {}
	var errands := 0
	for attempt in 12:
		walker.current_node = start
		walker.path = [start]
		walker.path_index = 0
		walker._rng.seed = 1000 + attempt
		walker.call("_choose_destination")
		if walker.path.size() < 2:
			continue
		labels[walker.trip_label] = true
		var destination := int(walker.path[walker.path.size() - 1])
		if graph.block_of_node(destination) != graph.block_of_node(start):
			cross_block += 1
		if walker.trip_kind == Pedestrian.Trip.ERRAND:
			errands += 1
			_check(
				(walker.get("_trip_anchor") as Vector3) != Vector3.ZERO,
				"an errand trip carries its real-world anchor"
			)
	_check(
		cross_block >= 10,
		"planned trips cross to another block (%d/12)" % cross_block
	)
	_check(labels.size() >= 2, "trip labels name the errand or commute")
	_check(errands > 0, "the planner sends some walkers on real errands")

	# A pooled walker can be recycled mid-errand. The fresh route must not keep
	# steering toward the old shop, bench, or shelter target.
	walker._set_activity(PedestrianActivity.Kind.BROWSE)
	walker._local_target = Vector3(999.0, 0.0, 999.0)
	walker._pending_activity = PedestrianActivity.Kind.SIT
	walker._pending_bench = {"position": Vector3.ZERO}
	walker._seeking_shelter = true
	walker._shelter_node = start
	walker.health = 1.0
	walker.call("relocate_to_node", start)
	_check(
		walker.activity == PedestrianActivity.Kind.NONE,
		"relocating a pooled walker clears its activity pose"
	)
	_check(
		walker._local_target == Vector3.ZERO,
		"relocating clears a stale errand target"
	)
	_check(
		walker._pending_activity == PedestrianActivity.Kind.NONE,
		"relocating clears a pending activity"
	)
	_check(walker._pending_bench.is_empty(), "relocating clears a pending bench")
	_check(not walker._seeking_shelter, "relocating clears the shelter errand")
	_check(
		walker.health == Pedestrian.MAX_HEALTH,
		"relocating a pooled walker restores its health"
	)
	walker.rescue_to_sidewalk(start)


## R10-6: staffed carts, window shoppers, staff breaks, and carried props.
## Pure activity rules are checked first, then the plan data, then live walkers.
func _check_street_activity() -> void:
	var city := main.get("city") as CityGenerator
	_check(city != null, "the city is available for the street-activity probe")
	if city == null:
		return
	_check(
		PedestrianActivity.label(PedestrianActivity.Kind.VENDOR) == "vendor"
		and PedestrianActivity.label(PedestrianActivity.Kind.BROWSE) == "browse",
		"vendor and browse activities report their labels"
	)
	_check(
		PedestrianActivity.needs_pose(PedestrianActivity.Kind.VENDOR)
		and PedestrianActivity.needs_pose(PedestrianActivity.Kind.BROWSE),
		"vendor and browse activities request the additive pose layer"
	)
	_check(
		city.pedestrians.size() == CityGenerator.PEDESTRIAN_COUNT,
		"street vendors come out of the existing crowd budget"
	)
	_check(
		city.street_vendors.size() >= 8,
		"nearby snack carts are staffed by vendors"
	)
	var staffed_ok := true
	for raw in city.street_vendors:
		var stall := raw as Dictionary
		var staffed := stall.get("walker") as Pedestrian
		if staffed == null or not staffed.is_street_vendor():
			staffed_ok = false
	_check(staffed_ok, "every staffed cart owns a live vendor walker")

	var browse: Dictionary = {}
	var break_errand: Dictionary = {}
	for raw in city.activity_errands:
		var errand := raw as Dictionary
		match String(errand.get("kind", "")):
			"browse":
				browse = errand
			"break":
				break_errand = errand
	_check(not browse.is_empty(), "shop frontages plan window-browsing errands")
	_check(not break_errand.is_empty(), "office frontages plan staff-break errands")
	_check(
		String(browse.get("carry", "")) == "shopping_bag",
		"window shoppers carry a shopping bag"
	)
	_check(
		String(break_errand.get("carry", "")) == "coffee_cup",
		"staff on a break carry a coffee"
	)
	_check(
		browse.has("yaw") and break_errand.has("yaw"),
		"browse and break errands fix the walker's facing"
	)

	if city.street_vendors.is_empty():
		return
	# The pose probe needs the cart inside the crowd's live radius. Pick the
	# nearest stall and stand on its customer side, then let the crowd manager
	# activate the vendor before measuring the blend.
	var stall: Dictionary = city.street_vendors[0]
	var nearest := INF
	for raw in city.street_vendors:
		var candidate := raw as Dictionary
		var candidate_staff: Vector3 = candidate["staff"]
		var distance := candidate_staff.distance_squared_to(player.global_position)
		if distance < nearest:
			nearest = distance
			stall = candidate
	var vendor_outward: Vector3 = (stall["outward"] as Vector3).normalized()
	player.teleport_to(
		(stall["staff"] as Vector3) + vendor_outward * 3.0 + Vector3.UP * 0.2
	)
	await _wait_physics(20)
	var anchor: Vector3 = stall["anchor"]
	var outward: Vector3 = (stall["outward"] as Vector3).normalized()
	var staff: Vector3 = stall["staff"]
	var service_position: Vector3 = (stall["service"] as Dictionary)["position"]
	_check(
		(staff - anchor).dot(outward) < -0.1,
		"the vendor post sits behind the cart"
	)
	_check(
		service_position.distance_to(anchor) > staff.distance_to(anchor),
		"customers reach the counter from the open sidewalk"
	)

	# A live vendor keeps the post, faces the street, and works the counter.
	var vendor := stall.get("walker") as Pedestrian
	if vendor != null:
		vendor.set_population_active(true)
		vendor._set_walker_near(true)
		await _wait_physics(36)
		_check(
			vendor.activity_name() == "vendor",
			"staffed carts run the vendor pose"
		)
		_check(
			vendor.activity_blend() > 0.8,
			"the vendor pose reaches full blend"
		)
		_check(
			vendor.global_position.distance_to(staff) < 0.35,
			"the vendor stays on its post"
		)
		_check(
			vendor.facing().dot(outward) > 0.75,
			"the vendor faces the open sidewalk"
		)

	# A live shopper browses with a bag; a commuter carries a case on the move.
	var walker := get_tree().get_first_node_in_group("pedestrians") as Pedestrian
	if walker == null:
		_check(false, "a walker is available for the street-activity probe")
		return
	var browse_node := city.sidewalk_graph.nearest_node(player.global_position)
	var browse_spot := city.sidewalk_graph.point(browse_node)
	walker.debug_reset_at(browse_spot + Vector3(1.2, 0.0, 0.0))
	walker._set_walker_near(true)
	walker.debug_carry("shopping_bag")
	walker.debug_activity(PedestrianActivity.Kind.BROWSE)
	await _wait_physics(28)
	_check(
		walker.activity_name() == "browse",
		"the window-shopping activity reports its label"
	)
	_check(
		walker.prop_visible("shopping_bag"),
		"the foreground shopper holds a shopping bag"
	)
	var walk_node := city.sidewalk_graph.nearest_node(player.global_position)
	var walk_point := city.sidewalk_graph.point(walk_node)
	walker.debug_reset_at(walk_point + Vector3(1.2, 0.0, 0.0))
	walker._set_walker_near(true)
	await _wait_physics(2)
	walker.debug_carry("briefcase")
	await _wait_physics(8)
	_check(
		walker.prop_visible("briefcase"),
		"a commuter carries a briefcase while walking"
	)
	walker.debug_carry("")


## R2-10: the outer ring reads as a working industrial district. Sawtooth
## roofs, truck doors, and silos come from hash-derived block data, so the
## city RNG sequence and the existing layout stay untouched.
func _check_industrial_identity() -> void:
	var city := main.get("city") as CityGenerator
	_check(city != null, "the city is available for the industrial probe")
	if city == null:
		return
	var industrial_blocks := 0
	var yards := 0
	var sawteeth := 0
	var silos := 0
	var bays := 0
	var canopies := 0
	var posts := 0
	var fascias := 0
	var signs := 0
	var sawtooth_roofs_clear := true
	var sawtooth_yard := false
	for i in CityGenerator.GRID_SIZE:
		for j in CityGenerator.GRID_SIZE:
			if city.district_at(i, j) != CityGenerator.District.INDUSTRIAL:
				continue
			industrial_blocks += 1
			for raw in city.block_buildings(i, j):
				var spec := raw as Dictionary
				var kit: Array = spec.get("industrial", [])
				if kit.is_empty():
					continue
				yards += 1
				var teeth := 0
				for raw_prop in kit:
					var prop := raw_prop as Dictionary
					match String(prop.get("kind", "")):
						"sawtooth":
							teeth += 1
							sawteeth += 1
						"silo":
							silos += 1
						"door":
							bays += 1
						"canopy":
							canopies += 1
						"post":
							posts += 1
						"fascia":
							fascias += 1
						"sign":
							signs += 1
				if teeth > 0:
					sawtooth_yard = true
					var roof: Array = spec.get("roof", [])
					if not roof.is_empty():
						sawtooth_roofs_clear = false
	print(
		"[Industrial] blocks=%d yards=%d sawteeth=%d silos=%d doors=%d"
		% [industrial_blocks, yards, sawteeth, silos, bays]
	)
	_check(
		industrial_blocks >= 40,
		"the city keeps a broad industrial outer ring"
	)
	_check(yards >= 30, "industrial lots plan a working yard kit")
	_check(sawteeth >= 30, "sawtooth roofs break up the industrial skyline")
	_check(silos >= 1, "shipyard silos rise above the sheds")
	_check(bays >= 30, "loading bays face the industrial street")
	_check(canopies >= bays, "every loading bay gets a weather canopy")
	_check(posts >= bays * 2, "loading canopies stand on posts")
	_check(
		fascias >= yards,
		"every industrial lot gets a pale eaves fascia"
	)
	_check(signs >= bays, "loading bays carry painted frontage signs")
	_check(
		sawtooth_roofs_clear and sawtooth_yard,
		"sawtooth roofs replace generic rooftop clutter"
	)


## R10-5: café furniture and vendor carts must land on real shop frontages,
## expose a working street-snack counter, and keep the new recessed doorways.
func _check_street_commerce() -> void:
	var city := main.get("city") as CityGenerator
	_check(city != null, "the city is available for the commerce probe")
	if city == null:
		return
	_check(
		city.activity_cafe_seats.size() >= 4,
		"café frontages plan chairs for the crowd"
	)
	_check(
		city.commerce_vendor_stalls.size() >= 1,
		"commercial blocks plan vendor carts"
	)
	var seats_clear := true
	for raw in city.activity_cafe_seats:
		var seat: Vector3 = (raw as Dictionary)["seat"]
		if city.is_inside_building(seat, 0.0):
			seats_clear = false
	_check(seats_clear, "every café seat sits outside the building mass")

	var cafe_plan_ok := false
	if not city.activity_cafe_seats.is_empty():
		var cafe_seat: Vector3 = (
			(city.activity_cafe_seats[0] as Dictionary)["seat"]
		)
		var cafe_plan := city.plan_cell(city.cell_coord_at(cafe_seat))
		cafe_plan_ok = (
			not cafe_plan.cafe_tables.is_empty()
			and not cafe_plan.cafe_chairs.is_empty()
		)
	_check(cafe_plan_ok, "the café set clips into its streamed cell plan")

	var shop_count := 0
	var shallow_shop := 0
	var all_recessed := true
	for raw in city.enterable_buildings:
		var entry := raw as Dictionary
		var recess := float(entry.get("door_recess", 0.0))
		if recess < 0.5:
			all_recessed = false
		if String(entry.get("archetype", "")) == "shop":
			shop_count += 1
			if recess < 0.85:
				shallow_shop += 1
	_check(shop_count > 0, "the city plans enterable shopfronts")
	_check(
		all_recessed,
		"every enterable doorway has a real recessed threshold"
	)
	_check(
		shallow_shop == 0,
		"shop doorways use the deep entry alcove"
	)

	var vendor_service: Dictionary = {}
	var vendor_cell: CityCell = null
	for node in get_tree().get_nodes_in_group("city_cells"):
		var cell := node as CityCell
		for raw in cell.interactable_services:
			var service := raw as Dictionary
			if (
				vendor_service.is_empty()
				and String(service.get("kind", "")) == "vendor"
			):
				vendor_service = service
				vendor_cell = cell
	_check(not vendor_service.is_empty(), "a loaded vendor cart exposes a service")
	_check(
		not vendor_service.is_empty()
		and String(vendor_service.get("label", "")) == "street snack",
		"the vendor service names a street snack"
	)
	_check(
		not vendor_service.is_empty()
		and int(vendor_service.get("price", 0)) == 3,
		"the street snack costs $3"
	)
	if vendor_cell != null:
		_check(
			vendor_cell.get_node_or_null("CommerceWood") != null,
			"the vendor cell carries batched cart furniture"
		)
		_check(
			vendor_cell.get_node_or_null("CommerceCanopies") != null,
			"the vendor cell carries its canopy batch"
		)
		var produce_node := (
			vendor_cell.get_node_or_null("CommerceProduce") as MultiMeshInstance3D
		)
		_check(
			produce_node != null
			and produce_node.multimesh != null
			and produce_node.multimesh.instance_count >= 6,
			"the vendor cart batches its produce fruit"
		)

	var interactor := main.get("street_interactor") as StreetInteractor
	if not vendor_service.is_empty() and interactor != null:
		var service_position: Vector3 = vendor_service["position"]
		_check(
			not city.is_inside_building(service_position, 0.0),
			"the vendor counter faces the open sidewalk"
		)
		player.teleport_to(Vector3(service_position.x, 0.2, service_position.z))
		GameState.set_money(100)
		player.health = 50.0
		player.hud.set_health(player.health)
		await _wait_physics(12)
		_check(
			interactor.current_kind() == "service",
			"the vendor cart claims the interaction prompt"
		)
		var before_health := player.health
		_check(interactor.interact_with_nearest(), "the street snack purchase runs")
		_check(GameState.money == 97, "the street snack costs $3")
		_check(player.health > before_health + 2.0, "the street snack restores health")
		player.health = PlayerController.MAX_HEALTH
		player.hud.set_health(player.health)
		GameState.set_money(100)
		interactor.interact_with_nearest()
		_check(GameState.money == 100, "a full player is not charged for a snack")
		player.health = PlayerController.MAX_HEALTH
		player.hud.set_health(player.health)


## R9-2: puddles are deterministic per cell and only draw when the road is wet.
func _check_puddles() -> void:
	var city := main.get("city") as CityGenerator
	_check(city != null, "the city is available for the puddle probe")
	if city == null:
		return
	var coord := city.cell_coord_at(Vector3.ZERO)
	var plan := city.plan_cell(coord)
	_check(not plan.puddles.is_empty(), "road cells plan rain puddles")
	var again := city.plan_cell(coord)
	_check(
		again.puddles.size() == plan.puddles.size(),
		"puddle layout is deterministic per cell"
	)
	if not plan.puddles.is_empty():
		var first: Transform3D = plan.puddles[0]
		_check(
			first.origin.y > 0.02 and first.origin.y < 0.04,
			"puddles sit on the asphalt surface"
		)

	clock.set_weather("rain", true)
	await _wait_physics(4)
	var puddles: MultiMeshInstance3D = null
	for node in get_tree().get_nodes_in_group("city_cells"):
		puddles = node.get_node_or_null("Puddles") as MultiMeshInstance3D
		if puddles != null:
			break
	_check(puddles != null, "streamed cells carry puddle geometry")
	if puddles != null:
		_check(puddles.visible, "rain reveals the puddles")
		clock.set_weather("clear", true)
		await _wait_physics(4)
		await _settle_weather()
		_check(not puddles.visible, "clear weather hides the puddles")


func _check_view_modes() -> void:
	player.firearm.set_armed(false)
	player.camera_rig.clear_view_override()
	await _wait_physics(2)
	_check(not player.camera_rig.is_first_person(), "player starts in third person")
	_check(hud.view_label.text == "THIRD PERSON", "HUD shows third person")

	_dispatch_action("toggle_view")
	await _wait_physics(2)
	_check(player.camera_rig.is_shoulder(), "V cycles to the second-person shoulder view")
	_check(player.camera_rig.has_explicit_view(), "V sets an explicit view override")
	_check(hud.view_label.text == "SECOND PERSON", "HUD shows second person")

	_dispatch_action("toggle_view")
	await _wait_physics(2)
	_check(player.camera_rig.is_first_person(), "V cycles from second to first person")
	_check(hud.view_label.text == "FIRST PERSON", "HUD shows first person")

	_dispatch_action("toggle_view")
	await _wait_physics(2)
	_check(not player.camera_rig.is_first_person(), "V cycles back to third person")
	_check(hud.view_label.text == "THIRD PERSON", "HUD returns to third person")

	player.camera_rig.set_explicit_view_mode(CameraRig.View.SHOULDER)
	await _wait_physics(12)
	_check(
		player.camera_rig.shoulder_blend() > 0.9,
		"the shoulder camera reaches its close framing"
	)
	_check(
		player.camera_rig.spring_arm.spring_length < 3.0,
		"second person pulls the spring arm in"
	)
	_check(
		player.camera_rig.camera.position.x > 0.4,
		"second person frames over the shoulder"
	)
	player.camera_rig.clear_view_override()

	player.camera_rig.clear_view_override()
	player.firearm.set_armed(true)
	await _wait_physics(4)
	_check(player.camera_rig.is_first_person(), "drawing the pistol still enters first person")
	_check(hud.view_label.text == "FIRST PERSON", "HUD follows the weapon view")

	player.camera_rig.set_explicit_view(false)
	await _wait_physics(2)
	player.firearm.set_armed(true)
	await _wait_physics(4)
	_check(not player.camera_rig.is_first_person(), "explicit third person survives drawing a pistol")
	player.firearm.set_armed(false)
	player.camera_rig.clear_view_override()
	await _wait_physics(2)


func _check_crouch() -> void:
	_dispatch_action("crouch")
	await _wait_physics(12)
	_check(player.is_crouched(), "C toggles crouch")
	_check(player.camera_rig.position.y < 1.7, "crouch lowers the camera")
	_check(hud.condition_label.text.contains("CROUCHED"), "HUD reports crouching")
	_dispatch_action("crouch")
	await _wait_physics(20)
	_check(not player.is_crouched(), "C stands the player back up")
	_check(player.camera_rig.position.y > 1.8, "camera returns to standing height")


func _check_sprint_pace() -> void:
	player.global_position = Vector3(27.0, 0.2, 27.0)
	player.camera_rig.rotation.y = PI * 0.5
	player.velocity = Vector3.ZERO
	player.melee.reset_state()
	await _wait_physics(2)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _wait_physics(75)
	var sprint_speed := Vector2(player.velocity.x, player.velocity.z).length()
	print("[WORLD] sprint speed %.2f at %s" % [sprint_speed, player.global_position])
	Input.action_release("sprint")
	Input.action_release("move_forward")
	_check(sprint_speed > PlayerController.WALK_SPEED, "sprint is faster than a walk")
	_check(not ("stamina_bar" in hud), "the HUD no longer carries a stamina bar")
	await _wait_physics(120)
	_check(player.melee.try_attack(), "a punch is available after a run")
	player.melee.reset_state()

	# The walk modifier is a real third pace, not a label: holding it after a
	# sprint settles the body back to a controlled step.
	Input.action_press("move_forward")
	Input.action_press("walk")
	await _wait_physics(45)
	var walk_speed := Vector2(player.velocity.x, player.velocity.z).length()
	Input.action_release("walk")
	Input.action_release("move_forward")
	_check(
		walk_speed > 1.0 and walk_speed < PlayerController.WALK_SPEED * 0.85,
		"holding walk caps the body at a walking pace"
	)
	await _wait_physics(10)

	Input.action_press("move_right")
	await _wait_physics(24)
	var lean := absf(player.camera_rig.camera.rotation.z)
	Input.action_release("move_right")
	await _wait_physics(30)
	var settled_lean := absf(player.camera_rig.camera.rotation.z)
	_check(lean > 0.002, "strafing banks the camera")
	_check(settled_lean < lean, "camera lean settles after the strafe")


func _check_animation_state() -> void:
	# The shared state machine first: thresholds, hysteresis, and priority.
	var anim := CharacterAnimState.new()
	anim.update(0.1, 0.0, false, false, false)
	_check(anim.state_name() == "IDLE", "the animation state starts idle")
	anim.update(0.1, 2.0, false, false, false)
	_check(anim.state_name() == "WALK", "walking speed selects the walk state")
	anim.update(0.1, 3.5, false, false, false)
	_check(anim.state_name() == "RUN", "running speed selects the run state")
	anim.update(0.1, 3.1, false, false, false)
	_check(anim.state_name() == "RUN", "run hysteresis holds through a small slowdown")
	anim.update(0.1, 2.5, false, false, false)
	_check(anim.state_name() == "WALK", "a larger slowdown drops back to walk")
	anim.update(0.1, 0.12, false, false, false)
	_check(anim.state_name() == "WALK", "walk hysteresis holds near a stop")
	anim.update(0.1, 0.0, false, false, false)
	_check(anim.state_name() == "IDLE", "stopping returns the body to idle")
	anim.update(0.1, 4.0, true, false, false)
	_check(anim.state_name() == "AIM", "aiming wins over locomotion")
	anim.update(0.1, 4.0, false, true, false)
	_check(anim.state_name() == "HIT", "a hit interrupts the aim pose")
	anim.update(0.1, 0.0, false, true, true)
	_check(anim.state_name() == "DEATH", "death outranks every other state")
	_check(anim.death_blend > 0.0, "death eases the body toward the ground")
	_check(
		CharacterAnimState.speed_scale(6.6, 3.3, 0.72, 2.2)
		> CharacterAnimState.speed_scale(1.65, 3.3, 0.72, 2.2),
		"the walk cycle speeds up with movement"
	)
	_check(
		is_equal_approx(
			CharacterAnimState.speed_scale(0.0, 3.3, 0.62, 2.2), 0.62
		),
		"the walk cycle respects its minimum rate"
	)

	# Player: guard reports aim, sprint reports run, and releasing settles back.
	player.global_position = Vector3(27.0, 0.2, 27.0)
	player.velocity = Vector3.ZERO
	await _wait_physics(4)
	_check(
		player.player_rig.animation_state_name() == "IDLE",
		"a standing player reports the idle state"
	)
	Input.action_press("block")
	await _wait_physics(3)
	_check(
		player.player_rig.animation_state_name() == "AIM",
		"a raised guard reports the aim state"
	)
	Input.action_release("block")
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _wait_physics(20)
	_check(
		player.player_rig.animation_locomotion_name() == "RUN",
		"a sprinting player reports the run state"
	)
	_check(
		player.player_rig.animation_speed_scale() > 1.5,
		"the player's walk clip speeds up at a run"
	)
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await _wait_physics(30)
	_check(
		player.player_rig.animation_state_name() != "RUN",
		"releasing sprint leaves the run state"
	)

	# Crowd: a fleeing walker uses the run state and a faster walk cycle.
	var city := main.get("city") as CityGenerator
	_check(city != null, "the city is available for the animation probe")
	var walker: Pedestrian = null
	if city != null:
		for candidate in city.pedestrians:
			if candidate.can_recycle():
				walker = candidate
				break
	_check(walker != null, "an idle walker is available for the crowd probe")
	if walker != null and city != null:
		var node := city.sidewalk_graph.nearest_node(player.global_position)
		walker.debug_place(node, node)
		await _wait_physics(2)
		walker.panic_from(walker.global_position + Vector3(2.0, 0.0, 0.0), 2.0)
		await _wait_physics(20)
		_check(
			walker.animation_locomotion_name() == "RUN",
			"a fleeing pedestrian reports the run state"
		)
		_check(
			walker.animation_speed_scale() > 1.5,
			"the crowd's walk clip speeds up into a flee"
		)
		walker.rescue_to_sidewalk(node)
		await _wait_physics(2)

	# Police: pursuit runs, stagger hits, down is death, and revive recovers.
	# Pause the director so its no-heat recall cannot overwrite the probe states.
	var director := main.get("police") as PoliceDirector
	if director != null:
		director.set_physics_process(false)
	var officer: PoliceOfficer = null
	var best_distance := INF
	if director != null:
		for candidate in director.officers:
			var distance := candidate.global_position.distance_to(
				player.global_position
			)
			# Stay inside the chase give-up radius but outside baton reach, so
			# the probe measures running rather than an immediate recall.
			if distance >= 8.0 and distance < 45.0 and distance < best_distance:
				best_distance = distance
				officer = candidate
		if officer == null and not director.officers.is_empty():
			officer = director.officers[0]
	_check(officer != null, "an officer is available for the animation probe")
	if officer != null:
		# Drive the shared state machine directly. The director's pathing can
		# briefly zero velocity at a corner, which made the animation probe
		# depend on where the nearest officer happened to be standing.
		var was_physics := officer.is_physics_processing()
		officer.set_physics_process(false)
		officer.state = PoliceOfficer.State.CHASE
		officer.velocity = Vector3(0.0, 0.0, PoliceOfficer.CHASE_SPEED)
		for _frame in 6:
			officer.call("_animate_visual", 1.0 / 60.0)
		_check(
			officer.animation_locomotion_name() == "RUN",
			"a pursuing officer reports the run state"
		)
		officer.state = PoliceOfficer.State.STAGGER
		officer._stagger_timer = 0.4
		officer.velocity = Vector3.ZERO
		for _frame in 2:
			officer.call("_animate_visual", 1.0 / 60.0)
		_check(
			officer.animation_state_name() == "HIT",
			"a staggered officer reports the hit state"
		)
		officer.state = PoliceOfficer.State.DOWN
		officer._down_timer = 1.0
		for _frame in 2:
			officer.call("_animate_visual", 1.0 / 60.0)
		_check(
			officer.animation_state_name() == "DEATH",
			"a downed officer reports the death state"
		)
		officer.revive()
		officer.call("_animate_visual", 1.0 / 60.0)
		_check(
			officer.animation_state_name() != "DEATH",
			"reviving an officer clears the death state"
		)
		officer.set_physics_process(was_physics)
	if director != null:
		director.set_physics_process(true)


func _check_foot_grounding() -> void:
	# Shared stance/contact maths first: the player, police, and crowd all use
	# these helpers, so a regression here would silently unplant every rig.
	_check(
		FootGrounding.stance_weight(0.20, true) > 0.99,
		"the left foot is planted early in the walk cycle"
	)
	_check(
		FootGrounding.stance_weight(0.20, false) < 0.01,
		"the right foot is swinging early in the walk cycle"
	)
	_check(
		FootGrounding.stance_weight(0.80, false) > 0.99,
		"the right foot takes over the stance late in the cycle"
	)
	_check(
		FootGrounding.ground_lift(0.0, CityGenerator.CURB_HEIGHT) > 0.15,
		"a delayed curb step lifts the visible body onto the slab"
	)
	_check(
		is_zero_approx(FootGrounding.ground_lift(0.16, 0.0)),
		"grounding never pushes a body down through a lower surface"
	)
	var knee := FootGrounding.solve_knee(
		Vector3.ZERO,
		Vector3(0.0, -0.60, 0.0),
		Vector3(0.0, 0.0, 0.20),
		0.40,
		0.40
	)
	_check(
		is_equal_approx(knee.distance_to(Vector3.ZERO), 0.40)
		and is_equal_approx(knee.distance_to(Vector3(0.0, -0.60, 0.0)), 0.40),
		"two-bone IK keeps both leg segments at their rest length"
	)
	var slope_normal := Vector3(0.28, 0.96, 0.0).normalized()
	var slope_quat := FootGrounding.slope_quaternion(slope_normal)
	_check(
		(slope_quat * Vector3.UP).angle_to(slope_normal) < 0.01,
		"the body tilt matches the ground normal"
	)
	var steep := FootGrounding.slope_quaternion(Vector3(0.0, 0.10, 0.99).normalized())
	_check(
		(steep * Vector3.UP).angle_to(Vector3.UP)
		<= FootGrounding.MAX_GROUND_ANGLE + 0.001,
		"steep faces clamp the body tilt instead of folding the character"
	)
	var flat := FootGrounding.project_on_plane(Vector3(1.0, -0.3, 0.0), Vector3.UP)
	_check(
		absf(flat.y) < 0.001 and flat.x > 0.9,
		"the foot plane projection removes the slope component"
	)

	# Flat-ground plant: both feet should sit on the pavement while idle.
	player.global_position = Vector3(27.0, 0.2, 27.0)
	player.velocity = Vector3.ZERO
	player.camera_rig.set_explicit_view(true)
	player.camera_rig.set_first_person(false)
	await _wait_physics(30)
	_check(player.player_rig.foot_ik_active(), "idle foot IK is active on flat ground")
	var flat_left := player.player_rig.foot_ground_clearance("foot_L")
	var flat_right := player.player_rig.foot_ground_clearance("foot_R")
	_check(
		absf(flat_left) < 0.055 and absf(flat_right) < 0.055,
		"both idle feet meet the pavement"
	)

	# Raised slab: the capsule and both feet must find the 16 cm curb top.
	var slab := _spawn_test_slab(Vector3(24.0, 0.0, 24.0), Vector3(6.0, 0.16, 6.0), 0.0)
	player.global_position = Vector3(24.0, 1.4, 24.0)
	player.velocity = Vector3.ZERO
	await _wait_physics(45)
	_check(player.is_on_floor(), "the player lands on the test slab")
	var slab_left := player.player_rig.foot_ground_clearance("foot_L")
	var slab_right := player.player_rig.foot_ground_clearance("foot_R")
	_check(
		absf(slab_left) < 0.06 and absf(slab_right) < 0.06,
		"both feet plant on the raised slab"
	)
	slab.queue_free()
	await _wait_physics(2)

	# Ramp: the body tips into the slope and both feet still find contact.
	var ramp := _spawn_test_slab(
		Vector3(24.0, 1.0, 24.0), Vector3(6.0, 0.16, 6.0), -0.35
	)
	player.global_position = Vector3(24.0, 2.4, 24.0)
	player.velocity = Vector3.ZERO
	await _wait_physics(60)
	_check(player.is_on_floor(), "the player stands on the test ramp")
	_check(
		absf(player.player_rig.slope_tilt_angle() - 0.35) < 0.09,
		"the body leans with the ramp normal"
	)
	var ramp_left := player.player_rig.foot_ground_clearance("foot_L")
	var ramp_right := player.player_rig.foot_ground_clearance("foot_R")
	_check(
		absf(ramp_left) < 0.07 and absf(ramp_right) < 0.07,
		"both feet follow the ramp instead of hovering or sinking"
	)
	ramp.queue_free()
	await _wait_physics(2)

	# Airborne: planting must switch off so the jump arc is not glued down.
	player.global_position = Vector3(27.0, 3.0, 27.0)
	player.velocity = Vector3(0.0, 2.0, 0.0)
	await _wait_physics(3)
	_check(
		not player.player_rig.foot_ik_active(),
		"foot IK releases while airborne"
	)

	# Crowd and police share the upward-only curb lift. Force their roots below
	# the slab and tick the visible body once, then check the correction.
	var city := main.get("city") as CityGenerator
	_check(city != null, "the city is available for the grounding probe")
	if city != null:
		var walker: Pedestrian = null
		for candidate in city.pedestrians:
			if candidate.can_recycle():
				walker = candidate
				break
		if walker != null:
			var node := city.sidewalk_graph.nearest_node(player.global_position)
			walker.debug_place(node, node)
			await _wait_physics(2)
			var sidewalk := city.sidewalk_graph.sidewalk_height(walker.global_position)
			walker.global_position.y = sidewalk - CityGenerator.CURB_HEIGHT
			walker.call("_tick_realistic_walker", 0.05)
			_check(
				walker.ground_lift() > 0.02,
				"a crowd walker lifts its visible feet onto a delayed curb"
			)
			walker.rescue_to_sidewalk(node)
		else:
			_check(false, "a walker is available for the grounding probe")
		var director := main.get("police") as PoliceDirector
		var officer: PoliceOfficer = null
		if director != null and not director.officers.is_empty():
			officer = director.officers[0]
		_check(officer != null, "an officer is available for the grounding probe")
		if officer != null:
			var officer_sidewalk := city.sidewalk_graph.sidewalk_height(
				officer.global_position
			)
			officer.global_position.y = officer_sidewalk - CityGenerator.CURB_HEIGHT
			officer.call("_animate_visual", 0.05)
			_check(
				officer.ground_lift() > 0.02,
				"an officer lifts its boots onto a delayed curb"
			)

	player.global_position = PlayerController.SPAWN_POSITION
	player.velocity = Vector3.ZERO
	await _wait_physics(20)


func _check_hit_reactions() -> void:
	# Pure reaction maths: the tilt axis must point along the knockback
	# direction, and a full fall must ease down, hold, and rise cleanly.
	var side := FallReaction.tilt_quaternion(Vector3.FORWARD, PI * 0.5)
	_check(
		(side * Vector3.UP).angle_to(Vector3.FORWARD) < 0.01,
		"a directional reaction tips the body toward the impact"
	)
	var fall := FallReaction.new()
	fall.begin(Vector3.BACK)
	fall.tick(0.12)
	_check(
		fall.angle > 0.15 and fall.angle < FallReaction.MAX_ANGLE,
		"an authored fall eases through the first beat"
	)
	fall.tick(0.40)
	_check(
		fall.phase == FallReaction.Phase.GROUNDED
		and absf(fall.angle - FallReaction.MAX_ANGLE) < 0.01
		and fall.lift > 0.1,
		"the body settles onto the pavement instead of snapping flat"
	)
	var grounded_angle := fall.angle
	fall.begin(Vector3.LEFT)
	fall.tick(0.016)
	_check(
		fall.angle >= grounded_angle - 0.005 and fall.lift > 0.1,
		"a second hit keeps a grounded body down instead of popping upright"
	)
	fall.recover()
	fall.tick(FallReaction.RISE_SECONDS + 0.05)
	_check(
		fall.is_upright() and absf(fall.angle) < 0.001 and fall.lift < 0.001,
		"the stand-up clears the fall and its pavement lift"
	)

	# Player: a side hit stores its direction and leans the whole body away,
	# then the flinch relaxes without leaving the rig tilted.
	player.camera_rig.set_explicit_view(false)
	player.teleport_to(Vector3(27.0, 0.2, 27.0))
	player.velocity = Vector3.ZERO
	player.restore_health()
	player.melee.reset_state()
	await _wait_physics(20)
	var source := player.global_position + Vector3(2.0, 0.0, 0.0)
	player.take_melee_hit(6.0, source)
	await _wait_physics(10)
	_check(
		player.hit_direction().dot(Vector3.LEFT) > 0.9,
		"the player stores the knockback direction"
	)
	_check(
		player.player_rig.slope_tilt_angle() > 0.03,
		"the player leans away from a side impact"
	)
	await _wait_physics(70)
	_check(
		player.player_rig.slope_tilt_angle() < 0.01,
		"the player flinch settles back to upright"
	)

	# Crowd: a non-lethal shot drives a directional fall, holds the body on the
	# ground for the knockdown beat, then stands it up before fleeing.
	var city := main.get("city") as CityGenerator
	var walker: Pedestrian = null
	if city != null:
		for candidate in city.pedestrians:
			if candidate.can_recycle():
				walker = candidate
				break
	_check(walker != null, "a walker is available for the hit-reaction probe")
	if walker == null:
		return
	walker.set_physics_process(false)
	walker.debug_reset_at(Vector3(22.0, 0.2, 36.0))
	walker.take_firearm_hit(
		10.0, Vector3.BACK, walker.global_position + Vector3.UP
	)
	for _frame in 30:
		walker.call("_tick_realistic_walker", 1.0 / 60.0)
	_check(walker.fall_angle() > 1.2, "a shot civilian falls over")
	_check(walker.state == Pedestrian.State.DOWN, "the civilian holds the ground beat")
	for _frame in 80:
		walker.call("_tick_realistic_walker", 1.0 / 60.0)
		if walker.state == Pedestrian.State.DOWN:
			walker.call("_tick_down", 1.0 / 60.0)
	_check(
		walker.state == Pedestrian.State.FLEE,
		"the civilian gets up and flees after the fall"
	)
	_check(walker.fall_angle() < 0.02, "the civilian stand-up clears the fall")
	walker.set_physics_process(true)
	walker.rescue_to_sidewalk(city.sidewalk_graph.nearest_node(walker.global_position))


func _spawn_test_slab(center: Vector3, size: Vector3, pitch: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "FootGroundingProbe"
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = center + Vector3(0.0, size.y * 0.5, 0.0)
	body.rotation.x = pitch
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	main.add_child(body)
	return body


func _check_injury_and_bandage() -> void:
	player.restore_health()
	await _wait_physics(2)
	var before := player.health
	var damage := player.take_melee_hit(30.0, player.global_position + Vector3(2.0, 0.0, 0.0))
	_check(is_equal_approx(damage, 30.0), "unblocked melee damage is exact")
	_check(is_equal_approx(player.health, before - 30.0), "health drops by the exact damage")
	_check(not player.wounds.is_empty(), "a heavy hit records a wound")
	_check(player.bleeding > 0.0, "a heavy hit causes bleeding")
	_check(hud.condition_label.text.contains("BLEEDING"), "HUD reports bleeding")
	var health_before_bandage := player.health
	var bandages_before := player.bandages
	_check(player.use_bandage(), "bandage action succeeds while bleeding")
	_check(player.bleeding == 0.0, "bandage stops bleeding")
	_check(player.wounds.is_empty(), "bandage clears recorded wounds")
	_check(player.bandages == bandages_before - 1, "bandage consumes one supply")
	_check(player.health > health_before_bandage, "bandage restores a little health")
	_check(not hud.condition_label.text.contains("BLEEDING"), "HUD clears the bleeding state")
	_check(not player.use_bandage(), "bandage is refused without a wound")
	_check(player.bandages == bandages_before - 1, "a refused bandage consumes nothing")

	# Light hits bruise and slow the player but must not bleed.
	player.restore_health()
	player.take_melee_hit(12.0, player.global_position + Vector3(0.0, 0.0, 2.0))
	_check(player.bleeding == 0.0, "light hits do not bleed")
	_check(not player.wounds.is_empty(), "light hits still record a bruise")


func _check_job_log() -> void:
	var job_log := main.get_node_or_null("JobLog") as JobLog
	_check(job_log != null, "main scene owns the contract desk")
	if job_log == null:
		return
	_check(not job_log.is_open(), "job log starts closed")
	job_log.open()
	_check(job_log.is_open() and get_tree().paused, "job log opens and pauses the tree")
	var entries := job_log.entries()
	_check(entries.size() == 4, "job log lists the mission and three side jobs")
	var categories := {}
	for entry in entries:
		categories[str(entry.get("category", ""))] = true
	for category in ["MISSION", "DELIVERY", "THEFT", "SHAKEDOWN"]:
		_check(categories.has(category), "job log categorises %s" % category)
	var tracked := 0
	for entry in entries:
		if bool(entry.get("tracked", false)):
			tracked += 1
	_check(tracked == 1, "job log marks the active contract as tracked")
	job_log.set_filter(JobLog.FILTER_SIDE)
	_check(job_log.filter() == JobLog.FILTER_SIDE, "job log filters side jobs")
	_check(
		job_log.get_node("Root").find_children("*", "Button", true, false).size() >= 3,
		"side-job filter keeps the three job cards"
	)
	var before := GameState.notifications.size()
	GameState.notify(GameState.CATEGORY_JOB, "Job log probe")
	_check(GameState.notifications.size() == before + 1, "notifications are recorded")
	_check(
		str(GameState.notifications[-1].get("category", "")) == GameState.CATEGORY_JOB,
		"notifications keep their category"
	)
	_check(hud.toast_label.text == "Job log probe", "notifications still reach the HUD toast")
	_check(hud._toast_tag.text == GameState.CATEGORY_JOB, "HUD toast shows its category")
	job_log.set_filter(JobLog.FILTER_LOG)
	_check(job_log.filter() == JobLog.FILTER_LOG, "job log opens the notification view")
	job_log.close()
	_check(not job_log.is_open() and not get_tree().paused, "job log closes and resumes")


func _check_contacts() -> void:
	var book := main.get("contact_book") as ContactBook
	_check(book != null, "main scene owns the contact book")
	if book == null:
		return
	_check(
		book.contact_ids().size() == 8
		and book.contact_ids()[0] == "rosa"
		and book.contact_ids()[1] == "kade"
		and book.contact_ids()[2] == "mara"
		and book.contact_ids()[3] == "nell"
		and book.contact_ids()[4] == "hollis"
		and book.contact_ids()[5] == "wren"
		and book.contact_ids()[6] == "sable"
		and book.contact_ids()[7] == "ivo",
		"the contact book holds Rosa, Kade, Mara, Nell, Hollis, Wren, Sable, and Ivo"
	)
	_check(book.trust("rosa") == 12, "Rosa starts at her authored trust")
	_check(book.trust("kade") == 8, "Kade starts at his authored trust")
	_check(book.trust("mara") == 10, "Mara starts at her authored trust")
	_check(book.trust("nell") == 6, "Nell starts at her authored trust")
	_check(book.trust("hollis") == 9, "Hollis starts at his authored trust")
	_check(book.trust("wren") == 7, "Wren starts at her authored trust")
	_check(book.trust("sable") == 6, "Sable starts at her authored trust")
	_check(book.trust("ivo") == 8, "Ivo starts at his authored trust")
	_check(
		ContactBook.contact_id_for_giver("Mara") == "mara"
		and ContactBook.contact_id_for_giver("nell") == "nell"
		and ContactBook.contact_id_for_giver("Hollis") == "hollis"
		and ContactBook.contact_id_for_giver("Wren") == "wren"
		and ContactBook.contact_id_for_giver("Sable") == "sable"
		and ContactBook.contact_id_for_giver("Ivo") == "ivo",
		"contract giver names map to their relationship ids"
	)
	_check(book.tier("rosa") == "STRANGER", "a new fixer starts as a stranger")
	_check(ContactBook.next_tier_at(12) == 20, "the next tier sits at 20 trust")
	_check(ContactBook.tier_for(20) == "KNOWN", "20 trust reads as known")
	_check(ContactBook.tier_for(50) == "TRUSTED", "50 trust reads as trusted")
	_check(ContactBook.tier_for(80) == "INNER CIRCLE", "80 trust reaches the inner circle")
	_check(ContactBook.next_tier_at(80) == -1, "the top tier has no next threshold")

	# The book listens to the live job signals instead of polling run state.
	var delivery := get_tree().get_first_node_in_group("delivery_job") as DeliveryJob
	var theft := get_tree().get_first_node_in_group("theft_job") as TheftJob
	var intimidation := get_tree().get_first_node_in_group("intimidation_job") as IntimidationJob
	_check(delivery != null and theft != null and intimidation != null, "the side jobs exist")
	if delivery == null or theft == null or intimidation == null:
		return
	delivery.delivered.emit(200)
	_check(book.trust("rosa") == 16, "a delivered parcel builds Rosa's trust")
	_check(book.completed("rosa") == 1, "the delivery counts for Rosa")
	_check(book.contact("rosa")["last"] == "Courier run delivered", "Rosa records the reason")
	delivery.run_expired.emit()
	_check(book.trust("rosa") == 14, "an expired parcel costs Rosa trust")
	_check(book.failed("rosa") == 1, "the expiry counts as a failure")
	theft.delivered.emit(300)
	intimidation.collected.emit(150)
	_check(book.trust("kade") == 19, "delivered cars and collected debts build Kade")
	_check(book.completed("kade") == 2, "Kade counts both kinds of work")

	var events: Array[Dictionary] = []
	book.relationship_changed.connect(
		func(id: String, trust: int, delta: int, tier_changed: bool) -> void:
			events.append({
				"id": id, "trust": trust, "delta": delta, "tier": tier_changed
			})
	)
	book.adjust("kade", 5, "Debt collected", "completed")
	_check(events.size() == 1, "a relationship change emits once")
	if not events.is_empty():
		_check(events[0]["id"] == "kade", "the change names the contact")
		_check(events[0]["trust"] == 24, "the change reports the new trust")
		_check(events[0]["delta"] == 5, "the change reports its delta")
		_check(events[0]["tier"], "crossing 20 reports a tier change")
	_check(book.tier("kade") == "KNOWN", "24 trust reads as known")
	_check(
		hud.toast_label.text.contains("Kade is now KNOWN"),
		"a tier change announces itself on the HUD"
	)
	book.adjust("kade", 5, "", "completed")
	_check(not events[-1]["tier"], "staying inside a tier reports no tier change")
	_check(book.tier("kade") == "KNOWN", "29 trust stays known")
	book.adjust("kade", 21, "Reset probe")
	_check(events[-1]["tier"], "crossing 50 reports a tier change")
	_check(book.tier("kade") == "TRUSTED", "50 trust reads as trusted")
	book.adjust("rosa", 500, "Reset probe")
	_check(book.trust("rosa") == 100, "trust clamps at 100")
	_check(book.tier("rosa") == "INNER CIRCLE", "maximum trust is the inner circle")
	book.adjust("rosa", -500, "Reset probe")
	_check(book.trust("rosa") == 0, "trust clamps at zero")
	_check(book.tier("rosa") == "STRANGER", "zero trust is a stranger")

	# A contract credits the contact who gave it, not always Rosa.
	var mara_before := book.trust("mara")
	var rosa_before := book.trust("rosa")
	var giver_probe := MissionDefinition.from_dictionary({
		"id": "giver_probe",
		"title": "Giver Probe",
		"giver": "Mara",
		"steps": [{
			"id": "one",
			"objective": "Go",
			"prompt": "Go",
			"position": [0.0, 0.0, 0.0],
		}],
	})
	_check(giver_probe != null, "a giver probe definition parses")
	var mission := get_tree().get_first_node_in_group("mission") as MissionManager
	if giver_probe != null and mission != null:
		mission.mission_completed.emit(giver_probe)
	_check(
		book.trust("mara") == mara_before + 10,
		"a contract credits Mara when she gives it"
	)
	_check(book.trust("rosa") == rosa_before, "another giver leaves Rosa's trust alone")
	book.load_save_data({})
	_check(book.trust("rosa") == 12 and book.trust("kade") == 8, "a blank load restores defaults")
	_check(book.trust("mara") == 10 and book.trust("nell") == 6, "a blank load restores Ash Row")
	_check(book.trust("hollis") == 9 and book.trust("wren") == 7, "a blank load restores Kilnworks")
	_check(book.trust("sable") == 6 and book.trust("ivo") == 8, "a blank load restores Meridian")
	_check(book.completed("kade") == 0, "a blank load clears counted work")

	# The contract desk exposes the relationships in a dedicated tab.
	var toast_before := hud.toast_label.text
	var notes_before := GameState.notifications.size()
	GameState.record(GameState.CATEGORY_CONTACT, "Record probe")
	_check(
		GameState.notifications.size() == notes_before + 1,
		"a secondary record enters the notification log"
	)
	_check(
		str(GameState.notifications[-1].get("message", "")) == "Record probe",
		"the secondary record keeps its message"
	)
	_check(
		hud.toast_label.text == toast_before,
		"a secondary record does not replace the visible toast"
	)
	var job_log := main.get_node_or_null("JobLog") as JobLog
	_check(job_log != null, "the contact tab lives on the contract desk")
	if job_log == null:
		return
	job_log.open()
	job_log.set_filter(JobLog.FILTER_CONTACTS)
	_check(job_log.filter() == JobLog.FILTER_CONTACTS, "the desk filters contacts")
	var cards := job_log.contact_entries()
	_check(cards.size() == 8, "the contacts tab holds eight cards")
	var names := []
	for card in cards:
		names.append(str(card.get("title", "")))
		_check(bool(card.get("is_contact", false)), "a contact card is flagged as a contact")
		_check(int(card.get("distance", 0)) == -1, "a contact card has no world distance")
		_check(str(card.get("detail", "")).contains("LAST"), "a contact card keeps its history")
	_check(
		names.has("Rosa") and names.has("Kade")
		and names.has("Mara") and names.has("Nell")
		and names.has("Hollis") and names.has("Wren")
		and names.has("Sable") and names.has("Ivo"),
		"the cards name all eight contacts"
	)
	_check(
		job_log.get_node("Root").find_children("*", "Button", true, false).size() >= 9,
		"the contacts tab keeps the filter and card buttons"
	)
	job_log.set_filter(JobLog.FILTER_ALL)
	job_log.close()
	_check(not job_log.is_open(), "the contact check closes the desk")


func _check_mission_catalog() -> void:
	var catalog := main.get("mission_catalog") as MissionCatalog
	_check(catalog != null, "main scene owns the mission catalog")
	if catalog == null:
		return
	var entries := catalog.entries()
	_check(entries.size() == 30, "the catalog holds thirty authored missions")
	if entries.size() != 30:
		return
	var seen := {}
	for entry in entries:
		var mission_id := str(entry.get("id", ""))
		_check(not mission_id.is_empty(), "a catalog mission keeps its id")
		_check(not seen.has(mission_id), "catalog mission ids are unique")
		seen[mission_id] = true
		_check(
			FileAccess.file_exists(str(entry.get("path", ""))),
			"catalog mission %s has a file" % mission_id
		)
		_check(not str(entry.get("title", "")).is_empty(), "catalog mission has a title")
		_check(int(entry.get("steps", 0)) >= 2, "catalog mission has authored beats")
		_check(str(entry.get("brief", "")).length() > 20, "catalog mission has a brief")
	_check(str(entries[0].get("id", "")) == "first_job", "First Job opens the catalog")
	_check(str(entries[0].get("status", "")) == "ACTIVE", "the first contract starts active")
	_check(str(entries[6].get("id", "")) == "rent_day", "Rent Day opens the Ash Row arc")
	_check(str(entries[11].get("id", "")) == "clock_out", "Clock Out closes the Ash Row arc")
	_check(str(entries[12].get("id", "")) == "night_shift", "Night Shift opens the Kilnworks yard arc")
	_check(str(entries[16].get("id", "")) == "waybill", "Waybill opens the Kilnworks paper arc")
	_check(str(entries[19].get("id", "")) == "closing_book", "Closing Book closes the Kilnworks catalog")
	_check(str(entries[20].get("id", "")) == "opening_bell", "Opening Bell opens the Meridian arc")
	_check(str(entries[24].get("id", "")) == "closing_bell", "Closing Bell closes the Meridian arc")
	_check(str(entries[25].get("id", "")) == "spare_key", "Spare Key opens the concourse arc")
	_check(str(entries[29].get("id", "")) == "last_guest", "Last Guest closes the catalog")
	_check(str(entries[6].get("giver", "")) == "Mara", "Mara gives the first Ash Row contract")
	_check(str(entries[9].get("giver", "")) == "Nell", "Nell gives the ledger contracts")
	_check(str(entries[12].get("giver", "")) == "Hollis", "Hollis gives the yard contracts")
	_check(str(entries[16].get("giver", "")) == "Wren", "Wren gives the manifest contracts")
	_check(str(entries[20].get("giver", "")) == "Sable", "Sable gives the exchange contracts")
	_check(str(entries[25].get("giver", "")) == "Ivo", "Ivo gives the concourse contracts")
	for index in range(1, entries.size()):
		_check(
			str(entries[index].get("status", "")) == "LOCKED",
			"later contract %d waits for the previous one" % index
		)
	_check(not catalog.can_start("first_job"), "the active contract cannot be restarted")
	_check(not catalog.can_start("the_short_straw"), "a locked contract cannot be started")
	_check(catalog.completed_count() == 0, "a new run has no completed contracts")
	_check(str(catalog.get_save_data().get("active", "")) == "first_job", "the catalog saves its active contract")

	var short := MissionDefinition.load_file(catalog.path_for("the_short_straw"))
	_check(short != null, "the second contract parses")
	if short != null:
		_check(short.title == "The Short Straw", "the second contract keeps its title")
		var vanish := short.steps[short.find_step_index("vanish")]
		_check(bool(vanish.get("arrive", false)), "an escape beat can complete on arrival")
		var counter := short.steps[short.find_step_index("counter")]
		_check(float(counter.get("heat", 0.0)) == 12.0, "a delivery beat can raise heat")
		_check(float(counter.get("time_limit", 0.0)) == 150.0, "a delivery beat can be timed")

	var heavy := MissionDefinition.load_file(catalog.path_for("heavy_weather"))
	_check(heavy != null, "the third contract parses")
	if heavy != null:
		var deliver := heavy.steps[heavy.find_step_index("deliver")]
		_check(bool(deliver.get("in_vehicle", false)), "a drive beat requires a vehicle")
		_check(bool(deliver.get("vehicle_required", false)), "a drive beat fails on foot")
		_check(float(deliver.get("radius", 0.0)) == 7.0, "the lock-up beat uses the lock-up radius")

	var branching_ok := true
	var branches_resolve := true
	for entry in entries.slice(1):
		var definition := MissionDefinition.load_file(
			catalog.path_for(str(entry.get("id", "")))
		)
		if definition == null:
			branching_ok = false
			branches_resolve = false
			continue
		var approach_beats := 0
		for step in definition.steps:
			var approaches: Array = step.get("approaches", [])
			if approaches.size() >= 2:
				approach_beats += 1
			for raw in approaches:
				var next_id := str((raw as Dictionary).get("next", ""))
				if (
					not next_id.is_empty()
					and next_id != "complete"
					and definition.find_step_index(next_id) < 0
				):
					branches_resolve = false
		if approach_beats < 1:
			branching_ok = false
	_check(branching_ok, "every authored contract offers a branching approach")
	_check(branches_resolve, "every authored branch target resolves")

	var city := main.get("city") as CityGenerator
	_check(city != null, "mission anchors resolve against the city")
	if city != null:
		for anchor in [
			"office_reception_north",
			"office_open_east",
			"shop_market_east",
			"shop_boutique_south",
			"shop_cafe_east",
			"shop_cafe_west",
			"shop_cafe_east_kerb",
			"shop_cafe_west_kerb",
			"shop_boutique_south_kerb",
			"ash_clock",
			"ash_clock_north",
			"ash_clock_kerb",
			"home_ash_row_west",
			"home_ash_row_east",
			"home_ash_row_north",
			"home_ash_row_south",
			"home_ash_row_west_kerb",
			"home_ash_row_east_kerb",
			"home_ash_row_south_kerb",
			"kilnworks_gate",
			"kilnworks_north",
			"kilnworks_kerb",
			"kilnworks_warehouse",
			"kilnworks_workshop",
			"kilnworks_warehouse_kerb",
			"kilnworks_workshop_kerb",
			"kilnworks_dock_north",
			"kilnworks_dock_south",
			"kilnworks_dock_east",
			"kilnworks_dock_west",
			"meridian_spire",
			"meridian_gate",
			"meridian_north",
			"meridian_kerb",
			"meridian_exchange",
			"meridian_exchange_kerb",
			"meridian_floor",
			"meridian_floor_kerb",
			"meridian_concourse",
			"meridian_concourse_kerb",
		]:
			_check(
				city.interior_anchor(anchor) != Vector3.ZERO,
				"mission anchor %s resolves" % anchor
			)


## Dialogue is content too: every catalog entry opens and closes with a line,
## every line names a speaker and a VO cue, and the HUD band is separate from
## the toast feed. The schema rejects unknown beats, duplicate lines, and
## malformed voice cues.
func _check_mission_dialogue() -> void:
	var mission := get_tree().get_first_node_in_group("mission") as MissionManager
	var catalog := main.get("mission_catalog") as MissionCatalog
	_check(mission != null and catalog != null, "dialogue has a runner and catalog")
	if mission == null or catalog == null:
		return
	_check(mission.has_signal("dialogue_line"), "the runner exposes a dialogue signal")
	_check(
		str(mission.last_dialogue.get("at", "")) == "start",
		"the first contract publishes its opening line"
	)
	_check(str(mission.last_dialogue.get("speaker", "")) == "Rosa", "the opening line names Rosa")
	_check(
		str(mission.last_dialogue.get("voice", "")) == "rosa_first_job_start",
		"the opening line carries its voice cue"
	)
	_check(
		MissionManager.voice_path("rosa_first_job_start").ends_with("/rosa_first_job_start.wav"),
		"a voice cue resolves to the VO folder"
	)

	hud.show_dialogue("Rosa", "Probe line", 30.0)
	_check(hud.dialogue_panel.visible, "the HUD shows a dialogue band")
	_check(hud.dialogue_speaker_label.text == "Rosa", "the band names the speaker")
	_check(hud.dialogue_text_label.text == "Probe line", "the band shows the line")
	hud.clear_dialogue()
	_check(not hud.dialogue_panel.visible, "the HUD can clear a dialogue line")

	var openings_and_closings := true
	var all_voiced := true
	for entry in catalog.entries():
		var definition := MissionDefinition.load_file(catalog.path_for(str(entry.get("id", ""))))
		if definition == null:
			openings_and_closings = false
			all_voiced = false
			continue
		if definition.dialogue_for("start").is_empty() \
				or definition.dialogue_for("complete").is_empty():
			openings_and_closings = false
		for line in definition.dialogue:
			if str(line.get("voice", "")).is_empty():
				all_voiced = false
	_check(openings_and_closings, "every contract has opening and closing dialogue")
	_check(all_voiced, "every authored line carries a VO cue")

	var probe := {
		"id": "dialogue_probe",
		"title": "Dialogue Probe",
		"steps": [
			{"id": "one", "objective": "Go", "prompt": "Go", "position": [0, 0, 0]},
		],
	}
	var bad := probe.duplicate(true)
	bad["dialogue"] = "not an array"
	_check(
		", ".join(MissionDefinition.validate(bad)).contains("dialogue must be an array"),
		"dialogue must be an array"
	)
	bad = probe.duplicate(true)
	bad["dialogue"] = [{"at": "missing", "speaker": "Rosa", "text": "Line"}]
	_check(
		", ".join(MissionDefinition.validate(bad)).contains("is not a step id"),
		"an unknown dialogue beat is rejected"
	)
	bad = probe.duplicate(true)
	bad["dialogue"] = [
		{"at": "start", "speaker": "Rosa", "text": "One"},
		{"at": "start", "speaker": "Kade", "text": "Two"},
	]
	_check(
		", ".join(MissionDefinition.validate(bad)).contains("already used"),
		"a beat cannot carry two lines"
	)
	bad = probe.duplicate(true)
	bad["dialogue"] = [{
		"at": "start", "speaker": "Rosa", "text": "Line", "voice": "Rosa Start",
	}]
	_check(
		", ".join(MissionDefinition.validate(bad)).contains("lowercase cue name"),
		"a voice cue must be a lowercase identifier"
	)


## Approaches are alternate valid methods for one beat: the runner tracks the
## nearest target whose `when` condition matches, completes the beat at any of
## them, and follows that approach's `next` id into a branch. The schema keeps
## branch targets honest, and save/load resumes a branch by step id.
func _check_mission_branching() -> void:
	var probe := {
		"id": "branch_probe",
		"title": "Branch Probe",
		"reward": 0,
		"steps": [
			{
				"id": "choose",
				"objective": "Reach the drop",
				"prompt": "Go",
				"position": [0.0, 0.0, 0.0],
				"radius": 3.0,
				"approaches": [
					{
						"id": "front",
						"objective": "Use the front door",
						"position": [3.0, 0.0, 0.0],
						"next": "front_done",
					},
					{
						"id": "side",
						"objective": "Use the side door",
						"position": [-3.0, 0.0, 0.0],
						"next": "side_done",
					},
				],
			},
			{
				"id": "front_done",
				"objective": "Leave by the front",
				"prompt": "Go",
				"position": [6.0, 0.0, 0.0],
				"next": "finish",
			},
			{
				"id": "side_done",
				"objective": "Leave by the side",
				"prompt": "Go",
				"position": [-6.0, 0.0, 0.0],
				"next": "finish",
			},
			{
				"id": "drive_choice",
				"objective": "Reach the kerb",
				"prompt": "Go",
				"position": [10.0, 0.0, 0.0],
				"radius": 3.0,
				"next": "finish",
				"approaches": [
					{
						"id": "walk_in",
						"when": {"in_vehicle": false},
						"objective": "Walk to the kerb",
						"position": [10.0, 0.0, 0.0],
					},
					{
						"id": "drive_in",
						"when": {"in_vehicle": true},
						"objective": "Drive to the kerb",
						"position": [10.0, 0.0, 0.0],
					},
				],
			},
			{
				"id": "finish",
				"objective": "Finish",
				"prompt": "Go",
				"position": [9.0, 0.0, 0.0],
			},
		],
	}
	_check(MissionDefinition.validate(probe).is_empty(), "a branching definition validates")

	var bad := probe.duplicate(true)
	bad["steps"][0]["next"] = "missing"
	_check(
		", ".join(MissionDefinition.validate(bad)).contains("is not a step id or complete"),
		"an unknown next beat is rejected"
	)
	bad = probe.duplicate(true)
	bad["steps"][0]["next"] = "choose"
	_check(
		", ".join(MissionDefinition.validate(bad)).contains("cannot point to itself"),
		"a beat cannot loop to itself"
	)
	bad = probe.duplicate(true)
	bad["steps"][0]["approaches"] = []
	_check(
		", ".join(MissionDefinition.validate(bad)).contains("must not be empty"),
		"a step cannot declare an empty approach list"
	)
	bad = probe.duplicate(true)
	bad["steps"][0]["approaches"][1]["id"] = "front"
	_check(
		", ".join(MissionDefinition.validate(bad)).contains("duplicate approach id"),
		"approach ids are unique within a beat"
	)
	bad = probe.duplicate(true)
	bad["steps"][0]["approaches"][0].erase("position")
	_check(
		", ".join(MissionDefinition.validate(bad)).contains("position must be"),
		"an approach needs its own target"
	)
	bad = probe.duplicate(true)
	bad["steps"][0]["approaches"][0]["when"] = {"in_vehicle": "yes"}
	_check(
		", ".join(MissionDefinition.validate(bad)).contains("when.in_vehicle must be a boolean"),
		"approach conditions are typed"
	)
	bad = probe.duplicate(true)
	bad["steps"][0]["approaches"][0]["when"] = {"weather": "rain"}
	_check(
		", ".join(MissionDefinition.validate(bad)).contains("unknown condition"),
		"an unknown approach condition is rejected"
	)

	var definition := MissionDefinition.from_dictionary(probe, "branch probe")
	_check(definition != null, "the branch probe parses")
	if definition == null:
		return
	_check(definition.step_count() == 5, "the branch probe keeps all five beats")

	var saved_position := player.global_position
	var saved_vehicle := player.in_vehicle
	var runner := MissionManager.new()
	add_child(runner)
	runner.player = player
	runner.definition = definition
	runner._begin_step(0, Vector3.ZERO)
	runner._build_markers()
	player.teleport_to(Vector3(2.8, 0.2, 0.0))
	var front := runner.current_step()
	_check(str(front.get("id", "")) == "front", "the nearest approach is tracked")
	_check(
		str(front.get("objective", "")) == "Use the front door",
		"the objective follows the tracked approach"
	)
	player.teleport_to(Vector3(-2.8, 0.2, 0.0))
	var side := runner.current_step()
	_check(str(side.get("id", "")) == "side", "a nearer approach takes over")

	runner._advance(side)
	_check(runner.state == "side_done", "an approach can branch to its own next beat")
	var branch_save := runner.get_save_data()
	_check(str(branch_save.get("state", "")) == "side_done", "a branch beat is saved by id")
	runner.load_save_data(branch_save)
	_check(runner.state == "side_done", "a branch beat restores by id")
	_check(
		str((branch_save.get("checkpoint", {}) as Dictionary).get("step", "")) == "side_done",
		"the branch checkpoint names the active branch beat"
	)
	runner._advance(runner.current_step())
	_check(runner.state == "finish", "a branch rejoins the shared tail")
	runner._advance(runner.current_step())
	_check(runner.state == "done", "the shared tail closes the contract")

	runner._begin_step(3, Vector3.ZERO)
	player.teleport_to(Vector3(9.8, 0.2, 0.0))
	player.in_vehicle = false
	_check(
		str(runner.current_step().get("id", "")) == "walk_in",
		"an on-foot condition selects the walking approach"
	)
	player.in_vehicle = true
	_check(
		str(runner.current_step().get("id", "")) == "drive_in",
		"an in-vehicle condition selects the driving approach"
	)
	player.in_vehicle = saved_vehicle
	player.teleport_to(saved_position)

	remove_child(runner)
	runner.free()


func _check_phone() -> void:
	var phone := main.get("phone") as Phone
	_check(phone != null, "main scene owns a phone")
	if phone == null:
		return
	_check(not phone.is_open(), "phone starts closed")
	_check(InputMap.has_action("toggle_phone"), "phone has an input action")
	_check(
		InputSetup.has_keyboard_binding("toggle_phone"),
		"phone has a keyboard binding"
	)
	var job_log := main.get_node_or_null("JobLog") as JobLog
	_check(job_log != null, "phone reads the contract desk")
	if job_log == null:
		return
	job_log.open()
	phone.open()
	_check(not phone.is_open(), "phone refuses to stack on the contract desk")
	job_log.close()
	phone.open()
	_check(phone.is_open() and get_tree().paused, "phone opens and pauses the tree")
	_check(phone.tab() == Phone.TAB_CONTRACTS, "phone starts on authored contracts")
	var contracts := phone.contract_entries()
	_check(contracts.size() == 30, "phone lists thirty authored contracts")
	if contracts.size() == 30:
		_check(
			str(contracts[0].get("status", "")) == "ACTIVE",
			"phone marks the active contract"
		)
		_check(
			str(contracts[1].get("status", "")) == "LOCKED",
			"phone locks the next contract until the active one closes"
		)
		_check(
			str(contracts[19].get("status", "")) == "LOCKED",
			"phone locks Closing Book behind earlier work"
		)
		_check(
			str(contracts[29].get("status", "")) == "LOCKED",
			"phone locks the finale behind earlier work"
		)
	_check(
		phone.get_node("Root").find_children("*", "Button", true, false).size() >= 6,
		"phone keeps its tabs and footer"
	)
	phone.set_tab(Phone.TAB_JOBS)
	_check(phone.tab() == Phone.TAB_JOBS, "phone switches to side jobs")
	var jobs := phone.job_entries()
	_check(jobs.size() == 4, "the contract desk still sees the mission and three side jobs")
	_check(phone.side_job_entries().size() == 3, "the jobs tab shows the three side jobs")
	var categories := {}
	for job in jobs:
		categories[str(job.get("category", ""))] = true
	for category in ["MISSION", "DELIVERY", "THEFT", "SHAKEDOWN"]:
		_check(categories.has(category), "phone categorises %s" % category)
	phone.set_tab(Phone.TAB_CONTACTS)
	_check(phone.tab() == Phone.TAB_CONTACTS, "phone switches to contacts")
	var people := phone.contact_entries()
	_check(people.size() == 8, "phone shows all eight contacts")
	var names := []
	for person in people:
		names.append(str(person.get("title", "")))
		_check(
			int(person.get("trust", -1)) >= 0 and int(person.get("trust", 101)) <= 100,
			"a phone contact keeps a clamped trust score"
		)
		_check(person.has("last"), "a phone contact carries its history field")
	_check(
		names.has("Rosa") and names.has("Kade")
		and names.has("Mara") and names.has("Nell")
		and names.has("Hollis") and names.has("Wren")
		and names.has("Sable") and names.has("Ivo"),
		"phone names all eight contacts"
	)
	phone.set_tab(Phone.TAB_MESSAGES)
	_check(phone.tab() == Phone.TAB_MESSAGES, "phone switches to messages")
	var messages := phone.messages()
	_check(not messages.is_empty(), "phone lists recorded messages")
	if not messages.is_empty():
		_check(
			str(messages[0].get("message", "")) == str(GameState.notifications[-1].get("message", "")),
			"phone shows the newest message first"
		)
	_check(
		phone.get_node("Root").find_children("*", "Button", true, false).size() >= 5,
		"phone keeps its tabs and footer actions"
	)
	phone.show_map()
	_check(not phone.is_open(), "the map shortcut closes the phone")
	var map_screen := get_tree().get_first_node_in_group("map_screen") as MapScreen
	_check(map_screen != null and map_screen.is_open(), "the map shortcut opens the city map")
	if map_screen != null:
		map_screen.close()
	phone.open()
	_check(phone.is_open() and get_tree().paused, "phone reopens after the map")
	phone.close()
	_check(not phone.is_open() and not get_tree().paused, "phone closes and resumes")
	var pause_menu := main.get_node_or_null("PauseMenu")
	_check(
		pause_menu != null and pause_menu.get("phone_button") != null,
		"the pause menu exposes the phone"
	)


func _check_street_furniture() -> void:
	var interactor := main.get_node_or_null("StreetInteractor") as StreetInteractor
	_check(interactor != null, "main scene owns the street interactor")
	if interactor == null:
		return
	var city := main.get("city") as CityGenerator
	var bench := Transform3D()
	var lamp: Dictionary = {}
	var benches: Array[Transform3D] = []
	var other_furniture: Array[Transform3D] = []
	var lamp_bases: Array[Vector3] = []
	# A streetlight on the active mission marker is not a valid isolation
	# probe: the mission deliberately owns the interact button there.
	var mission_step: Dictionary = {}
	var mission_node := get_tree().get_first_node_in_group("mission")
	if mission_node != null and mission_node.has_method("current_step"):
		mission_step = mission_node.current_step()
	var mission_target: Vector3 = mission_step.get("position", Vector3.ZERO)
	var mission_active := not mission_step.is_empty()
	for node in get_tree().get_nodes_in_group("city_cells"):
		var cell := node as CityCell
		if cell == null:
			continue
		benches.append_array(cell.interactable_benches)
		other_furniture.append_array(cell.interactable_bins)
		other_furniture.append_array(cell.interactable_hydrants)
	var best_bench := 1.0e9
	for transform in benches:
		var distance := player.global_position.distance_to(transform.origin)
		if distance < best_bench:
			best_bench = distance
			bench = transform
	# A streetlight with no bench within reach keeps the interaction choice
	# deterministic even though parks pair benches and path lamps.
	var best_lamp := 1.0e9
	for node in get_tree().get_nodes_in_group("city_cells"):
		var cell := node as CityCell
		if cell == null:
			continue
		for entry in cell.interactable_lamps:
			lamp_bases.append(entry.get("base", Vector3.ZERO))
			var light := entry.get("light") as OmniLight3D
			if light == null or not is_instance_valid(light):
				continue
			# Broken fixtures only offer an inspection prompt, so the toggle
			# checks below need a working practical.
			if bool(entry.get("broken", false)):
				continue
			var base: Vector3 = entry.get("base", Vector3.ZERO)
			var clear := true
			for transform in benches:
				if base.distance_to(transform.origin) < 4.0:
					clear = false
					break
			if clear:
				for transform in other_furniture:
					if base.distance_to(transform.origin) < 3.0:
						clear = false
						break
			if mission_active and base.distance_to(mission_target) < 6.0:
				clear = false
			if not clear:
				continue
			var distance := player.global_position.distance_to(base)
			if distance < best_lamp:
				best_lamp = distance
				lamp = entry
	# Officers walk the sidewalk graph and pause on its corner nodes. A prop
	# closer than a body plus its collision radius reads as standing inside the
	# pole, so the planned furniture must stay on the curbside strip.
	var walking_line_clear := true
	if city != null and city.sidewalk_graph != null:
		var graph := city.sidewalk_graph
		for furniture in other_furniture:
			var node := graph.nearest_node(furniture.origin)
			if node >= 0 and graph.point(node).distance_to(furniture.origin) < 0.65:
				walking_line_clear = false
		for base in lamp_bases:
			var node := graph.nearest_node(base)
			if node >= 0 and graph.point(node).distance_to(base) < 0.65:
				walking_line_clear = false
	_check(walking_line_clear, "street furniture stays off the sidewalk walking line")

	_check(not benches.is_empty(), "streamed cells expose benches")
	_check(not lamp.is_empty(), "streamed cells expose streetlights")
	if benches.is_empty() or lamp.is_empty():
		return

	# Batched street furniture used to be visual-only. A point inside the pole
	# and inside the bench must resolve to the cell's shared collision proxy.
	var lamp_base: Vector3 = lamp.get("base", Vector3.ZERO)
	var prop_points: Array[Vector3] = [
		lamp_base + Vector3.UP,
		bench.origin + Vector3.UP * 0.4,
	]
	for point in prop_points:
		var point_query := PhysicsPointQueryParameters3D.new()
		point_query.position = point
		point_query.collision_mask = 1
		var solid := false
		for hit in player.get_world_3d().direct_space_state.intersect_point(point_query, 8):
			var collider := hit.get("collider") as Node
			if collider != null and collider.name == "PropColliders":
				solid = true
		_check(solid, "street furniture carries a solid collision proxy")

	# Bench: sit, rest, and stand.
	player.teleport_to(bench.origin + Vector3(0.0, 0.2, 0.0))
	await _wait_physics(4)
	player.health = 50.0
	player.bleeding = 0.0
	if player.hud != null:
		player.hud.set_health(player.health)
	_check(interactor.interact_with_nearest(), "a nearby bench accepts interaction")
	_check(player.is_seated(), "sitting uses the bench")
	_check(interactor.current_kind() == "seat", "the seated prompt offers standing up")
	var health_before := player.health
	await _wait_physics(90)
	_check(player.health > health_before, "resting on a bench slowly restores health")
	_check(interactor.interact_with_nearest(), "standing up is an interaction")
	_check(not player.is_seated(), "interacting while seated stands the player up")
	_check(player.global_position.y >= bench.origin.y - 0.05, "standing returns to the pavement")

	# Streetlight: toggle the real light and the fixture emission together.
	# Stand beside the pole rather than inside it: the pole now carries a real
	# collider, so the old dead-centre teleport would be pushed off the base.
	var base: Vector3 = lamp.get("base", Vector3.ZERO)
	player.teleport_to(base + Vector3(0.8, 0.2, 0.0))
	await _wait_physics(4)
	var light := lamp.get("light") as OmniLight3D
	var material := lamp.get("material") as StandardMaterial3D
	var was_disabled := bool(light.get_meta("user_disabled", false))
	interactor.interact_with_nearest()
	_check(
		bool(light.get_meta("user_disabled", false)) != was_disabled,
		"a nearby streetlight toggles"
	)
	_check(
		(light.light_energy == 0.0) if not was_disabled else (light.light_energy > 0.0),
		"the streetlight bulb follows the switch"
	)
	_check(
		(material.emission_energy_multiplier == 0.0) if not was_disabled
		else (material.emission_energy_multiplier > 0.0),
		"the streetlight fixture glow follows the switch"
	)
	interactor.interact_with_nearest()
	_check(
		bool(light.get_meta("user_disabled", false)) == was_disabled,
		"the streetlight toggles back"
	)

	# Bins and hydrants: cached per cell and reachable on the pavement.
	var bin := Transform3D()
	var hydrant := Transform3D()
	var bin_clear := false
	var hydrant_clear := false
	var bin_distance := 1.0e9
	var hydrant_distance := 1.0e9
	for node in get_tree().get_nodes_in_group("city_cells"):
		var cell := node as CityCell
		if cell == null:
			continue
		for transform in cell.interactable_bins:
			var clear := true
			for bench_transform in benches:
				if transform.origin.distance_to(bench_transform.origin) < 3.0:
					clear = false
					break
			if not clear:
				continue
			var distance := player.global_position.distance_to(transform.origin)
			if distance < bin_distance:
				bin_distance = distance
				bin = transform
				bin_clear = true
		for transform in cell.interactable_hydrants:
			var clear := true
			for bench_transform in benches:
				if transform.origin.distance_to(bench_transform.origin) < 3.0:
					clear = false
					break
			if not clear:
				continue
			var distance := player.global_position.distance_to(transform.origin)
			if distance < hydrant_distance:
				hydrant_distance = distance
				hydrant = transform
				hydrant_clear = true
	_check(bin_clear, "streamed cells expose bins")
	_check(hydrant_clear, "streamed cells expose hydrants")
	if bin_clear:
		player.teleport_to(bin.origin + Vector3(0.0, 0.2, 0.0))
		await _wait_physics(4)
		interactor._scan()
		_check(interactor.current_kind() == "bin", "a bin claims the prompt on the pavement")
		interactor.interact_with_nearest()
		_check(
			not hud.toast_label.text.is_empty(),
			"searching a bin returns a flavour line"
		)
	if hydrant_clear:
		player.teleport_to(hydrant.origin + Vector3(0.0, 0.2, 0.0))
		await _wait_physics(4)
		interactor._scan()
		_check(interactor.current_kind() == "hydrant", "a hydrant claims the prompt at the curb")
		interactor.interact_with_nearest()
		_check(
			not hud.toast_label.text.is_empty(),
			"inspecting a hydrant returns a flavour line"
		)


## E5-1: Lowline's wider kit plans poster columns, news boxes, bike racks,
## utility cabinets, and sandwich boards. The probe checks the city-wide plan,
## the walking-line clearance, the streamed cell clip, and one real collider.
func _check_street_props() -> void:
	var city := main.get("city") as CityGenerator
	_check(city != null, "the city is available for the street prop probe")
	if city == null:
		return
	var counts := city.street_prop_counts()
	var kinds := [
		"poster_kiosk",
		"news_box",
		"bike_rack",
		"utility_cabinet",
		"sandwich_board",
	]
	var complete := true
	for kind in kinds:
		if int(counts.get(kind, 0)) < 1:
			complete = false
	_check(
		complete,
		"Lowline plans poster columns, news boxes, bike racks, cabinets, and boards"
	)
	var ash_row_kinds := ["wheelie_bin", "notice_board", "post_box"]
	var ash_row_complete := true
	for kind in ash_row_kinds:
		if int(counts.get(kind, 0)) < 1:
			ash_row_complete = false
	_check(
		ash_row_complete,
		"Ash Row plans wheelie bins, notice boards, and post boxes"
	)
	var ash_row_local := true
	for kind in ash_row_kinds:
		for transform in city.street_prop_transforms(kind):
			if city.district_at_world(transform.origin) != CityGenerator.District.RESIDENTIAL:
				ash_row_local = false
				break
	_check(ash_row_local, "the residential kit stays inside Ash Row")
	var kilnworks_kinds := ["oil_drum", "pallet_stack", "tyre_stack"]
	var kilnworks_complete := true
	for kind in kilnworks_kinds:
		if int(counts.get(kind, 0)) < 1:
			kilnworks_complete = false
	_check(
		kilnworks_complete,
		"Kilnworks plans oil drums, pallets, and tyre stacks"
	)
	var kilnworks_local := true
	for kind in kilnworks_kinds:
		for transform in city.street_prop_transforms(kind):
			if city.district_at_world(transform.origin) != CityGenerator.District.INDUSTRIAL:
				kilnworks_local = false
				break
	_check(kilnworks_local, "the industrial kit stays inside Kilnworks")

	var walking_line_clear := true
	if city.sidewalk_graph != null:
		for transform in city.street_prop_transforms():
			var node := city.sidewalk_graph.nearest_node(transform.origin)
			if (
				node >= 0
				and city.sidewalk_graph.point(node).distance_to(transform.origin)
				< 0.65
			):
				walking_line_clear = false
				break
	_check(
		walking_line_clear,
		"Lowline street props stay off the sidewalk walking line"
	)

	var kiosks := city.street_prop_transforms("poster_kiosk")
	_check(not kiosks.is_empty(), "a poster column is planned for the stream probe")
	if kiosks.is_empty():
		return
	var kiosk: Transform3D = kiosks[0]
	var plan := city.plan_cell(city.cell_coord_at(kiosk.origin))
	var clipped := false
	for raw in plan.street_props:
		if String((raw as Dictionary).get("kind", "")) == "poster_kiosk":
			clipped = true
			break
	_check(clipped, "the poster column clips into its streamed cell plan")

	var block := city.block_at_world(kiosk.origin)
	var inward := (city.block_center(block.x, block.y) - kiosk.origin)
	inward.y = 0.0
	player.teleport_to(
		kiosk.origin + inward.normalized() * 2.0 + Vector3.UP * 0.2
	)
	await _wait_physics(24)
	var point_query := PhysicsPointQueryParameters3D.new()
	point_query.position = kiosk.origin + Vector3.UP * 1.1
	point_query.collision_mask = 1
	var solid := false
	for hit in player.get_world_3d().direct_space_state.intersect_point(
		point_query, 8
	):
		var collider := hit.get("collider") as Node
		if collider != null and collider.name == "PropColliders":
			solid = true
	_check(solid, "a Lowline poster column carries a solid collision proxy")


## Ash Row's identity landmark is data first: the residential plaza block owns
## a clock tower, the fountain there is gone, and the four terrace anchors
## resolve inside the residential ring around it.
func _check_ash_clock() -> void:
	var city := main.get("city") as CityGenerator
	_check(city != null, "the city is available for the Ash Clock probe")
	if city == null:
		return
	var block := Vector2i(6, 16)
	var tower_center := city.block_center(block.x, block.y)
	var plan := city.plan_cell(city.cell_coord_at(tower_center))
	_check(not plan.clock_tower.is_empty(), "the Ash Row plaza plans a clock tower")
	_check(plan.fountains.is_empty(), "the clock tower replaces the plaza fountain")
	if not plan.clock_tower.is_empty():
		var center: Vector3 = plan.clock_tower["center"]
		_check(
			center.is_equal_approx(Vector3(-486.0, 0.14, 54.0)),
			"the Ash Clock stands on the residential plaza centre"
		)
		_check(
			float(plan.clock_tower["height"]) >= 40.0,
			"the Ash Clock rises above the terraces"
		)
	_check(
		city.district_at(block.x, block.y) == CityGenerator.District.RESIDENTIAL,
		"the Ash Clock block belongs to Ash Row"
	)
	var safehouse_center := city.block_center(
		CityGenerator.CENTER_INDEX, CityGenerator.CENTER_INDEX + 1
	)
	var safehouse_plan := city.plan_cell(city.cell_coord_at(safehouse_center))
	_check(
		not safehouse_plan.fountains.is_empty()
		and safehouse_plan.clock_tower.is_empty(),
		"other plazas keep their fountains"
	)
	_check(
		city.ash_clock_position().is_equal_approx(Vector3(-486.0, 0.14, 63.0)),
		"the Ash Clock paving sits south of the tower"
	)
	_check(
		city.interior_anchor("ash_clock").is_equal_approx(city.ash_clock_position()),
		"the clock anchor resolves to the paving"
	)
	var homes := [
		"home_ash_row_west",
		"home_ash_row_east",
		"home_ash_row_north",
		"home_ash_row_south",
	]
	var distinct := {}
	var all_residential := true
	for anchor_name in homes:
		var point := city.interior_anchor(anchor_name)
		if point == Vector3.ZERO:
			all_residential = false
			continue
		distinct[Vector2i(roundi(point.x), roundi(point.z))] = true
		if city.district_at_world(point) != CityGenerator.District.RESIDENTIAL:
			all_residential = false
	_check(all_residential, "the four Ash Row home anchors resolve in the district")
	_check(distinct.size() == 4, "the four home anchors name four different terraces")


## Kilnworks' identity is data first: the industrial plaza owns a brick stack,
## its fountain is gone, and the gate, dock, and two authored frontages resolve
## against the real east-belt blocks.
func _check_kilnworks() -> void:
	var city := main.get("city") as CityGenerator
	_check(city != null, "the city is available for the Kilnworks probe")
	if city == null:
		return
	var block := Vector2i(25, 16)
	var tower_center := city.block_center(block.x, block.y)
	_check(
		tower_center.is_equal_approx(Vector3(533.88, 0.0, 54.0)),
		"the Kilnworks block sits on the east belt"
	)
	var plan := city.plan_cell(city.cell_coord_at(tower_center))
	_check(not plan.kiln_stack.is_empty(), "the Kilnworks plaza plans a brick stack")
	_check(plan.fountains.is_empty(), "the stack replaces the plaza fountain")
	if not plan.kiln_stack.is_empty():
		var center: Vector3 = plan.kiln_stack["center"]
		_check(
			center.is_equal_approx(Vector3(533.88, 0.14, 54.0)),
			"the Kilnworks stack stands on the industrial plaza centre"
		)
		_check(
			float(plan.kiln_stack["height"]) >= 60.0,
			"the Kilnworks stack rises above the sheds"
		)
	_check(
		city.district_at(block.x, block.y) == CityGenerator.District.INDUSTRIAL,
		"the Kilnworks block belongs to the industrial district"
	)
	_check(
		city.kilnworks_position().is_equal_approx(Vector3(533.88, 0.14, 63.0)),
		"the Kilnworks gate sits south of the stack"
	)
	_check(
		city.interior_anchor("kilnworks_gate").is_equal_approx(city.kilnworks_position()),
		"the Kilnworks gate anchor resolves to the paving"
	)
	_check(
		city.interior_anchor("kilnworks_north").is_equal_approx(
			Vector3(533.88, 0.14, 45.0)
		),
		"the Kilnworks north anchor resolves beside the stack"
	)
	_check(
		city.interior_anchor("kilnworks_kerb").is_equal_approx(
			Vector3(533.88, 0.14, 67.5)
		),
		"the Kilnworks kerb anchor resolves at the gate kerb"
	)

	var industrial_enterables := 0
	var layouts := {}
	for raw in city.enterable_buildings:
		var entry := raw as Dictionary
		if String(entry.get("archetype", "")) != "industrial":
			continue
		industrial_enterables += 1
		layouts[String(entry.get("layout", ""))] = true
	_check(industrial_enterables >= 2, "the industrial belt plans enterable yard rooms")
	_check(
		layouts.has("warehouse") and layouts.has("workshop"),
		"Kilnworks plans a warehouse and a workshop front room"
	)
	var warehouse := city.interior_anchor("kilnworks_warehouse")
	var workshop := city.interior_anchor("kilnworks_workshop")
	_check(
		warehouse != Vector3.ZERO and workshop != Vector3.ZERO
		and warehouse != workshop,
		"the warehouse and workshop anchors resolve to different rooms"
	)
	_check(
		city.district_at_world(warehouse) == CityGenerator.District.INDUSTRIAL
		and city.district_at_world(workshop) == CityGenerator.District.INDUSTRIAL,
		"the two authored Kilnworks frontages sit in the industrial district"
	)
	_check(
		city.interior_anchor("kilnworks_warehouse_kerb") != Vector3.ZERO
		and city.interior_anchor("kilnworks_workshop_kerb") != Vector3.ZERO,
		"the warehouse and workshop kerbs resolve outside their doors"
	)

	var dock_sides := ["north", "south", "east", "west"]
	var dock_points := {}
	for side in dock_sides:
		var point := city.kilnworks_dock(side)
		_check(point != Vector3.ZERO, "the %s dock anchor resolves" % side)
		_check(
			city.district_at_world(point) == CityGenerator.District.INDUSTRIAL,
			"the %s dock anchor stays in the industrial district" % side
		)
		dock_points[Vector2i(roundi(point.x), roundi(point.z))] = true
	_check(dock_points.size() >= 3, "the four dock sides name different loading bays")


## Meridian's identity is data first: the tower block on the north-east belt
## owns the Spire, its fountain is gone, the exchange, floor, and concourse
## frontages resolve against authored Meridian blocks, and the district kit
## carries planters, directory totems, and bollards inside its own streets.
func _check_meridian() -> void:
	var city := main.get("city") as CityGenerator
	_check(city != null, "the city is available for the Meridian probe")
	if city == null:
		return
	var block := Vector2i(20, 12)
	var tower_center := city.block_center(block.x, block.y)
	_check(
		tower_center.is_equal_approx(Vector3(267.62, 0.0, -162.0)),
		"the Meridian Spire block sits on the north-east belt"
	)
	var plan := city.plan_cell(city.cell_coord_at(tower_center))
	_check(not plan.meridian_spire.is_empty(), "the Meridian plaza plans the Spire")
	_check(plan.fountains.is_empty(), "the Spire replaces the plaza fountain")
	if not plan.meridian_spire.is_empty():
		var center: Vector3 = plan.meridian_spire["center"]
		_check(
			center.is_equal_approx(Vector3(267.62, 0.14, -162.0)),
			"the Meridian Spire stands on the district plaza centre"
		)
		_check(
			float(plan.meridian_spire["height"]) >= 150.0,
			"the Meridian Spire rises above the Lowline tower"
		)
	_check(
		city.district_at(block.x, block.y) == CityGenerator.District.MERIDIAN,
		"the Spire block belongs to the Meridian district"
	)
	_check(
		city.meridian_position().is_equal_approx(Vector3(267.62, 0.14, -152.0)),
		"the Meridian gate sits south of the Spire"
	)
	_check(
		city.interior_anchor("meridian_spire").is_equal_approx(city.meridian_position())
		and city.interior_anchor("meridian_gate").is_equal_approx(city.meridian_position()),
		"the Spire and gate anchors resolve to the plaza paving"
	)
	_check(
		city.interior_anchor("meridian_north").is_equal_approx(
			Vector3(267.62, 0.14, -172.0)
		),
		"the Meridian north anchor resolves beside the Spire"
	)
	_check(
		city.interior_anchor("meridian_kerb").is_equal_approx(
			Vector3(267.62, 0.14, -147.5)
		),
		"the Meridian kerb anchor resolves at the gate kerb"
	)

	var meridian_enterables := 0
	var layouts := {}
	for raw in city.enterable_buildings:
		var entry := raw as Dictionary
		var layout_key := "%s/%s" % [
			entry.get("archetype", ""), entry.get("layout", "")
		]
		if layout_key in [
			"office/reception", "office/open", "lobby/concourse",
		]:
			if city.district_at_world(entry.get("center", Vector3.ZERO)) \
					== CityGenerator.District.MERIDIAN:
				meridian_enterables += 1
			layouts[layout_key] = true
	_check(
		meridian_enterables >= 3,
		"Meridian plans authored exchange, floor, and concourse frontages"
	)
	_check(
		layouts.has("office/reception")
		and layouts.has("office/open")
		and layouts.has("lobby/concourse"),
		"Meridian plans a reception, an open floor, and a concourse"
	)
	var exchange := city.interior_anchor("meridian_exchange")
	var floor_room := city.interior_anchor("meridian_floor")
	var concourse := city.interior_anchor("meridian_concourse")
	_check(
		exchange != Vector3.ZERO and floor_room != Vector3.ZERO
		and concourse != Vector3.ZERO
		and exchange != floor_room and exchange != concourse
		and floor_room != concourse,
		"the exchange, floor, and concourse anchors name different rooms"
	)
	_check(
		city.district_at_world(exchange) == CityGenerator.District.MERIDIAN
		and city.district_at_world(floor_room) == CityGenerator.District.MERIDIAN
		and city.district_at_world(concourse) == CityGenerator.District.MERIDIAN,
		"the three authored Meridian frontages sit in the district"
	)
	_check(
		city.interior_anchor("meridian_exchange_kerb") != Vector3.ZERO
		and city.interior_anchor("meridian_floor_kerb") != Vector3.ZERO
		and city.interior_anchor("meridian_concourse_kerb") != Vector3.ZERO,
		"the Meridian frontage kerbs resolve outside their doors"
	)

	var meridian_blocks := 0
	for i in CityGenerator.GRID_SIZE:
		for j in CityGenerator.GRID_SIZE:
			if city.district_at(i, j) == CityGenerator.District.MERIDIAN:
				meridian_blocks += 1
	_check(meridian_blocks == 23, "the Meridian district carves twenty-three blocks")

	var counts := city.street_prop_counts()
	var meridian_kinds := [
		"planter_box", "directory_totem", "bollard_cluster",
	]
	var meridian_complete := true
	for kind in meridian_kinds:
		if int(counts.get(kind, 0)) < 1:
			meridian_complete = false
	_check(
		meridian_complete,
		"Meridian plans planter boxes, directory totems, and bollard clusters"
	)
	var meridian_local := true
	for kind in meridian_kinds:
		for transform in city.street_prop_transforms(kind):
			if (
				city.district_at_world(transform.origin)
				!= CityGenerator.District.MERIDIAN
			):
				meridian_local = false
				break
	_check(meridian_local, "the Meridian kit stays inside Meridian")


## Interiors are carved out of the ground floor, so the checks look for a real
## hole in the facade (ray through the doorway), a dressed room in the loaded
## cell, and a player capsule that can stand on the room floor.
func _check_vehicle_prompt() -> void:
	var interactor := main.get("street_interactor") as StreetInteractor
	var cars := get_tree().get_nodes_in_group("cars")
	if cars.is_empty():
		cars = get_tree().get_nodes_in_group("traffic")
	_check(not cars.is_empty(), "the city exposes an enterable vehicle")
	if interactor == null or cars.is_empty():
		return
	var car := cars[0] as Vehicle
	player.teleport_to(
		car.global_position + car.global_basis.x * 1.8 + Vector3.UP * 0.2
	)
	await _wait_physics(12)
	_check(interactor.current_kind() == "vehicle", "a nearby car claims the prompt")
	var prompt_label := hud.get("prompt_label") as Label
	_check(
		prompt_label != null and prompt_label.text.contains("Enter vehicle"),
		"the car prompt names the enter action"
	)
	player.enter_vehicle(car)
	await _wait_physics(12)
	_check(
		prompt_label != null and prompt_label.text.contains("Exit vehicle"),
		"the driving prompt names the exit action"
	)
	player.exit_vehicle()
	await _wait_physics(4)


func _check_vehicle_transition() -> void:
	# Pure path maths: the acceptance suite can prove the door curve without
	# depending on frame timing or the physics server.
	var from := Vector3(2.0, 0.0, 1.0)
	var via := Vector3(1.0, 0.55, 2.0)
	var to := Vector3(0.0, 0.9, 0.0)
	_check(VehicleTransition.eased(0.0) == 0.0, "door easing starts at zero")
	_check(VehicleTransition.eased(1.0) == 1.0, "door easing ends at one")
	_check(
		VehicleTransition.path_point(from, via, to, 0.0).is_equal_approx(from),
		"the enter curve starts at the standing spot"
	)
	_check(
		VehicleTransition.path_point(from, via, to, 1.0).is_equal_approx(to),
		"the enter curve ends at the seat"
	)
	var midpoint := VehicleTransition.path_point(from, via, to, 0.5)
	var straight := from.lerp(to, 0.5)
	_check(
		midpoint.distance_to(straight) > 0.1,
		"the door curve bows out through the opening"
	)
	var seat := VehicleTransition.seat_point(Vector3(4.0, 0.0, -2.0))
	_check(
		seat.is_equal_approx(Vector3(4.0, VehicleTransition.SEAT_HEIGHT, -2.0)),
		"the seat point sits one seat height above the car origin"
	)
	var door := VehicleTransition.door_point(Vector3.ZERO, Vector3.RIGHT, 1.0)
	_check(
		is_equal_approx(
			door.x, VehicleTransition.HALF_WIDTH + VehicleTransition.DOOR_GAP
		),
		"the door point clears the bodywork"
	)
	var exits := VehicleTransition.exit_directions(
		Vector3.RIGHT, Vector3.FORWARD, -1.0
	)
	_check(exits[0].is_equal_approx(Vector3.LEFT), "exit prefers the entry side")
	_check(exits[1].is_equal_approx(Vector3.RIGHT), "exit can cross to the far side")
	_check(exits[2].is_equal_approx(Vector3.FORWARD), "exit can use the nose")
	_check(exits[3].is_equal_approx(Vector3.BACK), "exit can use the tail")
	_check(
		VehicleTransition.exit_offset() > VehicleTransition.HALF_WIDTH,
		"the exit offset stands clear of the shell"
	)

	var cars := get_tree().get_nodes_in_group("cars")
	var car: Vehicle = null
	for node in cars:
		var candidate := node as Vehicle
		if candidate != null and absf(candidate.speed) < 0.5:
			car = candidate
			break
	if car == null and not cars.is_empty():
		car = cars[0] as Vehicle
	_check(car != null, "a settled car is available for the door glide")
	if car == null:
		return

	var right := car.global_basis.x
	right.y = 0.0
	right = right.normalized()
	player.teleport_to(
		car.global_position + right * 2.0 + Vector3.UP * 0.05
	)
	await _wait_physics(10)
	var standing := player.global_position
	var seat_now := VehicleTransition.seat_point(car.global_position)
	_check(
		standing.distance_to(seat_now) > 0.5,
		"the player starts beside the car, not in the seat"
	)

	player.enter_vehicle(car)
	_check(player.in_vehicle, "enter flips the riding state immediately")
	_check(car.driver, "the car takes its driver immediately")
	_check(player.is_vehicle_transition_active(), "enter begins a door glide")
	_check(not player.get_node("Visual").visible, "the body hides for the glide")
	_check(player.collision_layer == 0, "collision pauses during the glide")
	_check(
		player.global_position.distance_to(standing) < 0.05,
		"enter does not snap the body to the seat"
	)
	await _wait_physics(8)
	var mid := player.vehicle_transition_progress()
	_check(mid > 0.0 and mid < 1.0, "the enter glide is in flight")
	_check(
		player.global_position.distance_to(standing) > 0.05,
		"the body travels toward the door"
	)
	await _wait_physics(30)
	_check(not player.is_vehicle_transition_active(), "the enter glide completes")
	_check(
		player.global_position.distance_to(
			VehicleTransition.seat_point(car.global_position)
		) < 0.05,
		"enter ends at the seat"
	)
	_check(player.in_vehicle and car.driver, "the car stays under control")

	player.exit_vehicle()
	_check(not player.in_vehicle, "exit flips the riding state immediately")
	_check(not car.driver, "the driver releases immediately")
	_check(player.is_vehicle_transition_active(), "exit begins a door glide")
	_check(player.get_node("Visual").visible, "the body returns on the exit frame")
	_check(player.collision_layer == 2, "collision returns on the exit frame")
	await _wait_physics(26)
	_check(not player.is_vehicle_transition_active(), "the exit glide completes")
	var planar := player.global_position - car.global_position
	planar.y = 0.0
	_check(
		planar.length() > VehicleTransition.HALF_WIDTH,
		"the body finishes outside the car shell"
	)
	_check(
		player.collision_mask == PlayerController.ON_FOOT_MASK,
		"on-foot collision is restored after the glide"
	)
	await _wait_physics(4)
	_check(player.is_on_floor(), "the body lands on the pavement after exiting")


func _check_doorway_camera() -> void:
	var city := main.get("city") as CityGenerator
	_check(city != null, "the doorway scan has a city")
	if city == null or city.enterable_buildings.is_empty():
		_fail("the city exposes an enterable doorway")
		return
	var entry: Dictionary = {}
	for raw in city.enterable_buildings:
		var candidate := raw as Dictionary
		if bool(candidate.get("focus", false)):
			entry = candidate
			break
	if entry.is_empty():
		entry = city.enterable_buildings[0]
	var door: Vector3 = entry["door"]
	var outward: Vector3 = entry["outward"]
	player.teleport_to(door + outward * 0.35 + Vector3.UP * 0.05)
	await _wait_physics(2)
	_check(player.is_in_doorway(), "the threshold strip reads as a doorway")
	player.camera_rig.set_doorway(0.0)
	await _wait_physics(20)
	_check(player.doorway_blend() > 0.6, "the doorway blend rises in the opening")
	_check(
		player.camera_rig.doorway_blend() > 0.6,
		"the camera receives the doorway tuck"
	)
	var tucked := player.camera_rig.doorway_blend()
	_check(
		absf(tucked - player.doorway_blend()) < 0.02,
		"the camera follows the doorway blend"
	)
	player.teleport_to(door + outward * 4.0 + Vector3.UP * 0.1)
	# The threshold scan runs at 5 Hz, then the tuck eases out at 4/s, so
	# releasing takes roughly 0.45 s rather than one frame.
	await _wait_physics(40)
	_check(not player.is_in_doorway(), "open pavement is not a doorway")
	_check(player.doorway_blend() < 0.05, "the doorway blend releases outside")
	_check(
		player.camera_rig.doorway_blend() < 0.05,
		"the camera tuck releases outside"
	)


func _check_interiors() -> void:
	var city := main.get("city") as CityGenerator
	_check(city != null, "main scene owns the city generator")
	if city == null:
		return
	_check(not city.enterable_buildings.is_empty(), "the plan marks enterable buildings")
	if city.enterable_buildings.is_empty():
		return
	var forced: Dictionary = {}
	var archetypes := {}
	var shop_layouts := {}
	var has_home_lobby := false
	for raw in city.enterable_buildings:
		var entry := raw as Dictionary
		var archetype := String(entry["archetype"])
		var layout := String(entry.get("layout", "market"))
		archetypes[archetype] = true
		if archetype == "shop":
			shop_layouts[layout] = true
		if archetype == "lobby" and layout == "home":
			has_home_lobby = true
		var door: Vector3 = entry["door"]
		var outward: Vector3 = entry["outward"]
		if (
			door.distance_to(Vector3(3.0, 0.2, 36.0)) < 45.0
			and outward.z > 0.5
		):
			forced = entry
	_check(forced.is_empty() == false, "a frontage across from the spawn is enterable")
	_check(
		archetypes.has("shop") and (archetypes.has("office") or archetypes.has("lobby")),
		"interiors cover more than one archetype"
	)
	_check(shop_layouts.size() >= 2, "shops use more than one floor plan")
	_check(
		shop_layouts.has("club") and shop_layouts.has("hotel"),
		"Lowline shops include a club and a hotel"
	)
	_check(has_home_lobby, "residential buildings include a home-style lobby")

	var landmark_center := city.block_center(
		CityGenerator.CENTER_INDEX + 1, CityGenerator.CENTER_INDEX
	)
	var landmark_plan := city.plan_cell(city.cell_coord_at(landmark_center))
	var big_signs := 0
	for raw in landmark_plan.shop_signs:
		var sign := raw as Dictionary
		var sign_transform: Transform3D = sign["transform"]
		if sign_transform.basis.x.length() >= 10.0:
			big_signs += 1
	_check(big_signs >= 2, "the landmark tower carries oversized signs")
	var crown_bands := 0
	for raw in landmark_plan.neon:
		var band := raw as Dictionary
		var band_center: Vector3 = band["center"]
		if band_center.y > 120.0:
			crown_bands += 1
	_check(crown_bands >= 4, "the landmark crown carries a neon band")
	if forced.is_empty():
		return
	_check(
		String(forced.get("layout", "")) == "reception",
		"the spawn frontage keeps the reception plan"
	)

	var center: Vector3 = forced["center"]
	var door: Vector3 = forced["door"]
	var outward: Vector3 = forced["outward"]
	var room_center: Vector3 = forced["room_center"]
	var room_size: Vector3 = forced["room_size"]
	_check(door.z > center.z, "the forced doorway faces the plaza")
	_check(
		room_size.x >= 5.0 and room_size.x <= 8.0,
		"the room fits the storefront width"
	)
	_check(
		room_size.z >= 4.6 and room_size.z <= 8.0,
		"the room is deep enough to walk into"
	)
	_check(
		room_size.y >= 2.0 and room_size.y <= 3.05,
		"the room keeps a walkable ceiling height"
	)

	# Start outside the threshold, chest high, and shoot a ray through the
	# doorway. A wall, glazing, or a parked prop across the opening would stop
	# the ray before the back of the room.
	var from := door + outward * 1.6 + Vector3(0.0, 1.25, 0.0)
	var to := door - outward * (room_size.z + 1.5) + Vector3(0.0, 1.25, 0.0)
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collision_mask = 1
	query.collide_with_areas = false
	query.exclude = [player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	_check(not hit.is_empty(), "the doorway has a collision surface at the back")
	if not hit.is_empty():
		_check(
			from.distance_to(hit["position"]) > room_size.z * 0.6,
			"the doorway is an open hole, not a closed facade"
		)
	# The clear standing spot is two metres inside the threshold, between the
	# doorway and the desk/counter row.
	var standing := door - outward * 2.0
	var point := PhysicsPointQueryParameters3D.new()
	point.position = standing + Vector3(0.0, 0.6, 0.0)
	point.collision_mask = 1
	var overlaps := get_world_3d().direct_space_state.intersect_point(point)
	_check(overlaps.is_empty(), "the room volume is carved out of the building")

	# Furniture is solid: a low ray from the threshold stops on the desk row
	# instead of passing through it to the back wall.
	var low_from := door - outward * 1.0 + Vector3(0.0, 0.45, 0.0)
	var low_to := door - outward * (room_size.z + 0.5) + Vector3(0.0, 0.45, 0.0)
	var low_query := PhysicsRayQueryParameters3D.create(low_from, low_to)
	low_query.collision_mask = 1
	low_query.collide_with_areas = false
	low_query.exclude = [player.get_rid()]
	var furniture_hit := get_world_3d().direct_space_state.intersect_ray(low_query)
	_check(
		not furniture_hit.is_empty()
		and low_from.distance_to(furniture_hit["position"]) < room_size.z,
		"interior furniture has collision"
	)

	# The owning cell has to batch the room dressing while it streams.
	var coord := city.cell_coord_at(room_center)
	var owning_cell: CityCell = null
	for node in get_tree().get_nodes_in_group("city_cells"):
		var cell := node as CityCell
		if cell != null and cell.coord == coord:
			owning_cell = cell
			break
	_check(owning_cell != null, "the enterable room lives in a loaded cell")
	if owning_cell != null:
		var wood := owning_cell.get_node_or_null("InteriorWood") as MultiMeshInstance3D
		var fixtures := owning_cell.get_node_or_null("InteriorFixtures") as MultiMeshInstance3D
		_check(wood != null and wood.multimesh.instance_count > 0, "the room is dressed")
		_check(fixtures != null and fixtures.multimesh.instance_count > 0, "the room has practical lighting")

	# Step inside and make sure the capsule rests on the room floor rather
	# than being ejected by the surrounding band masses.
	player.teleport_to(standing + Vector3(0.0, 0.2, 0.0))
	await _wait_physics(6)
	var offset := player.global_position - standing
	_check(
		Vector2(offset.x, offset.z).length() < 0.45,
		"the player can stand inside the room"
	)
	_check(player.global_position.y >= 0.0 and player.global_position.y < 0.8, "the room floor carries the player")


func _check_upper_floor() -> void:
	var city := main.get("city") as CityGenerator
	if city == null:
		return
	var entry: Dictionary = {}
	var upper_count := 0
	var upper_kinds := {}
	var mixed_use := 0
	var kind_mismatches := 0
	for raw in city.enterable_buildings:
		var candidate := raw as Dictionary
		if not bool(candidate.get("upper", false)):
			continue
		upper_count += 1
		var kind := String(candidate.get("upper_kind", ""))
		var archetype := String(candidate.get("archetype", ""))
		upper_kinds[kind] = true
		if bool(candidate.get("mixed_use", false)):
			mixed_use += 1
		var want := "office" if archetype == "office" else "apartment"
		if kind != want:
			kind_mismatches += 1
		if (
			entry.is_empty()
			and (candidate["door"] as Vector3).distance_to(Vector3(3.0, 0.2, 36.0)) < 45.0
		):
			entry = candidate
	_check(
		upper_count >= 2,
		"upper floors appear beyond the forced frontage"
	)
	_check(
		upper_kinds.has("apartment") and upper_kinds.has("office"),
		"upper floors mix apartments and offices"
	)
	_check(
		kind_mismatches == 0,
		"the upper floor matches the ground-floor use"
	)
	_check(
		mixed_use >= 1,
		"at least one shop carries a dwelling above"
	)
	_check(not entry.is_empty(), "the spawn frontage has an upper floor")
	if entry.is_empty():
		return
	var door: Vector3 = entry["door"]
	var outward: Vector3 = entry["outward"]
	var tangent: Vector3 = entry["tangent"]
	var room_center: Vector3 = entry["room_center"]
	var room_size: Vector3 = entry["room_size"]
	var upper_size: Vector3 = entry["upper_size"]
	var upper_floor: float = entry["upper_floor"]
	var upper_height: float = entry["upper_height"]
	_check(
		String(entry.get("upper_kind", "")) == "office",
		"the spawn office keeps a workroom upstairs"
	)
	_check(
		upper_size.x >= 5.0 and upper_size.z >= 5.0,
		"the upper room has a walkable footprint"
	)
	_check(
		upper_floor > room_size.y + 0.2,
		"the upper floor sits above the ground room"
	)
	_check(upper_height >= 2.2, "the upper room has standing headroom")

	# The upper volume must be empty, and a downward ray must land on its slab.
	var upper_point := room_center + Vector3(
		0.0, upper_floor + upper_height * 0.5, 0.0
	)
	var point := PhysicsPointQueryParameters3D.new()
	point.position = upper_point
	point.collision_mask = 1
	var overlaps := get_world_3d().direct_space_state.intersect_point(point)
	_check(overlaps.is_empty(), "the upper room volume is carved out of the tier")
	var floor_from := room_center + Vector3(0.0, upper_floor + 1.0, 0.0)
	var floor_to := room_center + Vector3(0.0, upper_floor - 0.5, 0.0)
	var query := PhysicsRayQueryParameters3D.create(floor_from, floor_to)
	query.collision_mask = 1
	query.exclude = [player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	_check(
		not hit.is_empty()
		and absf((hit["position"] as Vector3).y - (door.y + upper_floor)) < 0.25,
		"the upper floor carries collision"
	)

	# A practical lights the windowless upper room.
	var coord := city.cell_coord_at(room_center)
	var owning_cell: CityCell = null
	for node in get_tree().get_nodes_in_group("city_cells"):
		var cell := node as CityCell
		if cell != null and cell.coord == coord:
			owning_cell = cell
			break
	var upper_lights := 0
	if owning_cell != null:
		for child in owning_cell.get_children():
			var light := child as OmniLight3D
			if light != null and light.global_position.y > door.y + upper_floor - 0.4:
				upper_lights += 1
	_check(upper_lights > 0, "the upper room has its own practical")

	# Walk the real stair: face along the tangent from its low end and hold
	# forward. The ramp collision should carry the capsule to the landing.
	var stair_v := door - outward * (room_size.z - 0.6)
	var stair_start := stair_v + tangent * (-room_size.x * 0.5 + 0.45)
	player.teleport_to(stair_start + Vector3(0.0, 0.2, 0.0))
	player.camera_rig.rotation.y = atan2(-tangent.x, -tangent.z)
	await _wait_physics(4)
	Input.action_press("move_forward")
	await _wait_physics(150)
	Input.action_release("move_forward")
	await _wait_physics(10)
	var climbed := player.global_position.y - door.y
	_check(
		climbed > upper_floor * 0.75,
		"the stair carries the player up to the landing"
	)

	# The landing and slab hold the capsule at rest.
	var stand := room_center + Vector3(0.0, upper_floor + 0.25, 0.0)
	player.teleport_to(stand)
	await _wait_physics(10)
	_check(
		absf(player.global_position.y - (door.y + upper_floor)) < 0.25,
		"the player can stand on the upper floor"
	)
	_check(
		player.player_rig.foot_ik_active(),
		"foot IK stays active on the upper floor"
	)
	var upper_left := player.player_rig.foot_ground_clearance("foot_L")
	var upper_right := player.player_rig.foot_ground_clearance("foot_R")
	_check(
		absf(upper_left) < 0.07 and absf(upper_right) < 0.07,
		"both feet plant on the upper-floor slab"
	)


func _check_interior_mission() -> void:
	var mission := get_tree().get_first_node_in_group("mission") as MissionManager
	var city := main.get("city") as CityGenerator
	_check(mission != null, "main scene exposes the mission runner")
	if mission == null or city == null:
		return
	var focus: Dictionary = {}
	for raw in city.enterable_buildings:
		var entry := raw as Dictionary
		if bool(entry.get("focus", false)):
			focus = entry
			break
	_check(not focus.is_empty(), "the spawn block owns a focus frontage")
	if focus.is_empty():
		return

	var room_center: Vector3 = focus["room_center"]
	var pickup := mission.get_step_position("pickup")
	_check(
		pickup.distance_to(room_center) < 0.01,
		"the First Job pickup resolves inside the focus reception"
	)
	_check(
		pickup.distance_to(city.interior_anchor("focus_reception")) < 0.01,
		"the focus reception anchor matches the map record"
	)
	_check(
		city.interior_anchor("missing_anchor") == Vector3.ZERO,
		"unknown anchors keep the authored fallback"
	)

	# Approach from the door side: the pickup must claim E inside the room,
	# not the front desk or a bench that happens to share the block.
	var outward: Vector3 = (focus["outward"] as Vector3).normalized()
	player.teleport_to(room_center + outward * 1.6 + Vector3.UP * 0.2)
	await _wait_physics(12)
	_check(mission.state == "pickup", "the First Job starts at the interior pickup")
	var prompt_label := hud.get("prompt_label") as Label
	_check(
		prompt_label != null and prompt_label.text.contains("Pick up package"),
		"the interior pickup publishes its prompt"
	)
	var event := InputEventAction.new()
	event.action = "interact"
	event.pressed = true
	get_viewport().push_input(event)
	await _wait_physics(4)
	_check(mission.state == "deliver", "interacting inside the reception advances the job")


func _check_interior_services() -> void:
	var interactor := main.get("street_interactor") as StreetInteractor
	if interactor == null:
		return
	var coffee: Dictionary = {}
	var front_desk: Dictionary = {}
	for node in get_tree().get_nodes_in_group("city_cells"):
		var cell := node as CityCell
		for raw in cell.interactable_services:
			var service := raw as Dictionary
			if coffee.is_empty() and String(service.get("kind", "")) == "coffee":
				coffee = service
			if front_desk.is_empty() and String(service.get("kind", "")) == "work":
				front_desk = service
	_check(not coffee.is_empty(), "a loaded café exposes a coffee counter")
	_check(not front_desk.is_empty(), "the spawn front desk exposes a work counter")

	if not coffee.is_empty():
		var service_position: Vector3 = coffee["position"]
		player.teleport_to(Vector3(service_position.x, 0.2, service_position.z))
		GameState.set_money(100)
		player.health = 50.0
		player.hud.set_health(player.health)
		await _wait_physics(12)
		_check(
			interactor.current_kind() == "service",
			"the café counter claims the interaction prompt"
		)
		var before_health := player.health
		_check(interactor.interact_with_nearest(), "the coffee purchase runs")
		_check(GameState.money == 94, "coffee costs $6")
		_check(player.health > before_health + 3.0, "coffee restores health")
		player.health = PlayerController.MAX_HEALTH
		player.hud.set_health(player.health)
		GameState.set_money(100)
		interactor.interact_with_nearest()
		_check(GameState.money == 100, "a full player is not charged for coffee")

	if not front_desk.is_empty():
		var desk_position: Vector3 = front_desk["position"]
		player.teleport_to(Vector3(desk_position.x, 0.2, desk_position.z))
		await _wait_physics(20)
		_check(
			interactor.current_kind() == "service",
			"the front desk claims the interaction prompt"
		)
		interactor.interact_with_nearest()
		var job_log := get_tree().get_first_node_in_group("job_log") as JobLog
		_check(
			job_log != null and job_log.is_open(),
			"the front desk opens the contract desk"
		)
		if job_log != null and job_log.is_open():
			job_log.close()

	var map := get_tree().get_first_node_in_group("map_screen") as MapScreen
	_check(map != null, "the map screen is available")
	if map != null:
		var points := map.interior_service_points()
		var layouts := {}
		var city := main.get("city") as CityGenerator
		for raw in city.enterable_buildings:
			var entry := raw as Dictionary
			var center: Vector3 = entry["room_center"]
			for point in points:
				if point.distance_to(center) < 0.01:
					layouts[String(entry.get("layout", ""))] = true
					break
		_check(
			layouts.has("cafe")
			and layouts.has("market")
			and layouts.has("reception")
			and layouts.has("club"),
			"the map marks café, market, club, and front-desk interiors"
		)


## R2-15: pins the playable scale contract to
## docs/03-technical/scale-and-texel-audit.md. Imported assets are measured in
## the same metre units as the world, so an import or constant regression is
## caught here instead of only showing up in a screenshot.
## Q2/Q3/Q5: every car shares one destruction path. Gunfire wrecks the body,
## the blast hurts a bystander, and the burnt shell never disappears.
func _check_vehicle_wreck() -> void:
	player.restore_health()
	player.teleport_to(PlayerController.SPAWN_POSITION)
	await _wait_physics(2)
	var scene := load("res://scenes/vehicles/car.tscn") as PackedScene
	var wreck := scene.instantiate() as Car
	_check(wreck != null, "a civilian sedan is available for the wreck probe")
	if wreck == null:
		return
	add_child(wreck)
	wreck.global_position = player.global_position + Vector3(4.0, 0.1, 0.0)
	await _wait_physics(2)
	var condition_before := wreck.condition
	wreck.take_firearm_hit(
		20.0, Vector3.FORWARD, wreck.global_position + Vector3.UP
	)
	_check(wreck.condition < condition_before, "civilian cars take firearm damage")

	player.teleport_to(wreck.global_position + Vector3(3.0, 0.0, 0.0))
	player.health = PlayerController.MAX_HEALTH
	await _wait_physics(2)
	var health_before := player.health
	wreck.take_firearm_hit(
		500.0, Vector3.FORWARD, wreck.global_position + Vector3.UP
	)
	_check(wreck.destroyed, "enough gunfire explodes a civilian car")
	_check(
		player.health < health_before,
		"a vehicle explosion damages a player standing beside it"
	)
	_check(not wreck.is_in_group("cars"), "a wreck leaves the drivable group")
	_check(not wreck.is_in_group("traffic"), "a wreck stops acting as traffic")
	wreck.set_driver(true)
	_check(not wreck.driver, "a burnt shell refuses a driver")
	player.enter_vehicle(wreck)
	_check(not player.in_vehicle, "a burnt shell cannot be entered")
	await _wait_physics(20)
	_check(
		is_instance_valid(wreck) and not wreck.is_queued_for_deletion(),
		"a wreck persists instead of clearing itself"
	)

	# The driver of the exploding car is thrown out, not left in the shell.
	player.restore_health()
	player.teleport_to(PlayerController.SPAWN_POSITION)
	var ride := scene.instantiate() as Car
	add_child(ride)
	ride.global_position = player.global_position + Vector3(6.0, 0.1, 6.0)
	await _wait_physics(2)
	player.enter_vehicle(ride)
	await _wait_physics(30)
	_check(player.in_vehicle and ride.driver, "the player can board the blast probe")
	ride.take_firearm_hit(500.0, Vector3.FORWARD, ride.global_position + Vector3.UP)
	_check(ride.destroyed, "the driven car explodes under sustained fire")
	_check(not player.in_vehicle, "the blast throws the driver out of the car")
	_check(
		player.health < PlayerController.MAX_HEALTH,
		"the driver takes blast damage"
	)
	player.restore_health()
	player.teleport_to(PlayerController.SPAWN_POSITION)
	wreck.queue_free()
	ride.queue_free()
	await _wait_physics(2)


func _check_scale_metrics() -> void:
	var city := main.get("city") as CityGenerator
	_check(city != null, "the city exposes enterable scale data")

	var collision := player.get_node_or_null("Collision") as CollisionShape3D
	var capsule: CapsuleShape3D = null
	if collision != null:
		capsule = collision.shape as CapsuleShape3D
	_check(
		capsule != null and absf(capsule.height - 1.8) < 0.01,
		"player capsule is 1.8 m tall"
	)
	_check(
		capsule != null and absf(capsule.radius - 0.4) < 0.01,
		"player capsule is 0.8 m wide"
	)
	player.crouched = false
	player.camera_rig.set_crouch(0.0)
	player.camera_rig.set_seated(0.0)
	player.camera_rig.set_explicit_view(true)
	# The blend runs on render frames; wait for it to settle instead of racing
	# a fixed frame count on a loaded host.
	for settle in 60:
		await _wait_physics(1)
		if player.camera_rig.view_blend() > 0.99:
			break
	var eye_height := player.camera_rig.position.y + player.camera_rig.camera.position.y
	_check(
		eye_height > 1.58 and eye_height < 1.72,
		"first-person eye line is 1.65 m"
	)
	_check(
		player.camera_rig.camera.get_parent().name == "CameraOffset",
		"the spring arm cannot overwrite the camera eye offset"
	)
	_check(
		absf(player.camera_rig.camera.position.y - CameraRig.FP_EYE_OFFSET) < 0.05,
		"first-person camera sits at the authored eye offset"
	)
	player.camera_rig.clear_view_override()
	_check(
		PlayerController.STEP_HEIGHT >= CityGenerator.CURB_HEIGHT
		and PlayerController.STEP_HEIGHT <= 0.4,
		"step assist clears the 0.16 m curb without climbing walls"
	)

	var pedestrian: Node3D = null
	var walker_skeleton: Skeleton3D = null
	for node in get_tree().get_nodes_in_group("pedestrians"):
		var candidate := node as Node3D
		if candidate == null:
			continue
		var walker := candidate.get_node_or_null("Visual/WalkerLOD2")
		if walker == null:
			continue
		var skeleton := walker.find_child("Skeleton3D", true, false) as Skeleton3D
		if skeleton != null:
			pedestrian = candidate
			walker_skeleton = skeleton
			break
	_check(pedestrian != null, "a realistic walker is available for the scale probe")
	if pedestrian == null or walker_skeleton == null:
		return
	var ped_collision := pedestrian.get_node_or_null("Collision") as CollisionShape3D
	var ped_capsule: CapsuleShape3D = null
	if ped_collision != null:
		ped_capsule = ped_collision.shape as CapsuleShape3D
	_check(
		ped_capsule != null
		and ped_capsule.height >= 1.7
		and ped_collision.position.y + ped_capsule.height * 0.5 >= 1.7,
		"pedestrian hitbox reaches the visible head line"
	)
	var head_height := float(pedestrian.call("firearm_head_height"))
	_check(
		head_height >= 1.4 and head_height <= 1.6,
		"pedestrian headshots start at the neck, not the waist"
	)
	var eye_index := walker_skeleton.find_bone("eye_L")
	var eye_world := (
		walker_skeleton.global_transform
		* walker_skeleton.get_bone_global_pose(eye_index).origin
	)
	var eye_above_feet := eye_world.y - pedestrian.global_position.y
	_check(
		eye_above_feet > 1.45 and eye_above_feet < 1.85,
		"walker eye line sits at human height above the pavement"
	)
	var low_foot := 1.0e9
	for bone_name in ["toe_L", "toe_R"]:
		var index := walker_skeleton.find_bone(bone_name)
		if index < 0:
			continue
		var point := (
			walker_skeleton.global_transform
			* walker_skeleton.get_bone_global_pose(index).origin
		)
		low_foot = minf(low_foot, point.y - pedestrian.global_position.y)
	_check(
		low_foot > -0.06 and low_foot < 0.24,
		"walker feet meet the pavement instead of sinking"
	)

	var sedan_scene := load(
		"res://assets/third_party/tevy/family_sedan/lod0.glb"
	) as PackedScene
	var sedan := sedan_scene.instantiate() as Node3D
	add_child(sedan)
	var sedan_bounds := _mesh_bounds(sedan)
	_check(
		sedan_bounds.size.z > 4.7 and sedan_bounds.size.z < 5.1,
		"sedan is 4.9 m long"
	)
	_check(
		sedan_bounds.size.x > 1.9 and sedan_bounds.size.x < 2.2,
		"sedan is 2.1 m wide including mirrors"
	)
	_check(
		sedan_bounds.size.y > 1.3 and sedan_bounds.size.y < 1.6,
		"sedan is 1.44 m tall"
	)
	sedan.queue_free()

	_check(
		absf(CityGenerator.ROAD_WIDTH - 14.0) < 0.01,
		"boulevard carriageway is 14 m curb to curb"
	)
	_check(
		TrafficCar.LANE_OFFSET >= 2.7 and TrafficCar.LANE_OFFSET <= 3.3,
		"traffic runs 3 m from the centre line"
	)
	_check(
		sedan_bounds.size.x < TrafficCar.LANE_OFFSET * 2.0 - 2.0,
		"opposing cars keep more than a metre between their mirrors"
	)
	_check(
		CityGenerator.CURB_HEIGHT >= 0.12 and CityGenerator.CURB_HEIGHT <= 0.2,
		"curb face is 16 cm above the asphalt"
	)
	_check(
		is_equal_approx(CityCell.SIDEWALK_HEIGHT, SidewalkGraph.SIDEWALK_Y),
		"the sidewalk slab and walker plane share one height"
	)

	if city != null and not city.enterable_buildings.is_empty():
		var doors_ok := true
		var rooms_ok := true
		for raw in city.enterable_buildings:
			var entry := raw as Dictionary
			var door_w := float(entry.get("door_width", 0.0))
			var door_h := float(entry.get("door_height", 0.0))
			var room: Vector3 = entry.get("room_size", Vector3.ZERO)
			if (
				door_w < 1.6 or door_w > 2.0
				or door_h < 2.1 or door_h > 2.45
			):
				doors_ok = false
			if (
				room.y < 2.5 or room.y > 3.1
				or room.x < 4.5 or room.z < 4.5
			):
				rooms_ok = false
		_check(
			doors_ok,
			"every enterable doorway is 1.8 m wide and 2.35 m high"
		)
		_check(
			rooms_ok,
			"every enterable room clears 2.5 m and 4.5 m"
		)

	var asphalt_metres := 1.0 / WorldMaterials.ASPHALT_TILE
	var concrete_metres := 1.0 / WorldMaterials.CONCRETE_TILE
	_check(
		asphalt_metres > 2.5 and asphalt_metres < 3.5,
		"asphalt repeats every 2.9 m"
	)
	_check(
		concrete_metres > 4.0 and concrete_metres < 5.0,
		"concrete repeats every 4.5 m"
	)
	_check(
		is_equal_approx(1.0 / WorldMaterials.FACADE_TILE, concrete_metres),
		"facade and pavement share one texel density"
	)


func _mesh_bounds(node: Node) -> AABB:
	if node == null:
		return AABB()
	var bounds := AABB()
	var has_bounds := false
	if node is MeshInstance3D:
		var mesh := node as MeshInstance3D
		var box := mesh.global_transform * mesh.get_aabb()
		bounds = box
		has_bounds = true
	for child in node.get_children():
		var child_box := _mesh_bounds(child)
		if child_box.size == Vector3.ZERO:
			continue
		bounds = bounds.merge(child_box) if has_bounds else child_box
		has_bounds = true
	return bounds


func _check_save_round_trip() -> void:
	player.restore_health()
	clock.set_hour(18.5, true)
	clock.set_weather("rain", true)
	clock.wetness = 0.6
	player.crouched = true
	player.camera_rig.set_explicit_view(true)
	await _wait_physics(2)
	var world_data := clock.get_save_data()
	var player_data := player.get_save_data()
	_check(is_equal_approx(float(world_data["hour"]), 18.5), "world save records the hour")
	_check(str(world_data["weather"]) == "rain", "world save records the weather")
	_check(int(player_data["view_mode"]) == 1, "player save records first person")
	_check(bool(player_data["crouched"]), "player save records crouching")
	_check(int(player_data["bandages"]) == PlayerController.MAX_BANDAGES, "player save records bandages")

	clock.set_hour(9.0, true)
	clock.set_weather("clear", true)
	player.crouched = false
	player.camera_rig.set_explicit_view(false)
	clock.load_save_data(world_data)
	player.load_save_data(player_data)
	await _wait_physics(4)
	_check(is_equal_approx(clock.hour, 18.5), "world load restores the hour")
	_check(clock.weather == "rain", "world load restores the weather")
	_check(player.camera_rig.is_first_person(), "player load restores first person")
	_check(player.is_crouched(), "player load restores crouching")
	_check(hud.view_label.text == "FIRST PERSON", "HUD follows the loaded view")

	# Second person is a distinct persisted mode, not just a transient blend.
	player.camera_rig.set_explicit_view_mode(CameraRig.View.SHOULDER)
	await _wait_physics(2)
	var shoulder_data := player.get_save_data()
	_check(int(shoulder_data["view_mode"]) == 2, "player save records second person")
	player.camera_rig.set_explicit_view(false)
	player.load_save_data(shoulder_data)
	await _wait_physics(2)
	_check(player.camera_rig.is_shoulder(), "player load restores second person")
	_check(hud.view_label.text == "SECOND PERSON", "HUD follows the second-person load")

	player.camera_rig.clear_view_override()
	player.crouched = false
	player.camera_rig.set_crouch(0.0)


## End-to-end progression: close First Job through the runner, watch the next
## contract unlock, start it from the catalog, round-trip the save, then restore
## the completed run and confirm it is not reactivated.
func _check_mission_progression() -> void:
	var mission := get_tree().get_first_node_in_group("mission") as MissionManager
	var catalog := main.get("mission_catalog") as MissionCatalog
	_check(mission != null and catalog != null, "progression has a runner and catalog")
	if mission == null or catalog == null:
		return
	_check(
		mission.definition != null and mission.definition.id == "first_job",
		"First Job is still the active definition"
	)
	_check(not mission.failed, "the First Job delivery is not failed")
	_check(mission.state == "deliver", "progression starts from the delivery beat")
	_check(
		str(mission.last_dialogue.get("at", "")) == "deliver",
		"the active delivery beat published its line"
	)
	var deliver := mission.current_step()
	_check(not deliver.is_empty(), "the delivery beat is live")
	if deliver.is_empty():
		return

	player.teleport_to((deliver["position"] as Vector3) + Vector3.UP * 0.2)
	await _wait_physics(8)
	var event := InputEventAction.new()
	event.action = "interact"
	event.pressed = true
	get_viewport().push_input(event)
	await _wait_physics(4)
	_check(mission.state == "done", "the final First Job beat closes the contract")
	_check(
		str(mission.last_dialogue.get("at", "")) == "complete",
		"the final beat publishes its closing line"
	)
	_check(catalog.completed_count() == 1, "completion is recorded in the catalog")
	_check(catalog.can_start("the_short_straw"), "the next contract unlocks")
	var done_mission := mission.get_save_data()
	var done_catalog := catalog.get_save_data()
	var entries := catalog.entries()
	_check(
		str(entries[0].get("status", "")) == "COMPLETE",
		"the catalog marks First Job complete"
	)
	_check(
		str(entries[1].get("status", "")) == "AVAILABLE",
		"the catalog offers The Short Straw"
	)
	_check(
		str(entries[2].get("status", "")) == "LOCKED",
		"the third contract waits for The Short Straw"
	)

	_check(catalog.start("the_short_straw"), "the catalog starts the next contract")
	_check(
		str(mission.last_dialogue.get("at", "")) == "start",
		"starting a contract publishes its opening line"
	)
	_check(
		mission.definition != null and mission.definition.id == "the_short_straw",
		"the runner switches to The Short Straw"
	)
	_check(mission.state == "envelope", "The Short Straw begins at its first beat")
	_check(
		str(catalog.entry_for("the_short_straw").get("status", "")) == "ACTIVE",
		"the catalog tracks the new active contract"
	)
	_check(
		hud.objective_label.text.contains("The Short Straw"),
		"the HUD follows the new contract"
	)

	var slot := 3
	_check(SaveManager.save_game(slot, true), "progression writes a save slot")
	var save_text := FileAccess.get_file_as_string(SaveManager.get_slot_path(slot))
	var parsed: Variant = JSON.parse_string(save_text)
	_check(typeof(parsed) == TYPE_DICTIONARY, "the progression save parses")
	if typeof(parsed) == TYPE_DICTIONARY:
		var data := parsed as Dictionary
		var missions_value: Variant = data.get("missions", {})
		_check(typeof(missions_value) == TYPE_DICTIONARY, "the save carries a missions block")
		if typeof(missions_value) == TYPE_DICTIONARY:
			var missions := missions_value as Dictionary
			_check(
				str(missions.get("active", "")) == "the_short_straw",
				"the save records the active contract"
			)
			_check(
				(missions.get("completed", []) as Array).has("first_job"),
				"the save records the completed contract"
			)
	_check(SaveManager.load_game(slot), "the progression save loads")
	_check(mission.last_dialogue.is_empty(), "loading a save does not replay dialogue")
	_check(not hud.dialogue_panel.visible, "loading a save clears the subtitle")
	_check(catalog.completed_count() == 1, "the loaded catalog keeps one completion")
	_check(
		not catalog.can_start("the_short_straw"),
		"the restored active contract cannot be started twice"
	)
	_check(
		mission.definition != null and mission.definition.id == "the_short_straw",
		"the load restores the active contract"
	)
	_check(mission.state == "envelope", "the load restores the contract step")
	_check(
		str(catalog.entry_for("the_short_straw").get("status", "")) == "ACTIVE",
		"the loaded catalog marks the restored contract active"
	)

	# Loading a finished contract must not turn it back into active work.
	catalog.load_save_data(done_catalog)
	catalog.prepare_load("first_job")
	mission.load_save_data(done_mission)
	catalog.reconcile()
	_check(catalog.completed_count() == 1, "the finished run keeps its completion")
	_check(
		str(catalog.get_save_data().get("active", "")) == "",
		"a finished contract is not restored as active"
	)
	_check(
		str(catalog.entry_for("first_job").get("status", "")) == "COMPLETE",
		"the finished contract stays complete"
	)
	_check(
		str(catalog.entry_for("the_short_straw").get("status", "")) == "AVAILABLE",
		"the next contract stays available after the finished load"
	)

	# Exercise the two new step modes through real runner state: the café
	# counter raises heat, the safehouse escape advances on arrival, and the
	# Heavy Weather lock-up waits for a vehicle.
	_check(catalog.start("the_short_straw"), "the finished load can start the next contract")
	var envelope := mission.current_step()
	if not envelope.is_empty():
		player.teleport_to((envelope["position"] as Vector3) + Vector3.UP * 0.2)
		await _wait_physics(6)
		get_viewport().push_input(event)
		await _wait_physics(3)
	_check(mission.state == "counter", "the envelope beat advances to the café counter")
	var counter := mission.current_step()
	if not counter.is_empty():
		player.teleport_to((counter["position"] as Vector3) + Vector3.UP * 0.2)
		await _wait_physics(6)
		get_viewport().push_input(event)
		await _wait_physics(3)
	_check(mission.state == "vanish", "the café beat opens the escape")
	var police := get_tree().get_first_node_in_group("police_director") as PoliceDirector
	if police != null:
		_check(police.total_heat() > 0.0, "the café beat reports heat")
		police.clear_heat()
	var vanish := mission.current_step()
	if not vanish.is_empty():
		player.teleport_to((vanish["position"] as Vector3) + Vector3.UP * 0.2)
		await _wait_physics(8)
	_check(mission.state == "done", "the escape advances on arrival without a keypress")
	_check(catalog.completed_count() == 2, "the second completion is recorded")
	_check(catalog.can_start("heavy_weather"), "Heavy Weather unlocks after The Short Straw")

	_check(catalog.start("heavy_weather"), "the catalog starts Heavy Weather")
	var meet := mission.current_step()
	if not meet.is_empty():
		player.teleport_to((meet["position"] as Vector3) + Vector3.UP * 0.2)
		await _wait_physics(6)
		get_viewport().push_input(event)
		await _wait_physics(3)
	_check(mission.state == "wheels", "the chop-shop meet opens the garage run")
	var wheels := mission.current_step()
	if not wheels.is_empty():
		player.teleport_to((wheels["position"] as Vector3) + Vector3.UP * 0.2)
		await _wait_physics(8)
	_check(mission.state == "deliver", "the garage bay advances on arrival")
	var lock_up := mission.current_step()
	if not lock_up.is_empty():
		player.teleport_to((lock_up["position"] as Vector3) + Vector3.UP * 0.2)
		await _wait_physics(8)
	_check(mission.state == "deliver", "the lock-up waits for a vehicle on foot")
	_check(
		hud.prompt_label.text.is_empty(),
		"the lock-up withholds its prompt outside a vehicle"
	)


func _dispatch_action(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	player._unhandled_input(event)


func _wait_physics(count: int) -> void:
	for index in count:
		await get_tree().physics_frame


## Process-driven weather effects (fog, audio, puddle visibility) advance on
## the 0.1 s sky cadence, which can lag physics on a busy host. Wait real
## process time so those checks stay meaningful at any frame rate.
func _settle_weather() -> void:
	await get_tree().create_timer(0.2).timeout


func _check(condition: bool, label: String) -> void:
	check_count += 1
	if condition:
		print("[PASS] %s" % label)
	else:
		_fail(label)


func _fail(label: String) -> void:
	failures += 1
	push_error("[FAIL] %s" % label)


func _finish() -> void:
	if failures == 0:
		print("[WORLD] %d checks passed." % check_count)
		get_tree().quit(0)
	else:
		push_error("[WORLD] %d check(s) failed." % failures)
		get_tree().quit(1)
