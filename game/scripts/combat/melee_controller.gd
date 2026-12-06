class_name MeleeController
extends Node
## First combat verb: three-hit punch combo, held block, grab, and throw.
##
## The controller is a child of the player and owns only combat state. It reads
## the shared input actions, queries nodes in the `melee_targets` group, and
## emits signals so the HUD and audio stay outside the state machine. Targets
## are duck-typed (see `training_dummy.gd`) and must expose:
##   take_melee_hit(damage, impulse, hit_point) -> bool
##   melee_health() -> float
##   melee_max_health() -> float
##   melee_display_name() -> String
##   melee_target_radius() -> float
##   is_grabbable() -> bool
##   begin_grab(holder) -> void
##   release_from_grab(velocity) -> void

signal swing_started(combo_index: int)
signal hit_landed(target: Node3D, damage: float, hit_point: Vector3)
signal stamina_changed(value: float, maximum: float)
signal target_health_changed(target_name: String, current: float, maximum: float)
signal guard_broken
signal grabbed(target: Node3D)
signal thrown(target: Node3D)
signal attack_refused(reason: String)

enum Phase { IDLE, WINDUP, ACTIVE, RECOVERY, STAGGER }

const MAX_STAMINA := 100.0
const COMBO_COUNT := 3
const ATTACK_COST := [12.0, 12.0, 18.0]
const ATTACK_DAMAGE := [12.0, 12.0, 18.0]
const ATTACK_WINDUP := [0.10, 0.10, 0.16]
const ATTACK_ACTIVE := [0.07, 0.07, 0.10]
const ATTACK_RECOVERY := [0.16, 0.16, 0.30]
const ATTACK_KNOCKBACK := [2.2, 2.2, 4.5]
const ATTACK_RANGE := 2.0
const ATTACK_HALF_ANGLE := 0.96
const VERTICAL_REACH := 1.8
const COMBO_WINDOW := 0.55
const GRAB_COST := 14.0
const GRAB_RANGE := 2.2
const GRAB_HALF_ANGLE := 0.62
const THROW_COST := 10.0
const THROW_SPEED := 11.0
const THROW_LIFT := 3.2
const BLOCK_DRAIN := 5.0
const BLOCK_HIT_COST := 18.0
const BLOCK_DAMAGE_SCALE := 0.15
const STAGGER_TIME := 0.6
const STAMINA_REGEN_DELAY := 0.9
const STAMINA_REGEN_RATE := 32.0
const STAMINA_EMIT_INTERVAL := 0.1
const REFUSAL_COOLDOWN := 0.8
const MOVEMENT_ATTACK_SCALE := 0.35
const MOVEMENT_BLOCK_SCALE := 0.42
const MOVEMENT_GRAB_SCALE := 0.55
const HOLD_DISTANCE := 1.15
const HOLD_HEIGHT := 0.3
const TARGET_GROUP := "melee_targets"

var player: Node3D = null
var camera_rig: Node3D = null
var visual: Node3D = null
var firearm: Node = null

var stamina := MAX_STAMINA
var phase := Phase.IDLE
var combo_index := -1
var swings_started := 0
var hits_landed := 0
var grabs_started := 0
var throws_made := 0
var blocks_started := 0
var guard_breaks := 0
var last_strike_usec := 0

var _phase_time := 0.0
var _combo_time := 0.0
var _buffered_attack := false
var _hit_targets: Dictionary = {}
var _holding: Node3D = null
var _blocking := false
var _regen_delay := 0.0
var _stamina_emit_time := 0.0
var _stamina_last_emitted := MAX_STAMINA
var _refusal_time := 0.0
var _fx_serial := 0


func _ready() -> void:
	player = get_parent() as Node3D
	if player != null:
		camera_rig = player.get_node_or_null("CameraRig") as Node3D
		visual = player.get_node_or_null("Visual") as Node3D
		firearm = player.get_node_or_null("Firearm")
	process_physics_priority = 10


