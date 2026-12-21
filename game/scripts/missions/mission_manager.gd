class_name MissionManager
extends Node
## Data-driven mission runner. Content lives in game/data/missions/*.json.
##
## The manager owns one active definition at a time, shows one marker per step,
## advances when the player interacts within the step radius, and pays the
## definition reward on the final step. Adding a mission never changes this file.
##
## Each step begins a checkpoint. Death, leaving a step that requires a vehicle,
## or a step timeout fails the mission; R retries from the checkpoint.

const DEFAULT_MISSION_PATH := "res://data/missions/first_job.json"
const RETRY_HEIGHT := 0.2
## Recorded voice lines live beside the other original audio. A cue that has
## not been recorded yet leaves the subtitle in place and plays nothing.
const VOICE_DIR := "res://assets/audio/vo/"

## Emitted when a definition begins, whether from the catalog, a test, or the
## default start. Only completion pays out.
signal mission_started(definition: MissionDefinition)
signal mission_completed(definition: MissionDefinition)
## One authored line reached a beat. `voice` is the optional cue name; the HUD
## subtitle is already visible when this fires.
signal dialogue_line(speaker: String, text: String, voice: String)

var definition: MissionDefinition = null
var state := ""
var step_index := 0
var player: PlayerController = null
var hud: HUD = null
var city: CityGenerator = null
var markers: Array[Node3D] = []

var failed := false
var failure_reason := ""
var checkpoint_step := ""
var checkpoint_position := Vector3.ZERO
var reward_paid := false
var step_time_left := 0.0
## Last line the runner published, kept for tests and for systems that attach
## after start. Empty when the current beat has no authored dialogue.
var last_dialogue: Dictionary = {}

var _step_had_vehicle := false
var _voice_player: AudioStreamPlayer = null


func _ready() -> void:
	add_to_group("mission")
	_voice_player = AudioStreamPlayer.new()
	_voice_player.name = "Voice"
	_voice_player.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	add_child(_voice_player)


func setup(
	player_ref: PlayerController,
	hud_ref: HUD,
	city_ref: CityGenerator = null
) -> void:
	player = player_ref
	hud = hud_ref
	city = city_ref
	if player and not player.died.is_connected(_on_player_died):
		player.died.connect(_on_player_died)
	if player and not player.arrested.is_connected(_on_player_arrested):
		player.arrested.connect(_on_player_arrested)
	if not start_mission(DEFAULT_MISSION_PATH):
		if hud:
			hud.set_objective_override("", self)
			hud.set_prompt_override("", self)
			hud.set_objective("Mission data failed to load")
			hud.set_prompt("")


## Loads a definition and starts it from its declared first step. The player's
## current position becomes the initial checkpoint. `quiet` suppresses the
## start autosave and opening line while a save is being restored.
func start_mission(path: String, quiet := false) -> bool:
	var loaded := MissionDefinition.load_file(path)
	if loaded == null:
		push_error("[Mission] Could not start mission from %s" % path)
		return false

	_clear_markers()
	definition = loaded
	_resolve_step_anchors()
	failed = false
	failure_reason = ""
	reward_paid = false
	var start_position := definition.step_position(definition.start_step)
	if player:
		start_position = player.global_position
	_begin_step(definition.start_step, start_position)
	_build_markers()
	_refresh_markers()
	_refresh_objective()
	last_dialogue = {}
	if hud:
		hud.clear_dialogue()
	if not quiet:
		_play_dialogue("start")
	mission_started.emit(definition)
	if not quiet:
		SaveManager.autosave("mission start")
	return true


## Steps may name a semantic interior anchor instead of baking a coordinate
## into JSON. Resolve before the first step so markers, prompts, and checkpoints
## all agree with the generated city; a missing city keeps authored fallbacks.
func _resolve_step_anchors() -> void:
	if city == null or definition == null:
		return
	for step in definition.steps:
		var anchor := String(step.get("anchor", ""))
		if not anchor.is_empty():
			var position := city.interior_anchor(anchor)
			if position != Vector3.ZERO:
				step["position"] = position
		for raw in step.get("approaches", []):
			var approach := raw as Dictionary
			var approach_anchor := String(approach.get("anchor", ""))
			if approach_anchor.is_empty():
				continue
			var approach_position := city.interior_anchor(approach_anchor)
			if approach_position != Vector3.ZERO:
				approach["position"] = approach_position


