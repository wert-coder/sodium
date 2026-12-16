class_name PoliceOfficer
extends CharacterBody3D
## A visible foot patrol that investigates, pursues, and fights.
##
## Officers follow the sidewalk graph around a home block. Crimes send them to
## the scene; if they see an armed or recently offending player, they chase.
## At wanted and lockdown they draw a pistol and return fire; at alert they
## close the distance and use a baton. They have health and can be shot or
## punched like any other target, then get back up after a down timer.

signal investigation_started
signal investigation_finished
signal patrol_resumed
signal engaged
signal shot_fired
signal downed

enum State { PATROL, INVESTIGATE, SEARCH, CHASE, STAGGER, DOWN, RETURN, GRABBED }

## Uniform variants. Patrol is the common navy duty kit, traffic wears the
## hi-vis vest, and the sergeant wears the white shirt with gold rank trim.
enum Livery { PATROL, TRAFFIC, SERGEANT }

const LIVERY_NAMES := ["patrol", "traffic", "sergeant"]
const SKIN_TONES := [
	Color("#B78B6D"),
	Color("#8D5F43"),
	Color("#D6A98A"),
	Color("#6B4630"),
]
const PATROL_SPEED := 1.5
const RESPONSE_SPEED := 3.1
const CHASE_SPEED := 4.4
const ARRIVE_RADIUS := 0.35
const SEARCH_SECONDS := 7.0
const BODY_LAYER := 128
const SOLID_MASK := 1 | 2 | 4 | 8
const LOS_MASK := 1 | 4 | 8
const MAX_HEALTH := 52.0
const BATON_DAMAGE := 9.0
const BATON_RANGE := 2.3
const BATON_COOLDOWN := 1.25
const BATON_KNOCKBACK := 0.85
const POLICE_DAMAGE := 8.0
const POLICE_KNOCKBACK := 0.6
const SHOOT_RANGE := 24.0
const SHOOT_COOLDOWN := 0.9
const AIM_TIME := 0.35
const BASE_ACCURACY := 0.65
const CLOSE_RANGE := 8.0
const LONG_RANGE := 16.0
const CLOSE_ACCURACY_BONUS := 0.15
const LONG_ACCURACY_PENALTY := 0.22
const MOVING_ACCURACY_PENALTY := 0.18
const MIN_ACCURACY := 0.30
const MAX_ACCURACY := 0.85
const CHASE_GIVE_UP := 55.0
const CHASE_DIRECT_RANGE := 10.0
const CHASE_REPATH := 0.8
const LOST_SIGHT_SECONDS := 5.0
const DOWN_SECONDS := 25.0
## A responding cruiser has the right of way over a foot patrol. Without this
## yield an officer crossing the lane and the car waiting for them deadlock:
## the officer's body mask includes traffic, so neither can move.
const YIELD_RANGE := 10.0
const YIELD_SECONDS := 0.8
## An officer who wakes up inside the player's view reads as a spawn, not a
## rescue. Automatic revival waits for a patrol node outside this ring; a
## scripted revive() (tests, debug tools) still happens immediately.
const REVIVE_MIN_DISTANCE := 55.0
const HIT_FLASH_TIME := 0.18
const MUZZLE_TIME := 0.06
## Procedural run/hit body lean. Imported crowd and the player use the same
## state machine, so the three feel related without sharing a skeleton.
const RUN_LEAN := 0.10
const HIT_LEAN := -0.16
const GROUND_LIFT_RATE := 3.0
const LootPickupScript := preload("res://scripts/combat/loot_pickup.gd")
## The duty body is the same CC0 Tevy walker the crowd and player use, so the
## police silhouette matches the city instead of reading as a capsule toy.
const WALKER_BODY := preload("res://assets/third_party/tevy/casual_walker/lod1.glb")
const WALKER_PATROL_TEX := preload("res://assets/characters/police/lod1_patrol.png")
const WALKER_TRAFFIC_TEX := preload("res://assets/characters/police/lod1_traffic.png")
const WALKER_SERGEANT_TEX := preload("res://assets/characters/police/lod1_sergeant.png")
const WALKER_NATURAL_SPEED := 1.46
const WALKER_MAX_SCALE := 2.95
const AIM_BLEND_RATE := 9.0
## Walker bone-local arm hinge values, shared with PlayerRig's proven pose.
## Two-handed grip solved against the walker rig so both palms meet at chin
## height and the pistol points down the officer's sight line instead of
## hanging beside the hip.
const AIM_RIGHT_UPPER := Vector3(1.03, -0.12, 0.12)
const AIM_RIGHT_FORE := 0.84
const AIM_RIGHT_HAND_ROLL := -0.25
const AIM_RIGHT_WRIST := -0.55
const AIM_LEFT_UPPER := Vector3(1.40, 0.05, -0.50)
const AIM_LEFT_FORE := 0.53
const AIM_LEFT_HAND_ROLL := 0.77
const AIM_LEFT_WRIST := -0.83

var graph: SidewalkGraph = null
var state := State.PATROL
var home_node := -1
var home_district := 0
var livery := Livery.PATROL
var patrol_nodes: Array[int] = []
var path: Array[int] = []
var path_index := 0
var current_node := -1
var investigations := 0
var target_node: Node3D = null
var player_ref: Node3D = null
var engagement_tier := 1
var health := MAX_HEALTH
var shots_fired := 0
var shots_hit := 0
var shots_missed := 0
var baton_swings := 0
var baton_hits := 0
var damage_dealt := 0.0
var down_count := 0
var loot_dropped := 0
var _loot_this_down := false

## Test seam: -1 uses the distance/speed accuracy model, 0 forces a miss,
## 1 forces a hit. Production input never touches it.
var debug_accuracy_override := -1.0
var accuracy_bias := 0.0

var _search_timer := 0.0
var _search_elapsed := 0.0
var _search_yaw := 0.0
var _patrol_pause := 0.0
var _yield_time := 0.0
var _yield_dir := Vector3.ZERO
var _stagger_timer := 0.0
var _down_timer := 0.0
var _shoot_timer := 0.0
var _aim_timer := 0.0
var _baton_timer := 0.0
var _lost_sight := 0.0
var _last_seen := Vector3.ZERO
var _chase_path: Array[int] = []
var _chase_index := 0
var _chase_repath := 0.0
var _flash := 0.0
var _muzzle_time := 0.0
var _rng := RandomNumberGenerator.new()
var _visual: Node3D = null
var _uniform: StandardMaterial3D = null
var _skin_tone := Color("#B78B6D")
var _status_label: Label3D = null
var _health_root: Node3D = null
var _health_fill: Sprite3D = null
var _pistol: Node3D = null
var _baton: Node3D = null
var _muzzle: Node3D = null
var _muzzle_flash: MeshInstance3D = null
var _muzzle_light: OmniLight3D = null
var _head: Node3D = null
var _leg_l: Node3D = null
var _leg_r: Node3D = null
var _knee_l: Node3D = null
var _knee_r: Node3D = null
var _arm_l: Node3D = null
var _arm_r: Node3D = null
var _walk_phase := 0.0
var _ground_lift := 0.0
var _fall := FallReaction.new()
var _walk_amount := 0.0
var _anim_clock := 0.0
var _anim_state := CharacterAnimState.new()
var _strafe_clock := 0.0
var _walker: Node3D = null
## Visual height multiplier only; collision and aim stay on the shared rig.
var _height_scale := 1.0
var _walker_skeleton: Skeleton3D = null
var _walker_anim: AnimationPlayer = null
var _walker_clip := ""
var _walker_bone_indices := {}
var _walker_fingers: Dictionary = {}
var _walker_materials: Array[StandardMaterial3D] = []
var _pistol_anchor: BoneAttachment3D = null
var _pistol_prop: Node3D = null
var _baton_prop: Node3D = null
var _muzzle_prop: Node3D = null
var _muzzle_flash_prop: MeshInstance3D = null
var _muzzle_light_prop: OmniLight3D = null
var _aim_weight := 0.0


func setup(
	graph_ref: SidewalkGraph,
	start_node: int,
	nodes: Array[int],
	district: int,
	seed_value: int,
	target_ref: Node3D = null
) -> void:
	graph = graph_ref
	current_node = start_node
	home_node = start_node
	patrol_nodes = nodes
	home_district = district
	target_node = target_ref
	player_ref = target_ref
	_rng.seed = seed_value
	accuracy_bias = _rng.randf_range(-0.06, 0.06)
	livery = _livery_from_seed(seed_value)
	_height_scale = _rng.randf_range(0.97, 1.04)
	_skin_tone = SKIN_TONES[_rng.randi_range(0, SKIN_TONES.size() - 1)]
	if graph != null:
		position = graph.point(start_node)


## Picks the uniform before the visual is built. The director overrides this
## with a fixed patrol/traffic/sergeant mix so all three read in one scene.
func set_livery(value: int) -> void:
	livery = clampi(value, 0, LIVERY_NAMES.size() - 1)


func livery_name() -> String:
	return LIVERY_NAMES[clampi(livery, 0, LIVERY_NAMES.size() - 1)]


func _livery_from_seed(seed_value: int) -> int:
	var roll := absi(seed_value) % 10
	if roll >= 9:
		return Livery.SERGEANT
	if roll >= 7:
		return Livery.TRAFFIC
	return Livery.PATROL


func _ready() -> void:
	add_to_group("police")
	add_to_group("melee_targets")
	collision_layer = BODY_LAYER
	collision_mask = SOLID_MASK
	floor_snap_length = 0.4
	_build_collision()
	_build_visual()
	_update_health_bar()
	_choose_patrol_path()


func _process(delta: float) -> void:
	# The imported clips are evaluated after physics, so the aim and ground
	# pose overrides have to land in idle process to stick on top of the clip.
	_animate_visual(delta)


func _physics_process(delta: float) -> void:
	_tick_timers(delta)
	if state == State.DOWN:
		_tick_down(delta)
		return
	if state == State.STAGGER:
		_tick_stagger(delta)
		return
	if state == State.GRABBED:
		velocity = Vector3.ZERO
		return
	if state == State.CHASE:
		_tick_chase(delta)
		return
	if _yield_time > 0.0:
		_tick_yield(delta)
		return
	if (state == State.PATROL or state == State.INVESTIGATE
			or state == State.RETURN) and _start_yield():
		_tick_yield(delta)
		return
	if state == State.SEARCH:
		_tick_search(delta)
		return
	if state == State.PATROL and _patrol_pause > 0.0:
		velocity = Vector3.ZERO
		_patrol_pause = maxf(0.0, _patrol_pause - delta)
		if _patrol_pause <= 0.0:
			_choose_patrol_path()
		return
	if graph == null:
		return

	if path.is_empty() or path_index >= path.size():
		if state == State.INVESTIGATE:
			_begin_search()
			return
		if state == State.RETURN:
			_arrive_home()
			return
		_choose_patrol_path()
		if path.is_empty():
			return

	var target := graph.point(path[path_index])
	var to_target := target - global_position
	to_target.y = 0.0
	if to_target.length() <= ARRIVE_RADIUS:
		_arrive_at_node()
		return

	var direction := to_target.normalized()
	var speed := PATROL_SPEED
	if state != State.PATROL:
		speed = RESPONSE_SPEED
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	velocity.y = 0.0
	move_and_slide()
	global_position.y = move_toward(
		global_position.y,
		graph.sidewalk_height(global_position),
		10.0 * delta
	)
	rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), 8.0 * delta)


