class_name PoliceCruiser
extends TrafficCar
## A police cruiser built on the ambient-traffic road follower.
##
## In pursuit mode it ignores signals and intersection reservations, chooses the
## turn that closes on the target, and runs faster than civilian traffic. In
## roadblock mode it parks across the approach lane with its light bar flashing
## and physics disabled.

signal pursuit_started
signal roadblock_deployed
signal pit_attempted(target: Vehicle)

const BODY_COLOR := Color("#11151c")
const DOOR_COLOR := Color("#e8e5dc")
const DRIVER_COLOR := Color("#1b2d4d")
const PURSUIT_SPEED := 17.5
const PURSUIT_APPROACH_DISTANCE := 13.0
const PURSUIT_HOLD_DISTANCE := 6.0
## A cruiser that reaches a suspect on foot stops and puts its officers on the
## street instead of circling the block. The car stays as a command post with
## its light bar running; the foot pursuit belongs to the officers.
const DEPLOY_RANGE := 14.0
const DEPLOY_MAX_SPEED := 1.5
## A shunted police chassis is heavy and resists the spin a civilian compact
## takes. Without the cap a cruiser wedged between two cars can pirouette.
const POLICE_MAX_SPIN := 0.45
## A PIT needs a cruiser closing from the rear quarter with real speed on it.
## The hit lands on the suspect's rear corner, so the car yaws out of line
## instead of taking a straight push.
const PIT_MIN_SPEED := 6.0
const PIT_SPEED_ADVANTAGE := 2.0
const PIT_RANGE_MIN := 2.0
const PIT_RANGE_MAX := 9.0
const PIT_COOLDOWN := 6.0
const PIT_CLOSING_MIN := 3.0
const PIT_CLOSING_MAX := 12.0
const SIREN_PERIOD := 0.45
const SIREN_RED := Color(1.0, 0.08, 0.06)
const SIREN_BLUE := Color(0.08, 0.28, 1.0)

var pursuit_target: Node3D = null
var pursuing := false
var roadblock_mode := false
var siren_on := true
var pursuit_turns := 0
var pursuit_holds := 0
var holding := false
## Set once the cruiser has put its crew on the street. The car keeps its siren
## and follows the chase, but it never spawns a second crew.
var officers_deployed := false
## A cruiser released from a scene does not blink out of existence. It turns
## back into the lane, switches the light bar off, and drives away as ordinary
## traffic, freeing itself only once it is well out of sight.
var retiring := false
## Rear-quarter contact attempts. The director reads this to report a chase
## event; the cooldown keeps one cruiser from hammering the suspect every frame.
var pit_attempts := 0
var pit_cooldown := 0.0

var _light_red: StandardMaterial3D = null
var _light_blue: StandardMaterial3D = null
var _beacon: OmniLight3D = null
var _siren_phase := 0.0
var _roadblock_yaw := 0.0
var _release_life := 0.0
var _vehicle_health := 100.0


## Spawns a cruiser already aimed at a target. Set this up before add_child so
## the first planned leg can use the pursuit turn rule.
func setup_pursuit(
	target_ref: Node3D,
	centers: Array[float],
	graph_ref: SidewalkGraph,
	start_position: Vector3,
	start_direction: Vector3,
	bounds_value: float
) -> void:
	pursuit_target = target_ref
	pursuing = target_ref != null
	roadblock_mode = false
	pursuit_holds = 0
	holding = false
	road_centers = centers
	sidewalk_graph = graph_ref
	director = null
	driver_color = DRIVER_COLOR
	setup(
		start_direction,
		start_position,
		PURSUIT_SPEED,
		BODY_COLOR,
		bounds_value
	)


## Spawns a stationary car parked across the lane. The yaw is the direction the
## car body should face, normally the travel direction turned 90 degrees.
func setup_roadblock(
	centers: Array[float],
	graph_ref: SidewalkGraph,
	start_position: Vector3,
	start_direction: Vector3,
	block_yaw: float,
	bounds_value: float
) -> void:
	pursuit_target = null
	pursuing = false
	roadblock_mode = true
	_roadblock_yaw = block_yaw
	road_centers = centers
	sidewalk_graph = graph_ref
	director = null
	driver_color = DRIVER_COLOR
	setup(
		start_direction,
		start_position,
		PURSUIT_SPEED,
		BODY_COLOR,
		bounds_value
	)


