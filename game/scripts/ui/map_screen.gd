class_name MapScreen
extends CanvasLayer
## Full-screen city map with pan and zoom.
##
## `M` opens the map (unless the pause menu is open) and pauses the world, like
## the pause menu. `M` or `Esc` closes it and resumes. Drag to pan; scroll to
## zoom around the cursor. The map is north-up and draws the same city grid,
## markers, and icon shapes as the minimap.

const MIN_ZOOM := 1.0
const MAX_ZOOM := 12.0
const CITY_PADDING := 34.0
const PAD_PAN_SPEED := 420.0
const PAD_ZOOM_SPEED := 1.6

var player: PlayerController = null
var center_world := Vector2.ZERO
var pixels_per_meter := 2.0

var _canvas: MapCanvas = null
var _zoom_label: Label = null
var _header_subtitle: Label = null
var _close_button: Button = null
var _zoom_in_button: Button = null
var _zoom_out_button: Button = null
var hint_label: Label = null
var _fit_ppm := 0.0
var _dragging := false
var _focus_world := Vector2.ZERO
var _focus_zoom := 2.4


class MapCanvas extends Control:
	var host: MapScreen = null

	func _draw() -> void:
		if host != null:
			host.draw_map(self)


func _ready() -> void:
	layer = 15
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("map_screen")
	_build_ui()
	InputGlyphs.device_changed.connect(_on_device_changed)
	visible = false


func setup(player_ref: PlayerController) -> void:
	player = player_ref


## Controller navigation while the map is paused: left stick/d-pad pans and the
## triggers zoom around the view centre. Mouse drag and wheel keep working.
func _process(delta: float) -> void:
	if not visible or _canvas == null:
		return
	var pan := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if pan.length_squared() > 0.0:
		center_world += pan * PAD_PAN_SPEED / pixels_per_meter * delta
		_clamp_center()
		_canvas.queue_redraw()

	var zoom := (
		Input.get_action_strength("map_zoom_in")
		- Input.get_action_strength("map_zoom_out")
	)
	if absf(zoom) > 0.05:
		_zoom_at(exp(zoom * PAD_ZOOM_SPEED * delta), _canvas.size * 0.5)


func _input(event: InputEvent) -> void:
	if get_viewport().is_input_handled():
		return
	if event.is_action_pressed("toggle_map"):
		if _pause_menu_open():
			return
		toggle()
		get_viewport().set_input_as_handled()
		return
	if visible and event.is_action_pressed("release_mouse"):
		close()
		get_viewport().set_input_as_handled()
		return
	if visible and event.is_action_pressed("cancel"):
		close()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func open() -> void:
	if visible or _pause_menu_open() or _phone_open():
		return
	visible = true
	center_world = _player_world()
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.set_engine_paused(true)
	Sfx.play("ui_click", -8.0)
	_fit_to_city.call_deferred()
	_refresh_header()


## Opens the map already centred on a contract or service instead of the
## player. Runs after the deferred fit so the requested zoom is not overwritten.
func open_at(world: Vector2, zoom := 2.4) -> void:
	open()
	_focus_world = world
	_focus_zoom = zoom
	_apply_focus.call_deferred()


func _apply_focus() -> void:
	if not visible:
		return
	center_world = _focus_world
	pixels_per_meter = clampf(_focus_zoom, MIN_ZOOM, MAX_ZOOM)
	_clamp_center()
	_update_zoom_label()
	_canvas.queue_redraw()


func close() -> void:
	if not visible:
		return
	visible = false
	_dragging = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Sfx.set_engine_paused(false)
	Sfx.play("ui_click", -8.0, 1.05)


func is_open() -> bool:
	return visible


func view_size() -> Vector2:
	return _canvas.size


func zoom_in() -> void:
	_zoom_at(1.25, _canvas.size * 0.5)


func zoom_out() -> void:
	_zoom_at(0.8, _canvas.size * 0.5)


## World-to-screen projection for the full map canvas. Public so tests can
## verify that icons sit on their world positions.
func world_to_screen(world: Vector3, canvas_size := Vector2.ZERO) -> Vector2:
	var view_size := canvas_size
	if view_size == Vector2.ZERO:
		view_size = _canvas.size
	return view_size * 0.5 + (Vector2(world.x, world.z) - center_world) * pixels_per_meter