func investigate(world_position: Vector3) -> void:
	if graph == null or state == State.DOWN or state == State.GRABBED:
		return
	var target := graph.nearest_node(world_position)
	if target < 0:
		return
	current_node = graph.nearest_node(global_position)
	investigations += 1
	if target == current_node:
		_begin_search()
		return
	state = State.INVESTIGATE
	_clear_engagement()
	_patrol_pause = 0.0
	path = graph.find_path(current_node, target)
	if path.size() < 2:
		var fallback: Array[int] = [current_node, target]
		path = fallback
	path_index = 1
	velocity = Vector3.ZERO


## Starts or refreshes a foot pursuit. `tier` decides whether the officer uses
## a baton (alert) or a pistol (wanted and lockdown).
func pursue(target_ref: Node3D, tier: int) -> void:
	# A grabbed officer is held by the player; the director must not re-task it
	# into a chase or it would stand up already drawing a weapon.
	if graph == null or target_ref == null or state == State.DOWN or state == State.GRABBED:
		return
	engagement_tier = maxi(1, tier)
	target_node = target_ref
	if state == State.CHASE:
		_show_weapons()
		return
	state = State.CHASE
	path.clear()
	path_index = 0
	_chase_path.clear()
	_chase_index = 0
	_chase_repath = 0.0
	_lost_sight = 0.0
	# Stagger the first shot so a squad does not fire in lockstep.
	_aim_timer = _rng.randf_range(0.0, AIM_TIME * 0.5)
	_last_seen = target_ref.global_position
	_patrol_pause = 0.0
	velocity = Vector3.ZERO
	_show_label("POLICE", Color("#E5484D"))
	_show_weapons()
	engaged.emit()


## Drops an investigation or pursuit and walks back to the home corner.
func recall() -> void:
	if graph == null or state == State.DOWN or state == State.GRABBED:
		return
	_clear_engagement()
	path.clear()
	path_index = 0
	state = State.RETURN
	_patrol_pause = 0.0
	current_node = graph.nearest_node(global_position)
	if current_node == home_node:
		_arrive_home()
		return
	path = graph.find_path(current_node, home_node)
	if path.size() < 2:
		var fallback: Array[int] = [current_node, home_node]
		path = fallback
	path_index = 1
	velocity = Vector3.ZERO


func is_investigating() -> bool:
	return state == State.INVESTIGATE or state == State.SEARCH


func is_engaged() -> bool:
	return state == State.CHASE or state == State.STAGGER


func is_down() -> bool:
	return state == State.DOWN


## Firearm target contract. Two body shots or one headshot put an officer down.
func take_firearm_hit(damage: float, impulse: Vector3, _hit_point: Vector3) -> bool:
	if state == State.DOWN:
		return false
	health = maxf(0.0, health - damage)
	_flash = 1.0
	velocity = Vector3(impulse.x, 0.0, impulse.z) * 0.35
	_update_health_bar()
	_aim_timer = 0.0
	if health <= 0.0:
		_down(impulse)
		return true
	_react_to_attacker()
	_stagger_timer = 0.25
	state = State.STAGGER
	return true


## Melee target contract. Baton officers can also be punched and grabbed.
func take_melee_hit(damage: float, impulse: Vector3, _hit_point: Vector3) -> bool:
	if state == State.DOWN or state == State.GRABBED:
		return false
	health = maxf(0.0, health - damage)
	_flash = 1.0
	velocity = Vector3(impulse.x, 0.0, impulse.z) * 0.35
	_update_health_bar()
	_aim_timer = 0.0
	if health <= 0.0:
		_down(impulse)
		return true
	_react_to_attacker()
	_stagger_timer = 0.35
	state = State.STAGGER
	return true


## Vehicle target contract. A cruiser or a stolen car can knock an officer
## down the same way it knocks down a civilian; the body is heavy enough that
## a bumper hit hurts more than a baton.
func take_vehicle_hit(damage: float, impulse: Vector3, _hit_point: Vector3) -> bool:
	if state == State.DOWN or state == State.GRABBED:
		return false
	health = maxf(0.0, health - damage)
	_flash = 1.0
	velocity = Vector3(impulse.x, 0.0, impulse.z)
	_update_health_bar()
	_aim_timer = 0.0
	if health <= 0.0:
		_down(impulse)
		return true
	_react_to_attacker()
	_stagger_timer = 1.1
	state = State.STAGGER
	return true


func is_grabbable() -> bool:
	return state != State.GRABBED and state != State.DOWN and health > 0.0


func begin_grab(_holder: Node3D) -> void:
	state = State.GRABBED
	velocity = Vector3.ZERO
	collision_mask = 0
	path.clear()
	_chase_path.clear()
	_fall.reset()
	_status_label.visible = false
	if _pistol != null:
		_pistol.visible = false
	if _baton != null:
		_baton.visible = false
	if _visual != null:
		_visual.quaternion = Quaternion.IDENTITY
		_visual.position.y = 0.0


func release_from_grab(release_velocity: Vector3) -> void:
	if state == State.DOWN:
		return
	collision_mask = SOLID_MASK
	velocity = release_velocity
	_stagger_timer = 0.9 if release_velocity.length() > 0.5 else 0.4
	state = State.STAGGER
	if target_node != null and is_instance_valid(target_node):
		_show_weapons()


func firearm_head_height() -> float:
	return 1.45


func melee_health() -> float:
	return health


func melee_max_health() -> float:
	return MAX_HEALTH


func melee_display_name() -> String:
	return "Police Officer"


func melee_target_radius() -> float:
	return 0.38


func revive() -> void:
	if state != State.DOWN:
		return
	state = State.PATROL
	health = MAX_HEALTH
	down_count = 0
	_loot_this_down = false
	global_position = graph.point(home_node) if graph != null else global_position
	current_node = home_node
	collision_layer = BODY_LAYER
	collision_mask = SOLID_MASK
	_visual.rotation = Vector3.ZERO
	_visual.position.y = 0.0
	_ground_lift = 0.0
	_fall.reset()
	_visual.quaternion = Quaternion.IDENTITY
	velocity = Vector3.ZERO
	_clear_engagement()
	_update_health_bar()
	_patrol_pause = _rng.randf_range(0.6, 1.4)
	_choose_patrol_path()


func _tick_timers(delta: float) -> void:
	_shoot_timer = maxf(0.0, _shoot_timer - delta)
	_baton_timer = maxf(0.0, _baton_timer - delta)
	_muzzle_time = maxf(0.0, _muzzle_time - delta)
	_tick_flash(delta)
	if _muzzle_flash != null:
		_muzzle_flash.visible = _muzzle_time > 0.0
	if _muzzle_light != null:
		_muzzle_light.visible = _muzzle_time > 0.0
	if _muzzle_flash_prop != null:
		_muzzle_flash_prop.visible = _muzzle_time > 0.0
	if _muzzle_light_prop != null:
		_muzzle_light_prop.visible = _muzzle_time > 0.0


func _tick_flash(delta: float) -> void:
	if _flash <= 0.0:
		return
	_flash = maxf(0.0, _flash - delta / HIT_FLASH_TIME)
	if _uniform != null:
		_uniform.emission_enabled = true
		_uniform.emission = Color(1.0, 0.55, 0.4)
		_uniform.emission_energy_multiplier = _flash * 2.0
	for material in _walker_materials:
		material.emission_enabled = true
		material.emission = Color(1.0, 0.55, 0.4)
		material.emission_energy_multiplier = _flash * 1.4


func _tick_stagger(delta: float) -> void:
	_stagger_timer = maxf(0.0, _stagger_timer - delta)
	velocity = velocity.move_toward(Vector3.ZERO, 12.0 * delta)
	velocity.y = 0.0
	move_and_slide()
	if _stagger_timer > 0.0:
		return
	if target_node != null and is_instance_valid(target_node):
		state = State.CHASE
		_show_weapons()
	else:
		recall()


func _tick_chase(delta: float) -> void:
	if target_node == null or not is_instance_valid(target_node):
		recall()
		return
	var to_target := target_node.global_position - global_position
	to_target.y = 0.0
	var distance := to_target.length()
	if distance > CHASE_GIVE_UP or target_node.get("dead") == true:
		recall()
		return

	var visible := _has_line_of_sight(target_node)
	if visible:
		_last_seen = target_node.global_position
		_lost_sight = 0.0
	else:
		_lost_sight += delta

	if _lost_sight > LOST_SIGHT_SECONDS:
		investigate(_last_seen)
		return

	var can_shoot := visible and engagement_tier >= 2 and distance <= SHOOT_RANGE
	if can_shoot:
		# A short wind-up gives the player a beat to break line of sight; the
		# aim decays when the target is lost instead of snapping back instantly.
		_aim_timer = minf(_aim_timer + delta, AIM_TIME)
		if _aim_timer >= AIM_TIME:
			_try_shoot(target_node, distance)
	else:
		_aim_timer = maxf(0.0, _aim_timer - delta * 2.0)
	if visible and distance <= BATON_RANGE:
		_try_baton(target_node, to_target)

	var direction := Vector3.ZERO
	var speed := CHASE_SPEED
	if distance > CHASE_DIRECT_RANGE:
		_chase_repath = maxf(0.0, _chase_repath - delta)
		if _chase_repath <= 0.0:
			_rebuild_chase_path()
			_chase_repath = CHASE_REPATH
		direction = _next_chase_direction()
		if direction == Vector3.ZERO:
			direction = to_target.normalized()
	else:
		direction = to_target.normalized()

	# Keep a gunfight moving: while holding a pistol at range, sidestep in a
	# slow weave instead of becoming a stationary target in the open.
	if can_shoot and distance > BATON_RANGE and direction != Vector3.ZERO:
		_strafe_clock += delta
		var lateral := to_target.normalized().cross(Vector3.UP)
		if lateral.length_squared() > 0.0001:
			direction = (
				direction + lateral.normalized() * sin(_strafe_clock * 1.7) * 0.30
			).normalized()

	if can_shoot:
		speed *= 0.55
	if direction != Vector3.ZERO:
		velocity.x = direction.x * speed
		velocity.z = direction.z * speed
		velocity.y = 0.0
		move_and_slide()
		if graph != null:
			global_position.y = move_toward(
				global_position.y,
				graph.sidewalk_height(global_position),
				10.0 * delta
			)
	else:
		velocity = Vector3.ZERO

	# Face the muzzle at the target while shooting, even when the chase path
	# bends around a corner.
	var face := to_target.normalized() if can_shoot else direction
	if face != Vector3.ZERO:
		rotation.y = lerp_angle(rotation.y, atan2(-face.x, -face.z), 12.0 * delta)


func _rebuild_chase_path() -> void:
	if graph == null or target_node == null:
		_chase_path.clear()
		return
	var from_node := graph.nearest_node(global_position)
	var to_node := graph.nearest_node(target_node.global_position)
	_chase_path = graph.find_path(from_node, to_node)
	_chase_index = 1 if _chase_path.size() > 1 else 0


