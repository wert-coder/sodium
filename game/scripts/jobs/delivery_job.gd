class_name DeliveryJob
extends Node3D
## Repeatable courier work for the safehouse plaza.
##
## A walk-up board hands the player one parcel and a random drop point. The run
## pays cash on delivery and can be started again immediately. The board owns
## its prompt and timer; HUD objective overrides keep the mission objective
## visible whenever no run is active. Active runs are saved so a reload resumes
## the same drop instead of silently paying or cancelling it.

signal accepted
signal delivered(payout: int)
signal interaction_denied(reason: String)
signal run_expired

const PAYOUT := 200
const TIME_LIMIT := 180.0
const BOARD_RADIUS := 3.0
const DROP_RADIUS := 3.0
const BOARD_COLOR := Color("#F5C451")
const DROP_COLOR := Color("#7CC7FF")

## Sidewalk corners chosen from the block grid instead of arbitrary road
## coordinates. Every point is 18.5 m from a block centre, which stays clear of
## the largest building footprint and gives the marker a readable approach.
const DESTINATIONS := [
	{"name": "North Plaza", "position": Vector3(0.0, 0.13, 72.5)},
	{"name": "Landmark Row", "position": Vector3(72.5, 0.13, 0.0)},
	{"name": "East Arcade", "position": Vector3(72.5, 0.13, 54.0)},
	{"name": "South Corner", "position": Vector3(0.0, 0.13, -18.5)},
	{"name": "West Walk", "position": Vector3(-72.5, 0.13, 54.0)},
	{"name": "Transit Row", "position": Vector3(54.0, 0.13, 72.5)},
]

var player: PlayerController = null
var hud: HUD = null
var active := false
var destination_index := -1
var time_left := 0.0
var completed_runs := 0
var expired_runs := 0

var _marker: Node3D = null
var _rng := RandomNumberGenerator.new()
var _last_prompt := ""
var _last_objective := ""


func _ready() -> void:
	add_to_group("delivery_job")
	_rng.randomize()
	_build_board()
	_build_marker()


func setup(player_ref: PlayerController, hud_ref: HUD) -> void:
	player = player_ref
	hud = hud_ref
	if player != null and not player.died.is_connected(_on_player_died):
		player.died.connect(_on_player_died)
	if player != null and not player.arrested.is_connected(_on_player_arrested):
		player.arrested.connect(_on_player_arrested)
	_refresh_prompt(true)
	_refresh_objective(true)


func _process(delta: float) -> void:
	if player == null or hud == null:
		return
	if active:
		time_left = maxf(0.0, time_left - delta)
		if time_left <= 0.0:
			expired_runs += 1
			_cancel_active(
				"Out of time",
				"Courier run expired — no payout",
				true
			)
			run_expired.emit()
			return
		_animate_marker(delta)
	_refresh_prompt(false)
	_refresh_objective(false)


func _unhandled_input(event: InputEvent) -> void:
	if player == null or player.dead or not event.is_action_pressed("interact"):
		return
	if active:
		if is_drop_in_range():
			if _complete_delivery():
				get_viewport().set_input_as_handled()
		elif is_board_in_range():
			_deny("Deliver the parcel first")
			get_viewport().set_input_as_handled()
		return
	if not is_board_in_range():
		return
	if start_job():
		get_viewport().set_input_as_handled()


## Starts a run from the board. Public so the screenshot harness and tests can
## set up an active run without faking input; the board interaction still owns
## the duplicate-run refusal in normal play.
func start_job() -> bool:
	if player == null or player.dead:
		return false
	if active:
		_deny("Deliver the parcel first")
		return false
	for node in get_tree().get_nodes_in_group("theft_job"):
		if node != self and bool(node.get("active")):
			_deny("Finish the theft job first")
			return false
	for node in get_tree().get_nodes_in_group("intimidation_job"):
		if node != self and bool(node.get("active")):
			_deny("Finish the shakedown first")
			return false
	active = true
	destination_index = _choose_destination()
	time_left = TIME_LIMIT
	_place_marker()
	_refresh_prompt(true)
	_refresh_objective(true)
	Sfx.play("ui_confirm", -7.0)
	GameState.show_toast(
		"Courier run — deliver to %s" % destination_name()
	)
	accepted.emit()
	SaveManager.autosave("courier start")
	return true


func is_board_in_range() -> bool:
	if player == null or player.dead:
		return false
	return player.global_position.distance_to(global_position) <= BOARD_RADIUS


func is_drop_in_range() -> bool:
	if player == null or player.dead or not active:
		return false
	return player.global_position.distance_to(destination_position()) <= DROP_RADIUS


func destination_name() -> String:
	var target := _destination()
	if target.is_empty():
		return ""
	return str(target.get("name", "drop point"))