## Freezes the car across the approach and leaves the light bar running.
func deploy_roadblock(yaw: float) -> void:
	roadblock_mode = true
	pursuing = false
	pursuit_target = null
	cruise_speed = 0.0
	speed = 0.0
	velocity = Vector3.ZERO
	rotation.y = yaw
	set_physics_process(false)
	roadblock_deployed.emit()


func set_pursuit_target(target_ref: Node3D) -> void:
	pursuit_target = target_ref
	pursuing = target_ref != null


## Attempts a PIT manoeuvre on the suspect's car. The cruiser must be closing
## from behind with a speed advantage; the hit lands on the rear quarter on the
## side the cruiser is offset toward, which yaws the car out of the chase line.
## Returns true when the contact landed.
func try_pit(target_vehicle: Vehicle) -> bool:
	if destroyed or roadblock_mode or retiring or not pursuing:
		return false
	if target_vehicle == null or not is_instance_valid(target_vehicle):
		return false
	if target_vehicle.destroyed or pit_cooldown > 0.0:
		return false
	if absf(speed) < PIT_MIN_SPEED:
		return false
	if absf(speed) - absf(target_vehicle.speed) < PIT_SPEED_ADVANTAGE:
		return false
	var offset := global_position - target_vehicle.global_position
	offset.y = 0.0
	var distance := offset.length()
	if distance < PIT_RANGE_MIN or distance > PIT_RANGE_MAX:
		return false
	var forward := -target_vehicle.global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.001:
		return false
	forward = forward.normalized()
	# Only a cruiser behind the suspect can spin it; a car alongside or ahead
	# would just trade paint. The offset points backward from the suspect, so
	# its dot with the suspect's forward vector must be clearly negative.
	if offset.dot(forward) > -1.0:
		return false
	var right := target_vehicle.global_transform.basis.x
	right.y = 0.0
	if right.length_squared() < 0.001:
		return false
	right = right.normalized()
	var side := signf(offset.dot(right))
	if is_zero_approx(side):
		side = 1.0
	var contact := (
		target_vehicle.global_position
		- forward * 1.6
		+ right * side * 0.85
		+ Vector3.UP * 0.55
	)
	var push := target_vehicle.global_position - global_position
	push.y = 0.0
	if push.length_squared() < 0.001:
		push = right * side
	push = push.normalized()
	var closing := clampf(
		absf(speed) - absf(target_vehicle.speed), PIT_CLOSING_MIN, PIT_CLOSING_MAX
	)
	target_vehicle.receive_car_crash(closing, contact, push)
	pit_cooldown = PIT_COOLDOWN
	pit_attempts += 1
	Sfx.play_at("tyre_screech", global_position, -8.0, 1.05, 50.0)
	pit_attempted.emit(target_vehicle)
	return true


## Releases a cruiser from police duty without deleting it mid-street. The
## shared traffic driver carries it away from a standstill: the car pulls
## forward along its lane instead of pivoting on the spot. The director drops
## it from the fleet, so the retreat never counts against the response budget.
func depart() -> void:
	if retiring or destroyed:
		return
	retiring = true
	pursuing = false
	pursuit_target = null
	roadblock_mode = false
	siren_on = false
	Sfx.stop_siren(self)
	remove_from_group("police_cruisers")
	if _light_red != null:
		_light_red.emission_energy_multiplier = 0.0
	if _light_blue != null:
		_light_blue.emission_energy_multiplier = 0.0
	if _beacon != null:
		_beacon.visible = false
	cruise_speed = 11.0
	_release_life = 45.0
	# A parked roadblock left its physics off. Wake the body so the lane
	# follower can accelerate away under its own steering.
	set_physics_process(true)
	if speed < 1.0:
		speed = 0.0
		velocity = Vector3.ZERO
		_plan_next_leg()


func is_retiring() -> bool:
	return retiring


## The body absorbs small-arms fire. Seven body shots or four headshots wreck a
## cruiser; the shared blast path turns it into a persistent burning shell.
func take_firearm_hit(damage: float, impulse: Vector3, hit_point: Vector3) -> bool:
	if destroyed:
		return false
	_vehicle_health = maxf(
		0.0, _vehicle_health - damage * Vehicle.FIREARM_DAMAGE_SCALE
	)
	var applied := super.take_firearm_hit(damage, impulse, hit_point)
	if _vehicle_health <= 0.0:
		explode()
	return applied


func take_melee_hit(damage: float, impulse: Vector3, hit_point: Vector3) -> bool:
	if destroyed:
		return false
	_vehicle_health = maxf(
		0.0, _vehicle_health - damage * Vehicle.MELEE_DAMAGE_SCALE
	)
	var applied := super.take_melee_hit(damage, impulse, hit_point)
	if _vehicle_health <= 0.0:
		explode()
	return applied