func _next_chase_direction() -> Vector3:
	while _chase_index < _chase_path.size():
		var target := graph.point(_chase_path[_chase_index])
		var to_target := target - global_position
		to_target.y = 0.0
		if to_target.length() <= ARRIVE_RADIUS:
			_chase_index += 1
			continue
		return to_target.normalized()
	return Vector3.ZERO


## Chance to land a shot. Distance raises the difficulty, a moving target is
## harder to track, and each officer carries a small skill bias from setup.
func _hit_chance(target: Node3D, distance: float) -> float:
	if debug_accuracy_override >= 0.0:
		return clampf(debug_accuracy_override, 0.0, 1.0)
	var chance := BASE_ACCURACY + accuracy_bias
	if distance <= CLOSE_RANGE:
		chance += CLOSE_ACCURACY_BONUS
	else:
		var falloff := clampf(
			(distance - CLOSE_RANGE) / (LONG_RANGE - CLOSE_RANGE), 0.0, 1.0
		)
		chance -= LONG_ACCURACY_PENALTY * falloff
	var speed := 0.0
	if target is CharacterBody3D:
		speed = (target as CharacterBody3D).velocity.length()
	else:
		var target_velocity: Variant = target.get("velocity")
		if target_velocity != null and typeof(target_velocity) == TYPE_VECTOR3:
			speed = (target_velocity as Vector3).length()
	if speed > 4.0:
		chance -= MOVING_ACCURACY_PENALTY * clampf((speed - 4.0) / 6.0, 0.0, 1.0)
	return clampf(chance, MIN_ACCURACY, MAX_ACCURACY)


## A visible near-miss: offset the aim point sideways and slightly high or low
## so the tracer reads as a real round passing the target.
func _miss_point(from: Vector3, point: Vector3) -> Vector3:
	var direction := (point - from).normalized()
	var right := direction.cross(Vector3.UP)
	if right.length_squared() < 0.0001:
		right = Vector3.RIGHT
	else:
		right = right.normalized()
	var side := _rng.randf_range(0.35, 0.85)
	if _rng.randf() < 0.5:
		side = -side
	var lift := _rng.randf_range(-0.15, 0.35)
	return point + right * side + Vector3.UP * lift


func _try_shoot(target: Node3D, distance: float) -> void:
	if _shoot_timer > 0.0 or distance > SHOOT_RANGE:
		return
	_shoot_timer = SHOOT_COOLDOWN
	shots_fired += 1
	_show_muzzle()
	Sfx.play("pistol_shot", -8.0, 0.88)
	shot_fired.emit()

	var from := _muzzle.global_position if _muzzle != null else global_position + Vector3.UP * 1.2
	var point := target.global_position + Vector3.UP * 1.1
	point += Vector3(
		_rng.randf_range(-0.035, 0.035),
		_rng.randf_range(-0.02, 0.02),
		_rng.randf_range(-0.035, 0.035)
	)
	var will_hit := _rng.randf() < _hit_chance(target, distance)
	if not will_hit:
		point = _miss_point(from, point)

	# The muzzle ray is authoritative: cover blocks the round even when the
	# officer's line-of-sight check to the target's chest is clear.
	var query := PhysicsRayQueryParameters3D.create(from, point, LOS_MASK)
	query.collide_with_areas = false
	var blocked := get_world_3d().direct_space_state.intersect_ray(query)
	if not blocked.is_empty():
		_spawn_tracer(from, blocked["position"])
		shots_missed += 1
		return

	_spawn_tracer(from, point)
	if not will_hit or not target.has_method("take_firearm_hit"):
		shots_missed += 1
		return
	var direction := (point - from).normalized()
	var applied := float(
		target.call("take_firearm_hit", POLICE_DAMAGE, direction * POLICE_KNOCKBACK, point)
	)
	if applied > 0.0:
		shots_hit += 1
		damage_dealt += applied
	else:
		shots_missed += 1


func _try_baton(target: Node3D, direction: Vector3) -> void:
	if _baton_timer > 0.0:
		return
	_baton_timer = BATON_COOLDOWN
	baton_swings += 1
	Sfx.play("melee_swing", -6.0, 0.9)
	if not target.has_method("take_melee_hit"):
		return
	var point := target.global_position + Vector3.UP * 1.1
	var before := float(target.get("health")) if target.get("health") != null else 0.0
	target.call(
		"take_melee_hit",
		BATON_DAMAGE,
		direction.normalized() * BATON_KNOCKBACK,
		point
	)
	var after := float(target.get("health")) if target.get("health") != null else 0.0
	if after < before:
		baton_hits += 1
		damage_dealt += before - after
		Sfx.play("melee_hit", -5.0, 0.92)


func _react_to_attacker() -> void:
	var attacker := target_node
	if attacker == null or not is_instance_valid(attacker):
		attacker = player_ref
	if attacker != null and is_instance_valid(attacker):
		engagement_tier = maxi(engagement_tier, 2)
		pursue(attacker, engagement_tier)
	else:
		state = State.STAGGER
		_show_label("POLICE", Color("#E5484D"))


func _down(impulse := Vector3.ZERO) -> void:
	state = State.DOWN
	down_count += 1
	health = 0.0
	_aim_timer = 0.0
	_down_timer = DOWN_SECONDS
	velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	var local := global_basis.inverse() * impulse
	local.y = 0.0
	_fall.begin(local)
	_visual.position.y = 0.0
	_ground_lift = 0.0
	_status_label.visible = false
	_health_root.visible = false
	if _pistol != null:
		_pistol.visible = false
	if _baton != null:
		_baton.visible = false
	_sync_walker_weapons()
	_drop_loot()
	downed.emit()


func _drop_loot() -> void:
	if _loot_this_down:
		return
	var parent := get_parent()
	if parent == null:
		return
	_loot_this_down = true
	var kind := LootPickup.Kind.PISTOL if _rng.randf() < 0.35 else LootPickup.Kind.AMMO
	var pickup := LootPickupScript.new() as LootPickup
	pickup.name = "PoliceLoot"
	pickup.setup(kind, _rng.randi())
	parent.add_child(pickup)
	pickup.global_position = global_position + Vector3.UP * 0.05
	loot_dropped += 1


func _tick_down(delta: float) -> void:
	_down_timer = maxf(0.0, _down_timer - delta)
	if _down_timer <= FallReaction.RISE_SECONDS:
		_fall.recover()
	if _down_timer <= 0.0:
		var node := _revive_node()
		if node < 0:
			# The player is standing over the body. Stay down a little longer
			# instead of standing up in their face.
			_down_timer = 4.0
			return
		revive()
		if node != home_node and graph != null:
			current_node = node
			global_position = graph.point(node)
			_choose_patrol_path()


func _revive_node() -> int:
	if graph == null or player_ref == null or not is_instance_valid(player_ref):
		return home_node
	var player_position := player_ref.global_position
	if graph.point(home_node).distance_to(player_position) >= REVIVE_MIN_DISTANCE:
		return home_node
	var best := -1
	var best_distance := REVIVE_MIN_DISTANCE
	for node in patrol_nodes:
		var distance := graph.point(node).distance_to(player_position)
		if distance > best_distance:
			best_distance = distance
			best = node
	return best


func _has_line_of_sight(target: Node3D) -> bool:
	if target == null or not is_instance_valid(target) or not is_inside_tree():
		return false
	var from := global_position + Vector3.UP * 1.35
	var to := target.global_position + Vector3.UP * 1.1
	var query := PhysicsRayQueryParameters3D.create(from, to, LOS_MASK)
	query.collide_with_areas = false
	var result := get_world_3d().direct_space_state.intersect_ray(query)
	return result.is_empty()


## Steps out of the lane when a pursuing cruiser is closing on the officer's
## position. Only foot states that can safely break off call this; a chase,
## search, stagger, or down stays put.
func _start_yield() -> bool:
	if not is_inside_tree():
		return false
	for node in get_tree().get_nodes_in_group("police_cruisers"):
		var cruiser := node as PoliceCruiser
		if cruiser == null or not is_instance_valid(cruiser):
			continue
		if not cruiser.pursuing or cruiser.roadblock_mode or cruiser.holding:
			continue
		if cruiser.speed < 1.0:
			continue
		var to_officer := global_position - cruiser.global_position
		to_officer.y = 0.0
		var distance := to_officer.length()
		if distance > YIELD_RANGE or distance < 0.05:
			continue
		var forward := -cruiser.global_transform.basis.z
		forward.y = 0.0
		if forward.length_squared() < 0.01:
			continue
		forward = forward.normalized()
		if to_officer.dot(forward) < 0.2:
			continue
		var lateral := cruiser.global_transform.basis.x
		lateral.y = 0.0
		if lateral.length_squared() < 0.01:
			continue
		lateral = lateral.normalized()
		var side := signf(to_officer.dot(lateral))
		if absf(side) < 0.01:
			side = 1.0
		_yield_dir = lateral * side
		_yield_time = YIELD_SECONDS
		_patrol_pause = 0.0
		velocity = Vector3.ZERO
		return true
	return false


func _tick_yield(delta: float) -> void:
	_yield_time = maxf(0.0, _yield_time - delta)
	velocity.x = _yield_dir.x * RESPONSE_SPEED
	velocity.z = _yield_dir.z * RESPONSE_SPEED
	velocity.y = 0.0
	move_and_slide()
	if graph != null:
		global_position.y = move_toward(
			global_position.y,
			graph.sidewalk_height(global_position),
			10.0 * delta
		)
	rotation.y = lerp_angle(
		rotation.y,
		atan2(-_yield_dir.x, -_yield_dir.z),
		10.0 * delta
	)
	if _yield_time <= 0.0:
		velocity = Vector3.ZERO
		current_node = graph.nearest_node(global_position) if graph != null else -1


func _arrive_at_node() -> void:
	current_node = path[path_index]
	path_index += 1
	if path_index < path.size():
		return
	path.clear()
	path_index = 0
	match state:
		State.INVESTIGATE:
			_begin_search()
		State.RETURN:
			_arrive_home()
		State.PATROL:
			velocity = Vector3.ZERO
			_patrol_pause = _rng.randf_range(0.7, 1.9)


func _begin_search() -> void:
	state = State.SEARCH
	velocity = Vector3.ZERO
	_search_timer = SEARCH_SECONDS
	_search_elapsed = 0.0
	_search_yaw = rotation.y
	_show_label("SEARCHING", Color("#F5C451"))
	investigation_started.emit()


func _tick_search(delta: float) -> void:
	velocity = Vector3.ZERO
	_search_timer = maxf(0.0, _search_timer - delta)
	_search_elapsed += delta
	rotation.y = _search_yaw + sin(_search_elapsed * 1.4) * 0.8
	if _search_timer <= 0.0:
		investigation_finished.emit()
		recall()


func _arrive_home() -> void:
	state = State.PATROL
	_status_label.visible = false
	patrol_resumed.emit()
	_patrol_pause = _rng.randf_range(0.6, 1.4)


func _choose_patrol_path() -> void:
	if graph == null or patrol_nodes.is_empty():
		return
	current_node = graph.nearest_node(global_position)
	if current_node < 0:
		return
	for _attempt in 8:
		var destination := patrol_nodes[_rng.randi_range(0, patrol_nodes.size() - 1)]
		if destination == current_node:
			continue
		var found := graph.find_path(current_node, destination)
		if found.size() >= 2:
			path = found
			path_index = 1
			return
	for neighbour in graph.astar.get_point_connections(current_node):
		var fallback: Array[int] = [current_node, int(neighbour)]
		path = fallback
		path_index = 1
		return