func destination_position() -> Vector3:
	var target := _destination()
	if target.is_empty():
		return Vector3.ZERO
	return target["position"] as Vector3


## Contract-desk view of this job. Kept beside the run state so the log never
## has to reach into private markers or destination tables.
func get_job_entry() -> Dictionary:
	var target := global_position
	var summary := "Start a $%d delivery run at the courier board." % PAYOUT
	if active:
		target = destination_position()
		summary = "Deliver to %s — %ds left" % [destination_name(), int(ceil(time_left))]
	var distance := -1
	if player != null:
		distance = int(round(player.global_position.distance_to(target)))
	return {
		"id": "courier",
		"title": "Courier Run",
		"category": "DELIVERY",
		"group": "SIDE JOB",
		"status": "ACTIVE" if active else "READY",
		"summary": summary,
		"detail": "Carry the parcel to the marked drop point before the timer expires.",
		"reward": PAYOUT,
		"completed": completed_runs,
		"failed": expired_runs,
		"distance": distance,
		"position": target,
		"color": Color("#F5C451"),
		"tracked": active,
	}


## Active drop marker for HUD maps. Empty when no run is in progress, matching
## the mission manager's contract.
func get_active_marker() -> Dictionary:
	if not active:
		return {}
	var target := _destination()
	if target.is_empty():
		return {}
	return {
		"id": "courier_drop",
		"position": target["position"] as Vector3,
		"color": DROP_COLOR,
	}


func get_save_data() -> Dictionary:
	return {
		"active": active,
		"destination": destination_index,
		"time_left": time_left,
		"completed": completed_runs,
		"expired": expired_runs,
	}


func load_save_data(data: Dictionary) -> void:
	active = false
	destination_index = -1
	time_left = 0.0
	completed_runs = maxi(0, int(data.get("completed", 0)))
	expired_runs = maxi(0, int(data.get("expired", 0)))
	var saved_destination := int(data.get("destination", -1))
	var saved_time := clampf(float(data.get("time_left", 0.0)), 0.0, TIME_LIMIT)
	if (
		bool(data.get("active", false))
		and saved_destination >= 0
		and saved_destination < DESTINATIONS.size()
		and saved_time > 0.0
	):
		active = true
		destination_index = saved_destination
		time_left = saved_time
		_place_marker()
	else:
		_hide_marker()
	_refresh_prompt(true)
	_refresh_objective(true)


func _destination() -> Dictionary:
	if destination_index < 0 or destination_index >= DESTINATIONS.size():
		return {}
	return DESTINATIONS[destination_index] as Dictionary


func _choose_destination() -> int:
	var index := _rng.randi_range(0, DESTINATIONS.size() - 1)
	if DESTINATIONS.size() > 1 and index == destination_index:
		index = (index + 1) % DESTINATIONS.size()
	return index


func _complete_delivery() -> bool:
	if not active:
		return false
	active = false
	time_left = 0.0
	_hide_marker()
	completed_runs += 1
	GameState.add_money(PAYOUT)
	Sfx.play("cash", -6.0, 1.02)
	GameState.show_toast("+$%d — courier run complete" % PAYOUT)
	delivered.emit(PAYOUT)
	_refresh_prompt(true)
	_refresh_objective(true)
	SaveManager.autosave("courier complete")
	return true


## Clears a live run without paying. The timer path uses this for expiry; death
## also drops the parcel so the player does not resume a run while knocked out.
func _cancel_active(reason: String, toast: String, autosave: bool) -> void:
	active = false
	time_left = 0.0
	_hide_marker()
	GameState.show_toast(toast)
	interaction_denied.emit(reason)
	_refresh_prompt(true)
	_refresh_objective(true)
	if autosave:
		SaveManager.autosave("courier dropped")


func _on_player_died() -> void:
	if not active:
		return
	_cancel_active(
		"You were knocked out",
		"Courier run dropped — you were knocked out",
		false
	)


func _on_player_arrested() -> void:
	if not active:
		return
	_cancel_active(
		"You were arrested",
		"Courier run dropped — you were arrested",
		false
	)


func _refresh_prompt(force: bool) -> void:
	if hud == null or player == null:
		return
	var text := ""
	if active:
		if is_drop_in_range():
			text = "{interact} — Deliver parcel ($%d)" % PAYOUT
		elif is_board_in_range():
			text = "Courier run — deliver the parcel first"
	elif is_board_in_range():
		text = "{interact} — Start courier run ($%d)" % PAYOUT
	if not force and text == _last_prompt:
		return
	_last_prompt = text
	hud.set_prompt_override(text, self)


func _refresh_objective(force: bool) -> void:
	if hud == null or player == null:
		return
	var text := ""
	if active:
		var distance := int(round(
			player.global_position.distance_to(destination_position())
		))
		text = "Courier run — $%d\nDeliver to %s — %d m\n%d s left" % [
			PAYOUT,
			destination_name(),
			distance,
			int(ceilf(time_left)),
		]
	if not force and text == _last_objective:
		return
	_last_objective = text
	hud.set_objective_override(text, self)


