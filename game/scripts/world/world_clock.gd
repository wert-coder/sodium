class_name WorldClock
extends Node
## Time-of-day and weather director.
##
## One accelerated clock drives the celestial light, sky shader, fog, exposure,
## window glow, street lamps, rain, wet streets, thunder, and the HUD readout.
## It lives in the main scene so every streamed cell and future shop schedule
## samples the same time.

signal time_changed(hour: float)
signal weather_changed(state: String)

const SKY_SHADER := preload("res://assets/materials/world/sky_cycle.gdshader")

## One real second is one game minute, so a full day lasts 24 real minutes.
const MINUTES_PER_SECOND := 1.0
const START_HOUR := 21.5
const WEATHER_LABELS := {
	"clear": "CLEAR",
	"overcast": "OVERCAST",
	"rain": "RAIN",
	"storm": "STORM",
	"fog": "FOG",
}
const WEATHER_RAIN := {
	"clear": 0.0,
	"overcast": 0.03,
	"rain": 0.82,
	"storm": 1.0,
	"fog": 0.0,
}
const WEATHER_WET := {
	"clear": 0.0,
	"overcast": 0.16,
	"rain": 0.74,
	"storm": 0.95,
	"fog": 0.30,
}
const WEATHER_CLOUD := {
	"clear": 0.18,
	"overcast": 0.82,
	"rain": 0.94,
	"storm": 1.0,
	"fog": 0.56,
}
const WEATHER_SUN := {
	"clear": 1.0,
	"overcast": 0.48,
	"rain": 0.22,
	"storm": 0.08,
	"fog": 0.34,
}
const WEATHER_FOG := {
	"clear": 0.0012,
	"overcast": 0.0018,
	"rain": 0.0032,
	"storm": 0.0046,
	"fog": 0.0062,
}

var hour := START_HOUR
var weather := "clear"
var rain_intensity := 0.0
## Development probe hook: the rain particle field can be disabled to measure
## its fill-rate cost without changing the weather or wet-road state.
var rain_fx_enabled := true
var wetness := 0.0
var night_factor := 1.0
var window_glow := 1.0
var time_scale := 1.0

var _environment: Environment = null
var _sun: DirectionalLight3D = null
var _fill: DirectionalLight3D = null
var _sky_material: ShaderMaterial = null
var _player: Node3D = null
var _hud: HUD = null
var _rain: GPUParticles3D = null
var _weather_timer := 140.0
var _light_time := 0.0
var _flicker_time := 0.0
var _artificial := 1.0
var _flicker_lights: Array[OmniLight3D] = []
var _hud_time := 0.0
var _sky_time := 0.0
var _wet_timer := 0.0
var _wet_applied := -1.0
var _flash := 0.0
var _flash_timer := 0.0
var _thunder_delay := -1.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group("world_clock")
	_rng.seed = 0x5A17E
	# Shader globals must be registered before a material references one, or
	# Godot strips the uniform and warns every time the clock sets it.
	if not RenderingServer.global_shader_parameter_get_list().has("world_window_glow"):
		RenderingServer.global_shader_parameter_add(
			"world_window_glow", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0
		)


## Builds the dynamic sky used by the environment. Main owns the sky resource
## so the clock can update its shader without reaching through the environment.
func build_sky(panorama: Texture2D) -> Sky:
	_sky_material = ShaderMaterial.new()
	_sky_material.shader = SKY_SHADER
	_sky_material.set_shader_parameter("panorama", panorama)
	var sky := Sky.new()
	sky.sky_material = _sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	return sky


func bind_environment(
	environment: Environment,
	sun: DirectionalLight3D,
	fill: DirectionalLight3D
) -> void:
	_environment = environment
	_sun = sun
	_fill = fill
	_apply_lighting()
	_apply_sky()
	_apply_wetness(true)


## The rain field follows the player but its volume is authored once.
func attach_player(player: Node3D) -> void:
	_player = player
	_build_rain()
	if _hud != null:
		_hud.set_clock(hour, WEATHER_LABELS[weather])
		_hud.set_weather(WEATHER_LABELS[weather], weather)