func draw_map(canvas: Control) -> void:
	var view_size := canvas.size
	var origin := view_size * 0.5
	var view_rect := Rect2(Vector2.ZERO, view_size)
	canvas.draw_rect(view_rect, CityMap.BACKGROUND)
	var city := get_tree().get_first_node_in_group("city") as CityGenerator
	CityMap.draw_city(canvas, center_world, origin, pixels_per_meter, city, view_rect)
	if city != null:
		CityMap.draw_buildings(canvas, city, center_world, origin, pixels_per_meter, view_rect)
		CityMap.draw_landmarks(canvas, city, center_world, origin, pixels_per_meter, view_rect)
		CityMap.draw_interior_services(
			canvas, city, center_world, origin, pixels_per_meter, view_rect
		)
		CityMap.draw_district_labels(canvas, city, center_world, origin, pixels_per_meter, view_rect)
		CityMap.draw_street_labels(canvas, city, center_world, origin, pixels_per_meter, view_rect)

	var half := CityMap.EXTENT * pixels_per_meter
	var city_origin := origin + (Vector2.ZERO - center_world) * pixels_per_meter
	var footprint := Rect2(city_origin - Vector2(half, half), Vector2(half, half) * 2.0)
	canvas.draw_rect(footprint, Color(0.27, 0.85, 0.75, 0.45), false, 2.0)

	var inner := Rect2(Vector2(8.0, 8.0), view_size - Vector2(16.0, 16.0))

	var safehouse := get_tree().get_first_node_in_group("safehouse") as Node3D
	if safehouse != null:
		var point := world_to_screen(safehouse.global_position)
		if inner.has_point(point):
			CityMap.draw_safehouse(canvas, point, 7.0)

	for shop in service_markers():
		var shop_point := world_to_screen(shop["position"])
		if inner.has_point(shop_point):
			CityMap.draw_service(canvas, shop_point, String(shop["kind"]), 9.0)

	var marker := _active_marker()
	if not marker.is_empty():
		var point := world_to_screen(marker["position"])
		if inner.has_point(point):
			CityMap.draw_objective(canvas, point, marker.get("color", CityMap.OBJECTIVE), 9.0)

	var job := _job_marker()
	if not job.is_empty():
		var job_point := world_to_screen(job["position"])
		if inner.has_point(job_point):
			CityMap.draw_objective(canvas, job_point, job.get("color", CityMap.OBJECTIVE), 7.0)

	var theft := _theft_marker()
	if not theft.is_empty():
		var theft_point := world_to_screen(theft["position"])
		if inner.has_point(theft_point):
			CityMap.draw_objective(
				canvas,
				theft_point,
				theft.get("color", CityMap.OBJECTIVE),
				7.0
			)

	var shakedown := _intimidation_marker()
	if not shakedown.is_empty():
		var shakedown_point := world_to_screen(shakedown["position"])
		if inner.has_point(shakedown_point):
			CityMap.draw_objective(
				canvas,
				shakedown_point,
				shakedown.get("color", CityMap.OBJECTIVE),
				7.0
			)

	for node in get_tree().get_nodes_in_group("cars"):
		var car := node as Node3D
		if car == null or not is_instance_valid(car):
			continue
		if player != null and is_instance_valid(player) and player.in_vehicle and player.current_car == car:
			continue
		var point := world_to_screen(car.global_position)
		if inner.has_point(point):
			if car.is_in_group("owned_car"):
				CityMap.draw_owned_vehicle(canvas, point)
			else:
				CityMap.draw_vehicle(canvas, point, 7.0)

	for blip in police_points():
		var point: Vector2 = blip["point"]
		CityMap.draw_police(canvas, point, 7.0, bool(blip["roadblock"]))

	if player != null and is_instance_valid(player):
		var point := world_to_screen(player.global_position)
		if inner.has_point(point):
			CityMap.draw_player(canvas, point, player.get_facing_yaw(), 10.0)

	_draw_poi_labels(canvas, view_size, inner)
	CityMap.draw_north(canvas, Vector2(view_size.x - 26.0, 24.0))
	CityMap.draw_scale_bar(
		canvas,
		Vector2(20.0, view_size.y - 18.0),
		pixels_per_meter,
		100.0
	)