func _process(delta: float) -> void:
	if definition == null or failed:
		return
	for marker in markers:
		_animate_marker(marker, delta)
	_update_failure_conditions(delta)
	if failed:
		return
	if _try_arrive_step():
		return
	_refresh_objective()


## Arrival steps advance as soon as the player is inside the marker, so an
## escape or drive leg does not ask for a second interact press.
func _try_arrive_step() -> bool:
	var step := current_step()
	if step.is_empty() or not bool(step.get("arrive", false)) or player == null:
		return false
	if not _step_ready(step):
		return false
	if player.global_position.distance_to(step["position"]) > float(step["radius"]):
		return false
	_advance(step)
	return true


## Some steps only count from inside a vehicle. The runner checks this before
## showing the prompt or advancing, so a drive leg cannot be walked through.
func _step_ready(step: Dictionary) -> bool:
	if bool(step.get("in_vehicle", false)) and (player == null or not player.in_vehicle):
		return false
	return true


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("retry_mission"):
		if failed:
			retry_mission()
		return
	if not event.is_action_pressed("interact") or player == null or definition == null:
		return
	if state == "done" or failed:
		return
	var step := current_step()
	if step.is_empty():
		return
	if bool(step.get("arrive", false)) or not _step_ready(step):
		return
	if player.global_position.distance_to(step["position"]) <= float(step["radius"]):
		_advance(step)


func current_step() -> Dictionary:
	if definition == null or state == "done" or failed:
		return {}
	if step_index < 0 or step_index >= definition.steps.size():
		return {}
	var step: Dictionary = definition.steps[step_index]
	var approaches: Array = step.get("approaches", [])
	if approaches.is_empty():
		return step
	var index := _select_approach(step)
	if index < 0:
		return step
	return approaches[index]


## Picks the approach the HUD should track: the nearest target whose `when`
## condition matches the player's state. If every approach is conditional and
## none match, the nearest target still stays available so a beat can never
## dead-end. Approaches are alternate valid methods, not a scripted choice.
func _select_approach(step: Dictionary) -> int:
	var approaches: Array = step.get("approaches", [])
	if approaches.is_empty() or player == null:
		return 0 if not approaches.is_empty() else -1
	var in_vehicle := player.in_vehicle
	var best := -1
	var best_distance := INF
	var fallback := 0
	var fallback_distance := INF
	for index in approaches.size():
		var approach: Dictionary = approaches[index]
		var when: Dictionary = approach.get("when", {})
		var distance := player.global_position.distance_to(approach["position"] as Vector3)
		if distance < fallback_distance:
			fallback_distance = distance
			fallback = index
		if when.has("in_vehicle") and bool(when["in_vehicle"]) != in_vehicle:
			continue
		if distance < best_distance:
			best_distance = distance
			best = index
	return fallback if best < 0 else best


func current_target_position() -> Vector3:
	var step := current_step()
	if step.is_empty():
		return Vector3.ZERO
	return step["position"]


## Map-facing view of the active objective. Empty when the mission is complete
## or failed, so HUD maps and the minimap agree on when a marker exists.
## Contract-desk view of the primary mission. The job log reads this so the
## mission, side jobs, and notification history share one presentation model.
func get_job_entry() -> Dictionary:
	if definition == null:
		return {}
	var status := "ACTIVE"
	if failed:
		status = "FAILED"
	elif state == "done":
		status = "COMPLETE"
	var step := current_step()
	var objective := definition.complete_objective
	var target := Vector3.ZERO
	if not step.is_empty():
		objective = str(step.get("objective", objective))
		target = step["position"] as Vector3
	var distance := -1
	if player != null and target != Vector3.ZERO:
		distance = int(round(player.global_position.distance_to(target)))
	return {
		"id": "mission:%s" % definition.id,
		"title": definition.title,
		"category": "MISSION",
		"group": "MISSION",
		"status": status,
		"summary": objective,
		"detail": "Primary contract. Failure rewinds to the last checkpoint; R retries.",
		"reward": definition.reward,
		"completed": 1 if state == "done" else 0,
		"failed": 1 if failed else 0,
		"distance": distance,
		"position": target,
		"color": Color("#6FE3C1"),
		"tracked": status == "ACTIVE",
	}


func get_active_marker() -> Dictionary:
	var step := current_step()
	if step.is_empty():
		return {}
	return {
		"id": step.get("id", ""),
		"position": step["position"] as Vector3,
		"color": step.get("marker_color", Color("#6FE3C1")) as Color,
	}


