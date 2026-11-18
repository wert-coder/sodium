class_name MissionManager
extends Node
## Data-driven mission runner. Content lives in game/data/missions/*.json.
##
## The manager owns one active definition at a time, shows one marker per step,
## advances when the player interacts within the step radius, and pays the
## definition reward on the final step. Adding a mission never changes this file.

const DEFAULT_MISSION_PATH := "res://data/missions/first_job.json"

var definition: MissionDefinition = null
var state := ""
var step_index := 0
var player: CharacterBody3D = null
var hud: HUD = null
var markers: Array[Node3D] = []


func _ready() -> void:
	add_to_group("mission")


func setup(player_ref: CharacterBody3D, hud_ref: HUD) -> void:
	player = player_ref
	hud = hud_ref
	if not start_mission(DEFAULT_MISSION_PATH):
		if hud:
			hud.set_objective("Mission data failed to load")
			hud.set_prompt("")


## Loads a definition and starts it from its declared first step.
func start_mission(path: String) -> bool:
	var loaded := MissionDefinition.load_file(path)
	if loaded == null:
		push_error("[Mission] Could not start mission from %s" % path)
		return false

	_clear_markers()
	definition = loaded
	step_index = definition.start_step
	state = definition.step_id(step_index)
	_build_markers()
	_refresh_markers()
	_refresh_objective()
	return true


func _process(delta: float) -> void:
	if definition == null:
		return
	for marker in markers:
		_animate_marker(marker, delta)
	_refresh_objective()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("interact") or player == null or definition == null:
		return
	if state == "done":
		return
	var step := current_step()
	if step.is_empty():
		return
	if player.global_position.distance_to(step["position"]) <= float(step["radius"]):
		_advance(step)


func current_step() -> Dictionary:
	if definition == null or state == "done":
		return {}
	if step_index < 0 or step_index >= definition.steps.size():
		return {}
	return definition.steps[step_index]


func current_target_position() -> Vector3:
	var step := current_step()
	if step.is_empty():
		return Vector3.ZERO
	return step["position"]


func get_step_position(step_id_value: String) -> Vector3:
	if definition == null:
		return Vector3.ZERO
	return definition.step_position(definition.find_step_index(step_id_value))


func is_done() -> bool:
	return state == "done"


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

	if step_index + 1 >= definition.steps.size():
		_complete()
		return

	step_index += 1
	state = definition.step_id(step_index)
	_refresh_markers()
	_refresh_objective()


func _complete() -> void:
	if state == "done":
		return
	state = "done"
	step_index = definition.steps.size()
	_refresh_markers()
	if definition.reward > 0:
		GameState.add_money(definition.reward)
	if hud:
		hud.set_prompt("")
		hud.set_objective(definition.complete_objective)


func _refresh_objective() -> void:
	if hud == null or player == null or definition == null:
		return

	if state == "done":
		hud.set_objective(definition.complete_objective)
		hud.set_prompt("")
		return

	var step := current_step()
	if step.is_empty():
		return
	var distance := int(round(player.global_position.distance_to(step["position"])))
	hud.set_objective("%s\n%s — %d m" % [definition.title, step["objective"], distance])
	var radius := float(step["radius"])
	hud.set_prompt(str(step["prompt"]) if distance <= radius else "")


func _refresh_markers() -> void:
	for index in markers.size():
		markers[index].visible = state != "done" and index == step_index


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
	}


func load_save_data(data: Dictionary) -> void:
	if definition == null:
		return

	var mission_id := str(data.get("mission_id", ""))
	if not mission_id.is_empty() and mission_id != definition.id:
		push_warning(
			"[Mission] Save belongs to '%s' but '%s' is active; restarting"
			% [mission_id, definition.id]
		)
		step_index = definition.start_step
		state = definition.step_id(step_index)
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

	_refresh_markers()
	_refresh_objective()
