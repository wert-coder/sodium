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

const BODY_COLOR := Color("#11151c")
const DOOR_COLOR := Color("#e8e5dc")
const DRIVER_COLOR := Color("#1b2d4d")
const PURSUIT_SPEED := 17.5
const PURSUIT_APPROACH_DISTANCE := 13.0
const PURSUIT_HOLD_DISTANCE := 6.0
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
## A cruiser released from a scene does not blink out of existence. It turns
## back into the lane, switches the light bar off, and drives away as ordinary
## traffic, freeing itself only once it is well out of sight.
var retiring := false
var destroyed := false

var _light_red: StandardMaterial3D = null
var _light_blue: StandardMaterial3D = null
var _beacon: OmniLight3D = null
var _siren_phase := 0.0
var _roadblock_yaw := 0.0
var _release_turn := 0.0
var _release_life := 0.0
var _release_lane_yaw := 0.0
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


## Releases a cruiser from police duty without deleting it mid-street. A
## roadblock first turns back into the lane, then the shared traffic driver
## carries it away; a pursuit car simply eases off and keeps driving. The
## director drops it from the fleet, so the retreat never counts against the
## response budget.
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
	_release_lane_yaw = atan2(-direction.x, -direction.z)
	if speed < 1.0:
		_release_turn = 0.65
		set_physics_process(false)
		speed = 0.0
		velocity = Vector3.ZERO
	else:
		_release_turn = 0.0
		set_physics_process(true)


func is_retiring() -> bool:
	return retiring


## The body absorbs small-arms fire. Seven body shots or four headshots wreck a
## cruiser; a wreck burns, hurts everyone standing next to it, then clears.
func take_firearm_hit(damage: float, _impulse: Vector3, hit_point: Vector3) -> bool:
	if destroyed:
		return false
	_vehicle_health = maxf(0.0, _vehicle_health - damage * 0.55)
	_spawn_damage_sparks(hit_point)
	if _vehicle_health <= 0.0:
		_explode()
	return true


func take_melee_hit(damage: float, _impulse: Vector3, hit_point: Vector3) -> bool:
	if destroyed:
		return false
	_vehicle_health = maxf(0.0, _vehicle_health - damage * 0.30)
	_spawn_damage_sparks(hit_point)
	if _vehicle_health <= 0.0:
		_explode()
	return true


func _on_impact_damage(zone: String, damage: float, local_point: Vector3) -> void:
	super._on_impact_damage(zone, damage, local_point)
	if condition <= 0.0 and not destroyed:
		_explode()


func _spawn_damage_sparks(point: Vector3) -> void:
	var burst := CPUParticles3D.new()
	burst.one_shot = true
	burst.amount = 10
	burst.lifetime = 0.35
	burst.explosiveness = 1.0
	burst.direction = Vector3.UP
	burst.spread = 70.0
	burst.initial_velocity_min = 2.5
	burst.initial_velocity_max = 6.0
	burst.gravity = Vector3(0.0, -9.8, 0.0)
	var spark := SphereMesh.new()
	spark.radius = 0.025
	spark.height = 0.05
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#FFC46B")
	material.emission_enabled = true
	material.emission = Color("#FF9A3C")
	material.emission_energy_multiplier = 5.0
	spark.material = material
	burst.mesh = spark
	burst.global_position = point
	_add_fx(burst)
	var tree := get_tree()
	if tree != null:
		tree.create_timer(0.7).timeout.connect(burst.queue_free)


func _explode() -> void:
	if destroyed:
		return
	destroyed = true
	pursuing = false
	roadblock_mode = false
	siren_on = false
	holding = false
	Sfx.stop_siren(self)
	remove_from_group("police_cruisers")
	remove_from_group("traffic")
	set_physics_process(false)
	speed = 0.0
	velocity = Vector3.ZERO
	_apply_explosion_damage()
	_spawn_explosion_fx()
	Sfx.play_at("explosion", global_position + Vector3.UP, -1.5, 1.0, 120.0, 30.0)
	# The burnt shell stays solid long enough to read as a wreck, then clears
	# itself without leaving a permanent obstacle in the lane.
	var tree := get_tree()
	if tree != null:
		tree.create_timer(9.0).timeout.connect(queue_free)


func _apply_explosion_damage() -> void:
	var world := get_world_3d()
	if world == null:
		return
	var shape := SphereShape3D.new()
	shape.radius = 7.0
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP)
	query.collision_mask = 2 | 8 | 16 | 128
	query.collide_with_areas = false
	query.exclude = [get_rid()]
	var seen: Dictionary = {}
	for hit in world.direct_space_state.intersect_shape(query, 24):
		var body := hit.get("collider") as Node3D
		if body == null or seen.has(body.get_instance_id()):
			continue
		seen[body.get_instance_id()] = true
		var offset := body.global_position - global_position
		offset.y = 0.0
		if offset.length_squared() < 0.01:
			offset = Vector3.FORWARD
		var impulse := offset.normalized() * 7.0
		if body.has_method("take_vehicle_hit"):
			body.call("take_vehicle_hit", 80.0, impulse, body.global_position)
		elif body.has_method("take_firearm_hit"):
			body.call("take_firearm_hit", 65.0, impulse, body.global_position + Vector3.UP)