func get_step_position(step_id_value: String) -> Vector3:
	if definition == null:
		return Vector3.ZERO
	return definition.step_position(definition.find_step_index(step_id_value))


func is_done() -> bool:
	return state == "done"


func is_failed() -> bool:
	return failed


## Fails the active run once and freezes mission progress until a retry.
func fail_mission(reason: String) -> void:
	if definition == null or state == "done" or failed:
		return
	failed = true
	failure_reason = reason
	_refresh_markers()
	if hud:
		hud.clear_dialogue()
		_apply_failure_hud()
	Sfx.play("error", -5.0)
	GameState.show_toast("Mission failed — %s" % reason)


## Restores the player and mission to the last checkpoint. Returns false when
## there is nothing to retry, so callers can ignore the call safely.
func retry_mission() -> bool:
	if definition == null or not failed:
		return false
	if player != null and player.dead:
		return false
	failed = false
	failure_reason = ""
	var index := definition.find_step_index(checkpoint_step)
	if index < 0:
		index = definition.start_step
		checkpoint_position = definition.step_position(index)
	step_index = index
	state = definition.step_id(index)
	step_time_left = _current_step_limit()
	_step_had_vehicle = false
	if player:
		player.teleport_to(checkpoint_position + Vector3.UP * RETRY_HEIGHT)
		player.restore_health()
	_refresh_markers()
	_refresh_objective()
	Sfx.play("ui_confirm", -5.0)
	GameState.show_toast("Mission retried")
	return true


func _on_player_died() -> void:
	fail_mission("You were knocked out")


func _on_player_arrested() -> void:
	fail_mission("You were arrested")


func _begin_step(index: int, checkpoint: Vector3) -> void:
	if definition == null or definition.steps.is_empty():
		return
	step_index = clampi(index, 0, definition.steps.size() - 1)
	state = definition.step_id(step_index)
	checkpoint_step = state
	checkpoint_position = checkpoint
	step_time_left = _current_step_limit()
	_step_had_vehicle = player != null and player.in_vehicle


func _update_failure_conditions(delta: float) -> void:
	if player == null:
		return
	var step := current_step()
	if step.is_empty():
		return

	if _current_step_limit() > 0.0:
		step_time_left = maxf(0.0, step_time_left - delta)
		if step_time_left <= 0.0:
			fail_mission("Out of time")
			return

	if bool(step.get("vehicle_required", false)):
		if player.in_vehicle:
			_step_had_vehicle = true
		elif _step_had_vehicle:
			fail_mission("You left the vehicle")


func _advance(step: Dictionary) -> void:
	var sound := str(step.get("sound", ""))
	if not sound.is_empty():
		if Sfx.has_sound(sound):
			Sfx.play(sound, -5.0)
		else:
			push_warning("[Mission] Unknown sound '%s' in %s" % [sound, definition.id])
	var toast := str(step.get("toast", ""))
	if not toast.is_empty():
		GameState.show_toast(toast)

	# Authored steps may raise the district heat. The response is real pressure
	# for the escape beat that follows; it never gates completion by itself.
	var heat := float(step.get("heat", 0.0))
	if heat > 0.0 and player != null:
		var police := get_tree().get_first_node_in_group("police_director")
		if police != null and police.has_method("report_crime"):
			police.report_crime(player.global_position, heat)

	var next_id := str(step.get("next", ""))
	if next_id == "complete":
		_complete()
		return
	var next_index := -1
	if next_id.is_empty():
		next_index = step_index + 1
	else:
		next_index = definition.find_step_index(next_id)
	if next_index < 0 or next_index >= definition.steps.size():
		_complete()
		return

	# The completed objective is the checkpoint for the next step. Branch
	# targets can skip or reorder the authored beats, so the checkpoint is
	# always the target the player actually touched.
	_begin_step(next_index, step["position"])
	_refresh_markers()
	_refresh_objective()
	_play_dialogue(state)


func _complete() -> void:
	if state == "done":
		return
	state = "done"
	step_index = definition.steps.size()
	failed = false
	failure_reason = ""
	if not reward_paid:
		reward_paid = true
		if definition.reward > 0:
			GameState.add_money(definition.reward)
	_refresh_markers()
	if hud:
		hud.set_objective_override("", self)
		hud.set_prompt_override("", self)
		hud.set_prompt("")
		hud.set_objective(definition.complete_objective)
	_play_dialogue("complete")
	mission_completed.emit(definition)
	SaveManager.autosave("mission complete")