## Small diegetic labels for the safehouse and the three service points. They
## only appear once the zoom is close enough to separate the icons.
func _draw_poi_labels(canvas: Control, view_size: Vector2, inner: Rect2) -> void:
	if pixels_per_meter < 0.95:
		return
	var font := ThemeDB.fallback_font
	var safehouse := get_tree().get_first_node_in_group("safehouse") as Node3D
	if safehouse != null:
		var point := world_to_screen(safehouse.global_position)
		if inner.has_point(point):
			canvas.draw_string(
				font,
				point + Vector2(9.0, 4.0),
				"SAFEHOUSE",
				HORIZONTAL_ALIGNMENT_LEFT,
				-1.0,
				10,
				Color("#45E0D0")
			)
	for node in get_tree().get_nodes_in_group("service_points"):
		var service := node as Node3D
		if service == null or not is_instance_valid(service):
			continue
		var point := world_to_screen(service.global_position)
		if not inner.has_point(point):
			continue
		var kind := int(service.get("kind"))
		var label := "AMMO"
		var color := Color("#F5C451")
		if kind == 1:
			label = "GARAGE"
			color = Color("#7CC7FF")
		elif kind == 2:
			label = "CAR LOT"
			color = Color("#45E0D0")
		canvas.draw_circle(point, 3.2, color)
		canvas.draw_string(
			font,
			point + Vector2(7.0, 4.0),
			label,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1.0,
			9,
			color
		)


func _fit_to_city() -> void:
	var view_size := _canvas.size
	if view_size.x < 10.0 or view_size.y < 10.0:
		view_size = Vector2(1000.0, 520.0)
	var span := CityMap.EXTENT * 2.0 + CITY_PADDING * 2.0
	pixels_per_meter = clampf(minf(view_size.x, view_size.y) / span, MIN_ZOOM, MAX_ZOOM)
	_fit_ppm = pixels_per_meter
	center_world = _player_world()
	_update_zoom_label()
	_canvas.queue_redraw()


func _zoom_at(factor: float, point: Vector2) -> void:
	var before := _screen_to_world(point)
	pixels_per_meter = clampf(pixels_per_meter * factor, MIN_ZOOM, MAX_ZOOM)
	var after := _screen_to_world(point)
	center_world += before - after
	_clamp_center()
	_update_zoom_label()
	_canvas.queue_redraw()


func _screen_to_world(point: Vector2) -> Vector2:
	return center_world + (point - _canvas.size * 0.5) / pixels_per_meter


func _clamp_center() -> void:
	center_world.x = clampf(center_world.x, -CityMap.EXTENT, CityMap.EXTENT)
	center_world.y = clampf(center_world.y, -CityMap.EXTENT, CityMap.EXTENT)


func _on_canvas_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT:
			_dragging = button.pressed
			return
		if not button.pressed:
			return
		if button.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_at(1.2, button.position)
		elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_at(0.84, button.position)
	elif event is InputEventMouseMotion and _dragging:
		var motion := event as InputEventMouseMotion
		center_world -= motion.relative / pixels_per_meter
		_clamp_center()
		_canvas.queue_redraw()


func _update_zoom_label() -> void:
	if _zoom_label == null:
		return
	if _fit_ppm <= 0.0:
		_zoom_label.text = ""
		return
	_zoom_label.text = "%.1f×" % (pixels_per_meter / _fit_ppm)


func _on_device_changed(_device: String) -> void:
	_refresh_hint()


func _refresh_hint() -> void:
	if hint_label == null:
		return
	if InputGlyphs.is_gamepad():
		hint_label.text = "%s or %s pan · %s zoom · %s or %s to close" % [
			InputGlyphs.glyph("move"),
			"d-pad",
			InputGlyphs.glyph("accelerate"),
			InputGlyphs.glyph("toggle_map"),
			InputGlyphs.glyph("cancel"),
		]
	else:
		hint_label.text = "Drag to pan · Scroll or +/- to zoom · M or Esc to close"


func _phone_open() -> bool:
	var phone := get_tree().get_first_node_in_group("phone")
	return phone != null and phone.has_method("is_open") and bool(phone.call("is_open"))


func _pause_menu_open() -> bool:
	var menu := get_tree().get_first_node_in_group("pause_menu") as CanvasLayer
	return menu != null and menu.visible


func _player_world() -> Vector2:
	if player == null or not is_instance_valid(player):
		return Vector2.ZERO
	return Vector2(player.global_position.x, player.global_position.z)


func _active_marker() -> Dictionary:
	var mission := get_tree().get_first_node_in_group("mission")
	if mission == null or not mission.has_method("get_active_marker"):
		return {}
	return mission.get_active_marker()


func _job_marker() -> Dictionary:
	var job := get_tree().get_first_node_in_group("delivery_job")
	if job == null or not job.has_method("get_active_marker"):
		return {}
	return job.get_active_marker()


func _theft_marker() -> Dictionary:
	var job := get_tree().get_first_node_in_group("theft_job")
	if job == null or not job.has_method("get_active_marker"):
		return {}
	return job.get_active_marker()