func _clear_engagement() -> void:
	target_node = null
	engagement_tier = 1
	_chase_path.clear()
	_chase_index = 0
	_chase_repath = 0.0
	_lost_sight = 0.0
	_aim_timer = 0.0
	if _status_label != null:
		_status_label.visible = false
	if _pistol != null:
		_pistol.visible = false
	if _baton != null:
		_baton.visible = false
	_sync_walker_weapons()
	_health_root.visible = health < MAX_HEALTH


func _show_weapons() -> void:
	if _pistol != null:
		_pistol.visible = engagement_tier >= 2
	if _baton != null:
		_baton.visible = engagement_tier < 2
	_sync_walker_weapons()
	# The strip is a wounded-officer readout, not a nameplate: keep it hidden
	# at full health and refresh width/tint when weapons come out.
	_update_health_bar()


func _show_label(text: String, color: Color) -> void:
	if _status_label == null:
		return
	_status_label.text = text
	_status_label.modulate = color
	_status_label.visible = true


func _show_muzzle() -> void:
	_muzzle_time = MUZZLE_TIME
	if _muzzle_flash != null:
		_muzzle_flash.visible = true
		_muzzle_flash.rotation.z = _rng.randf_range(0.0, TAU)
	if _muzzle_light != null:
		_muzzle_light.visible = true
	if _muzzle_flash_prop != null:
		_muzzle_flash_prop.visible = true
	if _muzzle_light_prop != null:
		_muzzle_light_prop.visible = true


func _spawn_tracer(from: Vector3, to: Vector3) -> void:
	var root := get_parent()
	if root == null:
		return
	if _muzzle_prop != null and _muzzle_prop.is_inside_tree():
		from = _muzzle_prop.global_position
	var length := from.distance_to(to)
	if length < 0.05:
		return
	var tracer := MeshInstance3D.new()
	tracer.name = "PoliceTracer"
	tracer.add_to_group("gun_fx")
	var box := BoxMesh.new()
	box.size = Vector3(0.014, 0.014, length)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(1.0, 0.72, 0.55, 1.0)
	material.emission_enabled = true
	material.emission = Color(1.0, 0.55, 0.32, 1.0)
	material.emission_energy_multiplier = 4.0
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	box.material = material
	tracer.mesh = box
	root.add_child(tracer)
	tracer.global_position = (from + to) * 0.5
	var direction := (to - from).normalized()
	if absf(direction.dot(Vector3.UP)) < 0.999:
		tracer.look_at(to, Vector3.UP)
	get_tree().create_timer(0.08).timeout.connect(tracer.queue_free)


func _build_collision() -> void:
	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	collision.position.y = 0.85
	var shape := CapsuleShape3D.new()
	shape.radius = 0.3
	shape.height = 1.7
	collision.shape = shape
	add_child(collision)


func _build_visual() -> void:
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)

	# Livery palette. The silhouette stays identical so rank reads through
	# colour and trim instead of a different rig.
	var shirt_color := Color("#22344F")
	var vest_color := Color("#141E2C")
	var accent_color := Color("#6F839B")
	var high_vis := false
	var gold_rank := false
	match livery:
		Livery.TRAFFIC:
			shirt_color = Color("#1D2C3E")
			vest_color = Color("#C7D93F")
			accent_color = Color("#E6EDF3")
			high_vis = true
		Livery.SERGEANT:
			shirt_color = Color("#DCE1E8")
			vest_color = Color("#1B2C46")
			accent_color = Color("#D8B25A")
			gold_rank = true

	_uniform = StandardMaterial3D.new()
	_uniform.albedo_color = shirt_color
	_uniform.roughness = 0.82

	var trouser_material := StandardMaterial3D.new()
	trouser_material.albedo_color = Color("#111823")
	trouser_material.roughness = 0.9

	var vest_material := StandardMaterial3D.new()
	vest_material.albedo_color = vest_color
	vest_material.roughness = 0.72
	vest_material.metallic = 0.05
	if high_vis:
		vest_material.emission_enabled = true
		vest_material.emission = vest_color
		vest_material.emission_energy_multiplier = 0.16

	var skin := StandardMaterial3D.new()
	skin.albedo_color = _skin_tone
	skin.roughness = 0.78

	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color("#0B0E14")
	dark.roughness = 0.9

	var accent := StandardMaterial3D.new()
	accent.albedo_color = accent_color
	accent.roughness = 0.42
	accent.metallic = 0.35 if gold_rank else 0.18

	var reflective := StandardMaterial3D.new()
	reflective.albedo_color = Color("#E9EFF2")
	reflective.roughness = 0.26
	reflective.metallic = 0.55
	if high_vis:
		reflective.emission_enabled = true
		reflective.emission = Color("#DCE8B0")
		reflective.emission_energy_multiplier = 0.35

	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color("#F5C451")
	gold.roughness = 0.35
	gold.metallic = 0.7
	gold.emission_enabled = true
	gold.emission = Color("#F5C451")
	gold.emission_energy_multiplier = 0.4

	var glove := StandardMaterial3D.new()
	glove.albedo_color = Color("#151A21")
	glove.roughness = 0.86

	var hips := MeshInstance3D.new()
	var hips_mesh := BoxMesh.new()
	hips_mesh.size = Vector3(0.38, 0.16, 0.27)
	hips.mesh = hips_mesh
	hips.material_override = trouser_material
	hips.position.y = 0.80
	_visual.add_child(hips)

	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.285
	capsule.height = 0.72
	body.mesh = capsule
	body.material_override = _uniform
	body.position.y = 1.02
	_visual.add_child(body)

	# A tapered plate-carrier shell wraps the torso so the vest reads from
	# every angle. The front and back panels give the badge, radio, camera,
	# and label a flat mounting surface.
	var vest_shell := MeshInstance3D.new()
	vest_shell.name = "VestShell"
	var vest_mesh := CylinderMesh.new()
	vest_mesh.top_radius = 0.275
	vest_mesh.bottom_radius = 0.305
	vest_mesh.height = 0.30
	vest_mesh.radial_segments = 16
	vest_shell.mesh = vest_mesh
	vest_shell.material_override = vest_material
	vest_shell.position.y = 1.10
	_visual.add_child(vest_shell)

	_add_box(
		_visual, "VestFront", Vector3(0.30, 0.24, 0.025),
		Vector3(0.0, 1.10, -0.302), vest_material
	)
	_add_box(
		_visual, "VestBack", Vector3(0.30, 0.24, 0.025),
		Vector3(0.0, 1.10, 0.302), vest_material
	)
	_add_box(
		_visual, "VestStrapL", Vector3(0.075, 0.04, 0.34),
		Vector3(-0.13, 1.285, 0.0), vest_material
	)
	_add_box(
		_visual, "VestStrapR", Vector3(0.075, 0.04, 0.34),
		Vector3(0.13, 1.285, 0.0), vest_material
	)
	if high_vis:
		_add_box(
			_visual, "ReflectiveStripeA", Vector3(0.30, 0.032, 0.012),
			Vector3(0.0, 0.99, -0.318), reflective
		)
		_add_box(
			_visual, "ReflectiveStripeB", Vector3(0.30, 0.032, 0.012),
			Vector3(0.0, 1.18, -0.318), reflective
		)
		_add_box(
			_visual, "ReflectiveStripeC", Vector3(0.30, 0.032, 0.012),
			Vector3(0.0, 0.99, 0.318), reflective
		)
		_add_box(
			_visual, "ReflectiveStripeD", Vector3(0.30, 0.032, 0.012),
			Vector3(0.0, 1.18, 0.318), reflective
		)
		_add_box(
			_visual, "ReflectiveShoulderL", Vector3(0.10, 0.025, 0.012),
			Vector3(-0.14, 1.215, -0.318), reflective
		)
		_add_box(
			_visual, "ReflectiveShoulderR", Vector3(0.10, 0.025, 0.012),
			Vector3(0.14, 1.215, -0.318), reflective
		)

	_add_box(
		_visual, "Badge", Vector3(0.065, 0.075, 0.016),
		Vector3(-0.10, 1.16, -0.322), gold
	)
	_add_box(
		_visual, "Nameplate", Vector3(0.14, 0.028, 0.012),
		Vector3(0.06, 1.12, -0.322), reflective
	)
	_add_box(
		_visual, "EpauletteL", Vector3(0.13, 0.028, 0.10),
		Vector3(-0.265, 1.355, 0.0), accent
	)
	_add_box(
		_visual, "EpauletteR", Vector3(0.13, 0.028, 0.10),
		Vector3(0.265, 1.355, 0.0), accent
	)

	_add_box(
		_visual, "Radio", Vector3(0.07, 0.12, 0.045),
		Vector3(-0.105, 1.06, -0.322), dark
	)
	_add_cylinder(
		_visual, "RadioAntenna", 0.007, 0.09,
		Vector3(-0.105, 1.165, -0.322), dark
	)
	_add_box(
		_visual, "Bodycam", Vector3(0.058, 0.048, 0.028),
		Vector3(0.10, 1.18, -0.322), dark
	)
	_add_cylinder(
		_visual, "BodycamLens", 0.013, 0.012,
		Vector3(0.10, 1.18, -0.339), reflective,
		Vector3(PI * 0.5, 0.0, 0.0)
	)

	var belt := MeshInstance3D.new()
	var belt_mesh := BoxMesh.new()
	belt_mesh.size = Vector3(0.45, 0.075, 0.36)
	belt.mesh = belt_mesh
	belt.material_override = dark
	belt.position.y = 0.77
	_visual.add_child(belt)

	_add_box(
		_visual, "BeltBuckle", Vector3(0.065, 0.05, 0.018),
		Vector3(0.0, 0.77, -0.19), accent
	)
	_add_box(
		_visual, "MagPouchA", Vector3(0.07, 0.11, 0.05),
		Vector3(-0.14, 0.70, -0.19), dark
	)
	_add_box(
		_visual, "MagPouchB", Vector3(0.07, 0.11, 0.05),
		Vector3(-0.055, 0.70, -0.19), dark
	)
	_add_box(
		_visual, "CuffPouch", Vector3(0.09, 0.075, 0.055),
		Vector3(-0.185, 0.70, 0.16), dark
	)
	_add_box(
		_visual, "Holster", Vector3(0.085, 0.19, 0.075),
		Vector3(0.205, 0.665, -0.06), dark,
		Vector3(0.0, 0.0, -0.06)
	)
	_add_box(
		_visual, "HolsterGrip", Vector3(0.032, 0.075, 0.045),
		Vector3(0.215, 0.775, -0.06), accent,
		Vector3(0.0, 0.0, -0.35)
	)
	_add_cylinder(
		_visual, "BatonHolster", 0.018, 0.34,
		Vector3(-0.215, 0.64, 0.09), dark,
		Vector3(0.0, 0.0, 0.16)
	)

	_add_cylinder(
		_visual, "Collar", 0.115, 0.055,
		Vector3(0.0, 1.375, 0.0), _uniform
	)
	_add_cylinder(
		_visual, "Neck", 0.075, 0.11,
		Vector3(0.0, 1.39, 0.0), skin
	)

	# Readable chest and back markings. The label sits just proud of the plate
	# so it never z-fights, and switches to dark text on the hi-vis vest.
	var label_color := Color("#1A2230") if high_vis else Color("#E9EEF3")
	var back_label := Label3D.new()
	back_label.name = "BackLabel"
	back_label.text = "POLICE"
	back_label.font_size = 30
	back_label.pixel_size = 0.0028
	back_label.modulate = label_color
	back_label.position = Vector3(0.0, 1.10, 0.322)
	_visual.add_child(back_label)
	var front_label := Label3D.new()
	front_label.name = "FrontLabel"
	front_label.text = "POLICE"
	front_label.font_size = 18
	front_label.pixel_size = 0.0022
	front_label.modulate = label_color
	front_label.position = Vector3(0.0, 1.235, -0.322)
	front_label.rotation.y = PI
	_visual.add_child(front_label)

	_head = Node3D.new()
	_head.name = "HeadPivot"
	_head.position.y = 1.44
	_visual.add_child(_head)

	var head := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.19
	sphere.height = 0.38
	head.mesh = sphere
	head.material_override = skin
	_head.add_child(head)

	_add_sphere(
		_head, "EarL", 0.03, Vector3(-0.178, -0.005, 0.0), skin,
		Vector3(0.5, 0.85, 0.65)
	)
	_add_sphere(
		_head, "EarR", 0.03, Vector3(0.178, -0.005, 0.0), skin,
		Vector3(0.5, 0.85, 0.65)
	)
	_add_sphere(
		_head, "Nose", 0.036, Vector3(0.0, -0.018, -0.19), skin,
		Vector3(0.8, 1.0, 1.15)
	)
	_add_sphere(
		_head, "EyeL", 0.017, Vector3(-0.065, 0.038, -0.172), dark,
		Vector3(1.0, 0.75, 0.55)
	)
	_add_sphere(
		_head, "EyeR", 0.017, Vector3(0.065, 0.038, -0.172), dark,
		Vector3(1.0, 0.75, 0.55)
	)
	_add_box(
		_head, "BrowL", Vector3(0.055, 0.012, 0.012),
		Vector3(-0.065, 0.062, -0.176), dark
	)
	_add_box(
		_head, "BrowR", Vector3(0.055, 0.012, 0.012),
		Vector3(0.065, 0.062, -0.176), dark
	)
	_add_box(
		_head, "Mouth", Vector3(0.075, 0.012, 0.01),
		Vector3(0.0, -0.085, -0.183), dark
	)

	var cap_material := StandardMaterial3D.new()
	cap_material.albedo_color = Color("#101A2B")
	cap_material.roughness = 0.7

	var cap := MeshInstance3D.new()
	var cap_mesh := CylinderMesh.new()
	cap_mesh.top_radius = 0.225
	cap_mesh.bottom_radius = 0.225
	cap_mesh.height = 0.11
	cap.mesh = cap_mesh
	cap.material_override = cap_material
	cap.position.y = 0.15
	_head.add_child(cap)

	_add_sphere(
		_head, "CapCrown", 0.21, Vector3(0.0, 0.205, 0.0), cap_material,
		Vector3(1.0, 0.45, 1.0)
	)
	_add_cylinder(
		_head, "CapBand", 0.228, 0.038,
		Vector3(0.0, 0.113, 0.0), gold if gold_rank else accent
	)
	_add_box(
		_head, "CapBadge", Vector3(0.052, 0.062, 0.014),
		Vector3(0.0, 0.158, -0.222), gold
	)

	var brim := MeshInstance3D.new()
	var brim_mesh := CylinderMesh.new()
	brim_mesh.top_radius = 0.26
	brim_mesh.bottom_radius = 0.26
	brim_mesh.height = 0.024
	brim.mesh = brim_mesh
	brim.material_override = cap_material
	brim.position = Vector3(0.0, 0.105, -0.045)
	brim.scale.z = 1.25
	_head.add_child(brim)

	_arm_l = _build_arm(-1.0, accent, reflective, glove, high_vis)
	_arm_r = _build_arm(1.0, accent, reflective, glove, high_vis)
	_leg_l = _build_leg(
		-1.0, trouser_material, accent, reflective, dark, high_vis
	)
	_leg_r = _build_leg(
		1.0, trouser_material, accent, reflective, dark, high_vis
	)

	_build_weapons()
	_build_health_bar()
	_build_walker_body()

	_status_label = Label3D.new()
	_status_label.text = "SEARCHING"
	_status_label.font_size = 24
	_status_label.pixel_size = 0.005
	_status_label.outline_size = 7
	_status_label.modulate = Color("#F5C451")
	_status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	# The imported walker is 1.6 m tall; keep the status label just above the
	# cap instead of at the old procedural rig's 2.35 m mast.
	# Keep the duty label clear of the health strip. Both ride above the walker
	# head; the strip hugs the helmet, so the label clears it at 2.24.
	_status_label.position.y = 2.24
	_status_label.visible = false
	add_child(_status_label)


