class_name CoverAgent
extends CharacterBody3D
## Simple cover-seeking actor for E3-4.
##
## The agent does not shoot or fight. `alert()` gives it a threat; it asks
## [CoverQuery] for the best nearby point, runs there, crouches behind low
## cover, and re-queries when the threat moves or the cover stops blocking the
## sight line. With no threat it returns home and idles.
##
## This is the reusable brain future police and armed NPCs will build on.

signal cover_selected
signal cover_reached
signal cover_abandoned
signal home_reached

enum State { IDLE, SEEK, COVER, PINNED, RETURN }

const SPEED := 4.5
const ARRIVE_RADIUS := 0.35
const HOME_RADIUS := 0.5
const QUERY_INTERVAL := 0.55
const COVER_RECHECK := 0.75
const THREAT_EYE_HEIGHT := 1.4
const THREAT_REPOSITION := 2.5
const CROUCH_SCALE := 0.58
const CROUCH_RATE := 8.0
const BODY_LAYER := 64
const SOLID_MASK := 1 | 4 | 8

var state := State.IDLE
var threat: Node3D = null
var cover_point: CoverQuery.CoverPoint = null
var home_position := Vector3.ZERO
var query_count := 0
var covers_reached := 0

var _threat_timeout := 0.0
var _query_timer := 0.0
var _recheck_timer := 0.0
var _last_threat_eye := Vector3.ZERO
var _home_yaw := 0.0
var _crouch := 0.0
var _crouch_target := false
var _visual: Node3D = null
var _label: Label3D = null


func _ready() -> void:
	add_to_group("cover_agents")
	collision_layer = BODY_LAYER
	collision_mask = SOLID_MASK
	floor_snap_length = 0.4
	home_position = global_position
	_home_yaw = rotation.y
	_build_collision()
	_build_visual()


## Starts or refreshes an alert. The timeout lets a demo trainee relax when the
## shooter stops firing; future perception code can refresh it every frame.
func alert(target: Node3D, duration := 6.0) -> void:
	if target == null:
		clear_threat()
		return
	threat = target
	_threat_timeout = maxf(duration, 0.5)
	_last_threat_eye = _threat_eye()
	if state == State.IDLE or state == State.RETURN or state == State.PINNED:
		state = State.SEEK
		cover_point = null
		_query_timer = 0.0


func clear_threat() -> void:
	threat = null
	_threat_timeout = 0.0
	cover_point = null
	if state != State.IDLE:
		_return_home()


func is_in_cover() -> bool:
	return state == State.COVER


func is_crouched() -> bool:
	return _crouch > 0.5


func _physics_process(delta: float) -> void:
	_tick_crouch(delta)

	if state == State.IDLE:
		_tick_idle(delta)
		return
	if threat != null and not is_instance_valid(threat):
		clear_threat()
		return

	if state == State.SEEK or state == State.COVER or state == State.PINNED:
		_threat_timeout = maxf(0.0, _threat_timeout - delta)
		if _threat_timeout <= 0.0:
			clear_threat()
			return

	match state:
		State.SEEK:
			_tick_seek(delta)
		State.COVER:
			_tick_cover(delta)
		State.PINNED:
			_tick_pinned(delta)
		State.RETURN:
			_tick_return(delta)


func _tick_idle(delta: float) -> void:
	velocity = Vector3.ZERO
	rotation.y = lerp_angle(rotation.y, _home_yaw, 2.0 * delta)


func _tick_seek(delta: float) -> void:
	if threat == null:
		_return_home()
		return

	_query_timer = maxf(0.0, _query_timer - delta)
	if cover_point == null or _query_timer <= 0.0:
		_query_timer = QUERY_INTERVAL
		_find_cover()

	if cover_point == null:
		_pin_down()
		return

	var to_target := cover_point.position - global_position
	to_target.y = 0.0
	if to_target.length() <= ARRIVE_RADIUS:
		velocity = Vector3.ZERO
		state = State.COVER
		covers_reached += 1
		_recheck_timer = COVER_RECHECK
		_set_crouched(not cover_point.high)
		_face_threat()
		cover_reached.emit()
		return

	var direction := to_target.normalized()
	velocity.x = direction.x * SPEED
	velocity.z = direction.z * SPEED
	velocity.y = 0.0
	move_and_slide()
	rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), 10.0 * delta)


