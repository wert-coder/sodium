extends Node
## Development-only screenshot harness.
##
## Runs inside the normal game loop (unlike a --script MainLoop, which skips
## autoloads), so gameplay scripts compile and behave exactly as they do in a
## real session. It stays dormant unless --screenshot=<scenario> is passed.
##
## Usage:
##   Godot --path game -- --screenshot=title
##   Godot --path game -- --screenshot=guided_start
##   Godot --path game -- --screenshot=pickup
##   Godot --path game -- --screenshot=car
##   Godot --path game -- --screenshot=spawn
##   Godot --path game -- --screenshot=safehouse
##   Godot --path game -- --screenshot=sidewalk
##   Godot --path game -- --screenshot=footing
##   Godot --path game -- --screenshot=knockdown
##   Godot --path game -- --screenshot=vehicle_exit
##   Godot --path game -- --screenshot=vehicle_drive
##   Godot --path game -- --screenshot=radio
##   Godot --path game -- --screenshot=radio_kiln
##   Godot --path game -- --screenshot=vehicle_damage
##   Godot --path game -- --screenshot=hud_driving
##   Godot --path game -- --screenshot=vehicle_skid
##   Godot --path game -- --screenshot=pause
##   Godot --path game -- --screenshot=failed
##   Godot --path game -- --screenshot=traffic
##   Godot --path game -- --screenshot=pedestrians
##   Godot --path game -- --screenshot=pedestrian_activity
##   Godot --path game -- --screenshot=ambient_race|ambient_mugging|ambient_breakdown
##   Godot --path game -- --screenshot=street_commerce|street_vendor
##   Godot --path game -- --screenshot=gamepad
##   Godot --path game -- --screenshot=punch
##   Godot --path game -- --screenshot=shoot
##   Godot --path game -- --screenshot=police
##   Godot --path game -- --screenshot=arrest
##   Godot --path game -- --screenshot=pursuit
##   Godot --path game -- --screenshot=deployment
##   Godot --path game -- --screenshot=loot
##   Godot --path game -- --screenshot=economy
##   Godot --path game -- --screenshot=driveway
##   Godot --path game -- --screenshot=carlot
##   Godot --path game -- --screenshot=courier
##   Godot --path game -- --screenshot=theft
##   Godot --path game -- --screenshot=intimidation
##   Godot --path game -- --screenshot=downtown
##   Godot --path game -- --screenshot=ash_clock
##   Godot --path game -- --screenshot=kilnworks
##   Godot --path game -- --screenshot=meridian
##   Godot --path game -- --screenshot=skyline
##   Godot --path game -- --screenshot=park
##   Godot --path game -- --screenshot=industrial
##   Godot --path game -- --screenshot=furniture
##   Godot --path game -- --screenshot=first_person
##   Godot --path game -- --screenshot=crouch
##   Godot --path game -- --screenshot=dawn|day|dusk|rain|storm
##   Godot --path game -- --screenshot=interior|storefront
##   Godot --path game -- --screenshot=interior_boutique|interior_cafe|interior_home|interior_office|interior_pickup|interior_service
##   Godot --path game -- --screenshot=interior_upper|interior_upper_room|interior_apartment|interior_concourse
##   Godot --path game -- --screenshot=phone
##   Godot --path game -- --screenshot=story
##   Godot --path game -- --screenshot=dialogue
##
## Output: user://sodium_screenshot_<scenario>.png

const WARMUP_FRAMES := 150
const PUNCH_CAPTURE_FRAMES := 9

var _scenario := ""
var _active := false
var _knockdown_walker: Node3D = null
var _vehicle_exit_car: Vehicle = null
var _vehicle_drive_car: Vehicle = null
var _follow_camera: Camera3D = null
var _follow_offset := Vector3.ZERO


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--screenshot="):
			_scenario = argument.get_slice("=", 1)
			_active = true

	if not _active:
		set_process(false)
		return

	_run()


func _run() -> void:
	# Let the main scene instantiate and finish its first physics frames.
	for frame in 4:
		await get_tree().process_frame

	if _scenario == "title":
		await _capture_title()
		return

	await _ensure_game_scene()
	var scene := get_tree().current_scene
	if scene == null:
		push_error("[Screenshot] No current scene")
		get_tree().quit(1)
		return

	var player := scene.get_node_or_null("Player") as Node3D
	if player == null:
		push_error("[Screenshot] Player not found")
		get_tree().quit(1)
		return

	# The first-run coach only starts from an explicit New Game. The capture
	# opens it directly so the still does not depend on the profile state.
	if _scenario == "guided_start":
		var guide := scene.get_node_or_null("GuidedStart") as GuidedStart
		if guide != null:
			guide.begin()

	_apply_scenario(player, _scenario)

	# A moving gait reaches its stride within half a second; extra warm-up
	# only streams more city cells while the camera tracks the player.
	var warmup_frames := WARMUP_FRAMES
	if _scenario == "walk" or _scenario == "run":
		warmup_frames = 80
	for frame in warmup_frames:
		if _follow_camera != null:
			_follow_camera.global_position = player.global_position + _follow_offset
			_follow_camera.look_at(
				player.global_position + Vector3(0.0, 1.02, 0.0), Vector3.UP
			)
		await get_tree().process_frame

	# Toasts are transient UI, not part of the scene being documented.
	var hud := scene.get_node_or_null("HUD")
	if hud != null:
		var toast := hud.get("toast_label") as Label
		var toast_tween := hud.get("toast_tween") as Tween
		if toast_tween != null and toast_tween.is_valid():
			toast_tween.kill()
		if toast != null:
			toast.modulate.a = 0.0
		var toast_panel := hud.get("_toast_panel") as Control
		if toast_panel != null:
			toast_panel.modulate.a = 0.0
		# Dialogue is transient too. Only the dedicated dialogue capture stages
		# a line; every other scenario documents the world without it.
		var dialogue_tween := hud.get("_dialogue_tween") as Tween
		if dialogue_tween != null and dialogue_tween.is_valid():
			dialogue_tween.kill()
		var dialogue_panel := hud.get("dialogue_panel") as Control
		if dialogue_panel != null:
			dialogue_panel.visible = false

	# Combat poses are short, so trigger the punch only a few frames before the
	# capture instead of letting it finish during warm-up.
	if _scenario == "punch":
		var controller := player as PlayerController
		if controller != null and controller.melee != null:
			# A resting gamepad can drift and turn the body toward the camera
			# during warm-up. Lock the planted stance before the swing so the
			# profile view is deterministic.
			var visual := controller.get_node_or_null("Visual") as Node3D
			if visual != null:
				visual.rotation.y = 0.0
			controller.melee.try_attack()
			for frame in PUNCH_CAPTURE_FRAMES:
				await get_tree().physics_frame
			await get_tree().process_frame
	elif _scenario == "shoot":
		var controller := player as PlayerController
		if controller != null and controller.firearm != null:
			var dummy: Node3D = null
			for node in get_tree().get_nodes_in_group("melee_targets"):
				if node is TrainingDummy:
					dummy = node as Node3D
					break
			if dummy != null:
				controller.firearm.debug_aim_at(
					dummy.global_position + Vector3(0.0, 1.0, 0.0)
				)
			controller.firearm.try_fire()
			for frame in 1:
				await get_tree().physics_frame
			await get_tree().process_frame
			controller.set_physics_process(false)
	elif _scenario == "vehicle_exit" and _vehicle_exit_car != null:
		# The body is hidden while riding; exit restores it and plays the door
		# glide, so capture mid-step with the chase camera still framing the car.
		var exit_controller := player as PlayerController
		if exit_controller != null:
			exit_controller.exit_vehicle()
			for frame in 9:
				await get_tree().physics_frame
			await get_tree().process_frame
	elif _scenario == "vehicle_drive" and _vehicle_drive_car != null:
		# Let the launch settle, then hold a left-hand corner so the body roll
		# and front-wheel steer read in the chase camera.
		Input.action_press("accelerate", 1.0)
		for frame in 70:
			await get_tree().physics_frame
		Input.action_press("move_left", 0.7)
		for frame in 30:
			await get_tree().physics_frame
		Input.action_release("move_left")
		Input.action_release("accelerate")
		await get_tree().process_frame
	elif (_scenario == "radio" or _scenario == "radio_kiln") and _vehicle_drive_car != null:
		# The stereo readout updates on the track signal; hold the car at rest
		# so the HUD line is the subject rather than motion blur or body roll.
		await get_tree().process_frame
	elif _scenario == "vehicle_damage" and _vehicle_drive_car != null:
		# Park the body and use a fixed front-left diagnostic camera so the
		# front and left panel dents read at once.
		_park_camera_on_car(player, _vehicle_drive_car, Vector3(-3.7, 1.9, -4.6))
		await get_tree().process_frame
	elif _scenario == "hud_driving" and _vehicle_drive_car != null:
		# Roll forward briefly so the speed readout and body strip are both
		# live, then release and capture with the chase camera settled.
		Input.action_press("accelerate", 1.0)
		for frame in 55:
			await get_tree().physics_frame
		Input.action_release("accelerate")
		await get_tree().process_frame
	elif _scenario == "vehicle_skid" and _vehicle_drive_car != null:
		# Build speed, then hold left lock and the handbrake so the rear steps
		# out and the capture catches marks and smoke behind the car.
		Input.action_press("accelerate", 1.0)
		for frame in 80:
			await get_tree().physics_frame
		Input.action_press("move_left", 1.0)
		Input.action_press("handbrake")
		for frame in 55:
			await get_tree().physics_frame
		Input.action_release("handbrake")
		Input.action_release("move_left")
		Input.action_release("accelerate")
		for frame in 25:
			await get_tree().physics_frame
		_park_camera_on_car(player, _vehicle_drive_car, Vector3(-5.2, 4.2, 6.4))
		await get_tree().process_frame
	elif _scenario == "knockdown" and _knockdown_walker != null:
		# Stage the hit after warm-up so the capture lands on the grounded
		# beat of the authored fall rather than after the walker has fled.
		# The player body is hidden and its physics paused so it cannot
		# re-show itself in front of the fallen walker.
		var knockdown_controller := player as PlayerController
		if knockdown_controller != null:
			if knockdown_controller.visual != null:
				knockdown_controller.visual.visible = false
			knockdown_controller.set_physics_process(false)
		_knockdown_walker.call(
			"take_firearm_hit",
			10.0,
			Vector3.BACK,
			_knockdown_walker.global_position + Vector3.UP
		)
		for frame in 20:
			_knockdown_walker.call("_tick_realistic_walker", 1.0 / 60.0)
			await get_tree().physics_frame
		await get_tree().process_frame

	if _scenario == "walk" or _scenario == "run":
		var gait_rig := (player as PlayerController).player_rig
		# Land on a stride beat instead of the passing pose where both legs
		# cross. Pause the tree so the chosen frame survives the draw and save.
		for attempt in 240:
			var phase := gait_rig.walk_phase()
			if gait_rig.animation_locomotion_name() != "IDLE":
				var beat := absf(fposmod(phase + 0.25, 0.5) - 0.25)
				if beat < 0.03:
					break
			if _follow_camera != null:
				_follow_camera.global_position = player.global_position + _follow_offset
				_follow_camera.look_at(
					player.global_position + Vector3(0.0, 1.02, 0.0), Vector3.UP
				)
			await get_tree().physics_frame
		get_tree().paused = true

	if _scenario.begins_with("ambient_"):
		await _restage_ambient(player)
		_frame_ambient(scene)

	if _scenario == "dialogue":
		var capture_hud := scene.get_node_or_null("HUD") as HUD
		if capture_hud != null:
			capture_hud.show_dialogue(
				"Rosa",
				"Package's at the front desk. Don't open it, don't chat, and don't make me come find you.",
				30.0
			)

	if _scenario == "story":
		# Bring the act 2 card into view while the tail of act 1 stays on
		# screen, so the capture shows the handoff between acts. Done after
		# warm-up because the phone refreshes its list every half second.
		var story_capture_phone := scene.get_node_or_null("Phone") as Phone
		if story_capture_phone != null:
			_frame_story_act(story_capture_phone, "StoryAct2", 230)

	# Freeze the composed frame before reading it back. On macOS the window
	# framebuffer can lag the simulation by a few frames, and a drifting
	# gamepad would turn the chase camera after the scenario was framed. A
	# detached copy of the current camera plus a paused tree keeps every frame
	# identical while the readback catches up.
	_freeze_capture_camera(scene)
	get_tree().paused = true
	# Pausing stops the idle pass that is the last word on the walker pose: the
	# physics animation callback has just restored the arms-down clip. Re-apply
	# the aim override once now that nothing can overwrite it, so police stills
	# show the documented two-handed aim instead of a lowered pistol.
	for node in get_tree().get_nodes_in_group("police"):
		var posed_officer := node as PoliceOfficer
		if posed_officer != null and posed_officer.visible:
			if _scenario == "deployment" and posed_officer._pistol != null:
				# Warm-up can holster a crew that lost sight of the distant
				# suspect; the still documents the drawn sidearm, so force it.
				posed_officer._pistol.visible = true
				posed_officer._aim_weight = 1.0
			posed_officer._animate_visual(0.0)
	if _scenario == "police" or _scenario == "meridian":
		var capture_hud := scene.get_node_or_null("HUD") as HUD
		if capture_hud != null and capture_hud.prompt_label != null:
			capture_hud.prompt_label.visible = false
	for settle in 6:
		await get_tree().process_frame

	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var output := OS.get_user_data_dir().path_join("sodium_screenshot_%s.png" % _scenario)
	var error := image.save_png(output)
	if error != OK:
		push_error("[Screenshot] Save failed: %s" % error)
		get_tree().quit(1)
		return

	print("[Screenshot] Saved to %s" % output)
	get_tree().quit()


## Captures that document gameplay start from the game scene, not the title
## screen. The title screen is the project entry, so a capture run loads the
## game scene directly and waits until its player and city exist.
func _ensure_game_scene() -> void:
	var scene := get_tree().current_scene
	if scene != null and scene.get_node_or_null("Player") != null:
		return
	if scene is TitleScreen:
		get_tree().change_scene_to_file("res://scenes/main.tscn")
	for frame in 480:
		await get_tree().process_frame
		scene = get_tree().current_scene
		if scene != null and scene.get_node_or_null("Player") != null:
			return


func _capture_title() -> void:
	var title := get_tree().current_scene as TitleScreen
	if title == null:
		push_error("[Screenshot] Title screen is not the current scene")
		get_tree().quit(1)
		return
	title._refresh_saves()
	for settle in 10:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var output := OS.get_user_data_dir().path_join("sodium_screenshot_title.png")
	var error := image.save_png(output)
	if error != OK:
		push_error("[Screenshot] Save failed: %s" % error)
		get_tree().quit(1)
		return
	print("[Screenshot] Saved to %s" % output)
	get_tree().quit()