func _deny(reason: String) -> void:
	Sfx.play("error", -9.0)
	GameState.show_toast(reason)
	interaction_denied.emit(reason)


func _place_marker() -> void:
	if _marker == null:
		return
	_marker.global_position = destination_position()
	_marker.visible = true


func _hide_marker() -> void:
	if _marker != null:
		_marker.visible = false


func _animate_marker(delta: float) -> void:
	if _marker == null or not _marker.visible:
		return
	_marker.rotate_y(delta * 1.4)
	var floating := _marker.get_node_or_null("Floating") as Node3D
	if floating:
		floating.position.y = 1.2 + sin(Time.get_ticks_msec() * 0.002) * 0.12


func _build_marker() -> void:
	_marker = Node3D.new()
	_marker.name = "DropMarker"
	_marker.visible = false
	add_child(_marker)

	var material := _emissive_material(DROP_COLOR, 3.0)
	var base := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 1.1
	cylinder.bottom_radius = 1.1
	cylinder.height = 0.06
	base.mesh = cylinder
	base.material_override = material
	base.position.y = 0.04
	_marker.add_child(base)

	var floating := MeshInstance3D.new()
	floating.name = "Floating"
	var box := BoxMesh.new()
	box.size = Vector3(0.4, 0.4, 0.4)
	floating.mesh = box
	floating.material_override = material
	floating.position.y = 1.2
	floating.rotation = Vector3(0.6, 0.4, 0.0)
	_marker.add_child(floating)

	var label := Label3D.new()
	label.text = "DELIVER\n$%d" % PAYOUT
	label.font_size = 40
	label.pixel_size = 0.005
	label.outline_size = 8
	label.modulate = DROP_COLOR
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 2.1
	_marker.add_child(label)


func _build_board() -> void:
	var frame_material := _emissive_material(BOARD_COLOR, 0.7)
	var face_material := StandardMaterial3D.new()
	face_material.albedo_color = Color("#141A21")
	face_material.roughness = 0.92
	_add_box("Post", Vector3(0.14, 2.4, 0.14), Vector3(0.0, 1.2, 0.0), frame_material)
	_add_box("BoardFrameTop", Vector3(2.9, 0.12, 0.14), Vector3(0.0, 2.94, 0.0), frame_material)
	_add_box("BoardFrameBottom", Vector3(2.9, 0.12, 0.14), Vector3(0.0, 1.76, 0.0), frame_material)
	_add_box("BoardFrameLeft", Vector3(0.12, 1.06, 0.14), Vector3(-1.39, 2.35, 0.0), frame_material)
	_add_box("BoardFrameRight", Vector3(0.12, 1.06, 0.14), Vector3(1.39, 2.35, 0.0), frame_material)
	_add_box("BoardFace", Vector3(2.7, 1.1, 0.16), Vector3(0.0, 2.35, 0.02), face_material)
	_add_box("BoardBack", Vector3(2.72, 1.12, 0.04), Vector3(0.0, 2.35, -0.08), face_material)
	_add_box("Shelf", Vector3(2.2, 0.12, 0.7), Vector3(0.0, 1.1, 0.1), frame_material)
	_add_box("Crate", Vector3(0.55, 0.5, 0.55), Vector3(-0.5, 1.38, 0.1), frame_material)
	_add_box("CrateSmall", Vector3(0.38, 0.34, 0.38), Vector3(0.45, 1.3, 0.1), frame_material)
	_add_label(
		"COURIER BOARD\nDeliver for $%d" % PAYOUT,
		BOARD_COLOR,
		Vector3(0.0, 2.35, 0.13)
	)
	_add_light(BOARD_COLOR)
	# The board is a dozen tiny static plates; weld them into one
	# vertex-coloured mesh so the landmark costs one lit and one shadow draw.
	# The animated drop marker is hidden at build time and stays separate.
	MeshBatch.merge_vertex_colored(self, "CourierBatch")


func _emissive_material(color: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color.darkened(0.65)
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	return material


func _add_box(
	box_name: String,
	size: Vector3,
	local_position: Vector3,
	material: StandardMaterial3D
) -> void:
	var mesh := MeshInstance3D.new()
	mesh.name = box_name
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.position = local_position
	mesh.material_override = material
	add_child(mesh)


func _add_label(text: String, color: Color, local_position: Vector3) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 44
	label.pixel_size = 0.0055
	label.outline_size = 9
	label.modulate = color
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = local_position
	add_child(label)


func _add_light(color: Color) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 0.65
	light.omni_range = 6.0
	light.position.y = 2.2
	add_child(light)