func attach_hud(hud: HUD) -> void:
	_hud = hud
	if _hud != null:
		_hud.set_clock(hour, WEATHER_LABELS[weather])
		_hud.set_weather(WEATHER_LABELS[weather], weather)


func _process(delta: float) -> void:
	_advance_time(delta)
	_advance_weather(delta)
	_apply_lighting()
	_sky_time -= delta
	if _sky_time <= 0.0:
		_sky_time = 0.1
		_apply_sky()
	_update_rain(delta)
	_update_hud(delta)


func _advance_time(delta: float) -> void:
	var previous_hour := hour
	hour = fposmod(hour + delta * time_scale * MINUTES_PER_SECOND / 60.0, 24.0)
	if absf(hour - previous_hour) > 0.0001:
		time_changed.emit(hour)


func _advance_weather(delta: float) -> void:
	_weather_timer -= delta
	if _weather_timer <= 0.0:
		_weather_timer = _rng.randf_range(100.0, 220.0)
		_choose_next_weather()

	var target_rain: float = WEATHER_RAIN[weather]
	var target_wet: float = WEATHER_WET[weather]
	rain_intensity = move_toward(rain_intensity, target_rain, delta * 0.16)
	var dry_rate := 0.035 if target_wet < wetness else 0.13
	wetness = move_toward(wetness, target_wet, delta * dry_rate)

	# Surface materials are shared city-wide. Re-tinting them every 0.23 s through
	# a rain ramp is wasted work, so batch the visual update at 3 Hz while the
	# conditional wetness value the car and puddles read stays exact per frame.
	_wet_timer -= delta
	if _wet_timer <= 0.0 and absf(wetness - _wet_applied) > 0.012:
		_wet_timer = 0.34
		_apply_wetness(false)

	# Storms flash a few times a minute, with the thunder arriving after the
	# light by the distance the sound would take to travel.
	if weather == "storm" and rain_intensity > 0.55:
		_flash_timer -= delta
		if _flash_timer <= 0.0:
			_flash_timer = _rng.randf_range(4.5, 11.5)
			_flash = 1.0
			_thunder_delay = _rng.randf_range(0.35, 1.4)
	else:
		_flash_timer = maxf(0.0, _flash_timer - delta)
	_flash = maxf(0.0, _flash - delta * 3.2)
	if _thunder_delay > 0.0:
		_thunder_delay -= delta
		if _thunder_delay <= 0.0:
			_thunder_delay = -1.0
			# Thunder arrives from a random bearing, so a storm reads as a
			# sequence of distant strikes instead of a sound at the player.
			if _player != null:
				var bearing := _rng.randf_range(-PI, PI)
				var distance := _rng.randf_range(70.0, 150.0)
				var strike := _player.global_position + Vector3(
					cos(bearing) * distance, 0.0, sin(bearing) * distance
				)
				Sfx.play_at(
					"thunder",
					strike,
					-6.0,
					_rng.randf_range(0.86, 1.08),
					420.0,
					70.0,
					"Ambience"
				)
			else:
				Sfx.play("thunder", -4.0, _rng.randf_range(0.86, 1.08))


func _choose_next_weather() -> void:
	var roll := _rng.randf()
	var next := weather
	match weather:
		"clear":
			next = "overcast" if roll < 0.48 else ("rain" if roll < 0.74 else ("fog" if roll < 0.9 else "clear"))
		"overcast":
			next = "rain" if roll < 0.42 else ("clear" if roll < 0.7 else ("storm" if roll < 0.86 else "fog"))
		"rain":
			next = "overcast" if roll < 0.42 else ("storm" if roll < 0.62 else ("clear" if roll < 0.88 else "rain"))
		"storm":
			next = "rain" if roll < 0.62 else "overcast"
		"fog":
			next = "clear" if roll < 0.42 else ("overcast" if roll < 0.82 else "rain")
	if next != weather:
		set_weather(next)