func _refresh_objective() -> void:
	if hud == null or player == null or definition == null:
		return

	if failed:
		_apply_failure_hud()
		return

	# Release the failure claim as soon as the run is live again. The base
	# objective and prompt then behave exactly as before.
	hud.set_objective_override("", self)
	hud.set_prompt_override("", self)

	if state == "done":
		hud.set_objective(definition.complete_objective)
		hud.set_prompt("")
		return

	var step := current_step()
	if step.is_empty():
		return
	var distance := int(round(player.global_position.distance_to(step["position"])))
	var objective := "%s\n%s — %d m" % [definition.title, step["objective"], distance]
	if _current_step_limit() > 0.0:
		objective += "\n%d s left" % int(ceilf(step_time_left))
	if bool(step.get("in_vehicle", false)) and not player.in_vehicle:
		objective += "\nGet in a vehicle"
	hud.set_objective(objective)
	var radius := float(step["radius"])
	var show_prompt := (
		distance <= radius
		and not bool(step.get("arrive", false))
		and _step_ready(step)
	)
	hud.set_prompt(str(step["prompt"]) if show_prompt else "")


## Failure text and the retry prompt are a pair. Both use the critical tier so
## a nearby shop, board, or active side job cannot hide how to recover.
func _apply_failure_hud() -> void:
	if hud == null or definition == null:
		return
	hud.set_objective_override(
		_failure_text(), self, PromptManager.PRIORITY_CRITICAL
	)
	hud.set_prompt_override(
		"{retry_mission} — Retry mission", self, PromptManager.PRIORITY_CRITICAL
	)


func _failure_text() -> String:
	return "%s\nMission failed — %s\nPress {retry_mission} to retry" % [definition.title, failure_reason]


## Publishes the authored line for a beat. A missing line clears any previous
## subtitle so stale instructions never linger into the next beat.
func _play_dialogue(at: String) -> void:
	last_dialogue = {}
	if definition == null:
		if hud:
			hud.clear_dialogue()
		return
	var line := definition.dialogue_for(at)
	if line.is_empty():
		if hud:
			hud.clear_dialogue()
		return
	last_dialogue = {
		"at": at,
		"speaker": str(line["speaker"]),
		"text": str(line["text"]),
		"voice": str(line["voice"]),
	}
	if hud:
		hud.show_dialogue(str(line["speaker"]), str(line["text"]))
	_play_voice(str(line["voice"]))
	dialogue_line.emit(str(line["speaker"]), str(line["text"]), str(line["voice"]))


## Recorded cues are optional during production. The subtitle is the source of
## truth; a missing file is a silent placeholder, not an error.
func _play_voice(cue: String) -> void:
	if cue.is_empty() or _voice_player == null:
		return
	for extension in ["wav", "ogg"]:
		var path: String = VOICE_DIR + cue + "." + str(extension)
		if not ResourceLoader.exists(path):
			continue
		var stream := load(path) as AudioStream
		if stream == null:
			continue
		_voice_player.stream = stream
		_voice_player.play()
		return


static func voice_path(cue: String) -> String:
	return VOICE_DIR + cue + ".wav"


func _current_step_limit() -> float:
	var step := current_step()
	if step.is_empty():
		return 0.0
	return float(step.get("time_limit", 0.0))


func _refresh_markers() -> void:
	var step := current_step()
	for index in markers.size():
		var visible := not failed and state != "done" and index == step_index
		markers[index].visible = visible
		if visible and not step.is_empty():
			markers[index].position = step["position"] as Vector3
			_set_marker_color(markers[index], step.get("marker_color", Color("#FFC857")))


func _set_marker_color(marker: Node3D, color: Color) -> void:
	for child in marker.get_children():
		var mesh_instance := child as MeshInstance3D
		if mesh_instance == null:
			continue
		var material := mesh_instance.material_override as StandardMaterial3D
		if material == null:
			continue
		material.albedo_color = color
		material.emission = color


func _animate_marker(marker: Node3D, delta: float) -> void:
	if marker == null or not marker.visible:
		return
	marker.rotate_y(delta * 1.4)
	var floating := marker.get_node_or_null("Floating") as Node3D
	if floating:
		floating.position.y = 1.2 + sin(Time.get_ticks_msec() * 0.002) * 0.12