func _unhandled_input(event: InputEvent) -> void:
	if player == null or player.dead or player.seated or not is_inside_tree():
		return
	if event.is_action_pressed("attack"):
		if try_attack():
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("grab"):
		if try_grab():
			get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if player == null or player.dead:
		return
	_refusal_time = maxf(0.0, _refusal_time - delta)
	_combo_time = maxf(0.0, _combo_time - delta)
	_tick_stamina(delta)

	if _is_player_driving():
		if phase != Phase.IDLE or _holding != null or _blocking:
			cancel_action()
		return

	if _holding != null and not is_instance_valid(_holding):
		_holding = null

	if phase == Phase.STAGGER:
		_tick_stagger(delta)
		return

	if phase == Phase.IDLE:
		_update_block(delta)
		_update_holding()
		if phase == Phase.IDLE and _combo_time <= 0.0:
			combo_index = -1
		return

	_tick_attack(delta)


func _is_player_driving() -> bool:
	return bool(player.get("in_vehicle"))


## A drawn firearm owns the attack/block verbs; melee must not double-fire.
func _ranged_armed() -> bool:
	if firearm == null:
		return false
	return firearm.has_method("is_armed") and bool(firearm.call("is_armed"))


func _tick_stagger(delta: float) -> void:
	_phase_time = maxf(0.0, _phase_time - delta)
	if _phase_time <= 0.0:
		phase = Phase.IDLE


func _tick_attack(delta: float) -> void:
	_phase_time -= delta
	if phase == Phase.WINDUP:
		if _phase_time <= 0.0:
			phase = Phase.ACTIVE
			_phase_time = float(ATTACK_ACTIVE[combo_index])
		return
	if phase == Phase.ACTIVE:
		_strike()
		if _phase_time <= 0.0:
			phase = Phase.RECOVERY
			_phase_time = float(ATTACK_RECOVERY[combo_index])
		return
	if phase == Phase.RECOVERY and _phase_time <= 0.0:
		_phase_time = 0.0
		if _buffered_attack:
			_buffered_attack = false
			var next := (combo_index + 1) % COMBO_COUNT
			if not _begin_swing(next):
				phase = Phase.IDLE
		else:
			phase = Phase.IDLE
			_combo_time = COMBO_WINDOW


func _update_block(delta: float) -> void:
	if _holding != null or phase != Phase.IDLE or _ranged_armed():
		_blocking = false
		return
	var wants_block := Input.is_action_pressed("block")
	if wants_block and not _blocking:
		_blocking = true
		blocks_started += 1
	elif not wants_block:
		_blocking = false
	if not _blocking:
		return

	stamina = maxf(0.0, stamina - BLOCK_DRAIN * delta)
	_drain_stamina_emit(delta)
	_face_camera()
	if stamina <= 0.0:
		_blocking = false
		_emit_stamina(true)
		_enter_stagger()


func _update_holding() -> void:
	if _holding == null:
		return
	if not is_instance_valid(_holding):
		_holding = null
		return
	_face_camera()
	var forward := _forward()
	_holding.global_position = (
		player.global_position + forward * HOLD_DISTANCE + Vector3.UP * HOLD_HEIGHT
	)


## Starts a punch or buffers the next combo hit during the current swing.
func try_attack() -> bool:
	if player == null or _is_player_driving() or _ranged_armed():
		return false
	if _holding != null:
		return throw_held()
	if phase == Phase.STAGGER:
		return false
	if phase != Phase.IDLE:
		if phase == Phase.WINDUP or phase == Phase.ACTIVE or phase == Phase.RECOVERY:
			_buffered_attack = true
			return true
		return false

	var index := 0
	if _combo_time > 0.0 and combo_index >= 0:
		index = (combo_index + 1) % COMBO_COUNT
	return _begin_swing(index)


## Grabs a light target in front, or drops the target already held.
func try_grab() -> bool:
	if player == null or _is_player_driving() or _ranged_armed() or phase != Phase.IDLE:
		return false
	if _holding != null:
		drop_held()
		return true

	var target := _find_grab_target()
	if target == null:
		_refuse("nothing")
		return false
	if stamina < GRAB_COST:
		_refuse("stamina")
		return false

	stamina -= GRAB_COST
	_regen_delay = STAMINA_REGEN_DELAY
	_emit_stamina()
	_holding = target
	_blocking = false
	grabs_started += 1
	target.call("begin_grab", player)
	_update_holding()
	Sfx.play("melee_grab", -6.0)
	grabbed.emit(target)
	return true