## Re-stages the capture's incident after warm-up. The city needs its warm-up
## frames, but an event that started before them can finish, or run far down
## the lane, before the frame is composed; a loaded host renders fewer frames
## per simulated second, so a fixed wall-clock wait cannot place the actors.
## This restarts the scene at the player and advances it on physics beats.
func _restage_ambient(player: Node3D) -> void:
	var events := get_tree().get_first_node_in_group("ambient_events") as AmbientEvents
	if events == null:
		return
	var chosen := AmbientEvents.KIND_RACE
	if _scenario == "ambient_mugging":
		chosen = AmbientEvents.KIND_MUGGING
	elif _scenario == "ambient_breakdown":
		chosen = AmbientEvents.KIND_BREAKDOWN
	events.dismiss_active("capture")
	# Dismissal queue-frees the old actors; let a frame drop them before the
	# replacement is staged on the same stretch of kerb.
	for frame in 2:
		await get_tree().process_frame
	for attempt in 8:
		if events.start_event(chosen, player.global_position):
			break
		for frame in 20:
			await get_tree().physics_frame
	if not events.is_active():
		push_warning("[Screenshot] Ambient event could not stage: %s" % _scenario)
		return
	# Let the walker poses blend, and for the race let the grid launch and pull
	# a few car lengths apart, on fixed physics beats rather than wall time.
	var beats := 45
	if chosen == AmbientEvents.KIND_RACE:
		beats = 180
	for frame in beats:
		await get_tree().physics_frame


## Aims a detached camera at the actors the live ambient event actually
## placed. Each scene has a different subject (a launching grid, a pair facing
## off, a driver at the kerb), so the framing is chosen from the actors rather
## than from a hard-coded position that could miss a retried placement.
func _frame_ambient(scene: Node) -> void:
	var events := get_tree().get_first_node_in_group("ambient_events") as AmbientEvents
	if events == null:
		return
	var player := scene.get_node_or_null("Player") as Node3D
	var camera := Camera3D.new()
	camera.name = "AmbientCaptureCamera"
	camera.fov = 58.0
	scene.add_child(camera)
	var focus := events.event_origin()
	match events.active_kind():
		AmbientEvents.KIND_RACE:
			var racers := events.racers()
			if racers.size() >= 2:
				var lead := racers[0]
				var trail := racers[1]
				var forward := -lead.global_transform.basis.z
				var right := forward.cross(Vector3.UP).normalized()
				camera.global_position = (
					trail.global_position - forward * 11.0 + right * 3.6
					+ Vector3.UP * 3.0
				)
				camera.fov = 40.0
				focus = lead.global_position
		AmbientEvents.KIND_MUGGING:
			var victim := events.get_node_or_null("MuggingVictim") as Node3D
			var mugger := events.get_node_or_null("Mugger") as Node3D
			if victim != null and mugger != null:
				focus = (victim.global_position + mugger.global_position) * 0.5
				camera.global_position = _ambient_camera_spot(focus, player, 4.4)
		AmbientEvents.KIND_BREAKDOWN:
			var car := events.get_node_or_null("BrokenDownCar") as Node3D
			var driver := events.get_node_or_null("BreakdownDriver") as Node3D
			if car != null:
				focus = car.global_position
				if driver != null:
					focus = (car.global_position + driver.global_position) * 0.5
				camera.global_position = _ambient_camera_spot(focus, player, 5.8)
	if camera.global_position == Vector3.ZERO:
		camera.global_position = focus + Vector3(6.0, 3.4, 6.0)
	camera.look_at(focus + Vector3.UP * 0.85, Vector3.UP)
	camera.current = true


## Steps toward the player from the subject so the camera sits on the open
## street side of a kerbside scene instead of inside the frontage behind it.
func _ambient_camera_spot(focus: Vector3, player: Node3D, distance: float) -> Vector3:
	var toward := Vector3.FORWARD
	if player != null:
		toward = player.global_position - focus
		toward.y = 0.0
		if toward.length_squared() > 0.01:
			toward = toward.normalized()
		else:
			toward = Vector3.FORWARD
	return focus + toward * distance + Vector3.UP * 2.0


## Detaches a copy of the viewport camera at its current transform. Captures
## read the window framebuffer a few frames late, so the camera in the saved
## image must not keep moving after the scenario is framed.
func _freeze_capture_camera(scene: Node) -> void:
	var source := get_viewport().get_camera_3d()
	if source == null:
		return
	var frozen := Camera3D.new()
	frozen.name = "CaptureCamera"
	scene.add_child(frozen)
	frozen.global_transform = source.global_transform
	frozen.fov = source.fov
	frozen.near = source.near
	frozen.far = source.far
	frozen.cull_mask = source.cull_mask
	frozen.keep_aspect = source.keep_aspect
	frozen.h_offset = source.h_offset
	frozen.v_offset = source.v_offset
	frozen.projection = source.projection
	frozen.current = true


## Nearest planned interior to a point, optionally filtered by archetype.
func _nearest_enterable(
	city: CityGenerator,
	from: Vector3,
	archetype: String,
	layout := ""
) -> Dictionary:
	if city == null:
		return {}
	var best := 1.0e12
	var pick: Dictionary = {}
	for raw in city.enterable_buildings:
		var entry := raw as Dictionary
		if archetype != "" and String(entry["archetype"]) != archetype:
			continue
		if layout != "" and String(entry.get("layout", "")) != layout:
			continue
		var door: Vector3 = entry["door"]
		var distance := door.distance_to(from)
		if distance < best:
			best = distance
			pick = entry
	if pick.is_empty():
		if layout != "":
			return _nearest_enterable(city, from, archetype, "")
		if archetype != "":
			return _nearest_enterable(city, from, "")
	return pick


## Scrolls the phone's story list so `node_name` sits `offset` pixels below the
## top of the viewport. Called just before capture freezes the tree.
func _frame_story_act(phone: Phone, node_name: String, offset: int) -> void:
	var scroll: ScrollContainer = null
	for child in phone.find_children("*", "ScrollContainer", true, false):
		scroll = child as ScrollContainer
		break
	var matches := phone.find_children(node_name, "", true, false)
	var target: Control = null
	if not matches.is_empty():
		target = matches[0] as Control
	if scroll != null and target != null:
		# The card is the panel wrapping the named VBox; its position is in
		# content coordinates, which is what scroll_vertical counts.
		var panel := target.get_parent() as Control
		var top := panel.position.y if panel != null else target.position.y
		scroll.scroll_vertical = maxi(0, int(top) - offset)