func _build_markers() -> void:
	for step in definition.steps:
		var position: Vector3 = step["position"]
		var color: Color = step["marker_color"]
		markers.append(_create_marker(position, color))


func _clear_markers() -> void:
	for marker in markers:
		marker.visible = false
		marker.queue_free()
	markers.clear()


func _create_marker(world_position: Vector3, color: Color) -> Node3D:
	var marker := Node3D.new()
	marker.position = world_position

	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 3.0

	var base := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 1.1
	cylinder.bottom_radius = 1.1
	cylinder.height = 0.06
	base.mesh = cylinder
	base.material_override = material
	base.position.y = 0.04
	marker.add_child(base)

	var floating := MeshInstance3D.new()
	floating.name = "Floating"
	var box := BoxMesh.new()
	box.size = Vector3(0.4, 0.4, 0.4)
	floating.mesh = box
	floating.material_override = material
	floating.position.y = 1.2
	floating.rotation = Vector3(0.6, 0.4, 0.0)
	marker.add_child(floating)

	add_child(marker)
	return marker


func get_save_data() -> Dictionary:
	return {
		"state": state,
		"mission_id": definition.id if definition != null else "",
		"mission_title": definition.title if definition != null else "",
		"checkpoint": {
			"step": checkpoint_step,
			"position": [
				checkpoint_position.x,
				checkpoint_position.y,
				checkpoint_position.z,
			],
		},
		"reward_paid": reward_paid,
		"failed": failed,
		"failure_reason": failure_reason,
		"time_left": step_time_left,
	}


func load_save_data(data: Dictionary) -> void:
	# Restoring is not a story beat: clear any line left by the live session so
	# a loaded save never shows dialogue from a run the player just replaced.
	last_dialogue = {}
	if hud:
		hud.clear_dialogue()
	if definition == null:
		return

	var mission_id := str(data.get("mission_id", ""))
	if not mission_id.is_empty() and mission_id != definition.id:
		push_warning(
			"[Mission] Save belongs to '%s' but '%s' is active; restarting"
			% [mission_id, definition.id]
		)
		failed = false
		failure_reason = ""
		reward_paid = false
		_begin_step(definition.start_step, definition.step_position(definition.start_step))
		_refresh_markers()
		_refresh_objective()
		return

	var loaded := str(data.get("state", ""))
	if loaded == "done":
		state = "done"
		step_index = definition.steps.size()
	elif definition.find_step_index(loaded) >= 0:
		step_index = definition.find_step_index(loaded)
		state = loaded
	else:
		step_index = definition.start_step
		state = definition.step_id(step_index)

	failed = bool(data.get("failed", false)) and state != "done"
	failure_reason = str(data.get("failure_reason", "Mission failed")) if failed else ""
	reward_paid = bool(data.get("reward_paid", state == "done"))
	_step_had_vehicle = false

	var checkpoint_data: Variant = data.get("checkpoint", {})
	var has_checkpoint := false
	if typeof(checkpoint_data) == TYPE_DICTIONARY:
		var checkpoint := checkpoint_data as Dictionary
		var saved_step := str(checkpoint.get("step", ""))
		var saved_position: Variant = checkpoint.get("position")
		if _is_position(saved_position) and definition.find_step_index(saved_step) >= 0:
			checkpoint_step = saved_step
			checkpoint_position = _to_vector(saved_position as Array)
			has_checkpoint = true
	if not has_checkpoint:
		# Legacy saves predate checkpoints. The previous objective is the safest
		# equivalent of "where this step began"; retry must still resume the
		# active step stored in the save.
		var fallback_index := maxi(0, step_index - 1)
		checkpoint_step = (
			state if state != "done" else definition.step_id(definition.steps.size() - 1)
		)
		checkpoint_position = definition.step_position(fallback_index)

	var limit := _current_step_limit()
	if limit > 0.0:
		step_time_left = clampf(float(data.get("time_left", limit)), 0.01, limit)
	else:
		step_time_left = maxf(0.0, float(data.get("time_left", 0.0)))

	_refresh_markers()
	_refresh_objective()


static func _is_position(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	var position := value as Array
	if position.size() != 3:
		return false
	for component in position:
		if typeof(component) != TYPE_INT and typeof(component) != TYPE_FLOAT:
			return false
	return true


static func _to_vector(position: Array) -> Vector3:
	return Vector3(float(position[0]), float(position[1]), float(position[2]))