## Throws the held target forward. Called by attack while holding.
func throw_held() -> bool:
	if _holding == null or not is_instance_valid(_holding):
		_holding = null
		return false
	if stamina < THROW_COST:
		_refuse("stamina")
		return false

	var target := _holding
	_holding = null
	stamina -= THROW_COST
	_regen_delay = STAMINA_REGEN_DELAY
	_emit_stamina()
	var velocity := _forward() * THROW_SPEED + Vector3.UP * THROW_LIFT
	target.call("release_from_grab", velocity)
	throws_made += 1
	Sfx.play("melee_swing", -3.0, 0.78)
	thrown.emit(target)
	return true


## Drops the held target without throwing it.
func drop_held() -> void:
	if _holding == null:
		return
	var target := _holding
	_holding = null
	if is_instance_valid(target):
		target.call("release_from_grab", Vector3.ZERO)
		Sfx.play("melee_grab", -10.0, 0.8)


## Called by damage sources. Returns true when the hit was blocked.
## A block is only valid toward the attacker and while stamina remains; a
## depleted guard breaks and lets the full hit through.
func try_block_hit(source_position: Vector3) -> bool:
	if not _blocking or player == null:
		return false
	var offset := source_position - player.global_position
	offset.y = 0.0
	if offset.length_squared() > 0.0001:
		var facing := _forward()
		if facing.dot(offset.normalized()) < 0.15:
			return false
	if stamina <= 0.0:
		return false

	stamina = maxf(0.0, stamina - BLOCK_HIT_COST)
	_regen_delay = STAMINA_REGEN_DELAY
	_emit_stamina()
	if stamina <= 0.0:
		_blocking = false
		_emit_stamina(true)
		_enter_stagger()
		return false
	return true


## Cancels combat state when the player enters a vehicle or teleports.
func cancel_action() -> void:
	if _holding != null:
		drop_held()
	phase = Phase.IDLE
	_phase_time = 0.0
	_buffered_attack = false
	_blocking = false
	_hit_targets.clear()


## Restores stamina and clears all transient combat state.
## External stamina cost (sprinting). Shares the normal recovery delay so the
## player cannot sprint and punch on two separate budgets.
func drain_stamina(amount: float, delta := 0.0) -> void:
	if amount <= 0.0:
		return
	stamina = maxf(0.0, stamina - amount)
	_regen_delay = maxf(_regen_delay, STAMINA_REGEN_DELAY)
	_drain_stamina_emit(delta if delta > 0.0 else 0.016)


func reset_state() -> void:
	if _holding != null:
		drop_held()
	phase = Phase.IDLE
	_phase_time = 0.0
	_combo_time = 0.0
	combo_index = -1
	_buffered_attack = false
	_blocking = false
	_hit_targets.clear()
	stamina = MAX_STAMINA
	_regen_delay = 0.0
	_emit_stamina(true)


func is_attacking() -> bool:
	return phase == Phase.WINDUP or phase == Phase.ACTIVE or phase == Phase.RECOVERY


## 0–1 progress through the current wind-up, active, or recovery window.
## Animation reads this so hands stay in sync with the actual hit timing.
func phase_progress() -> float:
	if combo_index < 0 or combo_index >= COMBO_COUNT:
		return 0.0
	match phase:
		Phase.WINDUP:
			return clampf(1.0 - _phase_time / float(ATTACK_WINDUP[combo_index]), 0.0, 1.0)
		Phase.ACTIVE:
			return clampf(1.0 - _phase_time / float(ATTACK_ACTIVE[combo_index]), 0.0, 1.0)
		Phase.RECOVERY:
			return clampf(1.0 - _phase_time / float(ATTACK_RECOVERY[combo_index]), 0.0, 1.0)
	return 0.0


func is_blocking() -> bool:
	return _blocking


func is_staggered() -> bool:
	return phase == Phase.STAGGER


func is_holding() -> bool:
	return _holding != null and is_instance_valid(_holding)


func held_target() -> Node3D:
	return _holding


