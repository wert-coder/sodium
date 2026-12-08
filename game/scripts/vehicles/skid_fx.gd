class_name SkidFx
extends Node3D
## World-space tyre marks and smoke for the driven sedan.
##
## Marks live in one MultiMesh ring buffer so a long handbrake slide adds no
## nodes. Smoke is a small capped pool of short-lived billboards. The node is
## top-level under the car, so the body can drive away while the marks stay on
## the road behind it.

const MARK_INSTANCES := 192
const MARK_INTERVAL := 0.045
const SMOKE_INTERVAL := 0.055
const MAX_SMOKE := 36
const MARK_START_LEVEL := 0.15
const SMOKE_START_LEVEL := 0.30
const MARK_WIDTH := 0.16
const MARK_LENGTH := 0.36

var _marks: MultiMeshInstance3D = null
var _mark_index := 0
var _mark_count := 0
var _mark_timer := 0.0
var _smoke_timer := 0.0
var _level := 0.0
var _last_contacts: Dictionary = {}
var _smoke: Array[MeshInstance3D] = []
var _smoke_mesh: QuadMesh = null
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_rng.seed = 20261208
	_build_marks()
	_build_smoke()


func _build_marks() -> void:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.instance_count = MARK_INSTANCES
	multimesh.visible_instance_count = 0
	var slab := BoxMesh.new()
	slab.size = Vector3(MARK_WIDTH, 0.02, MARK_LENGTH)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.04, 0.04, 0.045, 0.55)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 1.0
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	slab.material = material
	multimesh.mesh = slab
	_marks = MultiMeshInstance3D.new()
	_marks.name = "SkidMarks"
	_marks.multimesh = multimesh
	_marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_marks)


func _build_smoke() -> void:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1.0, 1.0, 1.0, 0.30))
	gradient.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 64
	texture.height = 64
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	var material := StandardMaterial3D.new()
	material.albedo_texture = texture
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_smoke_mesh = QuadMesh.new()
	_smoke_mesh.size = Vector2.ONE
	_smoke_mesh.material = material


## Called by [Car] every physics step. `contacts` are the rear tyre contact
## points in world space, `yaw` is the body heading, and `delta` is the physics
## step. Marks and smoke are emitted on fixed intervals so the result does not
## depend on frame rate.
func update_skid(
	level: float,
	contacts: Array[Vector3],
	yaw: float,
	delta: float
) -> void:
	_level = lerpf(_level, clampf(level, 0.0, 1.0), clampf(12.0 * delta, 0.0, 1.0))
	if contacts.is_empty() or _level < MARK_START_LEVEL:
		_last_contacts.clear()
		return
	_mark_timer += delta * (0.55 + _level * 2.0)
	while _mark_timer >= MARK_INTERVAL:
		_mark_timer -= MARK_INTERVAL
		for index in contacts.size():
			var point: Vector3 = contacts[index]
			var direction := Vector3(0.0, 0.0, -1.0).rotated(Vector3.UP, yaw)
			if _last_contacts.has(index):
				var travel: Vector3 = point - (_last_contacts[index] as Vector3)
				travel.y = 0.0
				if travel.length() > 0.01:
					direction = travel.normalized()
			_last_contacts[index] = point
			_add_mark(point, direction)
	if _level < SMOKE_START_LEVEL:
		return
	_smoke_timer += delta
	while _smoke_timer >= SMOKE_INTERVAL:
		_smoke_timer -= SMOKE_INTERVAL
		for point in contacts:
			if _live_smoke_count() >= MAX_SMOKE:
				break
			_spawn_smoke(point)


func _add_mark(point: Vector3, direction: Vector3) -> void:
	if _marks == null or _marks.multimesh == null:
		return
	var basis := Basis(Vector3.UP, atan2(direction.x, direction.z))
	basis = basis.scaled(Vector3(1.0, 1.0, 0.72 + _level * 0.65))
	var transform := Transform3D(basis, point + Vector3.UP * 0.012)
	_marks.multimesh.set_instance_transform(_mark_index, transform)
	_mark_index = (_mark_index + 1) % MARK_INSTANCES
	_mark_count = mini(_mark_count + 1, MARK_INSTANCES)
	_marks.multimesh.visible_instance_count = _mark_count


func _spawn_smoke(point: Vector3) -> void:
	if _smoke_mesh == null:
		return
	var puff := MeshInstance3D.new()
	puff.name = "SkidSmoke"
	puff.mesh = _smoke_mesh
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(puff)
	puff.global_position = point + Vector3.UP * (0.12 + _rng.randf() * 0.08)
	var drift := Vector3(
		_rng.randf_range(-0.35, 0.35),
		_rng.randf_range(0.22, 0.52),
		_rng.randf_range(-0.35, 0.35)
	)
	puff.scale = Vector3.ONE * _rng.randf_range(0.16, 0.24)
	var tween := puff.create_tween()
	tween.set_parallel(true)
	tween.tween_property(puff, "global_position", puff.global_position + drift, 0.55)
	tween.tween_property(
		puff,
		"scale",
		Vector3.ONE * _rng.randf_range(0.6, 0.82),
		0.55
	).set_ease(Tween.EASE_OUT)
	tween.tween_property(puff, "transparency", 1.0, 0.55)
	tween.chain().tween_callback(puff.queue_free)
	_smoke.append(puff)


func _live_smoke_count() -> int:
	var live := 0
	for index in range(_smoke.size() - 1, -1, -1):
		if is_instance_valid(_smoke[index]):
			live += 1
		else:
			_smoke.remove_at(index)
	return live


func reset() -> void:
	if _marks != null and _marks.multimesh != null:
		_marks.multimesh.visible_instance_count = 0
	_mark_index = 0
	_mark_count = 0
	_mark_timer = 0.0
	_smoke_timer = 0.0
	_level = 0.0
	_last_contacts.clear()
	for puff in _smoke:
		if is_instance_valid(puff):
			puff.queue_free()
	_smoke.clear()


func mark_count() -> int:
	return _mark_count


func smoke_count() -> int:
	return _live_smoke_count()


func skid_level() -> float:
	return _level
