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
var _frames := 0
var _last_usec := 0
var _samples: Array[float] = []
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
	if not _active:
		set_process(false)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS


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

	var now := Time.get_ticks_usec()
	if _last_usec > 0:
		_samples.append(float(now - _last_usec) / 1000.0)
	_last_usec = now
	_frames += 1

	if _frames == WARMUP_FRAMES:
		_samples.clear()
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
		"[PERF] mode=%s frames=%d avg=%.2fms p95=%.2fms max=%.2fms fps=%.1f draws=%d objects=%d tris=%d res=%dx%d win=%dx%d tex=%dx%d scale=%.2f msaa=%d"
		% [
			"rain" if _rain else "map" if _open_map else "gameplay",
			count,
			average,
			p95,
			worst,
			1000.0 / maxf(average, 0.001),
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