## Builds the visible duty body on the shared crowd walker. The old
## articulated rig stays in the tree as a hidden proxy because the acceptance
## suite pins its node paths, livery materials, and target seams.
func _build_walker_body() -> void:
	if _visual == null:
		return
	for proxy_mesh in _visual.find_children("*", "MeshInstance3D", true, false):
		(proxy_mesh as MeshInstance3D).visible = false
	# FrontLabel/BackLabel are Label3Ds, so the mesh sweep above misses them.
	for proxy_label_name in ["FrontLabel", "BackLabel"]:
		var proxy_label := _visual.find_child(proxy_label_name, true, false) as Label3D
		if proxy_label != null:
			proxy_label.visible = false
	_walker = WALKER_BODY.instantiate() as Node3D
	if _walker == null:
		return
	_walker.name = "OfficerBody"
	_walker.rotation.y = PI
	_walker.scale = Vector3.ONE * _height_scale
	_visual.add_child(_walker)
	var uniform_texture := _walker_texture()
	var body_meshes := {}
	for node in _walker.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		# The imported body is the only part that needs a shadow; the duty kit
		# and weapons are small enough that their shadow pass is invisible.
		body_meshes[mesh_instance] = true
		mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for surface in mesh_instance.mesh.get_surface_count():
			var source := mesh_instance.get_active_material(surface)
			var material: StandardMaterial3D
			if source is StandardMaterial3D:
				material = source.duplicate() as StandardMaterial3D
			else:
				material = StandardMaterial3D.new()
			material.albedo_color = Color.WHITE
			material.albedo_texture = uniform_texture
			mesh_instance.set_surface_override_material(surface, material)
			_walker_materials.append(material)
	_walker_skeleton = _walker.find_child("Skeleton3D", true, false) as Skeleton3D
	_walker_anim = _walker.find_child("AnimationPlayer", true, false) as AnimationPlayer
	WalkerClips.configure(_walker_anim)
	if _walker_anim != null:
		# Physics ticks the clips before idle process, leaving the aim and
		# ground overrides last on the bone stack every rendered frame.
		_walker_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
		_walker_clip = "idle"
		_walker_anim.play(_walker_clip, 0.0)
		_walker_anim.seek(_rng.randf_range(0.0, 4.8), true)
		_walker_anim.speed_scale = 1.0
	if _walker_skeleton != null:
		for bone_name in [
			"hips", "chest", "spine1", "head",
			"upperarm_L", "upperarm_R", "forearm_L", "forearm_R",
			"hand_L", "hand_R",
		]:
			var index := _walker_skeleton.find_bone(bone_name)
			if index >= 0:
				_walker_bone_indices[bone_name] = index
		_cache_walker_fingers()
	_build_walker_kit()
	_sync_walker_weapons()
	for node in _walker.find_children("*", "MeshInstance3D", true, false):
		var kit_mesh := node as MeshInstance3D
		if not body_meshes.has(kit_mesh):
			kit_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _walker_texture() -> Texture2D:
	match livery:
		Livery.TRAFFIC:
			return WALKER_TRAFFIC_TEX
		Livery.SERGEANT:
			return WALKER_SERGEANT_TEX
	return WALKER_PATROL_TEX


func _walker_material(
	color: Color,
	roughness: float = 0.8,
	metallic: float = 0.0,
	emission: Color = Color.BLACK
) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	if emission != Color.BLACK:
		material.emission_enabled = true
		material.emission = emission
		material.emission_energy_multiplier = 0.18
	return material


func _walker_anchor(bone_name: String, anchor_name: String) -> BoneAttachment3D:
	if _walker_skeleton == null:
		return null
	var anchor := BoneAttachment3D.new()
	anchor.name = anchor_name
	anchor.bone_name = bone_name
	_walker_skeleton.add_child(anchor)
	return anchor