func _on_wrecked() -> void:
	super._on_wrecked()
	pursuing = false
	roadblock_mode = false
	siren_on = false
	holding = false
	Sfx.stop_siren(self)
	if _light_red != null:
		_light_red.emission_energy_multiplier = 0.0
	if _light_blue != null:
		_light_blue.emission_energy_multiplier = 0.0
	if _beacon != null:
		_beacon.visible = false


## Kept for older probes that called the private name directly.
func _explode() -> void:
	explode()


static func yaw_for(value: Vector3) -> float:
	return atan2(-value.x, -value.z)


func _ready() -> void:
	super._ready()
	remove_from_group("traffic")
	add_to_group("police_cruisers")
	if siren_on:
		Sfx.start_siren(self)
	if roadblock_mode:
		rotation.y = _roadblock_yaw
		cruise_speed = 0.0
		speed = 0.0
		velocity = Vector3.ZERO
		set_physics_process(false)
		roadblock_deployed.emit()
	elif pursuing:
		pursuit_started.emit()


## Police livery and roof light bar layered over the shared traffic body.
func _build_visual() -> void:
	super._build_visual()
	var parent: Node = _visual_root if _visual_root != null else self

	for side in [-1.0, 1.0]:
		_add_box(
			parent,
			"PoliceDoor",
			Vector3(0.035, 0.34, 1.55),
			Vector3(1.035 * side, 0.68, 0.05),
			_police_material(DOOR_COLOR)
		)
	_add_box(
		parent,
		"PushBar",
		Vector3(1.9, 0.18, 0.18),
		Vector3(0, 0.45, -2.32),
		_police_material(Color("#2d323b"))
	)

	_light_red = _beacon_material(SIREN_RED)
	_light_blue = _beacon_material(SIREN_BLUE)
	_add_box(
		parent,
		"SirenRed",
		Vector3(0.52, 0.13, 0.32),
		Vector3(-0.33, 1.53, 0.02),
		_light_red
	)
	_add_box(
		parent,
		"SirenBlue",
		Vector3(0.52, 0.13, 0.32),
		Vector3(0.33, 1.53, 0.02),
		_light_blue
	)
	_add_box(
		parent,
		"LightBarBase",
		Vector3(1.3, 0.07, 0.4),
		Vector3(0, 1.455, 0.02),
		_police_material(Color("#1b1f26"))
	)

	_beacon = OmniLight3D.new()
	_beacon.name = "Beacon"
	_beacon.position = Vector3(0, 1.52, 0.02)
	_beacon.omni_range = 9.0
	_beacon.light_energy = 1.8
	_beacon.shadow_enabled = false
	add_child(_beacon)


func _police_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = 0.25
	material.roughness = 0.45
	return material


func _beacon_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 6.0
	return material


## The lane follower still does the driving, but a nearby stationary suspect
## makes the cruiser pull up and hold instead of cruising past and circling the
## block. When the suspect runs, the cap releases and the chase resumes.
func _pursuit_speed_cap() -> float:
	if not pursuing or pursuit_target == null or not is_instance_valid(pursuit_target):
		return INF
	var distance := global_position.distance_to(pursuit_target.global_position)
	if distance > PURSUIT_APPROACH_DISTANCE:
		return INF
	if _target_speed() > 1.5:
		return INF
	return maxf(0.0, (distance - PURSUIT_HOLD_DISTANCE) * 1.7)


func _target_speed() -> float:
	if pursuit_target == null or not is_instance_valid(pursuit_target):
		return 0.0
	if pursuit_target.get("in_vehicle"):
		var car: Variant = pursuit_target.get("current_car")
		if car is Vehicle:
			return absf((car as Vehicle).speed)
	if pursuit_target is CharacterBody3D:
		return (pursuit_target as CharacterBody3D).velocity.length()
	return 0.0


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if not pursuing or pursuit_target == null or not is_instance_valid(pursuit_target):
		holding = false
		return
	var distance := global_position.distance_to(pursuit_target.global_position)
	# A suspect who is still moving keeps the chase alive. Once the car can
	# pull up beside a stopped suspect, it holds and puts the crew out.
	if distance > DEPLOY_RANGE or _target_speed() > 1.5 \
		or absf(speed) > DEPLOY_MAX_SPEED:
		holding = false
		return
	if not holding:
		holding = true
		pursuit_holds += 1
		Sfx.play_at("tyre_screech", global_position, -10.0, 1.0, 45.0)
	if not officers_deployed:
		var director := get_parent() as PoliceDirector
		if director != null:
			director.deploy_from_cruiser(self)
		officers_deployed = true