func locks_facing() -> bool:
	return is_attacking() or _blocking or _holding != null


func blocks_jump() -> bool:
	return is_attacking() or _blocking or _holding != null or is_staggered()


func movement_scale() -> float:
	if is_staggered():
		return 0.0
	if is_attacking():
		return MOVEMENT_ATTACK_SCALE
	if _blocking:
		return MOVEMENT_BLOCK_SCALE
	if _holding != null:
		return MOVEMENT_GRAB_SCALE
	return 1.0


func _begin_swing(index: int) -> bool:
	var cost: float = ATTACK_COST[index]
	if stamina < cost:
		_refuse("stamina")
		return false

	stamina -= cost
	_regen_delay = STAMINA_REGEN_DELAY
	_emit_stamina()
	combo_index = index
	_combo_time = COMBO_WINDOW
	_phase_time = float(ATTACK_WINDUP[index])
	phase = Phase.WINDUP
	_buffered_attack = false
	_hit_targets.clear()
	swings_started += 1
	_blocking = false
	_face_camera()
	Sfx.play("melee_swing", -5.0, 0.96 + 0.04 * index)
	swing_started.emit(index)
	return true


func _strike() -> void:
	var started := Time.get_ticks_usec()
	var origin := player.global_position + Vector3.UP * 1.0
	var forward := _forward()
	for node in get_tree().get_nodes_in_group(TARGET_GROUP):
		var target := node as Node3D
		if target == null or not is_instance_valid(target):
			continue
		if _hit_targets.has(target.get_instance_id()):
			continue
		if not target.has_method("take_melee_hit"):
			continue
		var radius := 0.35
		if target.has_method("melee_target_radius"):
			radius = float(target.call("melee_target_radius"))
		if not target_in_arc(origin, forward, target.global_position, ATTACK_RANGE + radius):
			continue
		var hit_point := target.global_position + Vector3.UP * 1.1
		if not _has_line_of_sight(origin, hit_point):
			continue

		var damage: float = ATTACK_DAMAGE[combo_index]
		var impulse := forward * float(ATTACK_KNOCKBACK[combo_index])
		if not bool(target.call("take_melee_hit", damage, impulse, hit_point)):
			continue
		_hit_targets[target.get_instance_id()] = true
		hits_landed += 1
		Sfx.play("melee_hit", -1.0, 0.94 + 0.05 * combo_index)
		_spawn_impact(hit_point, combo_index == COMBO_COUNT - 1)
		hit_landed.emit(target, damage, hit_point)
		_emit_target_health(target)
	last_strike_usec = Time.get_ticks_usec() - started


func _find_grab_target() -> Node3D:
	var origin := player.global_position + Vector3.UP * 1.0
	var forward := _forward()
	var nearest: Node3D = null
	var best := INF
	for node in get_tree().get_nodes_in_group(TARGET_GROUP):
		var target := node as Node3D
		if target == null or not is_instance_valid(target):
			continue
		if not target.has_method("is_grabbable") or not bool(target.is_grabbable()):
			continue
		if not target_in_arc(origin, forward, target.global_position, GRAB_RANGE, GRAB_HALF_ANGLE):
			continue
		var distance := player.global_position.distance_to(target.global_position)
		if distance < best:
			best = distance
			nearest = target
	if nearest == null:
		return null
	if not _has_line_of_sight(origin, nearest.global_position + Vector3.UP * 1.1):
		return null
	return nearest


func _has_line_of_sight(from: Vector3, to: Vector3) -> bool:
	var world := player.get_world_3d()
	if world == null:
		return true
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	var body := player as CollisionObject3D
	if body != null:
		query.exclude = [body.get_rid()]
	var hit := world.direct_space_state.intersect_ray(query)
	return hit.is_empty()


