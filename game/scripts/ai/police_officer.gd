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

enum State { PATROL, INVESTIGATE, SEARCH, CHASE, STAGGER, DOWN, RETURN }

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
const HIT_FLASH_TIME := 0.18
const MUZZLE_TIME := 0.06
## Procedural run/hit body lean. Imported crowd and the player use the same
## state machine, so the three feel related without sharing a skeleton.
const RUN_LEAN := 0.10
const HIT_LEAN := -0.16
const GROUND_LIFT_RATE := 3.0
const LootPickupScript := preload("res://scripts/combat/loot_pickup.gd")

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
var _health_fill: MeshInstance3D = null
var _health_fill_material: StandardMaterial3D = null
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


func _physics_process(delta: float) -> void:
	_tick_timers(delta)
	_animate_visual(delta)
	if state == State.DOWN:
		_tick_down(delta)
		return
	if state == State.STAGGER:
		_tick_stagger(delta)
		return
	if state == State.SEARCH:
		_tick_search(delta)
		return
	if state == State.CHASE:
		_tick_chase(delta)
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
	if graph == null or state == State.DOWN:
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
	if graph == null or target_ref == null or state == State.DOWN:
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
	if graph == null or state == State.DOWN:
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
	_stagger_timer = 0.35
	state = State.STAGGER
	return true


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


func _tick_flash(delta: float) -> void:
	if _flash <= 0.0:
		return
	_flash = maxf(0.0, _flash - delta / HIT_FLASH_TIME)
	if _uniform != null:
		_uniform.emission_enabled = true
		_uniform.emission = Color(1.0, 0.55, 0.4)
		_uniform.emission_energy_multiplier = _flash * 2.0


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
		revive()


func _has_line_of_sight(target: Node3D) -> bool:
	if target == null or not is_instance_valid(target) or not is_inside_tree():
		return false
	var from := global_position + Vector3.UP * 1.35
	var to := target.global_position + Vector3.UP * 1.1
	var query := PhysicsRayQueryParameters3D.create(from, to, LOS_MASK)
	query.collide_with_areas = false
	var result := get_world_3d().direct_space_state.intersect_ray(query)
	return result.is_empty()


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
	_health_root.visible = health < MAX_HEALTH


func _show_weapons() -> void:
	if _pistol != null:
		_pistol.visible = engagement_tier >= 2
	if _baton != null:
		_baton.visible = engagement_tier < 2
	_health_root.visible = true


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


func _spawn_tracer(from: Vector3, to: Vector3) -> void:
	var root := get_parent()
	if root == null:
		return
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

	_status_label = Label3D.new()
	_status_label.text = "SEARCHING"
	_status_label.font_size = 24
	_status_label.pixel_size = 0.005
	_status_label.outline_size = 7
	_status_label.modulate = Color("#F5C451")
	_status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_status_label.position.y = 2.35
	_status_label.visible = false
	add_child(_status_label)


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
	if _visual == null or _leg_l == null or _leg_r == null:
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
		return
	if speed > 0.12:
		_walk_phase += speed * delta * (2.15 + 0.9 * _anim_state.run_blend)
		_walk_amount = move_toward(
			_walk_amount,
			clampf(speed / CHASE_SPEED, 0.0, 1.3),
			delta * 8.0
		)
	else:
		_walk_amount = move_toward(_walk_amount, 0.0, delta * 8.0)

	var swing := sin(_walk_phase) * 0.52 * _walk_amount
	var blend := 1.0 - exp(-16.0 * delta)
	_leg_l.rotation.x = lerpf(_leg_l.rotation.x, swing, blend)
	_leg_r.rotation.x = lerpf(_leg_r.rotation.x, -swing, blend)
	if _knee_l != null:
		_knee_l.rotation.x = lerpf(
			_knee_l.rotation.x,
			maxf(0.0, -sin(_walk_phase)) * 0.70 * _walk_amount,
			blend
		)
	if _knee_r != null:
		_knee_r.rotation.x = lerpf(
			_knee_r.rotation.x,
			maxf(0.0, sin(_walk_phase)) * 0.70 * _walk_amount,
			blend
		)

	var left_target := -swing * 0.55
	var right_target := swing * 0.55
	if _pistol != null and _pistol.visible:
		# The gun hand comes up to a low ready while the free hand supports
		# it. The pistol is pitched back against the wrist so the barrel still
		# follows the aim line instead of pointing at the sky.
		right_target = 1.30
		left_target = 0.86
	elif state == State.SEARCH:
		left_target = 0.18
		right_target = 0.10
	if _arm_l != null:
		_arm_l.rotation.x = lerpf(_arm_l.rotation.x, left_target, blend)
	if _arm_r != null:
		_arm_r.rotation.x = lerpf(_arm_r.rotation.x, right_target, blend)
	if _pistol != null:
		var pistol_target := -1.15 if _pistol.visible else 0.0
		_pistol.rotation.x = lerpf(_pistol.rotation.x, pistol_target, blend)

	var bob := absf(sin(_walk_phase * 2.0)) * 0.022 * _walk_amount
	var lift_target := 0.0
	if graph != null:
		lift_target = FootGrounding.ground_lift(
			global_position.y,
			graph.sidewalk_height(global_position)
		)
	_ground_lift = move_toward(
		_ground_lift, lift_target, GROUND_LIFT_RATE * delta
	)
	_visual.position.y = lerpf(
		_visual.position.y, bob + _ground_lift, blend
	)
	_visual.rotation.x = lerpf(
		_visual.rotation.x,
		RUN_LEAN * _anim_state.run_blend + HIT_LEAN * _anim_state.hit_blend,
		blend
	)
	if _head != null:
		var look := sin(_anim_clock * 0.8) * 0.18 * (1.0 - _walk_amount)
		_head.rotation.y = lerpf(_head.rotation.y, look, blend)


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
	_health_root.position.y = 2.15
	add_child(_health_root)

	var background := MeshInstance3D.new()
	var back_mesh := QuadMesh.new()
	back_mesh.size = Vector2(0.74, 0.09)
	background.mesh = back_mesh
	var back_material := StandardMaterial3D.new()
	back_material.albedo_color = Color(0.04, 0.05, 0.07, 0.9)
	back_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	back_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	background.material_override = back_material
	_health_root.add_child(background)

	_health_fill = MeshInstance3D.new()
	var fill_mesh := QuadMesh.new()
	fill_mesh.size = Vector2(0.68, 0.055)
	_health_fill.mesh = fill_mesh
	_health_fill_material = StandardMaterial3D.new()
	_health_fill_material.albedo_color = Color("#E5484D")
	_health_fill_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_health_fill_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_health_fill.material_override = _health_fill_material
	_health_fill.position.z = 0.005
	_health_root.add_child(_health_fill)
	_health_root.visible = false


func _update_health_bar() -> void:
	if _health_fill == null:
		return
	var fraction := clampf(health / MAX_HEALTH, 0.0, 1.0)
	_health_fill.scale.x = maxf(fraction, 0.001)
	_health_fill.position.x = -0.34 * (1.0 - fraction)
	_health_fill_material.albedo_color = Color("#E5484D").lerp(
		Color("#6FE3C1"),
		fraction
	)
	_health_root.visible = state != State.DOWN and health < MAX_HEALTH