func _spawn_explosion_fx() -> void:
	var flash := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.8
	sphere.height = 1.6
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# Additive blending keeps the flash reading as light instead of a bubble
	# with a hard silhouette against the sky.
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.albedo_color = Color(1.0, 0.62, 0.18, 0.65)
	material.emission_enabled = true
	material.emission = Color("#FF8A2A")
	material.emission_energy_multiplier = 4.0
	sphere.material = material
	flash.mesh = sphere
	flash.global_position = global_position + Vector3.UP * 0.9
	_add_fx(flash)
	var tween := flash.create_tween()
	tween.set_parallel(true)
	tween.tween_property(flash, "scale", Vector3.ONE * 5.5, 0.42)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.5)
	tween.chain().tween_callback(flash.queue_free)

	var light := OmniLight3D.new()
	light.light_color = Color("#FF9A3C")
	light.light_energy = 9.0
	light.omni_range = 18.0
	light.shadow_enabled = false
	light.global_position = global_position + Vector3.UP * 1.2
	_add_fx(light)
	var light_tween := light.create_tween()
	light_tween.tween_property(light, "light_energy", 0.0, 0.6)
	light_tween.tween_callback(light.queue_free)

	var fire := CPUParticles3D.new()
	fire.one_shot = true
	fire.amount = 44
	fire.lifetime = 1.15
	fire.explosiveness = 0.92
	fire.direction = Vector3.UP
	fire.spread = 65.0
	fire.initial_velocity_min = 4.0
	fire.initial_velocity_max = 13.0
	fire.gravity = Vector3(0.0, -3.0, 0.0)
	var ember := SphereMesh.new()
	ember.radius = 0.09
	ember.height = 0.18
	var ember_material := StandardMaterial3D.new()
	ember_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ember_material.albedo_color = Color("#FFB057")
	ember_material.emission_enabled = true
	ember_material.emission = Color("#FF6A1E")
	ember_material.emission_energy_multiplier = 6.0
	ember.material = ember_material
	fire.mesh = ember
	fire.global_position = global_position + Vector3.UP * 0.8
	_add_fx(fire)
	var tree := get_tree()
	if tree != null:
		tree.create_timer(1.6).timeout.connect(fire.queue_free)

	var smoke := CPUParticles3D.new()
	smoke.amount = 28
	smoke.lifetime = 3.2
	smoke.direction = Vector3.UP
	smoke.spread = 24.0
	smoke.initial_velocity_min = 1.2
	smoke.initial_velocity_max = 3.4
	smoke.gravity = Vector3(0.0, 0.6, 0.0)
	smoke.scale_amount_min = 1.0
	smoke.scale_amount_max = 2.6
	smoke.emitting = false
	var puff := SphereMesh.new()
	puff.radius = 0.5
	puff.height = 1.0
	var smoke_material := StandardMaterial3D.new()
	smoke_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smoke_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_material.albedo_color = Color(0.10, 0.10, 0.11, 0.42)
	puff.material = smoke_material
	smoke.mesh = puff
	smoke.global_position = global_position + Vector3.UP * 1.2
	_add_fx(smoke)
	if tree != null:
		# Hold the smoke until the flash peaks; otherwise the dark puffs sit in
		# front of the fireball and turn the first frames into a grey bubble.
		tree.create_timer(0.22).timeout.connect(
			func() -> void:
				if is_instance_valid(smoke):
					smoke.emitting = true
		)
		tree.create_timer(6.0).timeout.connect(smoke.queue_free)


func _add_fx(node: Node3D) -> void:
	var host := get_parent()
	if host == null:
		host = get_tree().current_scene
	if host != null:
		host.add_child(node)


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
	if absf(speed) > 1.2 or distance > 22.0:
		holding = false
		return
	var to_target := pursuit_target.global_position - global_position
	to_target.y = 0.0
	if to_target.length_squared() < 0.01:
		return
	rotation.y = lerp_angle(
		rotation.y,
		atan2(-to_target.x, -to_target.z),
		minf(1.0, 5.0 * delta)
	)
	if not holding:
		holding = true
		pursuit_holds += 1
		Sfx.play_at("tyre_screech", global_position, -10.0, 1.0, 45.0)


func _process(delta: float) -> void:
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
	if _release_turn > 0.0:
		_release_turn = maxf(0.0, _release_turn - delta)
		rotation.y = lerp_angle(rotation.y, _release_lane_yaw, minf(1.0, 9.0 * delta))
		if _release_turn <= 0.0:
			rotation.y = _release_lane_yaw
			_plan_next_leg()
			set_physics_process(true)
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
		var exit := _intersection_center + option * EXIT_DISTANCE + _lane_offset(option)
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