func set_weather(state: String, immediate := false) -> void:
	if not WEATHER_LABELS.has(state):
		return
	if immediate:
		weather = state
		rain_intensity = WEATHER_RAIN[state]
		wetness = WEATHER_WET[state]
		_apply_wetness(true)
	else:
		weather = state
	_weather_timer = _rng.randf_range(100.0, 220.0)
	weather_changed.emit(state)
	if _hud != null:
		_hud.set_weather(WEATHER_LABELS[state], state)
	if _rain != null:
		_rain.visible = rain_intensity > 0.01
		_rain.emitting = rain_intensity > 0.01


## Jumps the clock without changing the weather cycle. Used by saves, tests,
## and screenshot scenarios.
func set_hour(value: float, immediate := false) -> void:
	hour = fposmod(value, 24.0)
	time_changed.emit(hour)
	if immediate:
		_light_time = 0.0
		_apply_lighting()
		_apply_sky()
		_update_hud(1.0)


func add_hours(amount: float) -> void:
	set_hour(hour + amount, true)


func phase_name() -> String:
	if hour >= 5.0 and hour < 8.0:
		return "DAWN"
	if hour >= 8.0 and hour < 17.0:
		return "DAY"
	if hour >= 17.0 and hour < 20.0:
		return "DUSK"
	return "NIGHT"


func time_text() -> String:
	return "%02d:%02d" % [int(hour), int(fmod(hour, 1.0) * 60.0)]


func weather_text() -> String:
	return WEATHER_LABELS[weather]


func _celestial_direction() -> Vector3:
	# East at 06:00, high south at noon, west at 18:00. A shallow z tilt keeps
	# the light from passing exactly through the street grid axis at noon.
	var solar := (hour - 6.0) / 12.0 * PI
	return Vector3(cos(solar), sin(solar), -0.32).normalized()


func _moon_direction(sun_direction: Vector3) -> Vector3:
	return Vector3(-sun_direction.x, -sun_direction.y, sun_direction.z * 0.6 + 0.28).normalized()