func _build_walker_kit() -> void:
	var vest_color := Color("#141E2C")
	var cap_color := Color("#101A2B")
	var accent_color := Color("#6F839B")
	var high_vis := false
	var gold_rank := false
	match livery:
		Livery.TRAFFIC:
			vest_color = Color("#C7D93F")
			accent_color = Color("#E6EDF3")
			high_vis = true
		Livery.SERGEANT:
			vest_color = Color("#1B2C46")
			cap_color = Color("#DCE1E8")
			accent_color = Color("#D8B25A")
			gold_rank = true
	var vest_material := _walker_material(vest_color, 0.86, 0.0)
	if high_vis:
		vest_material.emission_enabled = true
		vest_material.emission = vest_color
		vest_material.emission_energy_multiplier = 0.16
	var dark := _walker_material(Color("#0B0E14"), 0.9)
	var accent := _walker_material(accent_color, 0.42, 0.35 if gold_rank else 0.18)
	var gold := _walker_material(Color("#F5C451"), 0.35, 0.7, Color("#F5C451"))
	var reflective := _walker_material(Color("#E9EFF2"), 0.26, 0.55)
	if high_vis:
		reflective.emission_enabled = true
		reflective.emission = Color("#DCE8B0")
		reflective.emission_energy_multiplier = 0.35
	var cap_material := _walker_material(cap_color, 0.7)
	var label_color := Color("#1A2230") if high_vis else Color("#E9EEF3")

	var chest := _walker_anchor("chest", "ChestKit")
	if chest != null:
		# A plate carrier reads as gear because the front is a flat oval plate
		# that sits proud of the chest, not a billboard hovering in mid-air.
		var plate := MeshInstance3D.new()
		plate.name = "DutyVestPlate"
		var plate_mesh := BoxMesh.new()
		plate_mesh.size = Vector3(0.36, 0.34, 0.18)
		plate.mesh = plate_mesh
		plate.material_override = vest_material
		plate.position = Vector3(0.0, -0.075, 0.10)
		chest.add_child(plate)
		var back_plate := MeshInstance3D.new()
		back_plate.name = "DutyVestBackPlate"
		var back_mesh := BoxMesh.new()
		back_mesh.size = Vector3(0.34, 0.32, 0.10)
		back_plate.mesh = back_mesh
		back_plate.material_override = vest_material
		back_plate.position = Vector3(0.0, -0.075, -0.055)
		chest.add_child(back_plate)
		_add_box(
			chest, "DutyVestFront", Vector3(0.33, 0.28, 0.035),
			Vector3(0.0, -0.075, 0.206), vest_material
		)
		_add_box(
			chest, "DutyVestBack", Vector3(0.32, 0.30, 0.03),
			Vector3(0.0, -0.075, -0.126), vest_material
		)
		_add_box(
			chest, "DutyShoulderStrapL", Vector3(0.068, 0.045, 0.32),
			Vector3(-0.105, 0.155, 0.02), vest_material,
			Vector3(0.10, 0.0, 0.0)
		)
		_add_box(
			chest, "DutyShoulderStrapR", Vector3(0.068, 0.045, 0.32),
			Vector3(0.105, 0.155, 0.02), vest_material,
			Vector3(0.10, 0.0, 0.0)
		)
		_add_box(
			chest, "DutySideStrapL", Vector3(0.05, 0.06, 0.24),
			Vector3(-0.195, -0.115, 0.02), vest_material
		)
		_add_box(
			chest, "DutySideStrapR", Vector3(0.05, 0.06, 0.24),
			Vector3(0.195, -0.115, 0.02), vest_material
		)
		_add_box(
			chest, "DutyAdminPouch", Vector3(0.15, 0.095, 0.04),
			Vector3(-0.065, -0.175, 0.226), vest_material
		)
		_add_box(
			chest, "DutyAdminFlap", Vector3(0.15, 0.022, 0.05),
			Vector3(-0.065, -0.132, 0.231), dark
		)
		_add_box(
			chest, "DutyBadge", Vector3(0.052, 0.062, 0.014),
			Vector3(0.135, 0.03, 0.226), gold
		)
		_add_box(
			chest, "DutyNameplate", Vector3(0.105, 0.02, 0.012),
			Vector3(0.075, -0.105, 0.226), reflective
		)
		_add_box(
			chest, "DutyRadio", Vector3(0.062, 0.11, 0.05),
			Vector3(-0.145, -0.065, 0.222), dark
		)
		_add_cylinder(
			chest, "DutyRadioAntenna", 0.006, 0.085,
			Vector3(-0.145, 0.025, 0.222), dark
		)
		_add_box(
			chest, "DutyBodycam", Vector3(0.05, 0.042, 0.022),
			Vector3(0.0, 0.10, 0.196), dark
		)
		_add_cylinder(
			chest, "DutyBodycamLens", 0.011, 0.01,
			Vector3(0.0, 0.10, 0.210), reflective,
			Vector3(PI * 0.5, 0.0, 0.0)
		)
		if high_vis:
			for stripe_y in [-0.19, -0.075]:
				_add_box(
					chest, "DutyStripeFront", Vector3(0.335, 0.03, 0.012),
					Vector3(0.0, stripe_y, 0.221), reflective
				)
				_add_box(
					chest, "DutyStripeBack", Vector3(0.315, 0.03, 0.012),
					Vector3(0.0, stripe_y, -0.132), reflective
				)
		if gold_rank:
			_add_box(
				chest, "DutyRankBar", Vector3(0.10, 0.022, 0.014),
				Vector3(0.10, -0.04, 0.226), gold
			)
		var front_label := Label3D.new()
		front_label.name = "DutyFrontLabel"
		front_label.text = "POLICE"
		front_label.font_size = 24
		front_label.pixel_size = 0.0021
		front_label.outline_size = 7
		front_label.modulate = label_color
		front_label.position = Vector3(-0.04, 0.03, 0.232)
		chest.add_child(front_label)
		var back_label := Label3D.new()
		back_label.name = "DutyBackLabel"
		back_label.text = "POLICE"
		back_label.font_size = 38
		back_label.pixel_size = 0.0028
		back_label.outline_size = 7
		back_label.modulate = label_color
		back_label.position = Vector3(0.0, -0.035, -0.134)
		chest.add_child(back_label)
		for side in [-1.0, 1.0]:
			var epaulette := _add_box(
				chest, "DutyEpaulette",
				Vector3(0.085, 0.018, 0.15),
				Vector3(side * 0.21, 0.16, 0.0),
				gold if gold_rank else dark,
				Vector3(0.0, 0.0, side * 0.10)
			)
			if epaulette != null:
				epaulette.name = "DutyEpauletteL" if side < 0.0 else "DutyEpauletteR"

	var head := _walker_anchor("head", "HeadKit")
	if head != null:
		var cap := MeshInstance3D.new()
		cap.name = "DutyCap"
		var cap_mesh := CylinderMesh.new()
		cap_mesh.top_radius = 0.11
		cap_mesh.bottom_radius = 0.118
		cap_mesh.height = 0.075
		cap.mesh = cap_mesh
		cap.material_override = cap_material
		cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cap.position.y = 0.16
		head.add_child(cap)
		var crown := MeshInstance3D.new()
		crown.name = "DutyCapCrown"
		var crown_mesh := SphereMesh.new()
		crown_mesh.radius = 0.112
		crown_mesh.height = 0.224
		crown.mesh = crown_mesh
		crown.material_override = cap_material
		crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		crown.scale = Vector3(1.0, 0.55, 1.0)
		crown.position.y = 0.195
		head.add_child(crown)
		var cap_band := _add_cylinder(
			head, "DutyCapBand", 0.12, 0.028,
			Vector3(0.0, 0.128, 0.0), gold if gold_rank else accent
		)
		if cap_band != null:
			cap_band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var cap_brim := _add_box(
			head, "DutyCapBrim", Vector3(0.20, 0.018, 0.105),
			Vector3(0.0, 0.118, 0.105), cap_material,
			Vector3(-0.06, 0.0, 0.0)
		)
		if cap_brim != null:
			cap_brim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var cap_badge := _add_box(
			head, "DutyCapBadge", Vector3(0.038, 0.048, 0.012),
			Vector3(0.0, 0.163, 0.112), gold
		)
		if cap_badge != null:
			cap_badge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var hips := _walker_anchor("hips", "HipKit")
	if hips != null:
		var belt_tilt := -0.213
		_add_box(
			hips, "DutyBelt", Vector3(0.42, 0.075, 0.30),
			Vector3(0.0, -0.02, 0.0), dark,
			Vector3(belt_tilt, 0.0, 0.0)
		)
		_add_box(
			hips, "DutyBuckle", Vector3(0.06, 0.05, 0.018),
			Vector3(0.0, -0.02, 0.158), accent,
			Vector3(belt_tilt, 0.0, 0.0)
		)
		_add_box(
			hips, "DutyMagPouchA", Vector3(0.065, 0.10, 0.05),
			Vector3(-0.06, -0.095, 0.145), dark,
			Vector3(belt_tilt, 0.0, 0.0)
		)
		_add_box(
			hips, "DutyMagPouchB", Vector3(0.065, 0.10, 0.05),
			Vector3(0.06, -0.095, 0.145), dark,
			Vector3(belt_tilt, 0.0, 0.0)
		)
		_add_box(
			hips, "DutyHolster", Vector3(0.07, 0.17, 0.06),
			Vector3(-0.205, -0.10, 0.045), dark,
			Vector3(belt_tilt, 0.0, -0.05)
		)
		_add_box(
			hips, "DutyHolsterGrip", Vector3(0.028, 0.06, 0.04),
			Vector3(-0.205, -0.02, 0.045), accent,
			Vector3(belt_tilt, 0.0, -0.35)
		)
		_add_cylinder(
			hips, "DutyBatonRing", 0.024, 0.34,
			Vector3(0.205, -0.09, 0.03), dark,
			Vector3(belt_tilt, 0.0, 0.0)
		)

	var right_hand := _walker_anchor("hand_R", "RightHandKit")
	if right_hand != null:
		_pistol_anchor = right_hand
		_build_walker_pistol(right_hand)
		_build_walker_baton(right_hand)

	# The duty kit is a stack of small plates, straps, pouches, and badges.
	# Batching each bone anchor turns a dozen tiny surfaces into one draw
	# while keeping the kit attached to the animated chest, head, and hips.
	# Weapons stay separate because their visibility toggles per state.
	for anchor in [chest, head, hips]:
		if anchor != null:
			_merge_kit_anchor(anchor, "DutyKitBatch")

	# Their individual shadows are invisible at gameplay distance but the
	# shadow pass pays for every surface; the walker body still grounds the
	# officer. Disable kit shadows once, after every piece exists.
	for anchor in [chest, head, hips, right_hand]:
		if anchor == null:
			continue
		for child in anchor.find_children("*", "MeshInstance3D", true, false):
			(child as MeshInstance3D).cast_shadow = (
				GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			)