func _tick_cover(delta: float) -> void:
	velocity = Vector3.ZERO
	_set_crouched(not cover_point.high)
	_face_threat()

	_recheck_timer = maxf(0.0, _recheck_timer - delta)
	if _recheck_timer > 0.0:
		return
	_recheck_timer = COVER_RECHECK
	if threat == null:
		_return_home()
		return

	var eye := _threat_eye()
	var space := get_world_3d().direct_space_state
	var moved := eye.distance_to(_last_threat_eye) > THREAT_REPOSITION
	if moved or not CoverQuery.is_protected(space, eye, cover_point.position, cover_point.high):
		_last_threat_eye = eye
		_find_cover()
		if cover_point == null:
			_pin_down()
		elif cover_point.position.distance_to(global_position) > ARRIVE_RADIUS:
			state = State.SEEK
			_query_timer = QUERY_INTERVAL
		cover_abandoned.emit()


func _tick_pinned(delta: float) -> void:
	velocity = Vector3.ZERO
	_set_crouched(true)
	_face_threat()

	_query_timer = maxf(0.0, _query_timer - delta)
	if _query_timer > 0.0:
		return
	_query_timer = QUERY_INTERVAL
	_find_cover()
	if cover_point != null:
		state = State.SEEK


func _tick_return(delta: float) -> void:
	var to_home := home_position - global_position
	to_home.y = 0.0
	if to_home.length() <= HOME_RADIUS:
		global_position = home_position
		velocity = Vector3.ZERO
		state = State.IDLE
		_set_crouched(false)
		rotation.y = _home_yaw
		home_reached.emit()
		return

	var direction := to_home.normalized()
	velocity.x = direction.x * SPEED
	velocity.z = direction.z * SPEED
	velocity.y = 0.0
	move_and_slide()
	rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), 10.0 * delta)


func _find_cover() -> void:
	if threat == null:
		cover_point = null
		return
	query_count += 1
	cover_point = CoverQuery.find_best(
		get_world_3d().direct_space_state,
		global_position,
		_threat_eye()
	)
	if cover_point != null:
		cover_selected.emit()


func _pin_down() -> void:
	state = State.PINNED
	velocity = Vector3.ZERO
	_set_crouched(true)
	_face_threat()
	_query_timer = QUERY_INTERVAL


func _return_home() -> void:
	cover_point = null
	state = State.RETURN
	velocity = Vector3.ZERO
	_set_crouched(false)


func _threat_eye() -> Vector3:
	if threat == null:
		return global_position + Vector3.UP * THREAT_EYE_HEIGHT
	return threat.global_position + Vector3.UP * THREAT_EYE_HEIGHT


func _face_threat() -> void:
	if threat == null:
		return
	var direction := threat.global_position - global_position
	direction.y = 0.0
	if direction.length_squared() > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), 12.0 * _physics_delta())


func _physics_delta() -> float:
	return get_physics_process_delta_time()


func _set_crouched(value: bool) -> void:
	_crouch_target = value


func _tick_crouch(delta: float) -> void:
	var target := 1.0 if _crouch_target else 0.0
	_crouch = move_toward(_crouch, target, CROUCH_RATE * delta)
	if _visual != null:
		_visual.scale.y = lerpf(1.0, CROUCH_SCALE, _crouch)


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

	var coat := StandardMaterial3D.new()
	coat.albedo_color = Color("#2C4C58")
	coat.roughness = 0.85

	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.3
	capsule.height = 1.1
	body.mesh = capsule
	body.material_override = coat
	body.position.y = 0.55
	_visual.add_child(body)

	var head_material := StandardMaterial3D.new()
	head_material.albedo_color = Color("#B78B6D")
	head_material.roughness = 0.8

	var head := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.2
	sphere.height = 0.4
	head.mesh = sphere
	head.material_override = head_material
	head.position.y = 1.28
	_visual.add_child(head)

	var vest_material := StandardMaterial3D.new()
	vest_material.albedo_color = Color("#F5C451")
	vest_material.emission_enabled = true
	vest_material.emission = Color("#F5C451")
	vest_material.emission_energy_multiplier = 0.45

	var vest := MeshInstance3D.new()
	var vest_mesh := BoxMesh.new()
	vest_mesh.size = Vector3(0.5, 0.42, 0.2)
	vest.mesh = vest_mesh
	vest.material_override = vest_material
	vest.position = Vector3(0, 0.82, -0.2)
	_visual.add_child(vest)

	_label = Label3D.new()
	_label.text = "COVER TRAINEE"
	_label.font_size = 28
	_label.pixel_size = 0.005
	_label.outline_size = 7
	_label.modulate = Color("#F5C451")
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position.y = 1.95
	add_child(_label)