func _process(delta: float) -> void:
	pit_cooldown = maxf(0.0, pit_cooldown - delta)
	if destroyed:
		return
	if retiring:
		_tick_retirement(delta)
	if not siren_on or _light_red == null or _light_blue == null:
		return
	_siren_phase = fmod(_siren_phase + delta, SIREN_PERIOD * 2.0)
	var red_on := _siren_phase < SIREN_PERIOD
	_light_red.emission_energy_multiplier = 6.0 if red_on else 0.15
	_light_blue.emission_energy_multiplier = 0.15 if red_on else 6.0
	if _beacon != null:
		_beacon.light_color = SIREN_RED if red_on else SIREN_BLUE
		_beacon.light_energy = 1.8


func _tick_retirement(delta: float) -> void:
	_release_life = maxf(0.0, _release_life - delta)
	if _release_life > 0.0:
		return
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null or global_position.distance_to(player.global_position) > 70.0:
		queue_free()
	else:
		# The player is following the cruiser. Let it keep rolling and check
		# again shortly instead of deleting a visible car.
		_release_life = 10.0


## Pursuit cars run the lights. They still use the shared lane geometry but do
## not queue for a light or an intersection reservation.
func _signal_state_for_approach() -> int:
	if pursuing:
		return TrafficDirector.LIGHT_GREEN
	return super._signal_state_for_approach()


## A police chassis is heavy. The shared crash response still adds panel damage
## and a separation push, but the yaw kick is capped so a cruiser squeezed
## between two cars cannot spin like a top.
func receive_car_crash(closing: float, point: Vector3, push_dir: Vector3) -> void:
	super.receive_car_crash(closing, point, push_dir)
	crash_yaw_rate = clampf(crash_yaw_rate, -POLICE_MAX_SPIN, POLICE_MAX_SPIN)


## A pursuit or a roadblock never teleports across the map at the city edge.
## The director retires it once it falls out of range; letting it drive off the
## grid is better than a visible jump.
func _wrap_at_bounds() -> bool:
	if pursuing or roadblock_mode or retiring:
		return false
	return super._wrap_at_bounds()


func _update_reservation(_along: float, _hold_for_light: bool) -> void:
	if pursuing or roadblock_mode:
		_release_reservation()
		_waiting = false
		return
	super._update_reservation(_along, _hold_for_light)


## Aim every planned leg at the target. The three legal forward turns are
## scored by the distance from their exit point to the target, with a small
## straight-ahead bonus so a cruiser does not weave without reason.
func _choose_turn() -> Vector3:
	if not pursuing or pursuit_target == null or not is_instance_valid(pursuit_target):
		return super._choose_turn()
	var target_position := pursuit_target.global_position
	var options: Array[Vector3] = [
		direction,
		direction.rotated(Vector3.UP, -PI * 0.5),
		direction.rotated(Vector3.UP, PI * 0.5),
	]
	var best := direction
	var best_score := INF
	for option in options:
		var exit := _intersection_center + option * EXIT_DISTANCE \
			+ _lane_offset_at(option, _intersection_center)
		var score := exit.distance_squared_to(target_position)
		if option == direction:
			score *= 0.92
		if score < best_score:
			best_score = score
			best = option
	if best != direction:
		pursuit_turns += 1
	return best


func _exit_tree() -> void:
	Sfx.stop_siren(self)
	super._exit_tree()


## A carjacked cruiser becomes an ordinary player car: the siren stops and the
## director no longer treats it as a responder. The officer at the wheel does
## not evaporate; the shared carjack path calls _eject_driver, overridden below
## to put a patrol officer on the street.
func set_driver(value: bool) -> void:
	if value:
		retiring = false
		pursuing = false
		roadblock_mode = false
		siren_on = false
		Sfx.stop_siren(self)
		remove_from_group("police_cruisers")
		if _light_red != null:
			_light_red.emission_energy_multiplier = 0.0
		if _light_blue != null:
			_light_blue.emission_energy_multiplier = 0.0
		if _beacon != null:
			_beacon.visible = false
	super.set_driver(value)


func _eject_driver() -> void:
	var director := get_parent() as PoliceDirector
	if director != null:
		var door := global_position - global_transform.basis.x * 1.55 + Vector3.UP * 0.15
		director.spawn_dismount(door, director.player)
		return
	super._eject_driver()
