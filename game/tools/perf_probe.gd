extends Node
## Development-only frame-time probe.
##
## Dormant unless `--perf` or `--perf-map` is passed. Measures process-frame
## deltas after a warmup, prints average/p95/max, then quits. Run windowed with
## `--disable-vsync` for an uncapped frame budget:
##
##   Godot --path game --disable-vsync --resolution 1568x882 -- --perf
##   Godot --path game --disable-vsync --resolution 1568x882 -- --perf-map
##
## The `tex=` field is the actual 3D render size. On a HiDPI macOS display the
## canvas_items stretch mode can render larger than the window: a 1280x720 base
## project at 1568x882 measures 1921x1081. Use `tex=` to confirm the resolution
## before comparing frame times.
##
## The result is also written to `user://sodium_perf.txt`, so a background
## launch (`open -g`) can be read without capturing stdout.

const WARMUP_FRAMES := 180
const SAMPLE_FRAMES := 600

var _active := false
var _open_map := false
var _no_shadow := false
var _rain := false
var _rain_nofx := false
var _rain_nopuddle := false
var _no_ped := false
var _no_cars := false
var _no_hud := false
var _no_ssao := false
var _no_glow := false
var _frames := 0
var _last_usec := 0
var _samples: Array[float] = []
var _cpu_samples: Array[float] = []
var _physics_samples: Array[float] = []
var _clock: WorldClock = null


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument == "--perf":
			_active = true
		elif argument == "--perf-map":
			_active = true
			_open_map = true
		elif argument == "--perf-noshadow":
			_active = true
			_no_shadow = true
		elif argument == "--perf-rain":
			_active = true
			_rain = true
		elif argument == "--perf-rain-nofx":
			_active = true
			_rain = true
			_rain_nofx = true
		elif argument == "--perf-rain-nopuddle":
			_active = true
			_rain = true
			_rain_nopuddle = true
		elif argument == "--perf-noped":
			_active = true
			_no_ped = true
		elif argument == "--perf-nocars":
			_active = true
			_no_cars = true
		elif argument == "--perf-nohud":
			_active = true
			_no_hud = true
		elif argument == "--perf-nossao":
			_active = true
			_no_ssao = true
		elif argument == "--perf-noglow":
			_active = true
			_no_glow = true
	if not _active:
		set_process(false)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	# The title screen is the entry scene; probes measure the game scene.
	call_deferred("_start_game_scene")


func _start_game_scene() -> void:
	if get_tree().current_scene is TitleScreen:
		get_tree().change_scene_to_file("res://scenes/main.tscn")


