class_name EngineSmoke
extends Node3D
## Bonnet smoke for a damaged engine.
##
## One CPU particle emitter covers both the light steam that starts around 46%
## condition and the dark plume that warns of a stall. The node is created
## lazily by [Vehicle] only after a hard hit, so the 31 parked and ambient cars
## in the opening scene pay nothing. Particles are emitted in world space so the
## plume trails the car instead of sticking to the bonnet.

const AMOUNT := 26
const PUFF_SIZE := 0.86
const LIGHT_COLOR := Color(0.72, 0.72, 0.70, 0.30)
const HEAVY_COLOR := Color(0.20, 0.19, 0.18, 0.58)
const BURST_SECONDS := 0.65

var _particles: CPUParticles3D = null
var _level := 0.0
var _ratio := 0.0
var _active := false
var _burst := 0.0


func _ready() -> void:
	_build()


func _process(delta: float) -> void:
	if _burst <= 0.0:
		return
	_burst = maxf(0.0, _burst - delta)
	_apply_emission()


## Continuous damage smoke. `active` is false while nobody is driving, so a
## parked car does not keep puffing; an impact burst still finishes.
func set_level(level: float, active: bool) -> void:
	_level = clampf(level, 0.0, 1.0)
	_active = active
	_apply_emission()


## A hard hit puffs the bonnet even before continuous smoke begins.
func burst(strength: float) -> void:
	_burst = maxf(_burst, clampf(strength / 22.0, 0.35, 1.0))
	_apply_emission()


func level() -> float:
	return _level


func is_emitting() -> bool:
	return _particles != null and _particles.emitting


## Fully clears the plume, including a burst that has not decayed yet. Used by
## garage repair and by a wreck so no puff outlives the engine.
func clear() -> void:
	_level = 0.0
	_active = false
	_burst = 0.0
	_apply_emission()


func particle_ratio() -> float:
	return _ratio


func _apply_emission() -> void:
	if _particles == null:
		return
	var live := maxf(_level if _active else 0.0, _burst)
	_ratio = lerpf(0.35, 1.0, live)
	_particles.emitting = live > 0.03
	var next_amount := maxi(2, roundi(AMOUNT * _ratio))
	if _particles.amount != next_amount:
		_particles.amount = next_amount
	_particles.color = LIGHT_COLOR.lerp(HEAVY_COLOR, clampf(_level, 0.0, 1.0))


func _build() -> void:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1.0, 1.0, 1.0, 0.42))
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
	material.vertex_color_use_as_albedo = true

	var puff := QuadMesh.new()
	puff.size = Vector2(PUFF_SIZE, PUFF_SIZE)
	puff.material = material

	_particles = CPUParticles3D.new()
	_particles.name = "Puffs"
	_particles.amount = AMOUNT
	_particles.lifetime = 1.9
	_particles.preprocess = 0.8
	_particles.local_coords = false
	_particles.emitting = false
	_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_particles.emission_sphere_radius = 0.22
	_particles.direction = Vector3(0.0, 1.0, 0.32)
	_particles.spread = 24.0
	_particles.gravity = Vector3(0.0, 0.42, 0.0)
	_particles.initial_velocity_min = 0.28
	_particles.initial_velocity_max = 0.72
	_particles.damping_min = 0.2
	_particles.damping_max = 0.5
	_particles.scale_amount_min = 0.55
	_particles.scale_amount_max = 1.1
	_particles.color = LIGHT_COLOR
	_particles.mesh = puff
	_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_particles.visibility_aabb = AABB(Vector3(-5.0, -1.0, -5.0), Vector3(10.0, 7.0, 10.0))
	add_child(_particles)