func _intimidation_marker() -> Dictionary:
	var job := get_tree().get_first_node_in_group("intimidation_job")
	if job == null or not job.has_method("get_active_marker"):
		return {}
	return job.get_active_marker()


## Police blips currently inside the full-map viewport. Public so tests can
## verify placement and roadblock styling.
func police_points() -> Array[Dictionary]:
	var points: Array[Dictionary] = []
	if get_tree() == null or _canvas == null:
		return points
	var view_size := _canvas.size
	var inner := Rect2(Vector2(8.0, 8.0), view_size - Vector2(16.0, 16.0))
	for node in get_tree().get_nodes_in_group("police_cruisers"):
		var cruiser := node as Node3D
		if cruiser == null or not is_instance_valid(cruiser):
			continue
		var point := world_to_screen(cruiser.global_position)
		if inner.has_point(point):
			points.append({
				"point": point,
				"roadblock": bool(cruiser.get("roadblock_mode")),
			})
	return points


func _build_ui() -> void:
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)

	var dim := ColorRect.new()
	dim.color = Color(0.004, 0.007, 0.012, 0.93)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	root.add_child(margin)

	var panel := PanelContainer.new()
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.026, 0.036, 0.048, 0.985)
	panel_style.border_color = Color(0.27, 0.85, 0.75, 0.38)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(14)
	panel_style.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	panel_style.shadow_size = 18
	panel_style.set_content_margin_all(20)
	panel.add_theme_stylebox_override("panel", panel_style)
	margin.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	box.add_child(header)

	var title_box := VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 0)
	header.add_child(title_box)

	var eyebrow := Label.new()
	eyebrow.text = "SODIUM // SURVEILLANCE GRID"
	eyebrow.add_theme_font_size_override("font_size", 10)
	eyebrow.add_theme_color_override("font_color", Color("#45E0D0"))
	title_box.add_child(eyebrow)

	var title := Label.new()
	title.text = "CITY MAP"
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color("#F2F0EA"))
	title_box.add_child(title)

	_header_subtitle = Label.new()
	_header_subtitle.text = "CITY · SURVEILLANCE"
	_header_subtitle.add_theme_font_size_override("font_size", 11)
	_header_subtitle.add_theme_color_override("font_color", Color("#8B9AA7"))
	title_box.add_child(_header_subtitle)

	var header_spacer := Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_spacer)

	_zoom_out_button = Button.new()
	_zoom_out_button.text = "−"
	_zoom_out_button.tooltip_text = "Zoom out"
	_zoom_out_button.custom_minimum_size = Vector2(36.0, 36.0)
	_zoom_out_button.add_theme_font_size_override("font_size", 20)
	_style_map_button(_zoom_out_button, false)
	_zoom_out_button.pressed.connect(_on_zoom_out_pressed)
	header.add_child(_zoom_out_button)

	_zoom_in_button = Button.new()
	_zoom_in_button.text = "+"
	_zoom_in_button.tooltip_text = "Zoom in"
	_zoom_in_button.custom_minimum_size = Vector2(36.0, 36.0)
	_zoom_in_button.add_theme_font_size_override("font_size", 20)
	_style_map_button(_zoom_in_button, false)
	_zoom_in_button.pressed.connect(_on_zoom_in_pressed)
	header.add_child(_zoom_in_button)

	_zoom_label = Label.new()
	_zoom_label.text = "1.0×"
	_zoom_label.custom_minimum_size = Vector2(68.0, 0.0)
	_zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_zoom_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_zoom_label.add_theme_font_size_override("font_size", 12)
	_zoom_label.add_theme_color_override("font_color", Color("#B9C6D0"))
	header.add_child(_zoom_label)

	_close_button = Button.new()
	_close_button.text = "CLOSE  [M]"
	_close_button.custom_minimum_size = Vector2(118.0, 36.0)
	_style_map_button(_close_button, true)
	_close_button.pressed.connect(close)
	header.add_child(_close_button)

	var header_rule := ColorRect.new()
	header_rule.custom_minimum_size = Vector2(0.0, 1.0)
	header_rule.color = Color(0.27, 0.85, 0.75, 0.18)
	box.add_child(header_rule)

	var frame := PanelContainer.new()
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var frame_style := StyleBoxFlat.new()
	frame_style.bg_color = Color(0.012, 0.020, 0.028, 0.95)
	frame_style.border_color = Color(0.27, 0.85, 0.75, 0.22)
	frame_style.set_border_width_all(1)
	frame_style.set_corner_radius_all(8)
	frame_style.set_content_margin_all(1)
	frame.add_theme_stylebox_override("panel", frame_style)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(frame)

	_canvas = MapCanvas.new()
	_canvas.host = self
	_canvas.custom_minimum_size = Vector2(0.0, 440.0)
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.clip_contents = true
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.gui_input.connect(_on_canvas_input)
	frame.add_child(_canvas)

	var legend := HBoxContainer.new()
	legend.add_theme_constant_override("separation", 18)
	box.add_child(legend)
	_add_legend(legend, "Objective", CityMap.OBJECTIVE)
	_add_legend(legend, "You", CityMap.PLAYER)
	_add_legend(legend, "Vehicle", CityMap.VEHICLE)
	_add_legend(legend, "Police", CityMap.POLICE)
	_add_legend(legend, "Safehouse", CityMap.SAFEHOUSE)
	_add_legend(legend, "Ammo", CityMap.SERVICE_AMMO)
	_add_legend(legend, "Garage", CityMap.SERVICE_GARAGE)
	_add_legend(legend, "Car lot", CityMap.SERVICE_CAR_LOT)
	_add_legend(legend, "Interior service", CityMap.INTERIOR_SERVICE)
	_add_legend(legend, "Park", CityMap.PARK_FILL)
	_add_legend(legend, "Plaza", CityMap.PLAZA_FILL)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	box.add_child(footer)

	hint_label = Label.new()
	hint_label.text = "Drag to pan · Scroll or +/- to zoom · M or Esc to close"
	hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint_label.add_theme_font_size_override("font_size", 11)
	hint_label.add_theme_color_override("font_color", Color("#7C8B98"))
	footer.add_child(hint_label)

	var scale_hint := Label.new()
	scale_hint.text = "NORTH-UP · GRID 1:1"
	scale_hint.add_theme_font_size_override("font_size", 10)
	scale_hint.add_theme_color_override("font_color", Color("#5E6C78"))
	footer.add_child(scale_hint)
	_refresh_hint()