## True when a target centre is inside the horizontal reach and facing cone.
## Pure so tests can verify range and facing without standing up a scene.
static func target_in_arc(
	origin: Vector3,
	forward: Vector3,
	target: Vector3,
	reach: float,
	half_angle := ATTACK_HALF_ANGLE
) -> bool:
	var offset := target - origin
	if absf(offset.y) > VERTICAL_REACH:
		return false
	offset.y = 0.0
	var distance := offset.length()
	if distance > reach:
		return false
	if distance < 0.001:
		return true
	var flat_forward := Vector3(forward.x, 0.0, forward.z)
	if flat_forward.length_squared() < 0.0001:
		return false
	flat_forward = flat_forward.normalized()
	return flat_forward.dot(offset / distance) >= cos(half_angle)


func _forward() -> Vector3:
	if camera_rig != null:
		var forward := -camera_rig.global_basis.z
		forward.y = 0.0
		if forward.length_squared() > 0.0001:
			return forward.normalized()
	return Vector3.FORWARD


func _face_camera() -> void:
	if visual == null:
		return
	var forward := _forward()
	visual.rotation.y = atan2(-forward.x, -forward.z)


func _tick_stamina(delta: float) -> void:
	if _blocking or is_attacking() or _holding != null or is_staggered():
		return
	if _regen_delay > 0.0:
		_regen_delay = maxf(0.0, _regen_delay - delta)
		return
	if stamina >= MAX_STAMINA:
		return
	stamina = minf(MAX_STAMINA, stamina + STAMINA_REGEN_RATE * delta)
	_drain_stamina_emit(delta)


func _drain_stamina_emit(delta: float) -> void:
	_stamina_emit_time -= delta
	if _stamina_emit_time > 0.0:
		return
	_stamina_emit_time = STAMINA_EMIT_INTERVAL
	if absf(stamina - _stamina_last_emitted) >= 0.5:
		_emit_stamina()


func _emit_stamina(force := false) -> void:
	if not force and absf(stamina - _stamina_last_emitted) < 0.01:
		return
	_stamina_last_emitted = stamina
	_stamina_emit_time = STAMINA_EMIT_INTERVAL
	stamina_changed.emit(stamina, MAX_STAMINA)


func _emit_target_health(target: Node3D) -> void:
	if not target.has_method("melee_health") or not target.has_method("melee_max_health"):
		return
	var display_name := "Target"
	if target.has_method("melee_display_name"):
		display_name = str(target.call("melee_display_name"))
	target_health_changed.emit(
		display_name,
		float(target.call("melee_health")),
		float(target.call("melee_max_health"))
	)


func _enter_stagger() -> void:
	phase = Phase.STAGGER
	_phase_time = STAGGER_TIME
	_buffered_attack = false
	guard_breaks += 1
	Sfx.play("error", -8.0, 0.85)
	guard_broken.emit()


func _refuse(reason: String) -> void:
	if _refusal_time > 0.0:
		return
	_refusal_time = REFUSAL_COOLDOWN
	Sfx.play("error", -16.0, 1.05)
	attack_refused.emit(reason)


func _spawn_impact(position: Vector3, heavy: bool) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var root := Node3D.new()
	_fx_serial += 1
	root.name = "MeleeImpact%d" % _fx_serial
	root.add_to_group("melee_effects")

	var mesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.12 if not heavy else 0.18
	sphere.height = sphere.radius * 2.0
	mesh.mesh = sphere

	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(1.0, 0.78, 0.32, 1.0)
	material.emission_enabled = true
	material.emission = Color("#F5C451")
	material.emission_energy_multiplier = 2.5
	mesh.material_override = material
	root.add_child(mesh)

	scene.add_child(root)
	root.global_position = position
	var target_scale := Vector3.ONE * (2.6 if heavy else 1.8)
	var tween := root.create_tween()
	tween.set_parallel(true)
	tween.tween_property(root, "scale", target_scale, 0.18)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.18)
	tween.chain().tween_callback(root.queue_free)


## Restores stamina from a consumable or rest and notifies the HUD once.
func add_stamina(amount: float) -> void:
	if amount <= 0.0:
		return
	stamina = clampf(stamina + amount, 0.0, MAX_STAMINA)
	_regen_delay = 0.0
	_emit_stamina(true)


## Test and screenshot helper: overrides stamina and notifies the HUD.
func debug_set_stamina(value: float) -> void:
	stamina = clampf(value, 0.0, MAX_STAMINA)
	_regen_delay = 0.0
	_emit_stamina(true)