static var _kit_batch_material_cache: ShaderMaterial = null
const KIT_BATCH_SHADER := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.62;
	METALLIC = 0.18;
	EMISSION = COLOR.rgb * COLOR.a;
}
"""


## One vertex-coloured surface per bone anchor. Alpha in the merged colour
## array carries emissive strength, so the high-vis vest and reflective bands
## still glow while gold badges stay metallic-looking at distance.
func _merge_kit_anchor(anchor: Node3D, batch_name: String) -> void:
	var entries := MeshBatch.entries_from(anchor)
	if entries.is_empty():
		return
	var mesh := MeshBatch.build(entries, true)
	if mesh.get_surface_count() == 0:
		return
	for raw in anchor.find_children("*", "MeshInstance3D", true, false):
		var child := raw as MeshInstance3D
		if child.get_parent() != null:
			child.get_parent().remove_child(child)
		child.queue_free()
	if _kit_batch_material_cache == null:
		var shader := Shader.new()
		shader.code = KIT_BATCH_SHADER
		_kit_batch_material_cache = ShaderMaterial.new()
		_kit_batch_material_cache.shader = shader
	var batch := MeshInstance3D.new()
	batch.name = batch_name
	batch.mesh = mesh
	batch.material_override = _kit_batch_material_cache
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	anchor.add_child(batch)


func _build_walker_pistol(parent: Node3D) -> void:
	var metal := _walker_material(Color(0.16, 0.18, 0.21), 0.34, 0.65)
	var grip_material := _walker_material(Color(0.08, 0.07, 0.06), 0.92)
	var sight_material := _walker_material(Color(0.72, 0.74, 0.76), 0.3, 0.55)
	_pistol_prop = Node3D.new()
	_pistol_prop.name = "DutyPistol"
	# The hand bone's +Y runs wrist-to-fingers. The slide points down that
	# axis, while the grip drops into the palm under the knuckles.
	_pistol_prop.position = Vector3(0.0, 0.06, 0.0)
	_pistol_prop.rotation.x = PI * 0.5
	parent.add_child(_pistol_prop)
	var slide := MeshInstance3D.new()
	var slide_mesh := BoxMesh.new()
	slide_mesh.size = Vector3(0.052, 0.062, 0.19)
	slide.mesh = slide_mesh
	slide.material_override = metal
	slide.position = Vector3(0.0, 0.014, -0.075)
	_pistol_prop.add_child(slide)
	var frame := MeshInstance3D.new()
	var frame_mesh := BoxMesh.new()
	frame_mesh.size = Vector3(0.048, 0.036, 0.11)
	frame.mesh = frame_mesh
	frame.material_override = metal
	frame.position = Vector3(0.0, -0.026, -0.045)
	_pistol_prop.add_child(frame)
	var grip := MeshInstance3D.new()
	var grip_mesh := BoxMesh.new()
	grip_mesh.size = Vector3(0.046, 0.115, 0.058)
	grip.mesh = grip_mesh
	grip.material_override = grip_material
	grip.position = Vector3(0.0, -0.082, 0.0)
	grip.rotation.x = 0.18
	_pistol_prop.add_child(grip)
	# Trigger guard reads as a dark loop under the frame from the side.
	var guard := MeshInstance3D.new()
	var guard_mesh := BoxMesh.new()
	guard_mesh.size = Vector3(0.03, 0.012, 0.07)
	guard.mesh = guard_mesh
	guard.material_override = grip_material
	guard.position = Vector3(0.0, -0.058, -0.035)
	_pistol_prop.add_child(guard)
	var rear_sight := MeshInstance3D.new()
	var rear_mesh := BoxMesh.new()
	rear_mesh.size = Vector3(0.044, 0.012, 0.012)
	rear_sight.mesh = rear_mesh
	rear_sight.material_override = sight_material
	rear_sight.position = Vector3(0.0, 0.05, 0.0)
	_pistol_prop.add_child(rear_sight)
	var front_sight := MeshInstance3D.new()
	var front_mesh := BoxMesh.new()
	front_mesh.size = Vector3(0.012, 0.014, 0.012)
	front_sight.mesh = front_mesh
	front_sight.material_override = sight_material
	front_sight.position = Vector3(0.0, 0.05, -0.16)
	_pistol_prop.add_child(front_sight)
	_muzzle_prop = Node3D.new()
	_muzzle_prop.name = "DutyMuzzle"
	_muzzle_prop.position = Vector3(0.0, 0.014, -0.178)
	_pistol_prop.add_child(_muzzle_prop)
	_muzzle_flash_prop = MeshInstance3D.new()
	var flash_mesh := SphereMesh.new()
	flash_mesh.radius = 0.085
	flash_mesh.height = 0.17
	_muzzle_flash_prop.mesh = flash_mesh
	var flash_material := StandardMaterial3D.new()
	flash_material.albedo_color = Color(1.0, 0.78, 0.35, 1.0)
	flash_material.emission_enabled = true
	flash_material.emission = Color(1.0, 0.6, 0.18, 1.0)
	flash_material.emission_energy_multiplier = 6.0
	flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_muzzle_flash_prop.material_override = flash_material
	_muzzle_flash_prop.visible = false
	_muzzle_prop.add_child(_muzzle_flash_prop)
	_muzzle_light_prop = OmniLight3D.new()
	_muzzle_light_prop.light_color = Color(1.0, 0.72, 0.32, 1.0)
	_muzzle_light_prop.light_energy = 3.0
	_muzzle_light_prop.omni_range = 4.0
	_muzzle_light_prop.visible = false
	_muzzle_prop.add_child(_muzzle_light_prop)


func _build_walker_baton(parent: Node3D) -> void:
	_baton_prop = Node3D.new()
	_baton_prop.name = "DutyBaton"
	_baton_prop.position = Vector3(0.0, 0.30, 0.0)
	parent.add_child(_baton_prop)
	var baton := MeshInstance3D.new()
	var baton_mesh := CylinderMesh.new()
	baton_mesh.top_radius = 0.026
	baton_mesh.bottom_radius = 0.033
	baton_mesh.height = 0.60
	baton.mesh = baton_mesh
	baton.material_override = _walker_material(Color(0.12, 0.12, 0.14), 0.6)
	_baton_prop.add_child(baton)


func _sync_walker_weapons() -> void:
	if _pistol_prop != null:
		_pistol_prop.visible = _pistol != null and _pistol.visible
	if _baton_prop != null:
		_baton_prop.visible = _baton != null and _baton.visible


## BoneAttachment3D refreshes on the animation pass, which snaps the props
## back to the arms-down clip on the next tick. Re-pin the hand anchor after
## the aim overrides so the pistol rides the actual posed hand every frame.
func _sync_walker_hand_anchor() -> void:
	if _pistol_anchor == null or _walker_skeleton == null:
		return
	var index: int = _walker_bone_indices.get("hand_R", -1)
	if index < 0:
		return
	_pistol_anchor.global_transform = (
		_walker_skeleton.global_transform
		* _walker_skeleton.get_bone_global_pose(index)
	)


func _cache_walker_fingers() -> void:
	if _walker_skeleton == null:
		return
	for side in ["L", "R"]:
		var chain: Array[Dictionary] = []
		for finger in ["index", "middle", "pinky", "ring"]:
			for segment in [1, 2, 3]:
				var bone_name := "%s_%02d_%s" % [finger, segment, side]
				var index := _walker_skeleton.find_bone(bone_name)
				if index >= 0:
					chain.append({"index": index, "bend": 1.15 + 0.22 * segment})
		for segment in [1, 2, 3]:
			var thumb_name := "thumb_%02d_%s" % [segment, side]
			var thumb_index := _walker_skeleton.find_bone(thumb_name)
			if thumb_index >= 0:
				chain.append({"index": thumb_index, "bend": 0.48 + 0.18 * segment})
		_walker_fingers[side] = chain


func _curl_walker_fist(side: String, weight: float) -> void:
	if _walker_skeleton == null:
		return
	for entry in _walker_fingers.get(side, []):
		var index: int = entry["index"]
		var bend := float(entry["bend"])
		var rest := _walker_skeleton.get_bone_rest(index).basis.get_rotation_quaternion()
		var target := rest * Quaternion(Vector3.RIGHT, -bend)
		var current := _walker_skeleton.get_bone_pose_rotation(index)
		_walker_skeleton.set_bone_pose_rotation(
			index, current.slerp(target, clampf(weight, 0.0, 1.0))
		)


func _tick_walker_locomotion(delta: float, speed: float) -> void:
	if _walker_anim == null:
		return
	var moving := speed > 0.12
	var clip := "walk" if moving else "idle"
	if clip != _walker_clip:
		_walker_clip = clip
		_walker_anim.play(clip, 0.2)
		if not moving:
			_walker_anim.seek(_rng.randf_range(0.0, 4.8), true)
	_walker_anim.speed_scale = (
		CharacterAnimState.speed_scale(
			speed, WALKER_NATURAL_SPEED, 0.72, WALKER_MAX_SCALE
		)
		if moving
		else 1.0
	)


## While the pistol is drawn the imported stroll arms are replaced by a
## two-handed aim. Blending keeps the transition readable when an officer
## draws or holsters at the start and end of a chase.
func _tick_walker_aim(delta: float) -> void:
	var aiming := _pistol != null and _pistol.visible
	_aim_weight = move_toward(
		_aim_weight, 1.0 if aiming else 0.0, AIM_BLEND_RATE * delta
	)
	if _aim_weight <= 0.001 or _walker_skeleton == null:
		return
	var weight := _aim_weight
	_override_walker_bone(
		"upperarm_R",
		Basis(Vector3.RIGHT, AIM_RIGHT_UPPER.x)
		* Basis(Vector3.BACK, AIM_RIGHT_UPPER.z)
		* Basis(Vector3.UP, AIM_RIGHT_UPPER.y),
		weight
	)
	_override_walker_bone(
		"forearm_R", Basis(Vector3.RIGHT, AIM_RIGHT_FORE), weight
	)
	_override_walker_bone(
		"upperarm_L",
		Basis(Vector3.RIGHT, AIM_LEFT_UPPER.x)
		* Basis(Vector3.BACK, AIM_LEFT_UPPER.z)
		* Basis(Vector3.UP, AIM_LEFT_UPPER.y),
		weight
	)
	_override_walker_bone(
		"forearm_L", Basis(Vector3.RIGHT, AIM_LEFT_FORE), weight
	)
	_override_walker_bone(
		"chest", Basis(Vector3.UP, -0.05), weight
	)
	_override_walker_bone(
		"hand_R",
		Basis(Vector3.UP, AIM_RIGHT_HAND_ROLL)
		* Basis(Vector3.RIGHT, AIM_RIGHT_WRIST),
		weight
	)
	_override_walker_bone(
		"hand_L",
		Basis(Vector3.UP, AIM_LEFT_HAND_ROLL)
		* Basis(Vector3.RIGHT, AIM_LEFT_WRIST),
		weight
	)
	_curl_walker_fist("R", weight)
	_curl_walker_fist("L", weight)


func _override_walker_bone(
	bone_name: String,
	rotation: Basis,
	weight: float
) -> void:
	if not _walker_bone_indices.has(bone_name):
		return
	var index: int = _walker_bone_indices[bone_name]
	var rest := _walker_skeleton.get_bone_rest(index).basis.get_rotation_quaternion()
	var target := rest * rotation.get_rotation_quaternion()
	var current := _walker_skeleton.get_bone_pose_rotation(index)
	_walker_skeleton.set_bone_pose_rotation(
		index, current.slerp(target, clampf(weight, 0.0, 1.0))
	)


func _add_box(
	parent: Node3D,
	node_name: String,
	size: Vector3,
	pos: Vector3,
	material: Material,
	rotation: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	var box := BoxMesh.new()
	box.size = size
	instance.mesh = box
	instance.material_override = material
	instance.position = pos
	instance.rotation = rotation
	parent.add_child(instance)
	return instance


func _add_cylinder(
	parent: Node3D,
	node_name: String,
	radius: float,
	height: float,
	pos: Vector3,
	material: Material,
	rotation: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = height
	instance.mesh = cylinder
	instance.material_override = material
	instance.position = pos
	instance.rotation = rotation
	parent.add_child(instance)
	return instance


func _add_sphere(
	parent: Node3D,
	node_name: String,
	radius: float,
	pos: Vector3,
	material: Material,
	scale_factor: Vector3 = Vector3.ONE
) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	instance.mesh = sphere
	instance.material_override = material
	instance.position = pos
	instance.scale = scale_factor
	parent.add_child(instance)
	return instance


func _build_arm(
	side: float,
	accent: StandardMaterial3D,
	reflective: StandardMaterial3D,
	glove: StandardMaterial3D,
	high_vis: bool
) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = "ArmPivotL" if side < 0.0 else "ArmPivotR"
	pivot.position = Vector3(0.33 * side, 1.34, 0.0)
	_visual.add_child(pivot)

	var shoulder := MeshInstance3D.new()
	var shoulder_mesh := SphereMesh.new()
	shoulder_mesh.radius = 0.105
	shoulder_mesh.height = 0.21
	shoulder.mesh = shoulder_mesh
	shoulder.material_override = _uniform
	shoulder.scale = Vector3(1.1, 0.78, 1.0)
	pivot.add_child(shoulder)

	var arm := MeshInstance3D.new()
	var arm_mesh := CapsuleMesh.new()
	arm_mesh.radius = 0.072
	arm_mesh.height = 0.48
	arm.mesh = arm_mesh
	arm.material_override = _uniform
	arm.position.y = -0.25
	pivot.add_child(arm)

	# Unit patch sits on the outer sleeve, with a reflective band above the
	# elbow on the traffic livery.
	_add_box(
		pivot, "ShoulderPatch", Vector3(0.012, 0.07, 0.055),
		Vector3(0.082 * side, -0.13, 0.0), accent
	)
	if high_vis:
		_add_box(
			pivot, "ArmBand", Vector3(0.014, 0.032, 0.142),
			Vector3(0.082 * side, -0.215, 0.0), reflective
		)
	_add_cylinder(
		pivot, "Cuff", 0.078, 0.035,
		Vector3(0.0, -0.462, 0.0), glove
	)

	var hand := MeshInstance3D.new()
	var hand_mesh := SphereMesh.new()
	hand_mesh.radius = 0.078
	hand_mesh.height = 0.156
	hand.mesh = hand_mesh
	hand.material_override = glove
	hand.position.y = -0.50
	pivot.add_child(hand)
	return pivot


func _build_leg(
	side: float,
	trousers: StandardMaterial3D,
	accent: StandardMaterial3D,
	reflective: StandardMaterial3D,
	dark: StandardMaterial3D,
	high_vis: bool
) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = "LegPivotL" if side < 0.0 else "LegPivotR"
	pivot.position = Vector3(0.14 * side, 0.82, 0.0)
	_visual.add_child(pivot)

	var thigh := MeshInstance3D.new()
	var thigh_mesh := CapsuleMesh.new()
	thigh_mesh.radius = 0.10
	thigh_mesh.height = 0.42
	thigh.mesh = thigh_mesh
	thigh.material_override = trousers
	thigh.position.y = -0.20
	pivot.add_child(thigh)

	_add_box(
		pivot, "CargoPocket", Vector3(0.022, 0.13, 0.10),
		Vector3(0.104 * side, -0.17, 0.0), dark
	)
	_add_box(
		pivot, "CargoFlap", Vector3(0.024, 0.014, 0.10),
		Vector3(0.105 * side, -0.10, 0.0), accent
	)
	_add_box(
		pivot, "TrouserStripe", Vector3(0.012, 0.34, 0.032),
		Vector3(0.104 * side, -0.21, 0.055), accent
	)

	var knee := Node3D.new()
	knee.name = "KneeL" if side < 0.0 else "KneeR"
	knee.position.y = -0.42
	pivot.add_child(knee)

	var shin := MeshInstance3D.new()
	var shin_mesh := CapsuleMesh.new()
	shin_mesh.radius = 0.077
	shin_mesh.height = 0.38
	shin.mesh = shin_mesh
	shin.material_override = trousers
	shin.position.y = -0.18
	knee.add_child(shin)

	_add_box(
		knee, "BootShaft", Vector3(0.145, 0.14, 0.175),
		Vector3(0.0, -0.30, 0.0), dark
	)
	if high_vis:
		_add_box(
			knee, "ReflectiveStripeCalf", Vector3(0.135, 0.03, 0.012),
			Vector3(0.0, -0.215, -0.084), reflective
		)

	var shoe := MeshInstance3D.new()
	var shoe_mesh := BoxMesh.new()
	shoe_mesh.size = Vector3(0.15, 0.085, 0.27)
	shoe.mesh = shoe_mesh
	var shoe_material := StandardMaterial3D.new()
	shoe_material.albedo_color = Color("#08090C")
	shoe_material.roughness = 0.9
	shoe.material_override = shoe_material
	shoe.position = Vector3(0.0, -0.36, -0.04)
	knee.add_child(shoe)

	if side < 0.0:
		_knee_l = knee
	else:
		_knee_r = knee
	return pivot


func _build_weapons() -> void:
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.18, 0.2, 0.24)
	metal.metallic = 0.6
	metal.roughness = 0.35

	_pistol = Node3D.new()
	_pistol.name = "Pistol"
	_pistol.position = Vector3(-0.05, -0.40, -0.18)
	if _arm_r != null:
		_arm_r.add_child(_pistol)
	else:
		_visual.add_child(_pistol)

	var slide := MeshInstance3D.new()
	var slide_mesh := BoxMesh.new()
	slide_mesh.size = Vector3(0.06, 0.08, 0.22)
	slide.mesh = slide_mesh
	slide.material_override = metal
	slide.position.z = -0.09
	_pistol.add_child(slide)

	var grip := MeshInstance3D.new()
	var grip_mesh := BoxMesh.new()
	grip_mesh.size = Vector3(0.055, 0.14, 0.07)
	grip.mesh = grip_mesh
	var grip_material := StandardMaterial3D.new()
	grip_material.albedo_color = Color(0.09, 0.08, 0.07)
	grip_material.roughness = 0.9
	grip.material_override = grip_material
	grip.position = Vector3(0.0, -0.09, 0.02)
	grip.rotation.x = 0.2
	_pistol.add_child(grip)

	_muzzle = Node3D.new()
	_muzzle.name = "Muzzle"
	_muzzle.position = Vector3(0.0, 0.0, -0.22)
	_pistol.add_child(_muzzle)

	_muzzle_flash = MeshInstance3D.new()
	var flash_mesh := SphereMesh.new()
	flash_mesh.radius = 0.09
	flash_mesh.height = 0.18
	_muzzle_flash.mesh = flash_mesh
	var flash_material := StandardMaterial3D.new()
	flash_material.albedo_color = Color(1.0, 0.78, 0.35, 1.0)
	flash_material.emission_enabled = true
	flash_material.emission = Color(1.0, 0.6, 0.18, 1.0)
	flash_material.emission_energy_multiplier = 6.0
	flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_muzzle_flash.material_override = flash_material
	_muzzle_flash.position.z = -0.04
	_muzzle_flash.visible = false
	_muzzle.add_child(_muzzle_flash)

	_muzzle_light = OmniLight3D.new()
	_muzzle_light.light_color = Color(1.0, 0.72, 0.32, 1.0)
	_muzzle_light.light_energy = 3.0
	_muzzle_light.omni_range = 4.0
	_muzzle_light.visible = false
	_muzzle.add_child(_muzzle_light)

	_baton = Node3D.new()
	_baton.name = "Baton"
	_baton.position = Vector3(-0.045, -0.44, -0.16)
	if _arm_r != null:
		_arm_r.add_child(_baton)
	else:
		_visual.add_child(_baton)
	var baton := MeshInstance3D.new()
	var baton_mesh := CylinderMesh.new()
	baton_mesh.top_radius = 0.028
	baton_mesh.bottom_radius = 0.035
	baton_mesh.height = 0.62
	baton.mesh = baton_mesh
	var baton_material := StandardMaterial3D.new()
	baton_material.albedo_color = Color(0.12, 0.12, 0.14)
	baton_material.roughness = 0.6
	baton.material_override = baton_material
	baton.rotation.x = PI * 0.5
	_baton.add_child(baton)
	_pistol.visible = false
	_baton.visible = false


func _animate_visual(delta: float) -> void:
	if _visual == null:
		return
	_anim_clock += delta
	_fall.tick(delta)
	var speed := Vector2(velocity.x, velocity.z).length()
	_anim_state.update(
		delta,
		speed,
		_pistol != null and _pistol.visible,
		state == State.STAGGER,
		state == State.DOWN
	)
	if state == State.DOWN:
		_visual.position.y = _fall.lift
		_visual.quaternion = _fall.quaternion()
		if _walker_anim != null:
			_walker_anim.speed_scale = 0.0
		return
	_tick_walker_locomotion(delta, speed)
	_tick_walker_aim(delta)
	_sync_walker_hand_anchor()
	var lift_target := 0.0
	if graph != null:
		lift_target = FootGrounding.ground_lift(
			global_position.y,
			graph.sidewalk_height(global_position)
		)
	_ground_lift = move_toward(
		_ground_lift, lift_target, GROUND_LIFT_RATE * delta
	)
	var blend := 1.0 - exp(-16.0 * delta)
	_visual.position.y = lerpf(_visual.position.y, _ground_lift, blend)
	_visual.rotation.x = lerpf(
		_visual.rotation.x,
		RUN_LEAN * _anim_state.run_blend + HIT_LEAN * _anim_state.hit_blend,
		blend
	)
	_face_health_bar()


## Read helpers for the acceptance suite and the debug overlay.
func animation_state_name() -> String:
	return _anim_state.state_name()


func animation_locomotion_name() -> String:
	return _anim_state.locomotion_name()


## Upward visual correction that keeps boots on a raised slab while the root
## catches up to the curb height.
func ground_lift() -> float:
	return _ground_lift


## Current authored fall angle in radians. Zero is upright, 1.47 is grounded.
func fall_angle() -> float:
	return _fall.angle


func _build_health_bar() -> void:
	_health_root = Node3D.new()
	_health_root.name = "HealthBar"
	# Fallback height; _face_health_bar anchors the strip to the head pivot so
	# it follows the aim lean instead of hanging behind it.
	_health_root.position.y = 1.84
	add_child(_health_root)

	# Sprite3D owns its billboard path, unlike a flat quad whose zero-depth
	# AABB is culled when the officer turns side-on to the camera.
	var background := Sprite3D.new()
	background.texture = _health_bar_texture()
	background.pixel_size = 1.0
	background.scale = Vector3(0.74, 0.09, 1.0)
	background.modulate = Color("#B9C2CF").srgb_to_linear()
	background.shaded = false
	background.transparent = false
	background.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	background.double_sided = true
	background.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_health_root.add_child(background)

	_health_fill = Sprite3D.new()
	_health_fill.texture = _health_bar_texture()
	_health_fill.pixel_size = 1.0
	_health_fill.scale = Vector3(0.68, 0.055, 1.0)
	_health_fill.modulate = Color("#E5484D")
	_health_fill.shaded = false
	_health_fill.transparent = false
	_health_fill.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_health_fill.double_sided = true
	_health_fill.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_health_fill.position.z = 0.02
	_health_root.add_child(_health_fill)
	_health_root.visible = false


static var _bar_texture: ImageTexture = null


static func _health_bar_texture() -> ImageTexture:
	if _bar_texture == null:
		var image := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		image.fill(Color.WHITE)
		_bar_texture = ImageTexture.create_from_image(image)
	return _bar_texture


## Anchors the strip over the helmet and turns the holder square to the active
## camera so the fill's small depth offset points at the viewer; the sprites
## billboard on top of that. The anchor follows the head pivot because the aim
## lean pitches the whole visual forward.
func _face_health_bar() -> void:
	if _health_root == null:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var anchor := _health_root.global_position
	if _head != null:
		anchor = _head.global_position + Vector3(0.0, 0.42, 0.0)
	_health_root.global_transform = Transform3D(
		camera.global_transform.basis,
		anchor
	)


func _update_health_bar() -> void:
	if _health_fill == null:
		return
	var fraction := clampf(health / MAX_HEALTH, 0.0, 1.0)
	_health_fill.scale.x = maxf(fraction, 0.001)
	_health_fill.position.x = -0.34 * (1.0 - fraction)
	# Red below half, amber through the middle, teal at full health. A plain
	# red-to-teal lerp passes through a desaturated tan that disappears against
	# warm lit windows.
	# Sprite3D modulate is treated as a linear value, so sRGB colours are
	# converted before use or the strip washes out to pale pastel.
	if fraction >= 0.5:
		_health_fill.modulate = Color("#F5C451").srgb_to_linear().lerp(
			Color("#6FE3C1").srgb_to_linear(),
			(fraction - 0.5) * 2.0
		)
	else:
		_health_fill.modulate = Color("#E5484D").srgb_to_linear().lerp(
			Color("#F5C451").srgb_to_linear(),
			fraction * 2.0
		)
	_health_root.visible = state != State.DOWN and health < MAX_HEALTH
	_face_health_bar()