func _style_map_button(button: Button, primary: bool) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.05, 0.085, 0.10, 0.95) if not primary else Color(0.16, 0.55, 0.49, 0.95)
	normal.border_color = Color(0.27, 0.85, 0.75, 0.45) if not primary else Color(0.45, 0.95, 0.85, 0.75)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(7)
	normal.set_content_margin_all(8)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = normal.bg_color.lightened(0.10)
	hover.border_color = Color(0.45, 0.95, 0.85, 0.85)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = normal.bg_color.darkened(0.12)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", hover)
	button.add_theme_color_override("font_color", Color("#E8F2F0"))
	button.add_theme_color_override("font_hover_color", Color.WHITE)


func _on_zoom_in_pressed() -> void:
	Sfx.play("ui_click", -12.0)
	zoom_in()


func _on_zoom_out_pressed() -> void:
	Sfx.play("ui_click", -12.0)
	zoom_out()


## Refreshes the district, clock, and weather line above the map.
func _refresh_header() -> void:
	if _header_subtitle == null:
		return
	var district := "CITY"
	var city := get_tree().get_first_node_in_group("city") as CityGenerator
	if city != null and player != null and is_instance_valid(player):
		var block := city.block_at_world(player.global_position)
		district = CityMap.DISTRICT_NAMES[
			clampi(city.district_at(block.x, block.y), 0, 3)
		]
	var clock := get_tree().get_first_node_in_group("world_clock")
	if clock != null and clock.has_method("time_text"):
		_header_subtitle.text = "%s · %s · %s" % [
			district, clock.time_text(), clock.weather_text()
		]
	else:
		_header_subtitle.text = "%s · NORTH-UP" % district


## World positions of the interior-service dots, for tests and map focus.
func interior_service_points() -> Array[Vector3]:
	var city := get_tree().get_first_node_in_group("city") as CityGenerator
	return CityMap.interior_service_points(city)


## Walk-up shop positions and glyph kinds, shared by the full map and its
## tests so the ammo counter, garage, and lot cannot drift off the map.
func service_markers() -> Array[Dictionary]:
	var markers: Array[Dictionary] = []
	for node in get_tree().get_nodes_in_group("service_points"):
		var service := node as Node3D
		if service == null or not is_instance_valid(service):
			continue
		markers.append({
			"position": service.global_position,
			"kind": String(service.call("map_kind")),
		})
	return markers


func _add_legend(parent: HBoxContainer, text: String, color: Color) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	var swatch := ColorRect.new()
	swatch.custom_minimum_size = Vector2(9.0, 9.0)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	swatch.color = color
	row.add_child(swatch)
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 11)
	label.add_theme_color_override("font_color", Color("#AEBBC6"))
	row.add_child(label)