func _apply_scenario(player: Node3D, scenario: String) -> void:
	var camera_rig := player.get_node_or_null("CameraRig") as Node3D

	match scenario:
		"dawn", "day", "dusk", "rain", "storm":
			var clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if clock == null:
				push_warning("[Screenshot] WorldClock not found")
			player.global_position = Vector3(16.6, 0.2, -16.5)
			if camera_rig:
				camera_rig.rotation.y = PI
				camera_rig.set_look_pitch(-0.02)
			if clock != null:
				match scenario:
					"dawn":
						clock.set_hour(6.3, true)
						clock.set_weather("clear", true)
					"day":
						clock.set_hour(9.7, true)
						clock.set_weather("clear", true)
					"dusk":
						clock.set_hour(18.15, true)
						clock.set_weather("clear", true)
					"rain":
						clock.set_hour(21.0, true)
						clock.set_weather("rain", true)
					"storm":
						clock.set_hour(21.5, true)
						clock.set_weather("storm", true)
				clock.time_scale = 0.0
		"first_person", "crouch":
			var clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			player.global_position = Vector3(16.6, 0.2, -16.5)
			if camera_rig:
				camera_rig.rotation.y = PI
				camera_rig.set_look_pitch(-0.02)
			if clock != null:
				clock.set_hour(10.0, true)
				clock.set_weather("clear", true)
				clock.time_scale = 0.0
			var controller := player as PlayerController
			if controller != null:
				if scenario == "first_person":
					controller.camera_rig.set_explicit_view(true)
					controller.firearm.set_armed(true)
				else:
					controller.crouched = true
					controller.camera_rig.set_crouch(1.0)
					controller.firearm.set_armed(false)
		"spawn", "dialogue":
			# Hero view of the opening: the player in front of the safehouse,
			# with the service row and plaza behind. A detached camera keeps the
			# framing fixed when a connected gamepad drifts.
			var spawn_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if spawn_clock != null:
				spawn_clock.set_hour(19.2, true)
				spawn_clock.set_weather("clear", true)
				spawn_clock.time_scale = 0.0
			player.global_position = Vector3(0.0, 0.2, 30.0)
			var spawn_visual := player.get_node_or_null("Visual") as Node3D
			if spawn_visual:
				spawn_visual.rotation.y = 0.0
			var spawn_camera := Camera3D.new()
			spawn_camera.name = "SpawnHeroCamera"
			spawn_camera.fov = 55.0
			player.get_parent().add_child(spawn_camera)
			spawn_camera.global_position = Vector3(2.7, 1.72, 24.4)
			spawn_camera.look_at(Vector3(0.0, 1.05, 30.0), Vector3.UP)
			spawn_camera.current = true
		"spawn_live":
			# The unmodified opening view: spawn position and chase camera as
			# the player first sees them. Used to review camera height, arm
			# length, and framing without a detached hero camera.
			var live_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if live_clock != null:
				live_clock.set_hour(15.4, true)
				live_clock.set_weather("clear", true)
				live_clock.time_scale = 0.0
		"safehouse":
			# Three-quarter view of the safehouse from the avenue so the porch,
			# storeys, windows, and roof are all readable in one frame.
			var house_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if house_clock != null:
				house_clock.set_hour(17.4, true)
				house_clock.set_weather("clear", true)
				house_clock.time_scale = 0.0
			player.global_position = Vector3(5.0, 0.2, 30.0)
			var house_camera := Camera3D.new()
			house_camera.name = "SafehouseCamera"
			house_camera.fov = 52.0
			player.get_parent().add_child(house_camera)
			house_camera.global_position = Vector3(7.4, 2.8, 29.5)
			house_camera.look_at(Vector3(0.0, 3.4, 39.0), Vector3.UP)
			house_camera.current = true
		"pickup":
			# The First Job starts inside the focus reception. Stand across
			# the office doorway so the lit room and glowing objective read
			# from the street; the prompt itself is the interior_pickup shot.
			var pickup_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if pickup_clock != null:
				pickup_clock.set_hour(11.5, true)
				pickup_clock.set_weather("clear", true)
				pickup_clock.time_scale = 0.0
			var pickup_city := player.get_parent().get_node_or_null("City") as CityGenerator
			var pickup_focus: Dictionary = {}
			if pickup_city != null:
				for raw in pickup_city.enterable_buildings:
					var entry := raw as Dictionary
					if bool(entry.get("focus", false)):
						pickup_focus = entry
						break
			if pickup_focus.is_empty():
				push_warning("[Screenshot] No focus reception found")
				return
			var controller := player as PlayerController
			if controller != null:
				controller.firearm.set_armed(false)
				controller.camera_rig.set_explicit_view(true)
			var pickup_outward: Vector3 = (
				(pickup_focus["outward"] as Vector3).normalized()
			)
			player.global_position = (
				(pickup_focus["door"] as Vector3)
				+ pickup_outward * 4.6 + Vector3.UP * 0.2
			)
			if camera_rig:
				camera_rig.rotation.y = atan2(
					pickup_outward.x, pickup_outward.z
				)
				camera_rig.set_look_pitch(-0.03)
		"sidewalk":
			# Stand on the raised slab looking out over the curb and road.
			var sidewalk_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if sidewalk_clock != null:
				sidewalk_clock.set_hour(10.6, true)
				sidewalk_clock.set_weather("clear", true)
				sidewalk_clock.time_scale = 0.0
			player.global_position = Vector3(18.6, 0.32, -16.5)
			if camera_rig:
				camera_rig.rotation.y = -PI * 0.5
		"footing":
			# Daylight profile close-up of the stance foot on the raised slab,
			# with the curb edge and road in frame for height reference.
			var footing_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if footing_clock != null:
				footing_clock.set_hour(11.2, true)
				footing_clock.set_weather("clear", true)
				footing_clock.time_scale = 0.0
			player.global_position = Vector3(19.8, 0.32, -14.2)
			if camera_rig:
				camera_rig.rotation.y = PI * 0.5
				camera_rig.position.y = 0.74
				camera_rig.set_look_pitch(-0.04)
				var footing_arm := camera_rig.get_node_or_null("SpringArm3D") as SpringArm3D
				if footing_arm:
					footing_arm.spring_length = 2.15
					footing_arm.rotation.x = -0.04
				camera_rig.set_process(false)
		"knockdown":
			# Daylight street view of a civilian going down from a shot. The
			# walker is frozen and ticked manually after warm-up so the fall,
			# ground beat, and pavement lift are deterministic in the capture.
			var knockdown_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if knockdown_clock != null:
				knockdown_clock.set_hour(11.4, true)
				knockdown_clock.set_weather("clear", true)
				knockdown_clock.time_scale = 0.0
			var city := player.get_parent().get_node_or_null("City") as CityGenerator
			if city != null:
				for candidate in city.pedestrians:
					if candidate.can_recycle():
						_knockdown_walker = candidate
						break
			player.global_position = Vector3(22.0, 0.2, 37.7)
			if camera_rig:
				camera_rig.rotation.y = 0.0
				camera_rig.set_look_pitch(-0.12)
			if _knockdown_walker != null:
				_knockdown_walker.set_physics_process(false)
				var spot := Vector3(22.0, 0.2, 36.0)
				if city != null:
					var node := city.sidewalk_graph.nearest_node(spot)
					if node >= 0:
						spot = city.sidewalk_graph.point(node)
				_knockdown_walker.call("debug_reset_at", spot)
				_knockdown_walker.rotation.y = PI
				# Stand close so the lying walker is the subject. The player
				# body is hidden at capture time, after warm-up.
				player.global_position = spot + Vector3(1.7, 0.02, 2.3)
				if camera_rig:
					camera_rig.rotation.y = 0.64
					camera_rig.position.y = 1.05
					camera_rig.set_look_pitch(-0.3)
					var knockdown_arm := camera_rig.get_node_or_null(
						"SpringArm3D"
					) as SpringArm3D
					if knockdown_arm:
						knockdown_arm.spring_length = 2.2
						knockdown_arm.rotation.x = -0.3
					camera_rig.set_process(false)
		"puddles":
			# Rain at dusk, looking along the gutter so the wet asphalt, puddle
			# reflections, and lane paint all read in one frame.
			var puddle_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if puddle_clock != null:
				puddle_clock.set_hour(18.4, true)
				puddle_clock.set_weather("rain", true)
				puddle_clock.time_scale = 0.0
			# Stand in the gutter lane, not on the walkway, so passing
			# pedestrians never fill the camera's near plane. Looking north
			# along the curb puts the crosswalk and reflections ahead.
			player.global_position = Vector3(21.2, 0.18, -7.0)
			if camera_rig:
				camera_rig.rotation.y = PI
				camera_rig.set_look_pitch(-0.14)
		"facade":
			# Look at the nearest shop wall from across the curb so glazing,
			# signs, awnings, pilasters, sills, and cornices read.
			var facade_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if facade_clock != null:
				facade_clock.set_hour(9.7, true)
				facade_clock.set_weather("clear", true)
				facade_clock.time_scale = 0.0
			var facade_city := player.get_parent().get_node_or_null("City") as CityGenerator
			var facade_pick := _nearest_enterable(
				facade_city, player.global_position, "shop", ""
			)
			if facade_pick.is_empty():
				push_warning("[Screenshot] No shop frontage found for facade")
				return
			var facade_outward: Vector3 = facade_pick["outward"]
			var facade_door: Vector3 = facade_pick["door"]
			player.global_position = (
				facade_door + facade_outward * 6.5 + Vector3(0.0, 0.2, 0.0)
			)
			if camera_rig:
				camera_rig.rotation.y = atan2(facade_outward.x, facade_outward.z)
				camera_rig.set_look_pitch(0.14)
				var facade_spring := camera_rig.get_node_or_null("SpringArm3D") as SpringArm3D
				if facade_spring:
					facade_spring.rotation.x = 0.14
		"pause":
			var menu := player.get_parent().get_node_or_null("PauseMenu") as PauseMenu
			if menu != null:
				menu.open()
			else:
				push_warning("[Screenshot] PauseMenu not found")
		"map":
			var map := player.get_parent().get_node_or_null("MapScreen") as MapScreen
			if map != null:
				map.open()
			else:
				push_warning("[Screenshot] MapScreen not found")
		"jobs":
			var job_log := player.get_parent().get_node_or_null("JobLog") as JobLog
			if job_log != null:
				job_log.open()
			else:
				push_warning("[Screenshot] JobLog not found")
		"phone":
			var phone := player.get_parent().get_node_or_null("Phone") as Phone
			if phone != null:
				# Stage the reachable moment after First Job: completed, next
				# contract available, later contracts locked. This uses the same
				# save data the runner and catalog restore in play.
				var mission := player.get_parent().get_node_or_null("Mission") as MissionManager
				var catalog := player.get_parent().get_node_or_null("MissionCatalog") as MissionCatalog
				if (
					mission != null
					and catalog != null
					and mission.definition != null
					and mission.definition.id == "first_job"
				):
					var done := mission.get_save_data()
					done["state"] = "done"
					mission.load_save_data(done)
					catalog.reconcile()
				phone.open()
			else:
				push_warning("[Screenshot] Phone not found")
		"story":
			var story_phone := player.get_parent().get_node_or_null("Phone") as Phone
			if story_phone != null:
				# Stage the act-to-act handoff: every act 1 contract is done,
				# act 1 has paid its $2,500, and act 2 is live on Opening Bell.
				var story_mission := player.get_parent().get_node_or_null(
					"Mission"
				) as MissionManager
				var story_catalog := player.get_parent().get_node_or_null(
					"MissionCatalog"
				) as MissionCatalog
				var story_director := player.get_parent().get_node_or_null(
					"StoryDirector"
				) as StoryDirector
				if story_catalog != null and story_mission != null:
					story_catalog.completed.clear()
					for mission_id in [
						"first_job",
						"the_short_straw",
						"heavy_weather",
						"the_quiet_part",
						"rain_check",
						"last_light",
						"rent_day",
						"thin_walls",
						"second_bell",
						"cold_wash",
						"paper_trail",
						"clock_out",
						"night_shift",
						"hot_lot",
						"stack_watch",
						"last_load",
						"waybill",
						"paper_cut",
						"freight_line",
						"closing_book",
					]:
						story_catalog.completed[mission_id] = true
					story_catalog.active_id = ""
					if story_catalog.can_start("opening_bell"):
						story_catalog.start("opening_bell")
				if story_director != null:
					story_director.load_save_data({
						"act_id": "act2",
						"act_index": 1,
						"story_complete": false,
						"active_chapter": "meridian_exchange",
						"completed_chapters": ["lowline", "ash_row", "kilnworks"],
						"fired_beats": [
							"act1_ch1_open",
							"act1_ch1_first_job",
							"act1_ch1_short_straw",
							"act1_ch1_heavy_weather",
							"act1_ch1_last_light",
							"act1_ch2_open",
							"act1_ch2_rent_start",
							"act1_ch2_rent_day",
							"act1_ch2_cold_wash",
							"act1_ch2_clock_out",
							"act1_ch3_open",
							"act1_ch3_night_shift",
							"act1_ch3_waybill",
							"act1_ch3_closing_start",
							"act1_ch3_closing_book",
							"act2_ch1_open",
						],
						"epilogue_played": false,
						"reward_paid": false,
						"act_complete": false,
						"acts": [
							{
								"id": "act1",
								"complete": true,
								"reward_paid": true,
								"epilogue_played": true,
							},
							{
								"id": "act2",
								"complete": false,
								"reward_paid": false,
								"epilogue_played": false,
							},
						],
					})
				story_phone.open()
				story_phone.set_tab(Phone.TAB_STORY)
			else:
				push_warning("[Screenshot] Phone not found for story capture")
		"lowline":
			# Lowline's identity: a night storefront street in the commercial
			# ring, with rain, layered awnings, blade signs, and neon. Search
			# outward from the centre for a commercial block with buildings.
			var ll_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if ll_clock != null:
				ll_clock.set_hour(20.2, true)
				ll_clock.set_weather("rain", true)
				ll_clock.time_scale = 0.0
			var ll_city := player.get_parent().get_node_or_null("City") as CityGenerator
			var ll_block := Vector2i(-1, -1)
			if ll_city != null:
				for radius in range(4, 9):
					for step in radius * 2:
						var i := CityGenerator.CENTER_INDEX + radius
						var j := CityGenerator.CENTER_INDEX - radius + step
						if (
							ll_city.district_at(i, j) == CityGenerator.District.COMMERCIAL
							and ll_city.block_kind(i, j) == "buildings"
						):
							ll_block = Vector2i(i, j)
							break
					if ll_block.x >= 0:
						break
			if ll_block.x >= 0:
				player.global_position = (
					ll_city.block_center(ll_block.x, ll_block.y)
					+ Vector3(0.0, 0.2, 26.0)
				)
			var ll_pick := _nearest_enterable(ll_city, player.global_position, "shop")
			if ll_pick.is_empty():
				push_warning("[Screenshot] No Lowline storefront found")
				return
			var ll_outward: Vector3 = ll_pick["outward"]
			var ll_tangent: Vector3 = ll_pick["tangent"]
			# Stand back and along the street so the capture shows a run of
			# frontage rather than a single doorway.
			player.global_position = (
				ll_pick["door"]
				+ ll_outward * 7.0
				+ ll_tangent * 9.0
				+ Vector3(0.0, 0.2, 0.0)
			)
			if camera_rig != null:
				camera_rig.rotation.y = atan2(ll_outward.x, ll_outward.z)
				camera_rig.set_look_pitch(0.04)
		"street_props":
			# Lowline's wider street kit reads from the sidewalk: a poster
			# column, newspaper boxes, a bike rack, a utility cabinet, and
			# shopfront sandwich boards. Score every commercial curb edge by how
			# many kit families cluster within a few metres, then frame the
			# winning row from the roadway at low evening sun.
			var sp_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if sp_clock != null:
				sp_clock.set_hour(17.4, true)
				sp_clock.set_weather("clear", true)
				sp_clock.time_scale = 0.0
			var sp_city := player.get_parent().get_node_or_null("City") as CityGenerator
			if sp_city == null:
				push_warning("[Screenshot] City not found")
				return
			var sp_controller := player as PlayerController
			if sp_controller != null:
				sp_controller.firearm.set_armed(false)
				sp_controller.camera_rig.set_explicit_view(true)
			var sp_best: Dictionary = {}
			var sp_best_score := -1
			var sp_cache := {}
			var sp_center := CityGenerator.CENTER_INDEX
			for i in range(sp_center - 9, sp_center + 10):
				for j in range(sp_center - 9, sp_center + 10):
					if (
						sp_city.district_at(i, j) != CityGenerator.District.COMMERCIAL
						or sp_city.block_kind(i, j) != "buildings"
					):
						continue
					var block_center := sp_city.block_center(i, j)
					var coord := sp_city.cell_coord_at(block_center)
					if not sp_cache.has(coord):
						sp_cache[coord] = sp_city.plan_cell(coord)
					var plan: CityCellPlan = sp_cache[coord]
					var by_edge := {}
					for raw in plan.street_props:
						var entry := raw as Dictionary
						var origin: Vector3 = (entry["transform"] as Transform3D).origin
						if sp_city.block_at_world(origin) != Vector2i(i, j):
							continue
						var outward := origin - block_center
						outward.y = 0.0
						if outward.length_squared() < 0.01:
							continue
						var edge := Vector2i.ZERO
						if absf(outward.x) > absf(outward.z):
							edge.x = 1 if outward.x > 0.0 else -1
						else:
							edge.y = 1 if outward.z > 0.0 else -1
						if not by_edge.has(edge):
							by_edge[edge] = []
						(by_edge[edge] as Array).append(entry)
					for edge in by_edge:
						var entries: Array = by_edge[edge]
						var outward := Vector3(edge.x, 0.0, edge.y)
						if outward.length_squared() < 0.5:
							continue
						outward = outward.normalized()
						var anchor: Dictionary = entries[0]
						var anchor_kinds := 0
						var anchor_has_kiosk := false
						var anchor_score := -1
						for raw_anchor in entries:
							var anchor_origin: Vector3 = (
								(raw_anchor as Dictionary)["transform"] as Transform3D
							).origin
							var kinds := {}
							for raw_other in entries:
								var other_origin: Vector3 = (
									(raw_other as Dictionary)["transform"] as Transform3D
								).origin
								if anchor_origin.distance_to(other_origin) <= 12.0:
									kinds[String(raw_other["kind"])] = true
							var candidate_score := (
								kinds.size() * 10
								+ (5 if kinds.has("poster_kiosk") else 0)
							)
							if candidate_score > anchor_score:
								anchor_score = candidate_score
								anchor_kinds = kinds.size()
								anchor_has_kiosk = kinds.has("poster_kiosk")
								anchor = raw_anchor
						var score := (
							anchor_kinds * 100
							+ (50 if anchor_has_kiosk else 0)
							+ mini(entries.size(), 9)
						)
						if score > sp_best_score:
							sp_best_score = score
							sp_best = {
								"anchor": anchor,
								"entries": entries,
								"outward": outward,
							}
			if sp_best.is_empty():
				push_warning("[Screenshot] No Lowline street props found")
				return
			var sp_anchor: Transform3D = (sp_best["anchor"] as Dictionary)["transform"]
			var sp_outward: Vector3 = sp_best["outward"]
			var sp_tangent := Vector3(-sp_outward.z, 0.0, sp_outward.x)
			var sp_along := 0.0
			var sp_centroid := Vector3.ZERO
			var sp_near_count := 0
			for raw in sp_best["entries"]:
				var origin: Vector3 = (raw["transform"] as Transform3D).origin
				if origin.distance_to(sp_anchor.origin) <= 14.0:
					sp_along += (origin - sp_anchor.origin).dot(sp_tangent)
					sp_centroid += origin
					sp_near_count += 1
			sp_centroid /= float(sp_near_count)
			var sp_side := 1.0 if sp_along >= 0.0 else -1.0
			var sp_spot := (
				sp_centroid + sp_outward * 6.4 - sp_tangent * sp_side * 1.8
			)
			sp_spot.y = 0.2
			player.global_position = sp_spot
			var sp_target := sp_centroid + Vector3(0.0, 1.15, 0.0)
			if camera_rig != null:
				camera_rig.rotation.y = atan2(
					-(sp_target.x - sp_spot.x), -(sp_target.z - sp_spot.z)
				)
				camera_rig.set_look_pitch(-0.08)
		"ash_clock":
			# Ash Row's landmark reads from the road south of the plaza: the
			# clock faces sit high on the brick shaft, and the terrace kit lines
			# the kerb below. Dusk keeps the cream faces legible against the sky.
			var ac_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if ac_clock != null:
				ac_clock.set_hour(17.4, true)
				ac_clock.set_weather("clear", true)
				ac_clock.time_scale = 0.0
			var ac_mission := get_tree().get_first_node_in_group("mission") as MissionManager
			if ac_mission != null:
				ac_mission.start_mission("res://data/missions/rent_day.json", true)
			var ac_city := player.get_parent().get_node_or_null("City") as CityGenerator
			var ac_spot := Vector3(-486.0, 0.2, 76.0)
			var ac_target := Vector3(-486.0, 24.0, 54.0)
			if ac_city != null:
				var ac_center := ac_city.ash_clock_tower_center()
				ac_target = ac_center + Vector3(0.0, 24.0, 0.0)
				ac_spot = ac_center + Vector3(0.0, 0.2, 22.0)
			player.global_position = ac_spot
			var ac_controller := player as PlayerController
			if ac_controller != null:
				ac_controller.firearm.set_armed(false)
				ac_controller.camera_rig.set_explicit_view(true)
			if camera_rig != null:
				camera_rig.rotation.y = atan2(
					-(ac_target.x - ac_spot.x), -(ac_target.z - ac_spot.z)
				)
				camera_rig.set_look_pitch(0.50)
		"kilnworks":
			# Kilnworks' landmark reads from the road south of the gate: the
			# brick stack, its ember crown, and the two shorter flues rise over
			# the boiler house while the yard sheds frame the kerb below.
			var kw_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if kw_clock != null:
				kw_clock.set_hour(17.8, true)
				kw_clock.set_weather("clear", true)
				kw_clock.time_scale = 0.0
			var kw_mission := get_tree().get_first_node_in_group("mission") as MissionManager
			if kw_mission != null:
				kw_mission.start_mission("res://data/missions/night_shift.json", true)
			var kw_city := player.get_parent().get_node_or_null("City") as CityGenerator
			var kw_spot := Vector3(533.88, 0.2, 86.0)
			var kw_target := Vector3(533.88, 26.0, 54.0)
			if kw_city != null:
				var kw_center := kw_city.kilnworks_tower_center()
				kw_target = kw_center + Vector3(0.0, 26.0, 0.0)
				kw_spot = kw_center + Vector3(0.0, 0.2, 32.0)
			player.global_position = kw_spot
			var kw_controller := player as PlayerController
			if kw_controller != null:
				kw_controller.firearm.set_armed(false)
				kw_controller.camera_rig.set_explicit_view(true)
			if camera_rig != null:
				camera_rig.rotation.y = atan2(
					-(kw_target.x - kw_spot.x), -(kw_target.z - kw_spot.z)
				)
				camera_rig.set_look_pitch(0.62)
		"meridian":
			# Meridian's identity reads as a district: a raised view frames
			# the slender Spire and its lit crown above the surrounding
			# towers. The player waits at the gate so the cell ring loads
			# around the landmark and the HUD keeps a live Meridian objective.
			var md_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if md_clock != null:
				md_clock.set_hour(16.2, true)
				md_clock.set_weather("clear", true)
				md_clock.time_scale = 0.0
			var md_mission := get_tree().get_first_node_in_group("mission") as MissionManager
			if md_mission != null:
				md_mission.start_mission("res://data/missions/opening_bell.json", true)
			var md_city := player.get_parent().get_node_or_null("City") as CityGenerator
			var md_center := Vector3(267.62, 0.0, -162.0)
			if md_city != null:
				md_center = md_city.meridian_tower_center()
				player.global_position = md_city.meridian_position() + Vector3(0.0, 0.2, 0.0)
			var md_controller := player as PlayerController
			if md_controller != null:
				md_controller.firearm.set_armed(false)
				md_controller.camera_rig.set_explicit_view(true)
			var md_camera := Camera3D.new()
			md_camera.name = "MeridianCaptureCamera"
			player.get_parent().add_child(md_camera)
			md_camera.global_position = md_center + Vector3(20.0, 118.0, 115.0)
			md_camera.look_at(md_center + Vector3(0.0, 138.0, 0.0), Vector3.UP)
			md_camera.fov = 50.0
			md_camera.current = true
		"landmark":
			# The Lowline landmark sign reads from the street south of the
			# tower: stand in first person on the road and look straight up at
			# the south-face board and the crown band.
			var lm_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if lm_clock != null:
				lm_clock.set_hour(20.1, true)
				lm_clock.set_weather("clear", true)
				lm_clock.time_scale = 0.0
			var lm_city := player.get_parent().get_node_or_null("City") as CityGenerator
			var lm_spot := Vector3(54.0, 0.2, 27.5)
			var lm_target := Vector3(54.0, 26.0, 15.0)
			if lm_city != null:
				lm_target = (
					lm_city.block_center(
						CityGenerator.CENTER_INDEX + 1, CityGenerator.CENTER_INDEX
					)
					+ Vector3(0.0, 26.0, 15.0)
				)
			player.global_position = lm_spot
			var lm_controller := player as PlayerController
			if lm_controller != null:
				lm_controller.firearm.set_armed(false)
				lm_controller.camera_rig.set_explicit_view(true)
			if camera_rig != null:
				camera_rig.rotation.y = atan2(
					-(lm_target.x - lm_spot.x), -(lm_target.z - lm_spot.z)
				)
				camera_rig.set_look_pitch(1.10)
		"night_street":
			# Stand in the pool of the nearest working practical, looking back
			# at the lit head. Broken and flickering fixtures are covered by the
			# world suite rather than a single unlucky capture.
			var clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if clock != null:
				clock.set_hour(21.6, true)
				clock.set_weather("clear", true)
				clock.time_scale = 0.0
			var target := Vector3(18.5, 0.0, -18.5)
			var best := INF
			for node in get_tree().get_nodes_in_group("city_lights"):
				var light := node as OmniLight3D
				if light == null or not is_instance_valid(light):
					continue
				if bool(light.get_meta("broken", false)) \
						or bool(light.get_meta("user_disabled", false)):
					continue
				var base := light.global_position - Vector3(1.25, 5.15, 0)
				var distance := base.length()
				if distance < best:
					best = distance
					target = base
			# Stand in the intersection outside the block so the facade does
			# not crowd the frame. The block centre comes from the authored
			# plan, not a nominal 54 m pitch.
			var night_city := player.get_parent().get_node_or_null("City") as CityGenerator
			var block_center := Vector3.ZERO
			if night_city != null:
				var night_block := night_city.block_at_world(target)
				block_center = night_city.block_center(night_block.x, night_block.y)
			else:
				block_center = Vector3(
					round(target.x / 54.0) * 54.0, 0.0,
					round(target.z / 54.0) * 54.0
				)
			var outward := target - block_center
			outward.y = 0.0
			outward = outward.normalized()
			player.global_position = target + outward * 6.2 + Vector3(0.0, 0.2, 0.0)
			if camera_rig:
				var to_target := target - player.global_position
				camera_rig.rotation.y = atan2(-to_target.x, -to_target.z)
				camera_rig.set_look_pitch(0.12)
				var spring := camera_rig.get_node_or_null("SpringArm3D") as SpringArm3D
				if spring != null:
					spring.rotation.x = 0.12
		"edge", "coast":
			var clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if clock != null:
				clock.set_hour(15.6, true)
				clock.set_weather("clear", true)
				clock.time_scale = 0.0
			if scenario == "edge":
				player.global_position = Vector3(846.0, 0.2, 36.0)
				if camera_rig != null:
					camera_rig.rotation.y = -PI * 0.5
					camera_rig.set_look_pitch(-0.03)
			else:
				var terrain := player.get_parent().get_node_or_null("Terrain") as CityTerrain
				var shore_y := 0.2
				if terrain != null:
					shore_y = terrain.height_at(-900.0, 27.0) + 0.2
				player.global_position = Vector3(-900.0, shore_y, 27.0)
				if camera_rig != null:
					camera_rig.rotation.y = PI * 0.5
					camera_rig.set_look_pitch(-0.03)
		"interior_upper":
			# Stand just inside a stair frontage and look across the room at
			# the rear stair, open ceiling slot, and upper landing.
			var clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if clock != null:
				clock.set_hour(17.2, true)
				clock.set_weather("clear", true)
				clock.time_scale = 0.0
			var city := player.get_parent().get_node_or_null("City") as CityGenerator
			var pick: Dictionary = {}
			var best := 1.0e12
			if city != null:
				for raw in city.enterable_buildings:
					var entry := raw as Dictionary
					if not bool(entry.get("upper", false)):
						continue
					var distance := (entry["door"] as Vector3).distance_to(
						player.global_position
					)
					if distance < best:
						best = distance
						pick = entry
			if pick.is_empty():
				push_warning("[Screenshot] No upper-floor frontage found")
				return
			var door: Vector3 = pick["door"]
			var outward: Vector3 = pick["outward"]
			var controller := player as PlayerController
			if controller != null:
				controller.firearm.set_armed(false)
				controller.camera_rig.set_explicit_view(true)
			player.global_position = (
				door - outward * 2.0 + Vector3(0.0, 0.2, 0.0)
			)
			if camera_rig != null:
				camera_rig.rotation.y = atan2(outward.x, outward.z)
				camera_rig.set_look_pitch(0.02)
		"interior_apartment":
			# Stand in a mixed-use apartment above a shop, looking across the
			# bed, wardrobe, sofa, and rug toward the street windows.
			var clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if clock != null:
				clock.set_hour(17.2, true)
				clock.set_weather("clear", true)
				clock.time_scale = 0.0
			var city := player.get_parent().get_node_or_null("City") as CityGenerator
			var pick: Dictionary = {}
			var best := 1.0e12
			if city != null:
				for raw in city.enterable_buildings:
					var entry := raw as Dictionary
					if (
						not bool(entry.get("upper", false))
						or String(entry.get("upper_kind", "")) != "apartment"
					):
						continue
					var distance := (entry["door"] as Vector3).distance_to(
						player.global_position
					)
					if distance < best:
						best = distance
						pick = entry
			if pick.is_empty():
				push_warning("[Screenshot] No apartment upper found")
				return
			var outward: Vector3 = pick["outward"]
			var tangent: Vector3 = pick["tangent"]
			var room_center: Vector3 = pick["room_center"]
			var room_size: Vector3 = pick["room_size"]
			var upper_size: Vector3 = pick["upper_size"]
			var controller := player as PlayerController
			if controller != null:
				controller.firearm.set_armed(false)
				controller.camera_rig.set_explicit_view(true)
			player.global_position = (
				room_center
				- outward * (room_size.z * 0.5 - 1.4)
				- tangent * (upper_size.x * 0.5 - 1.4)
				+ Vector3(0.0, float(pick["upper_floor"]) + 0.2, 0.0)
			)
			if camera_rig != null:
				var look := (outward + tangent * 0.28).normalized()
				camera_rig.rotation.y = atan2(-look.x, -look.z)
				camera_rig.set_look_pitch(-0.06)
		"interior_upper_room":
			# Stand in the upper room looking back at the stair opening and
			# guard rail, with the work desk and storage in frame.
			var clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if clock != null:
				clock.set_hour(17.2, true)
				clock.set_weather("clear", true)
				clock.time_scale = 0.0
			var city := player.get_parent().get_node_or_null("City") as CityGenerator
			var pick: Dictionary = {}
			var best := 1.0e12
			if city != null:
				for raw in city.enterable_buildings:
					var entry := raw as Dictionary
					if not bool(entry.get("upper", false)):
						continue
					var distance := (entry["door"] as Vector3).distance_to(
						player.global_position
					)
					if distance < best:
						best = distance
						pick = entry
			if pick.is_empty():
				push_warning("[Screenshot] No upper-floor frontage found")
				return
			var outward: Vector3 = pick["outward"]
			var tangent: Vector3 = pick["tangent"]
			var room_center: Vector3 = pick["room_center"]
			var room_size: Vector3 = pick["room_size"]
			var controller := player as PlayerController
			if controller != null:
				controller.firearm.set_armed(false)
				controller.camera_rig.set_explicit_view(true)
			player.global_position = (
				room_center + outward * (room_size.z * 0.5 - 0.8)
				+ tangent * (-room_size.x * 0.5 + 0.8)
				+ Vector3(0.0, float(pick["upper_floor"]) + 0.2, 0.0)
			)
			if camera_rig != null:
				var look := (-outward + tangent * 0.40).normalized()
				camera_rig.rotation.y = atan2(-look.x, -look.z)
				camera_rig.set_look_pitch(-0.03)
		"interior_service":
			# Stand at a loaded café bar with the coffee counter in reach, so
			# the capture shows the diegetic prompt and the bar itself.
			var clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if clock != null:
				clock.set_hour(18.45, true)
				clock.set_weather("clear", true)
				clock.time_scale = 0.0
			var controller := player as PlayerController
			if controller != null:
				controller.firearm.set_armed(false)
				controller.camera_rig.set_explicit_view(true)
			var best := 1.0e12
			var coffee: Dictionary = {}
			for node in get_tree().get_nodes_in_group("city_cells"):
				var cell := node as CityCell
				for raw in cell.interactable_services:
					var service := raw as Dictionary
					if String(service.get("kind", "")) != "coffee":
						continue
					var distance := player.global_position.distance_to(
						service["position"] as Vector3
					)
					if distance < best:
						best = distance
						coffee = service
			if coffee.is_empty():
				push_warning("[Screenshot] No loaded café counter found")
				return
			var position: Vector3 = coffee["position"]
			var facing: Vector3 = coffee.get("facing", Vector3.FORWARD)
			# `facing` points from the customer spot at the counter, so step
			# back along it to frame the bar instead of standing inside it.
			player.global_position = position - facing * 1.45 + Vector3(0.0, 0.2, 0.0)
			if camera_rig != null:
				camera_rig.rotation.y = atan2(-facing.x, -facing.z)
				camera_rig.set_look_pitch(-0.08)
		"interior_pickup":
			# The First Job now starts inside the focus reception. Stand just
			# inside the doorway so the capture shows the doorway framing, the
			# front desk, and the live pickup marker together.
			var clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if clock != null:
				clock.set_hour(17.2, true)
				clock.set_weather("clear", true)
				clock.time_scale = 0.0
			var controller := player as PlayerController
			if controller != null:
				controller.firearm.set_armed(false)
				controller.camera_rig.set_explicit_view(true)
			var city := player.get_parent().get_node_or_null("City") as CityGenerator
			var focus: Dictionary = {}
			if city != null:
				for raw in city.enterable_buildings:
					var entry := raw as Dictionary
					if bool(entry.get("focus", false)):
						focus = entry
						break
			if focus.is_empty():
				push_warning("[Screenshot] No focus reception found")
				return
			var outward: Vector3 = (focus["outward"] as Vector3).normalized()
			var room_center: Vector3 = focus["room_center"]
			var tangent: Vector3 = (focus["tangent"] as Vector3).normalized()
			player.global_position = (
				room_center + outward * 1.90 + tangent * 1.00 + Vector3.UP * 0.2
			)
			if camera_rig != null:
				# Look in from the door, biased toward the reception counter on
				# the left wall so the desk, stair, and marker share the frame.
				camera_rig.rotation.y = atan2(outward.x, outward.z) + 0.32
				camera_rig.set_look_pitch(-0.03)
		"interior", "interior_boutique", "interior_cafe", "interior_home", "interior_office", "interior_club", "interior_hotel", "interior_concourse", "storefront":
			var main := player.get_parent()
			var clock := main.get_node_or_null("WorldClock") as WorldClock
			var interior_hour := 18.45
			if scenario == "storefront":
				interior_hour = 13.4
			elif scenario == "interior_home":
				interior_hour = 19.15
			elif scenario == "interior_office":
				interior_hour = 16.8
			elif scenario == "interior_club":
				interior_hour = 21.6
			elif scenario == "interior_hotel":
				interior_hour = 17.2
			elif scenario == "interior_concourse":
				interior_hour = 18.6
			if clock != null:
				clock.set_hour(interior_hour, true)
				clock.set_weather("clear", true)
				clock.time_scale = 0.0
			var city := main.get_node_or_null("City") as CityGenerator
			var archetype := "shop"
			var layout := ""
			if scenario == "interior_home":
				archetype = "lobby"
				layout = "home"
			elif scenario == "interior_office":
				archetype = "office"
			elif scenario == "interior_cafe":
				layout = "cafe"
			elif scenario == "interior":
				layout = "market"
			elif scenario == "interior_boutique":
				layout = "boutique"
			elif scenario == "interior_club":
				layout = "club"
			elif scenario == "interior_hotel":
				layout = "hotel"
			elif scenario == "interior_concourse":
				archetype = "lobby"
				layout = "concourse"
			var pick := _nearest_enterable(
				city, player.global_position, archetype, layout
			)
			if pick.is_empty():
				push_warning("[Screenshot] No matching enterable room found")
				return
			var outward: Vector3 = pick["outward"]
			var tangent: Vector3 = pick["tangent"]
			var door: Vector3 = pick["door"]
			var room_size: Vector3 = pick["room_size"]
			var controller := player as PlayerController
			if controller != null:
				controller.firearm.set_armed(false)
				controller.camera_rig.set_explicit_view(true)
			if scenario == "storefront":
				player.global_position = (
					door + outward * 5.5 + Vector3(0.0, 0.2, 0.0)
				)
				if camera_rig != null:
					camera_rig.rotation.y = atan2(outward.x, outward.z)
			elif scenario in [
				"interior_boutique", "interior_home", "interior_office",
				"interior_club", "interior_hotel", "interior_concourse"
			]:
				# Stand just inside the threshold and look across the room, so
				# the furniture and side walls read in depth.
				var inward_shift := 0.6
				if scenario == "interior_boutique":
					inward_shift = 0.35
				player.global_position = (
					door - outward * 1.7 + tangent * inward_shift
					+ Vector3(0.0, 0.2, 0.0)
				)
				if camera_rig != null:
					var inward_yaw := 0.28
					if scenario == "interior_boutique":
						inward_yaw = 0.42
					camera_rig.rotation.y = (
						atan2(outward.x, outward.z) + inward_yaw
					)
			else:
				# Stand at the back of the room looking out through the open
				# door, so the counter, shelving, and street read together.
				player.global_position = (
					door - outward * (room_size.z - 1.0)
					+ Vector3(0.0, 0.2, 0.0)
				)
				if camera_rig != null:
					camera_rig.rotation.y = atan2(-outward.x, -outward.z)
			if camera_rig != null:
				var interior_pitch := 0.06 if scenario == "storefront" else -0.03
				camera_rig.set_look_pitch(interior_pitch)
				var spring := camera_rig.get_node_or_null("SpringArm3D") as SpringArm3D
				if spring != null:
					spring.rotation.x = interior_pitch
		"bench":
			var main := player.get_parent()
			var clock := main.get_node_or_null("WorldClock") as WorldClock
			if clock != null:
				clock.set_hour(19.4, true)
				clock.set_weather("clear", true)
				clock.time_scale = 0.0
			var interactor := main.get_node_or_null("StreetInteractor") as StreetInteractor
			var best := 1.0e9
			var bench := Transform3D()
			for node in get_tree().get_nodes_in_group("city_cells"):
				var cell := node as CityCell
				if cell == null:
					continue
				for transform in cell.interactable_benches:
					var distance := player.global_position.distance_to(transform.origin)
					if distance < best:
						best = distance
						bench = transform
			if best < 1.0e9 and interactor != null:
				player.global_position = bench.origin + Vector3(0.0, 0.2, 0.0)
				interactor.interact_with_nearest()
				if camera_rig != null:
					var facing := atan2(-bench.basis.z.x, -bench.basis.z.z)
					camera_rig.rotation.y = facing + PI * 0.72
					camera_rig.set_look_pitch(-0.12)
				else:
					push_warning("[Screenshot] No bench found")
		"street_commerce":
			# A café frontage from across the sidewalk: doorway, two tables,
			# chairs, and umbrellas in one frame, with two walkers seated so
			# the seating reads as in use during the daytime lull.
			var cafe_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if cafe_clock != null:
				cafe_clock.set_hour(12.4, true)
				cafe_clock.set_weather("clear", true)
				cafe_clock.time_scale = 0.0
			var cafe_city := player.get_parent().get_node_or_null("City") as CityGenerator
			var cafe_site: Dictionary = {}
			var cafe_best := INF
			if cafe_city != null:
				for raw_site in cafe_city.commerce_sites:
					var candidate := raw_site as Dictionary
					if String(candidate.get("kind", "")) != "cafe":
						continue
					var cafe_anchor: Vector3 = candidate["anchor"]
					var cafe_distance := cafe_anchor.distance_squared_to(
						player.global_position
					)
					if cafe_distance < cafe_best:
						cafe_best = cafe_distance
						cafe_site = candidate
			if cafe_site.is_empty():
				push_warning("[Screenshot] No café commerce site found")
				return
			var cafe_anchor: Vector3 = cafe_site["anchor"]
			var cafe_outward: Vector3 = (cafe_site["outward"] as Vector3).normalized()
			var cafe_tangent: Vector3 = (cafe_site["tangent"] as Vector3).normalized()
			var cafe_spot := cafe_anchor + cafe_outward * 5.4 + cafe_tangent * 2.0
			player.global_position = Vector3(cafe_spot.x, 0.2, cafe_spot.z)
			var cafe_target := (
				cafe_anchor + cafe_outward * 1.2 - cafe_tangent * 0.4
			)
			if camera_rig != null:
				camera_rig.rotation.y = atan2(
					-(cafe_target.x - cafe_spot.x), -(cafe_target.z - cafe_spot.z)
				)
				camera_rig.set_look_pitch(-0.09)
			var cafe_controller := player as PlayerController
			if cafe_controller != null:
				cafe_controller.firearm.set_armed(false)
				cafe_controller.camera_rig.set_explicit_view(true)
			var cafe_visual := player.get_node_or_null("Visual") as Node3D
			if cafe_visual != null:
				cafe_visual.visible = false
			player.set_physics_process(false)
			var cafe_seats: Array[Dictionary] = []
			if cafe_city != null:
				for raw_seat in cafe_city.activity_cafe_seats:
					var entry := raw_seat as Dictionary
					var seat: Vector3 = entry["seat"]
					if seat.distance_to(cafe_anchor) < 5.0:
						cafe_seats.append(entry)
			var cafe_walkers := get_tree().get_nodes_in_group("pedestrians")
			for index in mini(cafe_seats.size(), 2):
				if index >= cafe_walkers.size():
					break
				var sitter := cafe_walkers[index] as Pedestrian
				var seat: Vector3 = cafe_seats[index]["seat"]
				sitter.debug_reset_at(Vector3(seat.x, 0.12, seat.z))
				sitter.debug_activity(PedestrianActivity.Kind.SIT, cafe_seats[index])
		"street_vendor":
			# A snack cart on the kerb: canopy, produce, and the contextual
			# purchase prompt, with the player standing at the counter.
			var vendor_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if vendor_clock != null:
				vendor_clock.set_hour(12.8, true)
				vendor_clock.set_weather("clear", true)
				vendor_clock.time_scale = 0.0
			var vendor_city := player.get_parent().get_node_or_null("City") as CityGenerator
			var vendor_site: Dictionary = {}
			var vendor_best := INF
			if vendor_city != null:
				for raw_site in vendor_city.street_vendors:
					var candidate := raw_site as Dictionary
					var vendor_anchor: Vector3 = candidate["anchor"]
					var vendor_distance := vendor_anchor.distance_squared_to(
						player.global_position
					)
					if vendor_distance < vendor_best:
						vendor_best = vendor_distance
						vendor_site = candidate
				if vendor_site.is_empty():
					for raw_site in vendor_city.commerce_sites:
						var candidate := raw_site as Dictionary
						if String(candidate.get("kind", "")) != "vendor":
							continue
						var vendor_anchor: Vector3 = candidate["anchor"]
						var vendor_distance := (
							vendor_anchor.distance_squared_to(
								player.global_position
							)
						)
						if vendor_distance < vendor_best:
							vendor_best = vendor_distance
							vendor_site = candidate
			if vendor_site.is_empty():
				push_warning("[Screenshot] No vendor commerce site found")
				return
			var vendor_anchor: Vector3 = vendor_site["anchor"]
			var vendor_outward: Vector3 = (
				vendor_site["outward"] as Vector3
			).normalized()
			var vendor_tangent: Vector3 = (
				vendor_site["tangent"] as Vector3
			).normalized()
			var vendor_service: Vector3 = (
				vendor_site["service"] as Dictionary
			)["position"]
			var vendor_spot := (
				vendor_anchor + vendor_outward * 2.3 - vendor_tangent * 1.1
			)
			player.global_position = Vector3(vendor_spot.x, 0.2, vendor_spot.z)
			var vendor_face := vendor_anchor + Vector3(0.0, 0.9, 0.0) - vendor_spot
			if camera_rig != null:
				camera_rig.rotation.y = atan2(-vendor_face.x, -vendor_face.z)
				camera_rig.set_look_pitch(-0.1)
			var vendor_controller := player as PlayerController
			if vendor_controller != null:
				vendor_controller.firearm.set_armed(false)
				vendor_controller.camera_rig.set_explicit_view(true)
			var vendor_visual := player.get_node_or_null("Visual") as Node3D
			if vendor_visual != null:
				vendor_visual.visible = false
			# A customer waiting at the counter sells the commerce idea better
			# than an empty cart. The vendor behind the counter keeps its post.
			var vendor_walkers := get_tree().get_nodes_in_group("pedestrians")
			for raw_walker in vendor_walkers:
				var customer := raw_walker as Pedestrian
				if customer == null or customer.is_street_vendor():
					continue
				var customer_spot := vendor_service + vendor_tangent * 0.85
				customer_spot -= vendor_outward * 0.35
				customer.debug_reset_at(
					Vector3(customer_spot.x, 0.12, customer_spot.z)
				)
				customer.rotation.y = atan2(-vendor_outward.x, -vendor_outward.z)
				customer.debug_activity(PedestrianActivity.Kind.TALK)
				break
		"street_activity":
			# A shopfront in daylight: one window shopper with a bag and one
			# staff member on a coffee break further along the same frontage.
			var activity_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if activity_clock != null:
				activity_clock.set_hour(11.6, true)
				activity_clock.set_weather("clear", true)
				activity_clock.time_scale = 0.0
			var activity_city := player.get_parent().get_node_or_null("City") as CityGenerator
			if activity_city == null:
				push_warning("[Screenshot] No city for the street-activity capture")
				return
			var browse_errands: Array[Dictionary] = []
			var break_errands: Array[Dictionary] = []
			for raw_errand in activity_city.activity_errands:
				var errand := raw_errand as Dictionary
				match String(errand.get("kind", "")):
					"browse":
						browse_errands.append(errand)
					"break":
						break_errands.append(errand)
			var browse_pick: Dictionary = {}
			var break_pick: Dictionary = {}
			var pair_best := INF
			for candidate in browse_errands:
				var candidate_point: Vector3 = candidate["point"]
				var nearest_break: Dictionary = {}
				var nearest_distance := 16.0 * 16.0
				for raw_break in break_errands:
					var candidate_break := raw_break as Dictionary
					var break_distance := (
						(candidate_break["point"] as Vector3)
						.distance_squared_to(candidate_point)
					)
					if break_distance < nearest_distance:
						nearest_distance = break_distance
						nearest_break = candidate_break
				if nearest_break.is_empty():
					continue
				var score := candidate_point.distance_squared_to(
					player.global_position
				)
				score += nearest_distance * 0.2
				if score < pair_best:
					pair_best = score
					browse_pick = candidate
					break_pick = nearest_break
			if browse_pick.is_empty():
				var browse_best := INF
				for candidate in browse_errands:
					var distance := (
						(candidate["point"] as Vector3)
						.distance_squared_to(player.global_position)
					)
					if distance < browse_best:
						browse_best = distance
						browse_pick = candidate
			if browse_pick.is_empty():
				push_warning("[Screenshot] No shop window found for the activity capture")
				return
			var browse_point: Vector3 = browse_pick["point"]
			var browse_outward: Vector3 = (
				browse_pick.get("outward", Vector3.FORWARD) as Vector3
			).normalized()
			var browse_tangent: Vector3 = (
				browse_pick.get("tangent", Vector3.RIGHT) as Vector3
			).normalized()
			var browse_side := float(browse_pick.get("side", 1.0))
			var focus := browse_point
			if not break_pick.is_empty():
				focus = (browse_point + (break_pick["point"] as Vector3)) * 0.5
			var street_spot := focus + browse_outward * 5.2
			street_spot += browse_tangent * browse_side * 1.2
			player.global_position = Vector3(street_spot.x, 0.2, street_spot.z)
			var street_face := focus + Vector3(0.0, 1.25, 0.0) - street_spot
			if camera_rig != null:
				camera_rig.rotation.y = atan2(-street_face.x, -street_face.z)
				camera_rig.set_look_pitch(-0.05)
			var activity_controller := player as PlayerController
			if activity_controller != null:
				activity_controller.firearm.set_armed(false)
				activity_controller.camera_rig.set_explicit_view(true)
			var activity_visual := player.get_node_or_null("Visual") as Node3D
			if activity_visual != null:
				activity_visual.visible = false
			var actors: Array[Pedestrian] = []
			for raw_walker in get_tree().get_nodes_in_group("pedestrians"):
				var actor := raw_walker as Pedestrian
				if actor != null and not actor.is_street_vendor():
					actors.append(actor)
			var shopper: Pedestrian = null
			var worker: Pedestrian = null
			for actor in actors:
				if shopper == null and actor._walker_variant_index == 0:
					shopper = actor
				if worker == null and actor._walker_variant_index == 2:
					worker = actor
			if shopper == null and not actors.is_empty():
				shopper = actors[0]
			if worker == null:
				for actor in actors:
					if actor != shopper:
						worker = actor
						break
			if shopper != null:
				shopper.debug_reset_at(
					Vector3(browse_point.x, 0.12, browse_point.z)
				)
				shopper.rotation.y = float(browse_pick.get("yaw", 0.0))
				shopper.debug_carry("shopping_bag")
				shopper.debug_activity(PedestrianActivity.Kind.BROWSE)
			if worker != null and not break_pick.is_empty():
				var break_point: Vector3 = break_pick["point"]
				worker.debug_reset_at(
					Vector3(break_point.x, 0.12, break_point.z)
				)
				worker.rotation.y = atan2(
					-(street_spot.x - break_point.x),
					-(street_spot.z - break_point.z)
				)
				worker.debug_carry("coffee_cup")
				worker.debug_activity(
					int(break_pick.get(
						"activity", PedestrianActivity.Kind.LEAN
					))
				)
		"failed":
			player.global_position = Vector3(18.0, 0.2, 20.5)
			if camera_rig:
				camera_rig.rotation.y = -0.25
			var mission := player.get_parent().get_node_or_null("Mission") as MissionManager
			if mission != null:
				mission.fail_mission("You were knocked out")
			else:
				push_warning("[Screenshot] MissionManager not found")
		"traffic":
			# Stand on the north-east sidewalk looking at the nearby intersection
			# with the lane/light debug overlay enabled. The foot chase camera
			# sits against the facade here, so a detached three-quarter view of
			# the nearest intersection makes the overlay the subject.
			player.global_position = Vector3(36.0, 0.2, 44.0)
			if camera_rig:
				camera_rig.rotation.y = 0.5
			var traffic_city := player.get_parent().get_node_or_null("City") as CityGenerator
			if (
				traffic_city != null
				and not traffic_city.road_centers_x.is_empty()
				and not traffic_city.road_centers_z.is_empty()
			):
				var junction := player.global_position
				var junction_distance := INF
				for road_x in traffic_city.road_centers_x:
					for road_z in traffic_city.road_centers_z:
						var center := Vector3(road_x, 0.0, road_z)
						var distance := center.distance_squared_to(player.global_position)
						if distance < junction_distance:
							junction_distance = distance
							junction = center
				var overview := Camera3D.new()
				overview.name = "TrafficOverviewCamera"
				overview.fov = 58.0
				player.get_parent().add_child(overview)
				overview.global_position = junction + Vector3(-15.0, 14.0, 15.0)
				overview.look_at(junction + Vector3(0.0, 0.6, 0.0), Vector3.UP)
				overview.current = true
			var debug := get_tree().get_first_node_in_group("traffic_debug") as TrafficDebug
			if debug != null:
				debug.set_enabled(true)
			else:
				push_warning("[Screenshot] TrafficDebug not found")
		"pedestrians":
			# Stand on the avenue looking south at the zebra crossing between
			# the centre block and its eastern neighbour. Five walkers spread
			# across the stripes, both directions represented, with the AI
			# overlay showing the crossing edge and their routes.
			player.global_position = Vector3(27.0, 0.2, 11.0)
			if camera_rig:
				camera_rig.rotation.y = PI
			var visual := player.get_node_or_null("Visual") as Node3D
			if visual:
				visual.rotation.y = PI
			var city := player.get_parent().get_node_or_null("City") as CityGenerator
			var walkers := get_tree().get_nodes_in_group("pedestrians")
			if city != null and city.sidewalk_graph != null and walkers.size() >= 5:
				var graph := city.sidewalk_graph
				var west := graph.block_node(15, 15, 2)
				var east := graph.block_node(16, 15, 3)
				var start := graph.point(west)
				var finish := graph.point(east)
				var spread := [0.06, 0.26, 0.46, 0.66, 0.86]
				for index in spread.size():
					var walker := walkers[index] as Pedestrian
					if index % 2 == 0:
						walker.debug_place(west, east)
					else:
						walker.debug_place(east, west)
					walker.global_position = start.lerp(finish, spread[index])
			else:
				push_warning("[Screenshot] Sidewalk graph or pedestrians not found")
			var debug := get_tree().get_first_node_in_group("traffic_debug") as TrafficDebug
			if debug != null:
				debug.set_enabled(true)
			else:
				push_warning("[Screenshot] TrafficDebug not found")
		"pedestrian_activity":
			# Stand along the sidewalk beside the street bench nearest spawn and
			# stage the four secondary idles: sit, phone, smoke, talk, lean.
			var activity_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if activity_clock != null:
				activity_clock.set_weather("clear", true)
				activity_clock.set_hour(11.0, true)
			var activity_city := player.get_parent().get_node_or_null("City") as CityGenerator
			var activity_walkers := get_tree().get_nodes_in_group("pedestrians")
			if (
				activity_city == null
				or activity_city.activity_benches.is_empty()
				or activity_walkers.size() < 5
			):
				push_warning("[Screenshot] Activity bench or walkers not found")
			else:
				var activity_bench: Dictionary = {}
				var bench_distance := INF
				for raw_bench in activity_city.activity_benches:
					var candidate := raw_bench as Dictionary
					var candidate_seat: Vector3 = candidate["seat"]
					var distance := Vector2(
						candidate_seat.x - player.global_position.x,
						candidate_seat.z - player.global_position.z
					).length_squared()
					if distance < bench_distance:
						bench_distance = distance
						activity_bench = candidate
				var activity_seat: Vector3 = activity_bench["seat"]
				var activity_yaw: float = activity_bench["yaw"]
				var activity_basis := Basis(Vector3.UP, activity_yaw)
				var side := activity_basis.x
				# `activity_yaw` is the walker facing rotation, not the bench
				# transform: the bench front is the walker's model-forward axis.
				var facing := activity_basis * Vector3.FORWARD
				# Stand just in front of the bench in first person so the seated
				# silhouette, gestures, and hand props all fill the frame. The
				# camera sits off-axis so the corner lamp does not split the bench.
				player.global_position = Vector3(
					activity_seat.x, 0.2, activity_seat.z
				) - side * 1.4 + facing * 3.3
				var to_bench := activity_seat - player.global_position
				var look_yaw := atan2(-to_bench.x, -to_bench.z)
				var activity_camera := camera_rig as CameraRig
				if activity_camera:
					activity_camera.set_explicit_view(true)
					activity_camera.rotation.y = look_yaw
					activity_camera.set("pitch", -0.15)
				var activity_visual := player.get_node_or_null("Visual") as Node3D
				if activity_visual:
					activity_visual.rotation.y = look_yaw
					activity_visual.visible = false
				player.set_physics_process(false)
				var sitter := activity_walkers[0] as Pedestrian
				sitter.debug_reset_at(Vector3(activity_seat.x, 0.12, activity_seat.z))
				sitter.debug_activity(PedestrianActivity.Kind.SIT, activity_bench)
				var kinds := [
					PedestrianActivity.Kind.PHONE,
					PedestrianActivity.Kind.SMOKE,
					PedestrianActivity.Kind.TALK,
					PedestrianActivity.Kind.LEAN,
				]
				var offsets := [
					Vector3(-1.35, 0.0, 0.8),
					Vector3(1.35, 0.0, 0.8),
					Vector3(-2.5, 0.0, 1.0),
					Vector3(2.5, 0.0, 1.0),
				]
				var turns := [0.0, 0.0, 0.55, -0.4]
				for index in kinds.size():
					var walker := activity_walkers[index + 1] as Pedestrian
					var offset: Vector3 = offsets[index]
					var spot: Vector3 = Vector3(
						activity_seat.x, 0.12, activity_seat.z
					) + side * offset.x + facing * offset.z
					walker.debug_reset_at(spot)
					var to_player := player.global_position - spot
					walker.rotation.y = (
						atan2(-to_player.x, -to_player.z) + float(turns[index])
					)
					walker.debug_activity(kinds[index])
		"vehicle_prompt":
			# Stand beside a parked car at dusk so the shared contextual prompt
			# shows the vehicle action with the car in frame.
			var clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if clock != null:
				clock.set_hour(17.6, true)
				clock.set_weather("clear", true)
				clock.time_scale = 0.0
			var controller := player as PlayerController
			if controller != null:
				controller.firearm.set_armed(false)
				controller.camera_rig.set_explicit_view(false)
			var cars := get_tree().get_nodes_in_group("cars")
			if cars.is_empty():
				push_warning("[Screenshot] No cars in scene")
				return
			var car := cars[0] as Vehicle
			var side := car.global_basis.x.normalized()
			player.global_position = (
				car.global_position + side * 2.35 + Vector3.UP * 0.2
			)
			var to_car := car.global_position - player.global_position
			if camera_rig != null:
				camera_rig.rotation.y = atan2(-to_car.x, -to_car.z)
				camera_rig.set_look_pitch(-0.08)
		"car":
			var car_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if car_clock != null:
				car_clock.set_hour(18.4, true)
				car_clock.set_weather("clear", true)
				car_clock.time_scale = 0.0
			var cars := get_tree().get_nodes_in_group("cars")
			if cars.is_empty():
				push_warning("[Screenshot] No cars in scene")
				return
			var car := cars[0] as Node3D
			player.call("enter_vehicle", car)
			if camera_rig:
				camera_rig.rotation.y = car.rotation.y
		"vehicle_drive", "radio", "radio_kiln":
			# A daylight cornering capture: the sedan is entered on the spawn
			# plaza, then the capture hook accelerates and turns so the body
			# roll, suspension travel, and wheel steer are all visible. The
			# radio variants hold still and show a station readout instead.
			var drive_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if drive_clock != null:
				drive_clock.set_hour(15.5, true)
				drive_clock.set_weather("clear", true)
				drive_clock.time_scale = 0.0
			var drive_car: Car = null
			for node in get_tree().get_nodes_in_group("cars"):
				if node is Car:
					drive_car = node as Car
					break
			if drive_car == null:
				push_warning("[Screenshot] No parked sedan for the drive capture")
				return
			_vehicle_drive_car = drive_car
			drive_car.global_position = player.global_position + Vector3(8.0, 0.12, 8.0)
			drive_car.rotation.y = 0.0
			var drive_controller := player as PlayerController
			if drive_controller != null:
				drive_controller.enter_vehicle(drive_car)
				drive_controller.global_position = VehicleTransition.seat_point(
					drive_car.global_position
				)
			if _scenario == "radio_kiln":
				Radio.set_station("kiln_fm")
				Radio.finish_stream_for_test()
			if camera_rig:
				camera_rig.rotation.y = drive_car.rotation.y
		"vehicle_damage", "vehicle_skid", "hud_driving":
			# These captures share one parked sedan. The damage variant
			# crumples the left and front panels, the skid variant uses the
			# execute hook to slide the car, and hud_driving rolls forward so
			# the body strip and speed readout are both live.
			var stunt_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if stunt_clock != null:
				stunt_clock.set_hour(12.0, true)
				stunt_clock.set_weather("clear", true)
				stunt_clock.time_scale = 0.0
			var stunt_car: Car = null
			for node in get_tree().get_nodes_in_group("cars"):
				if node is Car:
					stunt_car = node as Car
					break
			if stunt_car == null:
				push_warning("[Screenshot] No parked sedan for the stunt capture")
				return
			_vehicle_drive_car = stunt_car
			stunt_car.global_position = player.global_position + Vector3(8.0, 0.12, 8.0)
			stunt_car.rotation.y = 0.0
			var stunt_controller := player as PlayerController
			if stunt_controller != null:
				stunt_controller.enter_vehicle(stunt_car)
				stunt_controller.global_position = VehicleTransition.seat_point(
					stunt_car.global_position
				)
			if scenario == "vehicle_damage" or scenario == "hud_driving":
				stunt_car.apply_impact_damage(20.0, Vector3(-0.95, 0.55, -1.2))
				stunt_car.apply_impact_damage(20.0, Vector3(-0.95, 0.5, 0.4))
				stunt_car.apply_impact_damage(20.0, Vector3(0.22, 0.55, -2.2))
			if camera_rig:
				camera_rig.rotation.y = stunt_car.rotation.y
		"vehicle_exit":
			# Start seated in a parked sedan; the capture stage exits so the
			# body and chase camera show the door glide instead of an empty car.
			var exit_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if exit_clock != null:
				exit_clock.set_hour(10.9, true)
				exit_clock.set_weather("clear", true)
				exit_clock.time_scale = 0.0
			var parked_cars := get_tree().get_nodes_in_group("cars")
			if parked_cars.is_empty():
				push_warning("[Screenshot] No cars in scene")
				return
			_vehicle_exit_car = parked_cars[0] as Vehicle
			if _vehicle_exit_car == null:
				push_warning("[Screenshot] No vehicle for the exit capture")
				return
			var exit_right := _vehicle_exit_car.global_basis.x
			exit_right.y = 0.0
			exit_right = exit_right.normalized()
			var controller := player as PlayerController
			if controller != null:
				controller.global_position = (
					_vehicle_exit_car.global_position
					+ exit_right * 2.0
					+ Vector3.UP * 0.25
				)
				controller.enter_vehicle(_vehicle_exit_car)
			if camera_rig:
				camera_rig.rotation.y = _vehicle_exit_car.rotation.y
		"punch":
			# Daylight profile of the strike. The camera is detached from the
			# chase rig so the fist, shoulder line, torso twist, and guard hand
			# all read side-on instead of stacking behind the player.
			var punch_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if punch_clock != null:
				punch_clock.set_hour(11.4, true)
				punch_clock.set_weather("clear", true)
				punch_clock.time_scale = 0.0
			player.global_position = Vector3(7.0, 0.25, 37.9)
			if camera_rig:
				camera_rig.rotation.y = 0.0
			var visual := player.get_node_or_null("Visual") as Node3D
			if visual:
				visual.rotation.y = 0.0
			var profile := Camera3D.new()
			profile.name = "PunchProfileCamera"
			profile.fov = 46.0
			player.get_parent().add_child(profile)
			profile.global_position = player.global_position + Vector3(3.35, 1.35, -0.7)
			profile.look_at(player.global_position + Vector3(0.0, 1.05, -0.3), Vector3.UP)
			profile.current = true
		"walk", "run":
			# Side-on gait capture. The chase rig faces -Z so forward input
			# keeps a straight line; a detached camera tracks alongside at a
			# fixed offset so the leg cycle and arm swing read in profile.
			var gait_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if gait_clock != null:
				gait_clock.set_hour(11.4, true)
				gait_clock.set_weather("clear", true)
				gait_clock.time_scale = 0.0
			player.global_position = Vector3(27.0, 0.2, 50.0)
			# Walk the centre of the avenue and keep only world collision so a
			# passing car or a pedestrian cannot interrupt the gait capture.
			(player as CharacterBody3D).collision_mask = 1
			if camera_rig:
				camera_rig.rotation.y = 0.0
			var gait_visual := player.get_node_or_null("Visual") as Node3D
			if gait_visual:
				gait_visual.rotation.y = 0.0
			_follow_camera = Camera3D.new()
			_follow_camera.name = "GaitProfileCamera"
			_follow_camera.fov = 48.0
			player.get_parent().add_child(_follow_camera)
			_follow_offset = Vector3(3.65, 1.45, -0.35)
			_follow_camera.global_position = player.global_position + _follow_offset
			_follow_camera.look_at(
				player.global_position + Vector3(0.0, 1.02, 0.0), Vector3.UP
			)
			_follow_camera.current = true
			Input.action_press("move_forward")
			if _scenario == "run":
				Input.action_press("sprint")
		"shoot":
			# Face the training dummy down the sights: the first-person pistol,
			# muzzle flash, tracer, HUD ammo, and reticle are all readable.
			player.global_position = Vector3(7.0, 0.25, 41.0)
			if camera_rig:
				camera_rig.rotation.y = 0.0
				camera_rig.set_look_pitch(-0.06)
				var spring := camera_rig.get_node_or_null("SpringArm3D") as SpringArm3D
				if spring:
					spring.rotation.x = -0.06
			var controller := player as PlayerController
			if controller != null and controller.firearm != null:
				controller.firearm.set_armed(true)
				controller.firearm.debug_set_ammo(12, 48)
				Input.action_press("block")
				# The aim blend takes about 0.13 s. Wait for it to settle so the
				# capture shows the sights on the reticle instead of mid-transition.
				for frame in 12:
					await get_tree().physics_frame
			else:
				push_warning("[Screenshot] Firearm controller not found")
		"police":
			# Two officers hold the street with pistols drawn, one already
			# wounded, HUD on WANTED. The pair stands in profile so the extended
			# two-handed aim reads; the suspect waits off frame to the left.
			player.global_position = Vector3(-6.0, 0.2, 23.0)
			var visual := player.get_node_or_null("Visual") as Node3D
			if visual:
				visual.rotation.y = 0.0
			for node in get_tree().get_nodes_in_group("pedestrians"):
				var walker := node as Node3D
				if walker != null and walker.global_position.distance_to(
					Vector3(0.0, 0.0, 24.0)
				) < 6.0:
					walker.visible = false
			var police_camera := Camera3D.new()
			police_camera.name = "PoliceCamera"
			police_camera.fov = 55.0
			player.get_parent().add_child(police_camera)
			police_camera.global_position = Vector3(-0.8, 1.9, 27.2)
			police_camera.look_at(Vector3(-0.3, 1.35, 23.1), Vector3.UP)
			police_camera.current = true
			var police_fill := OmniLight3D.new()
			police_fill.light_color = Color("#FFD9B0")
			police_fill.light_energy = 1.2
			police_fill.omni_range = 7.0
			police_fill.shadow_enabled = false
			police_fill.position = Vector3(0.4, 2.6, 26.2)
			player.get_parent().add_child(police_fill)
			var controller := player as PlayerController
			var police := player.get_parent().get_node_or_null("Police") as PoliceDirector
			if controller != null and controller.firearm != null:
				controller.firearm.set_armed(false)
			if police != null and police.officers.size() >= 2:
				police.clear_heat()
				police.report_crime(player.global_position, 55.0)
				for index in 2:
					var officer := police.officers[index]
					officer.global_position = Vector3(
						-1.7 + index * 3.4,
						0.2,
						23.1 + (0.55 if index == 0 else 0.0)
					)
					# Face left toward the off-frame suspect so the camera sees
					# the aim in profile instead of muzzle-on.
					officer.rotation.y = -PI * 0.5 + (
						0.05 if index == 0 else -0.06
					)
					officer.pursue(controller, 2)
					# Settle the draw pose while physics still ticks; freezing
					# first lets the walk clip overwrite the aim.
					for pose in 8:
						officer._animate_visual(0.2)
				# One officer has taken a body shot: the health bar and hit
				# flash make the damage model readable in a still.
				police.officers[0].take_firearm_hit(
					FirearmController.BODY_DAMAGE,
					Vector3.FORWARD,
					police.officers[0].global_position + Vector3.UP
				)
				police.set_process(false)
				for officer in police.officers:
					officer.set_physics_process(false)
			else:
				push_warning("[Screenshot] Police director not found")
		"officers":
			# Show one officer per livery on the south sidewalk. Freeze the
			# director and physics so the patrols hold the line-up for capture.
			var clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if clock != null:
				clock.set_hour(10.4, true)
				clock.set_weather("clear", true)
				clock.time_scale = 0.0
			player.global_position = Vector3(19.4, 0.32, -16.5)
			if camera_rig:
				camera_rig.rotation.y = PI * 0.5
				camera_rig.set_look_pitch(-0.20)
			var controller := player as PlayerController
			if controller != null:
				controller.camera_rig.set_explicit_view(true)
				if controller.firearm != null:
					controller.firearm.set_armed(false)
			var police := player.get_parent().get_node_or_null("Police") as PoliceDirector
			if police != null:
				var by_livery := {}
				for officer in police.officers:
					if not by_livery.has(officer.livery_name()):
						by_livery[officer.livery_name()] = officer
				var order := ["patrol", "traffic", "sergeant"]
				police.set_process(false)
				for index in order.size():
					var officer: PoliceOfficer = by_livery.get(order[index])
					if officer == null:
						continue
					officer.state = PoliceOfficer.State.PATROL
					officer.velocity = Vector3.ZERO
					officer.global_position = Vector3(
						16.9,
						0.32,
						-15.75 - index * 0.75
					)
					officer.rotation.y = -PI * 0.5
					officer._status_label.visible = false
					officer._animate_visual(0.2)
				for officer in police.officers:
					officer.set_physics_process(false)
			else:
				push_warning("[Screenshot] Police director not found")
		"officers_aim":
			# Same lineup with sidearms out, so the imported aim pose and the
			# hand-mounted pistol can be checked in daylight.
			var aim_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if aim_clock != null:
				aim_clock.set_hour(10.4, true)
				aim_clock.set_weather("clear", true)
				aim_clock.time_scale = 0.0
			player.global_position = Vector3(19.4, 0.32, -16.5)
			if camera_rig:
				camera_rig.rotation.y = PI * 0.5
				camera_rig.set_look_pitch(-0.20)
			var aim_controller := player as PlayerController
			if aim_controller != null:
				aim_controller.camera_rig.set_explicit_view(true)
				if aim_controller.firearm != null:
					aim_controller.firearm.set_armed(false)
			var aim_police := player.get_parent().get_node_or_null("Police") as PoliceDirector
			if aim_police != null:
				var aim_by_livery := {}
				for officer in aim_police.officers:
					if not aim_by_livery.has(officer.livery_name()):
						aim_by_livery[officer.livery_name()] = officer
				var aim_order := ["patrol", "traffic", "sergeant"]
				aim_police.set_process(false)
				for index in aim_order.size():
					var officer: PoliceOfficer = aim_by_livery.get(aim_order[index])
					if officer == null:
						continue
					officer.global_position = Vector3(
						16.9,
						0.32,
						-15.75 - index * 0.78
					)
					officer.rotation.y = -PI * 0.5
					officer.pursue(aim_controller, 2)
					for pose in 8:
						officer._animate_visual(0.2)
					# The lineup documents the body and pistol, not the combat
					# label; pursue() raises it, so clear it after the pose.
					officer._status_label.visible = false
				for officer in aim_police.officers:
					officer.set_physics_process(false)
			else:
				push_warning("[Screenshot] Police director not found")
		"arrest":
			# A compliant suspect is taken in: the BUSTED overlay carries the
			# cash fine, the player is back on the safehouse sidewalk, and the
			# active contract shows its arrest failure. Hold the overlay so the
			# capture is not taken after it fades.
			var arrest_controller := player as PlayerController
			if arrest_controller != null and arrest_controller.firearm != null:
				arrest_controller.firearm.set_armed(false)
			var arrest_police := player.get_parent().get_node_or_null(
				"Police"
			) as PoliceDirector
			var arrest_penalty := player.get_parent().get_node_or_null(
				"ArrestPenalty"
			) as ArrestPenalty
			if arrest_police != null and arrest_penalty != null:
				arrest_police.clear_heat()
				var arrest_district := arrest_police.city.district_at_world(
					player.global_position
				)
				arrest_police.player_arrested.emit(
					arrest_district, arrest_police.arrest_fine()
				)
				arrest_penalty._overlay_time = 600.0
			else:
				push_warning("[Screenshot] Arrest penalty not found")
		"pursuit":
			# Stand on the northbound lane facing a lockdown roadblock with two
			# pursuit cars closing behind it, light bars running, HUD on
			# LOCKDOWN. The director is frozen so the cars hold the pose.
			player.global_position = Vector3(30.0, 0.2, 18.0)
			if camera_rig:
				camera_rig.rotation.y = 0.0
			var visual := player.get_node_or_null("Visual") as Node3D
			if visual:
				visual.rotation.y = 0.0
			var controller := player as PlayerController
			if controller != null and controller.firearm != null:
				controller.firearm.set_armed(false)
			var police := player.get_parent().get_node_or_null("Police") as PoliceDirector
			if police != null:
				police.clear_heat()
				police.report_crime(player.global_position, 100.0)
				var block: PoliceCruiser = null
				var pursuits: Array[PoliceCruiser] = []
				for cruiser in police.cruisers:
					if cruiser.roadblock_mode:
						block = cruiser
					else:
						pursuits.append(cruiser)
				if block != null:
					block.global_position = Vector3(30.0, 0.05, 10.0)
					block.rotation.y = PI * 0.5
					block.set_physics_process(false)
				var spots := [
					Vector3(23.5, 0.05, 4.0),
					Vector3(30.0, 0.05, -8.0),
				]
				for index in mini(pursuits.size(), spots.size()):
					var cruiser := pursuits[index]
					cruiser.global_position = spots[index]
					cruiser.rotation.y = PI + (0.15 if index == 0 else -0.1)
					cruiser.set_physics_process(false)
				for officer in police.officers:
					officer.set_physics_process(false)
				police.set_process(false)
			else:
				push_warning("[Screenshot] Police director not found")
		"deployment":
			# A holding cruiser has pulled up beside a wanted suspect and put
			# its two-officer crew on the street. The car keeps its light bar
			# while the crew aims drawn pistols; traffic and officers freeze
			# after posing so the frame holds.
			var deploy_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if deploy_clock != null:
				deploy_clock.set_hour(20.4, true)
				deploy_clock.set_weather("clear", true)
				deploy_clock.time_scale = 0.0
			# Park the suspect at the next intersection so the detached camera
			# has a clean view and no streetlight prompt competes with the HUD.
			player.global_position = Vector3(44.0, 0.2, 34.0)
			for node in get_tree().get_nodes_in_group("pedestrians"):
				var walker := node as Node3D
				if walker != null and walker.global_position.distance_to(
					Vector3(28.0, 0.0, 17.0)
				) < 12.0:
					walker.visible = false
			# A detached camera just behind the suspect's shoulder keeps the car,
			# both door officers, and the light bar large enough to read.
			var deploy_camera := Camera3D.new()
			deploy_camera.name = "DeploymentCamera"
			deploy_camera.fov = 42.0
			player.get_parent().add_child(deploy_camera)
			deploy_camera.global_position = Vector3(22.4, 2.3, 19.3)
			deploy_camera.look_at(Vector3(26.8, 1.0, 15.2), Vector3.UP)
			deploy_camera.current = true
			var deploy_controller := player as PlayerController
			if deploy_controller != null and deploy_controller.firearm != null:
				deploy_controller.firearm.set_armed(false)
			var deploy_police := player.get_parent().get_node_or_null("Police") as PoliceDirector
			if deploy_police != null:
				deploy_police.clear_heat()
				deploy_police.report_crime(player.global_position, 55.0)
				var deploy_cruiser: PoliceCruiser = null
				for cruiser in deploy_police.cruisers:
					if not cruiser.roadblock_mode and not cruiser.is_retiring():
						deploy_cruiser = cruiser
						break
				if deploy_cruiser != null:
					deploy_cruiser.global_position = Vector3(25.8, 0.05, 14.4)
					deploy_cruiser.rotation.y = -2.25
					deploy_cruiser.set_pursuit_target(player)
					deploy_cruiser.holding = true
					deploy_cruiser.pursuit_holds = maxi(1, deploy_cruiser.pursuit_holds)
					var crew_start := deploy_police.officers.size()
					deploy_police.deploy_from_cruiser(deploy_cruiser)
					deploy_cruiser.officers_deployed = true
					deploy_cruiser.set_physics_process(false)
					for index in range(crew_start, deploy_police.officers.size()):
						var crew_officer := deploy_police.officers[index]
						# Step the crew clear of the car body so the extended
						# arms and sidearms read against the street instead of
						# disappearing into the hood.
						var to_suspect := player.global_position - crew_officer.global_position
						to_suspect.y = 0.0
						if to_suspect.length_squared() > 0.01:
							crew_officer.global_position += to_suspect.normalized() * 1.6
						to_suspect = player.global_position - crew_officer.global_position
						crew_officer.rotation.y = atan2(-to_suspect.x, -to_suspect.z)
						crew_officer._animate_visual(0.2)
						for pose in 5:
							crew_officer._animate_visual(0.2)
						# The duty label duplicates across the two door positions
						# from this angle; the uniforms already read POLICE.
						crew_officer._status_label.visible = false
						crew_officer.set_physics_process(false)
				else:
					push_warning("[Screenshot] No pursuit cruiser to deploy")
				for officer in deploy_police.officers:
					if officer.global_position.distance_to(deploy_cruiser.global_position if deploy_cruiser != null else Vector3.ZERO) > 6.0:
						officer.visible = false
					officer.set_physics_process(false)
				deploy_police.set_process(false)
			else:
				push_warning("[Screenshot] Police director not found")
		"loot":
			# A downed officer leaves a glowing sidearm or ammo pickup on the
			# road. The player stands just outside the collection radius.
			player.global_position = Vector3(0.0, 0.2, 28.0)
			if camera_rig:
				camera_rig.rotation.y = 0.0
			var visual := player.get_node_or_null("Visual") as Node3D
			if visual:
				visual.rotation.y = 0.0
			var controller := player as PlayerController
			if controller != null and controller.firearm != null:
				controller.firearm.set_armed(false)
			var police := player.get_parent().get_node_or_null("Police") as PoliceDirector
			if police != null and not police.officers.is_empty():
				police.clear_heat()
				var officer := police.officers[0]
				officer.global_position = Vector3(-2.2, 0.2, 25.2)
				officer.rotation.y = PI
				officer.set_physics_process(false)
				officer.take_firearm_hit(
					PoliceOfficer.MAX_HEALTH,
					Vector3.ZERO,
					officer.global_position + Vector3.UP
				)
				# Show the sidearm variant: the drop kind is random in play, but
				# the pistol reads more clearly than the ammo crate in a still.
				var dropped := get_tree().get_first_node_in_group("loot") as LootPickup
				if dropped != null and dropped.kind != LootPickup.Kind.PISTOL:
					var spot := dropped.global_position
					dropped.free()
					var pistol := LootPickup.new()
					pistol.name = "PoliceLootPistol"
					pistol.setup(LootPickup.Kind.PISTOL, 11)
					player.get_parent().add_child(pistol)
					pistol.global_position = spot
				# Freeze the response so the dropped pickup is the only subject
				# that moves while the capture settles.
				for other in police.officers:
					other.set_physics_process(false)
				police.set_process(false)
			else:
				push_warning("[Screenshot] Police director not found")
		"economy":
			# Stand on the plaza side of the ammo kiosk so its open counter,
			# awning, AMMO sign, and price board are all readable.
			var economy_visual := player.get_node_or_null("Visual") as Node3D
			if economy_visual:
				economy_visual.visible = false
			player.global_position = Vector3(-8.0, 0.2, 33.15)
			if camera_rig:
				camera_rig.rotation.y = PI
				camera_rig.set_look_pitch(0.0)
				var economy_arm := camera_rig.get_node_or_null("SpringArm3D") as SpringArm3D
				if economy_arm:
					economy_arm.spring_length = 3.0
					economy_arm.rotation.x = 0.0
				camera_rig.set_process(false)
		"driveway":
			# A car on the marked service driveway, seen from the west road.
			# This is the approach a driver takes to the garage and used-car lot.
			var approach_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if approach_clock != null:
				approach_clock.set_hour(15.6, true)
				approach_clock.set_weather("clear", true)
				approach_clock.time_scale = 0.0
			var approach_garage := player.get_parent().get_node_or_null("VehicleGarage") as VehicleGarage
			if approach_garage != null:
				approach_garage.purchase()
			else:
				push_warning("[Screenshot] VehicleGarage not found")
			GameState.set_money(150)
			var approach_visual := player.get_node_or_null("Visual") as Node3D
			if approach_visual:
				approach_visual.visible = false
			player.global_position = Vector3(-25.0, 0.2, 45.0)
			if approach_garage != null and approach_garage.owned_car != null:
				var approach_car := approach_garage.owned_car
				approach_car.global_position = Vector3(-21.0, 0.2, 45.0)
				approach_car.rotation.y = -PI * 0.5
				approach_car.speed = 0.0
				approach_car.set_physics_process(false)
			if camera_rig:
				camera_rig.rotation.y = -PI * 0.5
				var approach_arm := camera_rig.get_node_or_null("SpringArm3D") as SpringArm3D
				if approach_arm:
					approach_arm.spring_length = 4.2
					approach_arm.rotation.x = -0.16
				camera_rig.set_process(false)
		"garage":
			# The owned car sits in the repair bay, framed by the canopy, work
			# wall, tire stack, and lit GARAGE sign from the plaza approach.
			var garage_shop := player.get_parent().get_node_or_null("VehicleGarage") as VehicleGarage
			if garage_shop != null:
				garage_shop.purchase()
			else:
				push_warning("[Screenshot] VehicleGarage not found")
			GameState.set_money(150)
			var garage_visual := player.get_node_or_null("Visual") as Node3D
			if garage_visual:
				garage_visual.visible = false
			player.global_position = Vector3(-8.0, 0.2, 38.6)
			if garage_shop != null and garage_shop.owned_car != null:
				var bay_car := garage_shop.owned_car
				bay_car.global_position = Vector3(-8.0, 0.2, 43.7)
				bay_car.rotation.y = 0.0
				bay_car.speed = 0.0
				bay_car.set_physics_process(false)
			if camera_rig:
				camera_rig.rotation.y = PI
				camera_rig.set_look_pitch(-0.06)
				var garage_arm := camera_rig.get_node_or_null("SpringArm3D") as SpringArm3D
				if garage_arm:
					garage_arm.spring_length = 4.4
					garage_arm.rotation.x = -0.06
				camera_rig.set_process(false)
		"carlot":
			# Buy the sedan so the capture shows the lot sign, painted stall,
			# spawned car, and the blue repair bay in one frame.
			var carlot_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if carlot_clock != null:
				carlot_clock.set_hour(15.6, true)
				carlot_clock.set_weather("clear", true)
				carlot_clock.time_scale = 0.0
			var garage := player.get_parent().get_node_or_null("VehicleGarage") as VehicleGarage
			if garage != null:
				garage.purchase()
			else:
				push_warning("[Screenshot] VehicleGarage not found")
			# Show the wallet after paying the $600 from the First Job payout.
			GameState.set_money(150)
			# The player body would hide the car, so hide it and pull the chase
			# arm in; otherwise the 5.5 m foot camera makes the lot sign tiny.
			var visual := player.get_node_or_null("Visual") as Node3D
			if visual:
				visual.visible = false
			player.global_position = Vector3(-18.8, 0.2, 50.6)
			if camera_rig:
				camera_rig.rotation.y = -0.55
				var arm := camera_rig.get_node_or_null("SpringArm3D") as SpringArm3D
				if arm:
					arm.spring_length = 3.6
					arm.rotation.x = -0.12
				camera_rig.set_process(false)
		"courier":
			# Stand just south of the board, looking north across the plaza.
			# The sign and the idle start prompt are the subject; the mission
			# objective stays in the corner because no run is active.
			GameState.set_money(750)
			player.global_position = Vector3(8.0, 0.2, 50.8)
			if camera_rig:
				camera_rig.rotation.y = 0.0
				var courier_arm := camera_rig.get_node_or_null("SpringArm3D") as SpringArm3D
				if courier_arm:
					courier_arm.spring_length = 4.2
					courier_arm.rotation.x = -0.12
				camera_rig.set_process(false)
		"theft":
			# An active theft with the marked car parked outside the shutter.
			# The frame shows the lock-up sign, the glowing target marker, the
			# car, and the live theft objective together.
			SaveManager.autosave_enabled = false
			var theft := player.get_parent().get_node_or_null("ChopShop") as TheftJob
			if theft != null:
				theft.start_job()
				if theft.target_car != null:
					theft.target_car.global_position = Vector3(24.0, 0.05, 64.0)
					theft.target_car.rotation.y = 0.0
					theft.target_car.speed = 0.0
			else:
				push_warning("[Screenshot] ChopShop not found")
			GameState.set_money(750)
			player.global_position = Vector3(31.0, 0.2, 62.0)
			if camera_rig:
				camera_rig.rotation.y = 1.57
				var theft_arm := camera_rig.get_node_or_null("SpringArm3D") as SpringArm3D
				if theft_arm:
					theft_arm.spring_length = 4.6
					theft_arm.rotation.x = -0.06
				camera_rig.set_process(false)
		"intimidation":
			# An active shakedown with the debtor staged beside the board. The
			# frame shows the sign, the violet mark, and the live objective.
			SaveManager.autosave_enabled = false
			var shakedown := player.get_parent().get_node_or_null("ShakedownBoard") as IntimidationJob
			if shakedown != null:
				shakedown.start_job()
				if shakedown.target != null:
					shakedown.target.global_position = Vector3(-16.8, 0.13, 58.2)
					shakedown.target.rotation.y = PI
			else:
				push_warning("[Screenshot] ShakedownBoard not found")
			GameState.set_money(750)
			player.global_position = Vector3(-14.0, 0.2, 62.0)
			if camera_rig:
				camera_rig.rotation.y = 1.15
				var shakedown_arm := camera_rig.get_node_or_null("SpringArm3D") as SpringArm3D
				if shakedown_arm:
					shakedown_arm.spring_length = 4.8
					shakedown_arm.rotation.x = -0.12
				camera_rig.set_process(false)
		"downtown":
			# Stand west of the landmark tower and look east down the avenue.
			player.global_position = Vector3(-135.0, 0.2, 27.0)
			if camera_rig:
				camera_rig.rotation.y = -PI * 0.5
				camera_rig.set_look_pitch(0.08)
		"skyline":
			# Stand on the western ring road and look east down the long avenue
			# toward the downtown towers.
			var skyline_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if skyline_clock != null:
				skyline_clock.set_hour(18.3, true)
				skyline_clock.set_weather("clear", true)
				skyline_clock.time_scale = 0.0
			player.global_position = Vector3(-300.0, 0.2, 27.0)
			if camera_rig:
				camera_rig.rotation.y = -PI * 0.5
				camera_rig.set_look_pitch(0.12)
		"park":
			# Find the park closest to the centre and look across it.
			var park_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if park_clock != null:
				park_clock.set_hour(10.3, true)
				park_clock.set_weather("clear", true)
				park_clock.time_scale = 0.0
			var city := player.get_parent().get_node_or_null("City") as CityGenerator
			var best := Vector3.ZERO
			var best_distance := INF
			if city != null:
				for i in CityGenerator.GRID_SIZE:
					for j in CityGenerator.GRID_SIZE:
						if city.block_kind(i, j) != "park":
							continue
						var center := city.block_center(i, j)
						var distance := Vector2(center.x, center.z).length()
						if distance < best_distance:
							best_distance = distance
							best = center
			player.global_position = best + Vector3(0.0, 0.2, 15.0)
			if camera_rig:
				camera_rig.rotation.y = 0.0
		"residential":
			# A low-rise residential street, used to review the masonry and
			# storefront detail away from the downtown towers.
			var home_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if home_clock != null:
				home_clock.set_hour(15.8, true)
				home_clock.set_weather("clear", true)
				home_clock.time_scale = 0.0
			var city := player.get_parent().get_node_or_null("City") as CityGenerator
			var best := Vector3.ZERO
			var best_distance := INF
			if city != null:
				for i in CityGenerator.GRID_SIZE:
					for j in CityGenerator.GRID_SIZE:
						if city.block_kind(i, j) != "buildings":
							continue
						var center := city.block_center(i, j)
						if city.district_at_world(center) != CityGenerator.District.RESIDENTIAL:
							continue
						var distance := Vector2(center.x, center.z).length()
						if distance < best_distance:
							best_distance = distance
							best = center
			player.global_position = best + Vector3(0.0, 0.2, 18.5)
			if camera_rig:
				camera_rig.rotation.y = 0.0
				camera_rig.set_look_pitch(0.06)
		"industrial":
			# A working yard in the outer ring. Prefer a lot with a silo, then
			# frame the sawtooth roof, loading canopy, and frontage from the
			# street corner with a detached camera.
			var industrial_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if industrial_clock != null:
				industrial_clock.set_hour(15.4, true)
				industrial_clock.set_weather("clear", true)
				industrial_clock.time_scale = 0.0
			var city := player.get_parent().get_node_or_null("City") as CityGenerator
			var target: Dictionary = {}
			var target_outward := Vector3.ZERO
			var target_silo := Vector3.ZERO
			var best_score := INF
			if city != null:
				for i in CityGenerator.GRID_SIZE:
					for j in CityGenerator.GRID_SIZE:
						if city.district_at(i, j) != CityGenerator.District.INDUSTRIAL:
							continue
						var block_center := city.block_center(i, j)
						var block_distance := Vector2(
							block_center.x, block_center.z
						).length()
						if block_distance > 820.0:
							continue
						for raw_spec in city.block_buildings(i, j):
							var spec := raw_spec as Dictionary
							var kit: Array = spec.get("industrial", [])
							var teeth := 0
							var silo_position := Vector3.ZERO
							for raw_prop in kit:
								var prop := raw_prop as Dictionary
								match String(prop.get("kind", "")):
									"sawtooth":
										teeth += 1
									"silo":
										silo_position = prop["position"]
							if teeth == 0:
								continue
							var spec_size: Vector3 = spec["size"]
							var score := block_distance - (
								90.0 if silo_position != Vector3.ZERO else 0.0
							)
							# Prefer low sheds: a tall brick block hides its own
							# sawtooth roof from the street-level camera.
							score += spec_size.y * 4.0
							if score >= best_score:
								continue
							best_score = score
							target = spec
							target_outward = spec["outward"]
							target_silo = silo_position
			if target.is_empty():
				push_warning("[Screenshot] No industrial yard found")
				return
			var size: Vector3 = target["size"]
			var target_face: Vector3 = target["center"]
			target_face += target_outward * (
				size.x * 0.5 if absf(target_outward.x) > 0.5 else size.z * 0.5
			)
			var tangent := Vector3(
				target_outward.z, 0.0, -target_outward.x
			)
			var yard_side := 1.0
			if target_silo != Vector3.ZERO:
				yard_side = signf((target_silo - target_face).dot(tangent))
				if yard_side == 0.0:
					yard_side = 1.0
			var industrial_camera := Camera3D.new()
			industrial_camera.name = "IndustrialCamera"
			industrial_camera.fov = 68.0
			player.get_parent().add_child(industrial_camera)
			# Stand on the far curb at a three-quarter angle so the facade,
			# loading canopy, sawtooth silhouette, and side-yard silo all read
			# from street level. Keep enough distance to avoid a wall-only frame.
			industrial_camera.global_position = (
				target_face + target_outward * 24.0
				+ tangent * 26.0 * yard_side + Vector3.UP * 7.5
			)
			industrial_camera.look_at(
				target_face + tangent * 3.0 * yard_side
				+ Vector3.UP * 6.5,
				Vector3.UP
			)
			industrial_camera.current = true
			# Put the player on the near sidewalk for scale, clear of the lens
			# and on the opposite side of the yard from the silo.
			player.global_position = (
				target_face + target_outward * 2.6
				- tangent * 3.0 * yard_side + Vector3.UP * 0.2
			)
		"masonry":
			# Face-on look at a sunlit brick frontage, framed with a detached
			# camera so street furniture and the chase arm cannot hide the
			# masonry, storefront, or service detail.
			var masonry_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if masonry_clock != null:
				masonry_clock.set_hour(15.7, true)
				masonry_clock.set_weather("clear", true)
				masonry_clock.time_scale = 0.0
			var city := player.get_parent().get_node_or_null("City") as CityGenerator
			var sun := Vector3(
				cos((15.7 - 6.0) / 12.0 * PI), 0.0, -0.32
			).normalized()
			var target: Dictionary = {}
			var target_face := Vector3.ZERO
			var target_outward := Vector3.ZERO
			var best_score := INF
			if city != null:
				for i in CityGenerator.GRID_SIZE:
					for j in CityGenerator.GRID_SIZE:
						if city.block_kind(i, j) != "buildings":
							continue
						var block_center := city.block_center(i, j)
						if city.district_at_world(block_center) != CityGenerator.District.RESIDENTIAL:
							continue
						var block_distance := Vector2(
							block_center.x, block_center.z
						).length()
						if block_distance > 780.0:
							continue
						for raw_spec in city.block_buildings(i, j):
							var spec := raw_spec as Dictionary
							if not bool(spec.get("brick", false)):
								continue
							var offset: Vector3 = spec["center"] - block_center
							var outward := Vector3.ZERO
							if absf(offset.x) > absf(offset.z):
								outward = Vector3(signf(offset.x), 0.0, 0.0)
							else:
								outward = Vector3(0.0, 0.0, signf(offset.z))
							if outward.dot(sun) < 0.35:
								continue
							var size: Vector3 = spec["size"]
							if size.y < 7.0 or size.y > 30.0:
								continue
							var score := block_distance + absf(size.y - 14.0) * 4.0
							if score >= best_score:
								continue
							best_score = score
							target = spec
							target_face = (
								(spec["center"] as Vector3)
								+ outward * (
									size.x * 0.5 if outward.x != 0.0 else size.z * 0.5
								)
							)
							target_outward = outward
			if target.is_empty():
				push_warning("[Screenshot] No sunlit brick frontage found")
				return
			var face_height := (target["size"] as Vector3).y
			var masonry_camera := Camera3D.new()
			masonry_camera.name = "MasonryCamera"
			masonry_camera.fov = 60.0
			player.get_parent().add_child(masonry_camera)
			masonry_camera.global_position = (
				target_face + target_outward * 15.5 + Vector3.UP * 2.7
			)
			masonry_camera.look_at(
				target_face + Vector3.UP * minf(face_height * 0.45, 6.5),
				Vector3.UP
			)
			masonry_camera.current = true
			player.global_position = (
				target_face + target_outward * 18.0 + Vector3.UP * 0.2
			)
		"furniture":
			# Find the hydrant closest to spawn and stand on the sidewalk just
			# inside it. The slight yaw offset keeps the player silhouette from
			# hiding the hardware while the curb, drains, and bins read behind.
			var city := player.get_parent().get_node_or_null("City") as CityGenerator
			var target := Vector3.ZERO
			var found := false
			var best_distance := INF
			if city != null:
				for i in CityGenerator.GRID_SIZE:
					for j in CityGenerator.GRID_SIZE:
						var furniture := city.block_furniture(i, j)
						if furniture.is_empty():
							continue
						for raw_transform in furniture["hydrants"]:
							var hydrant: Transform3D = raw_transform
							var distance := hydrant.origin.length()
							if distance < best_distance:
								best_distance = distance
								target = hydrant.origin
								found = true
			if found:
				var inward := -Vector3(target.x, 0.0, target.z).normalized()
				player.global_position = target + inward * 2.7 + Vector3(0.0, 0.2, 0.0)
				var to_target := target - player.global_position
				if camera_rig:
					camera_rig.rotation.y = atan2(-to_target.x, -to_target.z) + 0.26
					camera_rig.set_look_pitch(-0.4)
			else:
				push_warning("[Screenshot] No hydrant planned near spawn")
		"gamepad":
			# Stand inside the pickup prompt with the gamepad glyph set active,
			# so the capture shows the controller hint, prompt, and HUD together.
			player.global_position = Vector3(18.0, 0.2, 20.5)
			if camera_rig:
				camera_rig.rotation.y = -0.25
			InputGlyphs.set_device(InputGlyphs.GAMEPAD)
		"ambient_race", "ambient_mugging", "ambient_breakdown":
			# E4-6 street incidents. Stage the scene at the opening plaza and
			# let the normal director run it; `_frame_ambient` then aims a
			# detached camera at whatever actors the event actually placed, so
			# the capture proves placement and poses, not a hand-built diorama.
			var ambient_clock := player.get_parent().get_node_or_null("WorldClock") as WorldClock
			if ambient_clock != null:
				ambient_clock.set_hour(12.4, true)
				ambient_clock.set_weather("clear", true)
				ambient_clock.time_scale = 0.0
			player.global_position = Vector3(0.0, 0.2, 27.0)
			var ambient_visual := player.get_node_or_null("Visual") as Node3D
			if ambient_visual != null:
				ambient_visual.visible = false
			player.set_physics_process(false)
			var ambient_events := get_tree().get_first_node_in_group("ambient_events") as AmbientEvents
			if ambient_events == null:
				push_warning("[Screenshot] AmbientEvents not found")
				return
			var ambient_kind := AmbientEvents.KIND_RACE
			if scenario == "ambient_mugging":
				ambient_kind = AmbientEvents.KIND_MUGGING
			elif scenario == "ambient_breakdown":
				ambient_kind = AmbientEvents.KIND_BREAKDOWN
			if not ambient_events.start_event(ambient_kind, player.global_position):
				push_warning("[Screenshot] Ambient event could not stage: %s" % scenario)
		"guided_start":
			# The card is opened before this call; keep the normal spawn framing.
			pass
		_:
			push_warning("[Screenshot] Unknown scenario '%s'" % scenario)


## Parks the chase rig in a fixed three-quarter diagnostic view. Used by the
## vehicle damage and skid captures, where the normal chase arm either clips
## the car or looks past the evidence. Screenshot-only; the game camera is not
## touched outside these scenarios.
func _park_camera_on_car(player: Node3D, car: Vehicle, offset: Vector3) -> void:
	var controller := player as PlayerController
	if controller == null or car == null:
		return
	controller.set_physics_process(false)
	var rig := controller.camera_rig
	rig.set_process(false)
	var arm := rig.get_node_or_null("SpringArm3D") as SpringArm3D
	if arm == null:
		return
	var horizontal := Vector3(offset.x, 0.0, offset.z).rotated(
		Vector3.UP, car.rotation.y
	)
	var distance := horizontal.length()
	var total := sqrt(distance * distance + offset.y * offset.y)
	rig.global_position = car.global_position + Vector3.UP * 0.72
	rig.rotation.y = atan2(horizontal.x, horizontal.z)
	arm.rotation.x = -atan2(offset.y, distance)
	arm.spring_length = total
	arm.collision_mask = 0
	rig.camera.fov = 52.0