func _process(_delta: float) -> void:
	if _no_shadow and _frames == 1:
		var sun := get_tree().root.find_child("Sun", true, false) as DirectionalLight3D
		if sun != null:
			sun.shadow_enabled = false
		else:
			print("[PERF] sun not found for --perf-noshadow")
	if _rain and _frames == 30:
		_clock = get_tree().get_first_node_in_group("world_clock") as WorldClock
		if _clock != null:
			_clock.set_hour(21.0, true)
			_clock.set_weather("rain", true)
		else:
			print("[PERF] world clock not found for --perf-rain")
	if _rain and _frames == 45:
		if _clock != null and _rain_nofx:
			_clock.rain_fx_enabled = false
		if _rain_nopuddle:
			for node in get_tree().get_nodes_in_group("city_puddles"):
				var puddles := node as Node3D
				if puddles != null:
					puddles.visible = false
	if _frames == 1 and (_no_ssao or _no_glow):
		var world := get_tree().root.find_child("WorldEnvironment", true, false) as WorldEnvironment
		if world != null and world.environment != null:
			if _no_ssao:
				world.environment.ssao_enabled = false
			if _no_glow:
				world.environment.glow_enabled = false
	if _frames == 1 and _no_hud:
		var hud := get_tree().get_first_node_in_group("hud") as CanvasLayer
		if hud != null:
			hud.visible = false
	if _frames == 1 and _no_ped:
		var city := get_tree().get_first_node_in_group("city")
		if city != null:
			city.set_process(false)
		for node in get_tree().get_nodes_in_group("pedestrians"):
			if node is Pedestrian:
				var walker := node as Pedestrian
				walker.set_population_active(false)
				walker.set_population_visible(false)
	if _frames == 1 and _no_cars:
		for group in ["cars", "traffic"]:
			for node in get_tree().get_nodes_in_group(group):
				var car := node as Node3D
				if car != null:
					car.process_mode = Node.PROCESS_MODE_DISABLED
					car.visible = false

	var now := Time.get_ticks_usec()
	if _last_usec > 0:
		_samples.append(float(now - _last_usec) / 1000.0)
		if _frames >= WARMUP_FRAMES:
			_cpu_samples.append(
				Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
			)
			_physics_samples.append(
				Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
			)
	_last_usec = now
	_frames += 1

	if _frames == WARMUP_FRAMES:
		_samples.clear()
		_cpu_samples.clear()
		_physics_samples.clear()
		if _open_map:
			var map := get_tree().get_first_node_in_group("map_screen")
			if map != null and map.has_method("open"):
				map.open()
	if _frames < WARMUP_FRAMES + SAMPLE_FRAMES:
		return

	_samples.sort()
	var total := 0.0
	for sample in _samples:
		total += sample
	var count := maxi(_samples.size(), 1)
	var average := total / count
	var p95 := _samples[int((count - 1) * 0.95)]
	var worst := _samples[count - 1]
	var cpu_p95 := _percentile(_cpu_samples, 0.95)
	var physics_p95 := _percentile(_physics_samples, 0.95)
	var cpu_avg := _average(_cpu_samples)
	var physics_avg := _average(_physics_samples)
	var pedestrians := get_tree().get_nodes_in_group("pedestrians").size()
	var active_pedestrians := 0
	for node in get_tree().get_nodes_in_group("pedestrians"):
		if node is Pedestrian and (node as Pedestrian).is_population_active():
			active_pedestrians += 1
	var cars := get_tree().get_nodes_in_group("cars").size()
	var traffic := get_tree().get_nodes_in_group("traffic").size()
	var police := get_tree().get_nodes_in_group("police").size()
	var city_lights := get_tree().get_nodes_in_group("city_lights").size()
	var lit_lights := 0
	for node in get_tree().get_nodes_in_group("city_lights"):
		var light := node as Light3D
		if light != null and light.visible and light.light_energy > 0.01:
			lit_lights += 1
	var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var draw_calls := int(RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
	))
	var triangles := int(RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME
	))
	var objects := int(RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME
	))
	var viewport_size := get_viewport().get_visible_rect().size
	var window_size := DisplayServer.window_get_size()
	var texture_size := get_viewport().get_texture().get_size()
	var line := (
		"[PERF] mode=%s frames=%d avg=%.2fms p95=%.2fms max=%.2fms fps=%.1f cpu95=%.2fms cpuavg=%.2fms phys95=%.2fms physavg=%.2fms nodes=%d peds=%d peds_on=%d cars=%d traffic=%d police=%d lights=%d lit=%d draws=%d objects=%d tris=%d res=%dx%d win=%dx%d tex=%dx%d scale=%.2f msaa=%d"
		% [
			"rain" if _rain else "map" if _open_map else "gameplay",
			count,
			average,
			p95,
			worst,
			1000.0 / maxf(average, 0.001),
			cpu_p95,
			cpu_avg,
			physics_p95,
			physics_avg,
			nodes,
			pedestrians,
			active_pedestrians,
			cars,
			traffic,
			police,
			city_lights,
			lit_lights,
			draw_calls,
			objects,
			triangles,
			int(viewport_size.x),
			int(viewport_size.y),
			window_size.x,
			window_size.y,
			texture_size.x,
			texture_size.y,
			get_viewport().scaling_3d_scale,
			get_viewport().msaa_3d,
		]
	)
	print(line)
	var file := FileAccess.open(
		OS.get_user_data_dir().path_join("sodium_perf.txt"),
		FileAccess.WRITE
	)
	if file != null:
		file.store_line(line)
	get_tree().quit()


func _percentile(samples: Array[float], ratio: float) -> float:
	if samples.is_empty():
		return 0.0
	var sorted := samples.duplicate()
	sorted.sort()
	return sorted[int((sorted.size() - 1) * ratio)]


func _average(samples: Array[float]) -> float:
	if samples.is_empty():
		return 0.0
	var total := 0.0
	for sample in samples:
		total += sample
	return total / samples.size()