func _apply_lighting() -> void:
	if _sun == null or _environment == null:
		return
	var sun_direction := _celestial_direction()
	var sun_height := sun_direction.y
	# The visual day ramps earlier than the sun's geometric horizon so dawn and
	# dusk read as a lit city in a street canyon, not a switched-off night.
	var day := smoothstep(-0.22, 0.10, sun_height)
	var twilight := clampf(1.0 - absf(sun_height) * 5.0, 0.0, 1.0) * clampf(1.0 - smoothstep(0.3, 0.55, absf(sun_height)), 0.0, 1.0)
	night_factor = 1.0 - smoothstep(-0.14, 0.04, sun_height)
	# Windows and street lamps follow occupancy, not the sky: they stay on
	# through early dawn and switch on before the last light leaves the street.
	var artificial := 1.0 - smoothstep(0.0, 0.20, sun_height)
	var sun_scale: float = WEATHER_SUN[weather]
	var moon_direction := _moon_direction(sun_direction)

	var celestial := sun_direction
	var sun_energy := 0.0
	var sun_color := Color("#FFB36B").lerp(Color("#FFF1DC"), smoothstep(0.05, 0.4, sun_height))
	if sun_height > -0.04:
		sun_energy = (0.08 + 1.55 * smoothstep(0.0, 0.45, sun_height)) * sun_scale
		celestial = sun_direction
	else:
		# A city never goes fully black: the moon plus the accumulated glow of
		# windows, lamps, and signs keeps pavements and faces readable at 1080p.
		sun_energy = 0.24 * night_factor * (1.0 - rain_intensity * 0.5)
		sun_color = Color("#AFC4F0")
		celestial = moon_direction

	if _sun != null:
		_sun.light_color = sun_color
		_sun.light_energy = sun_energy
		_sun.visible = sun_energy > 0.015
		var up := Vector3.UP if absf(celestial.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
		_sun.look_at(_sun.global_position - celestial, up)

	if _fill != null:
		_fill.light_energy = lerpf(0.46, 0.30, day) + twilight * 0.06 + rain_intensity * 0.06
		_fill.light_color = Color("#7C8CA8").lerp(Color("#52698F"), day)
		_fill.visible = _fill.light_energy > 0.01

	var fog_color := Color("#232D40").lerp(Color("#A7B5C6"), day)
	fog_color = fog_color.lerp(Color("#D08A63"), twilight * 0.42)
	fog_color = fog_color.lerp(Color("#555E6B"), rain_intensity * 0.55)
	_environment.fog_light_color = fog_color
	_environment.fog_light_energy = lerpf(0.50, 0.78, day) * (1.0 + rain_intensity * 0.24)
	_environment.fog_density = lerpf(0.0010, 0.0014, day) + float(WEATHER_FOG[weather]) * 0.55
	_environment.fog_sky_affect = lerpf(0.10, 0.22, day) + rain_intensity * 0.18
	_environment.background_energy_multiplier = (lerpf(0.62, 0.86, day) + twilight * 0.08) * (1.0 - rain_intensity * 0.16)
	_environment.ambient_light_energy = (lerpf(0.94, 0.72, day) + twilight * 0.22) * (1.0 - rain_intensity * 0.16)
	_environment.tonemap_exposure = lerpf(1.18, 0.98, day) + rain_intensity * 0.04
	_environment.glow_intensity = lerpf(0.56, 0.16, day)

	_light_time -= get_process_delta_time()
	if _light_time <= 0.0:
		_light_time = 0.5
		_apply_city_lights(artificial)
		window_glow = lerpf(0.14, 1.0, artificial)
		RenderingServer.global_shader_parameter_set("world_window_glow", window_glow)
	# Flickering sodium lamps refresh faster than the sky cadence, but only the
	# handful of flicker fixtures are touched between the full group scans.
	_flicker_time -= get_process_delta_time()
	if _flicker_time <= 0.0:
		_flicker_time = 0.1
		_apply_flicker()


func _apply_sky() -> void:
	if _sky_material == null or _environment == null:
		return
	var sun_direction := _celestial_direction()
	var moon_direction := _moon_direction(sun_direction)
	var sun_height := sun_direction.y
	var day := smoothstep(-0.22, 0.10, sun_height)
	var twilight := clampf(1.0 - absf(sun_height) * 5.0, 0.0, 1.0)
	var sun_scale: float = WEATHER_SUN[weather]

	var zenith := Color("#050812").lerp(Color("#4779B3"), day)
	zenith = zenith.lerp(Color("#272540"), twilight * 0.5)
	var horizon := Color("#141C2E").lerp(Color("#BCCBD9"), day)
	horizon = horizon.lerp(Color("#D9855E"), twilight * 0.52)
	var ground := Color("#05060A").lerp(Color("#2C3138"), day)
	var cloud := Color("#27303F").lerp(Color("#C8D3DE"), day)
	cloud = cloud.lerp(Color("#4A525E"), rain_intensity * 0.75)

	var cloud_amount: float = lerpf(0.18, 1.0, float(WEATHER_CLOUD[weather]))
	var sun_uniform := smoothstep(-0.03, 0.06, sun_height) * (0.55 + day * 0.95) * sun_scale
	var moon_uniform := night_factor * 0.55 * (1.0 - rain_intensity * 0.7)

	_sky_material.set_shader_parameter("zenith_color", zenith)
	_sky_material.set_shader_parameter("horizon_color", horizon)
	_sky_material.set_shader_parameter("ground_color", ground)
	_sky_material.set_shader_parameter("cloud_color", cloud)
	_sky_material.set_shader_parameter("cloud_amount", cloud_amount)
	_sky_material.set_shader_parameter("sun_color", Color("#FFD9A6").lerp(Color("#FFF4DE"), day))
	_sky_material.set_shader_parameter("sun_direction", sun_direction)
	_sky_material.set_shader_parameter("sun_energy", sun_uniform)
	_sky_material.set_shader_parameter("moon_direction", moon_direction)
	_sky_material.set_shader_parameter("moon_energy", moon_uniform)
	_sky_material.set_shader_parameter("night_amount", night_factor)
	_sky_material.set_shader_parameter("star_amount", night_factor)
	_sky_material.set_shader_parameter("panorama_energy", lerpf(0.52, 0.16, day) * (1.0 - rain_intensity * 0.2))
	_sky_material.set_shader_parameter("panorama_mix", lerpf(0.9, 0.10, day))
	_sky_material.set_shader_parameter("panorama_tint", Color.WHITE.lerp(Color(0.88, 0.94, 1.0), day))
	_sky_material.set_shader_parameter("flash", _flash * 0.32)


func _apply_city_lights(factor: float) -> void:
	_artificial = factor
	_flicker_lights.clear()
	var lights := get_tree().get_nodes_in_group("city_lights")
	for node in lights:
		var light := node as OmniLight3D
		if light == null:
			continue
		var base := float(light.get_meta("base_energy", light.light_energy))
		var disabled := bool(light.get_meta("user_disabled", false))
		var broken := bool(light.get_meta("broken", false))
		if bool(light.get_meta("flicker", false)) and not broken:
			_flicker_lights.append(light)
		var energy := 0.0 if disabled or broken else base * factor
		light.light_energy = energy
		light.visible = factor > 0.02 and not disabled and not broken
		var material := light.get_meta("fixture_material") as StandardMaterial3D
		var base_emission := float(light.get_meta("fixture_emission", 0.0))
		var glow := 0.0
		if not disabled and not broken:
			glow = base_emission * maxf(factor, 0.12)
		if material != null:
			material.emission_energy_multiplier = glow
		_set_fixture_glow(light, glow)
	# Decorative streetlight heads carry no OmniLight. They share the cell's
	# practical fixture batch, whose custom data holds a glow per instance.
	for node in get_tree().get_nodes_in_group("city_fixture_batches"):
		var batch := node as MultiMeshInstance3D
		if batch == null or batch.multimesh == null:
			continue
		var decorative := batch.get_meta("decorative_indices", []) as Array
		if not decorative.is_empty():
			var glow := (
				float(batch.get_meta("decorative_emission", 1.35))
				* maxf(factor, 0.0)
			)
			for raw in decorative:
				var index := int(raw)
				if index < 0 or index >= batch.multimesh.instance_count:
					continue
				var state := batch.multimesh.get_instance_custom_data(index)
				state.r = glow
				batch.multimesh.set_instance_custom_data(index, state)
		# Decorative batches are driven entirely by per-instance custom data;
		# they carry no shared material that needs an emission update.
		if batch.has_meta("lit_material"):
			var fixture_material := batch.get_meta("lit_material") as StandardMaterial3D
			if fixture_material != null:
				fixture_material.emission_energy_multiplier = (
					float(batch.get_meta("fixture_emission", 1.35))
					* maxf(factor, 0.0)
				)
	# Paint the current flicker phase immediately so a 0.5 s tick never shows
	# a stuttering fixture at full output.
	_apply_flicker()


## Deterministic per-pole phase with occasional short dropouts. Only the cached
## flicker fixtures are written, so this can run at 10 Hz without rescanning the
## city-light group or disturbing steady practicals.
func _apply_flicker() -> void:
	if _artificial <= 0.05:
		return
	var now := float(Time.get_ticks_msec()) * 0.001
	for light in _flicker_lights:
		if not is_instance_valid(light):
			continue
		if bool(light.get_meta("user_disabled", false)) \
				or bool(light.get_meta("broken", false)):
			continue
		var base := float(light.get_meta("base_energy", light.light_energy))
		var seed_value := float(light.get_meta("flicker_seed", 0.0))
		var pulse := 0.5 + 0.5 * sin(now * 9.0 + seed_value)
		var dropout := fposmod(now + seed_value * 0.13, 6.0) < 0.16
		var scale := 0.0 if dropout else lerpf(0.45, 1.0, pulse)
		light.light_energy = base * _artificial * scale
		light.visible = scale > 0.02
		var material := light.get_meta("fixture_material") as StandardMaterial3D
		if material != null:
			var base_emission := float(light.get_meta("fixture_emission", 0.0))
			var glow := base_emission * scale * maxf(_artificial, 0.12)
			material.emission_energy_multiplier = glow
			_set_fixture_glow(light, glow)


## Batched practical heads carry their emission in per-instance custom data.
## Lamps that still own a standalone mesh simply have no fixture_batch meta.
func _set_fixture_glow(light: OmniLight3D, glow: float) -> void:
	# Most practicals use their own mesh instead of a cell fixture batch.
	# Godot 4.7 logs a missing-meta error when the caller passes a null
	# default, so check for the key before reading it.
	if not light.has_meta("fixture_batch"):
		return
	var batch := light.get_meta("fixture_batch") as MultiMesh
	if batch == null:
		return
	if not light.has_meta("fixture_instance"):
		return
	var index := int(light.get_meta("fixture_instance"))
	if index < 0 or index >= batch.instance_count:
		return
	var state := batch.get_instance_custom_data(index)
	state.r = glow
	batch.set_instance_custom_data(index, state)


func _apply_wetness(force: bool) -> void:
	if not force and absf(wetness - _wet_applied) < 0.008:
		return
	_wet_applied = wetness
	WorldMaterials.apply_wetness(wetness)


func _build_rain() -> void:
	if _rain != null or _player == null:
		return
	_rain = GPUParticles3D.new()
	_rain.name = "RainField"
	_rain.amount = 2600
	_rain.lifetime = 0.95
	_rain.preprocess = 0.8
	_rain.visibility_aabb = AABB(Vector3(-24, -22, -24), Vector3(48, 46, 48))
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(18.0, 1.2, 18.0)
	process.direction = Vector3(0.14, -1.0, 0.05)
	process.spread = 3.0
	process.initial_velocity_min = 20.0
	process.initial_velocity_max = 27.0
	process.gravity = Vector3(0.0, -9.8, 0.0)
	process.scale_min = 0.7
	process.scale_max = 1.5
	_rain.process_material = process

	var quad := QuadMesh.new()
	quad.size = Vector2(0.020, 0.50)
	var drop := StandardMaterial3D.new()
	drop.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop.albedo_color = Color(0.66, 0.76, 0.92, 0.30)
	drop.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	drop.billboard_keep_scale = true
	drop.cull_mode = BaseMaterial3D.CULL_DISABLED
	drop.disable_receive_shadows = true
	quad.material = drop
	_rain.draw_pass_1 = quad
	_rain.emitting = false
	_rain.visible = false
	add_child(_rain)


func _update_rain(_delta: float) -> void:
	if _rain == null or _player == null:
		return
	_rain.global_position = _player.global_position + Vector3(0.0, 12.0, 0.0)
	var active := rain_fx_enabled and rain_intensity > 0.01
	_rain.visible = active
	_rain.emitting = active
	_rain.amount_ratio = clampf(rain_intensity, 0.0, 1.0)


func _update_hud(delta: float) -> void:
	_hud_time -= delta
	if _hud_time > 0.0 or _hud == null:
		return
	_hud_time = 0.25
	_hud.set_clock(hour, WEATHER_LABELS[weather])


func get_save_data() -> Dictionary:
	return {
		"hour": hour,
		"weather": weather,
		"wetness": wetness,
	}


func load_save_data(data: Dictionary) -> void:
	hour = fposmod(float(data.get("hour", START_HOUR)), 24.0)
	var state := str(data.get("weather", "clear"))
	wetness = clampf(float(data.get("wetness", WEATHER_WET.get(state, 0.0))), 0.0, 1.0)
	set_weather(state if WEATHER_LABELS.has(state) else "clear", true)
	_apply_lighting()
	_apply_sky()
	_update_hud(1.0)
