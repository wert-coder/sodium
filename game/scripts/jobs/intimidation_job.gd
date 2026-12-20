class_name IntimidationJob
extends Node3D
## Repeatable shakedown work for the safehouse plaza.
##
## A violet collection board on the west sidewalk sends the player to a debtor
## standing on a city sidewalk. The player draws the pistol and holds the debtor
## at gunpoint for a few seconds; sustained pressure pays cash, then the debtor
## calls the police. The job owns the victim, timer, marker, and HUD overrides.
## Active runs are saved so a reload resumes the same debtor and pressure
## instead of paying or cancelling the job silently.

signal accepted
signal collected(payout: int)
signal interaction_denied(reason: String)
signal run_expired
signal run_failed(reason: String)

const PAYOUT := 300
const TIME_LIMIT := 150.0
const BOARD_RADIUS := 3.0
const PRESSURE_RADIUS := 5.0
const PRESSURE_TIME := 3.0
## Lowering the pistol or stepping away lets the debtor recover courage.
const PRESSURE_DECAY := 1.5
const HEAT := 20.0
const VICTIM_NAME := "Debtor"
const BOARD_COLOR := Color("#C07CFF")
const TARGET_COLOR := Color("#D99CFF")
const VICTIM_JACKET := Color("#43566B")
const PedestrianScript := preload("res://scripts/ai/pedestrian.gd")

## Sidewalk points around the centre. Every point sits on a raised slab just
## inside a block edge and at least 30 m from the board, so the trip is real and
## the debtor is never hidden inside a building.
const VICTIM_SPOTS := [
	{"name": "East Arcade", "position": Vector3(35.5, 0.13, 54.0)},
	{"name": "Market Row", "position": Vector3(18.5, 0.13, 18.0)},
	{"name": "West Walk", "position": Vector3(-72.5, 0.13, 54.0)},
	{"name": "North Walk", "position": Vector3(-54.0, 0.13, 72.5)},
	{"name": "Transit Row", "position": Vector3(54.0, 0.13, 89.5)},
	{"name": "Landmark Row", "position": Vector3(0.0, 0.13, 89.5)},
]

var player: PlayerController = null
var hud: HUD = null
var police: PoliceDirector = null
var active := false
var victim_index := -1
var time_left := 0.0
var pressure := 0.0
var completed_runs := 0
var failed_runs := 0

var target: Pedestrian = null

var _marker: Node3D = null
var _rng := RandomNumberGenerator.new()
var _last_prompt := ""
var _last_objective := ""


func _ready() -> void:
	add_to_group("intimidation_job")
	_rng.randomize()
	# Face the plaza so the sign is readable on the normal walk-up from the
	# safehouse rather than only from the road behind it.
	rotation.y = PI * 0.5
	_build_board()
	_build_marker()


func setup(player_ref: PlayerController, hud_ref: HUD, police_ref: PoliceDirector) -> void:
	player = player_ref
	hud = hud_ref
	police = police_ref
	if player != null and not player.died.is_connected(_on_player_died):
		player.died.connect(_on_player_died)
	if player != null and not player.arrested.is_connected(_on_player_arrested):
		player.arrested.connect(_on_player_arrested)
	if (
		player != null
		and player.firearm != null
		and not player.firearm.shot_fired.is_connected(_on_shot_fired)
	):
		player.firearm.shot_fired.connect(_on_shot_fired)
	_refresh_prompt(true)
	_refresh_objective(true)


func _process(delta: float) -> void:
	if player == null or hud == null:
		return
	if active:
		if not is_instance_valid(target):
			_fail_target("The debtor is gone", "Shakedown failed — the debtor got away", true)
			return
		# Grabbing, punching, shooting, or otherwise moving the debtor ends the
		# job: the mark has to stay on the sidewalk and in one piece.
		if target.health < Pedestrian.MAX_HEALTH or target.state != Pedestrian.State.IDLE:
			_fail_target("The debtor bolted", "Shakedown failed — the debtor got away", true)
			return
		time_left = maxf(0.0, time_left - delta)
		if time_left <= 0.0:
			_cancel_active(
				"Out of time",
				"Shakedown failed — the debtor walked",
				true,
				true
			)
			run_expired.emit()
			return
		if _can_pressure():
			pressure = minf(PRESSURE_TIME, pressure + delta)
			if pressure >= PRESSURE_TIME:
				_complete_shakedown()
				return
		else:
			pressure = maxf(0.0, pressure - delta * PRESSURE_DECAY)
		_face_target(delta)
		_follow_marker(delta)
	_refresh_prompt(false)
	_refresh_objective(false)


func _unhandled_input(event: InputEvent) -> void:
	if player == null or player.dead or not event.is_action_pressed("interact"):
		return
	if active:
		if is_board_in_range():
			_deny("The debtor is waiting")
			get_viewport().set_input_as_handled()
		return
	if not is_board_in_range():
		return
	if player.in_vehicle:
		_deny("Step out to take the job")
		get_viewport().set_input_as_handled()
		return
	if start_job():
		get_viewport().set_input_as_handled()


## Starts a run and spawns the debtor. Public so tests and the screenshot
## harness can set up a run without faking input; the board still owns the
## duplicate-run, on-foot, and job-exclusion rules in normal play.
func start_job() -> bool:
	if player == null or player.dead:
		return false
	if player.in_vehicle:
		_deny("Step out to take the job")
		return false
	if active:
		_deny("Finish the shakedown first")
		return false
	if _job_active("delivery_job"):
		_deny("Finish the courier run first")
		return false
	if _job_active("theft_job"):
		_deny("Finish the theft job first")
		return false
	active = true
	victim_index = _choose_victim()
	time_left = TIME_LIMIT
	pressure = 0.0
	if _spawn_victim(victim_index) == null:
		active = false
		victim_index = -1
		_deny("No debtor is available")
		return false
	_place_marker()
	_refresh_prompt(true)
	_refresh_objective(true)
	Sfx.play("ui_confirm", -7.0)
	GameState.show_toast("Shakedown — lean on the debtor")
	accepted.emit()
	SaveManager.autosave("intimidation start")
	return true


func is_board_in_range() -> bool:
	if player == null or player.dead:
		return false
	return player.global_position.distance_to(global_position) <= BOARD_RADIUS


func is_victim_in_range() -> bool:
	if player == null or player.dead or not active or not is_instance_valid(target):
		return false
	return player.global_position.distance_to(target.global_position) <= PRESSURE_RADIUS


func victim_name() -> String:
	if victim_index < 0 or victim_index >= VICTIM_SPOTS.size():
		return "the debtor"
	return str((VICTIM_SPOTS[victim_index] as Dictionary).get("name", "the debtor"))


func target_position() -> Vector3:
	if not is_instance_valid(target):
		return Vector3.ZERO
	return target.global_position


func pressure_ratio() -> float:
	return clampf(pressure / PRESSURE_TIME, 0.0, 1.0)


## Contract-desk view of the shakedown run.
func get_job_entry() -> Dictionary:
	var point := global_position
	var summary := "Lean on a debtor at the collection board."
	if active:
		if is_instance_valid(target):
			point = target.global_position
		summary = "Hold the debtor at gunpoint — %ds left" % int(ceil(time_left))
		if pressure > 0.0:
			summary += " · %d%%" % int(round(pressure_ratio() * 100.0))
	var distance := -1
	if player != null:
		distance = int(round(player.global_position.distance_to(point)))
	return {
		"id": "shakedown",
		"title": "Shakedown",
		"category": "SHAKEDOWN",
		"group": "SIDE JOB",
		"status": "ACTIVE" if active else "READY",
		"summary": summary,
		"detail": "Draw the pistol and hold the debtor for three seconds. Police are called.",
		"reward": PAYOUT,
		"completed": completed_runs,
		"failed": failed_runs,
		"distance": distance,
		"position": point,
		"color": Color("#C07CFF"),
		"tracked": active,
	}


## Active debtor marker for HUD maps. Empty when no run is in progress.
func get_active_marker() -> Dictionary:
	if not active or not is_instance_valid(target):
		return {}
	return {
		"id": "intimidation_target",
		"position": target.global_position,
		"color": TARGET_COLOR,
	}


func get_save_data() -> Dictionary:
	return {
		"active": active,
		"victim": victim_index,
		"time_left": time_left,
		"pressure": pressure,
		"completed": completed_runs,
		"failed": failed_runs,
	}


func load_save_data(data: Dictionary) -> void:
	_despawn_victim()
	active = false
	victim_index = -1
	time_left = 0.0
	pressure = 0.0
	completed_runs = maxi(0, int(data.get("completed", 0)))
	failed_runs = maxi(0, int(data.get("failed", 0)))
	var saved_victim := int(data.get("victim", -1))
	var saved_time := clampf(float(data.get("time_left", 0.0)), 0.0, TIME_LIMIT)
	if (
		bool(data.get("active", false))
		and saved_victim >= 0
		and saved_victim < VICTIM_SPOTS.size()
		and saved_time > 0.0
	):
		active = true
		victim_index = saved_victim
		time_left = saved_time
		pressure = clampf(float(data.get("pressure", 0.0)), 0.0, PRESSURE_TIME)
		if _spawn_victim(victim_index) == null:
			active = false
			victim_index = -1
			time_left = 0.0
			pressure = 0.0
		else:
			_place_marker()
	if not active:
		_hide_marker()
	_refresh_prompt(true)
	_refresh_objective(true)


func _job_active(group_name: String) -> bool:
	for node in get_tree().get_nodes_in_group(group_name):
		if node != self and bool(node.get("active")):
			return true
	return false


func _choose_victim() -> int:
	var index := _rng.randi_range(0, VICTIM_SPOTS.size() - 1)
	if VICTIM_SPOTS.size() > 1 and index == victim_index:
		index = (index + 1) % VICTIM_SPOTS.size()
	return index


func _spawn_victim(index: int) -> Pedestrian:
	if index < 0 or index >= VICTIM_SPOTS.size():
		return null
	_despawn_victim()
	var spot: Dictionary = VICTIM_SPOTS[index]
	var victim := PedestrianScript.new() as Pedestrian
	if victim == null:
		return null
	victim.name = "IntimidationTarget"
	victim.display_name = VICTIM_NAME
	victim.jacket_color = VICTIM_JACKET
	# The victim stands still: the job owns the pose and facing. A null graph
	# keeps the pedestrian AI from choosing a route, and physics is disabled
	# below so aimed weapons cannot make this particular mark flee.
	victim.setup(null, -1, 0.0, VICTIM_JACKET, 4100 + index * 97)
	add_child(victim)
	victim.global_position = spot["position"] as Vector3
	victim.rotation.y = PI
	victim.state = Pedestrian.State.IDLE
	victim.set_physics_process(false)
	target = victim
	return victim


func _despawn_victim() -> void:
	if not is_instance_valid(target):
		target = null
		return
	remove_child(target)
	target.queue_free()
	target = null


func _can_pressure() -> bool:
	if not active or player == null or player.dead or player.in_vehicle:
		return false
	if player.firearm == null or not player.firearm.is_armed():
		return false
	if not player.firearm.is_aiming():
		return false
	return is_victim_in_range()


func _complete_shakedown() -> void:
	if not active:
		return
	active = false
	time_left = 0.0
	pressure = PRESSURE_TIME
	_despawn_victim()
	_hide_marker()
	completed_runs += 1
	GameState.add_money(PAYOUT)
	# The debtor hands over the cash, then calls it in. The response is escape
	# pressure, not a completion gate.
	if police != null and player != null:
		police.report_crime(player.global_position, HEAT)
	Sfx.play("cash", -6.0, 0.96)
	GameState.show_toast("Debtor paid — $%d; police alerted" % PAYOUT)
	collected.emit(PAYOUT)
	_refresh_prompt(true)
	_refresh_objective(true)
	SaveManager.autosave("intimidation complete")


func _fail_target(reason: String, toast: String, autosave: bool) -> void:
	if not active:
		return
	_cancel_active(reason, toast, autosave, true)
	run_failed.emit(reason)


## Clears a live run without paying. Expiry and violence use this; death also
## drops the debtor so a knockout never resumes a shakedown.
func _cancel_active(
	reason: String,
	toast: String,
	autosave: bool,
	count_failure: bool
) -> void:
	active = false
	time_left = 0.0
	pressure = 0.0
	_despawn_victim()
	_hide_marker()
	if count_failure:
		failed_runs += 1
	GameState.show_toast(toast)
	interaction_denied.emit(reason)
	_refresh_prompt(true)
	_refresh_objective(true)
	if autosave:
		SaveManager.autosave("intimidation dropped")


func _on_player_died() -> void:
	if not active:
		return
	_cancel_active(
		"You were knocked out",
		"Shakedown dropped — you were knocked out",
		false,
		false
	)
	run_failed.emit("You were knocked out")


func _on_player_arrested() -> void:
	if not active:
		return
	_cancel_active(
		"You were arrested",
		"Shakedown dropped — you were arrested",
		false,
		false
	)
	run_failed.emit("You were arrested")


func _on_shot_fired(_hit: bool, _headshot: bool) -> void:
	if not active:
		return
	_fail_target("Shots fired", "Shakedown failed — shots fired", true)


func _face_target(delta: float) -> void:
	if not is_instance_valid(target) or player == null:
		return
	var offset := player.global_position - target.global_position
	offset.y = 0.0
	if offset.length_squared() < 0.001:
		return
	target.rotation.y = lerp_angle(
		target.rotation.y,
		atan2(-offset.x, -offset.z),
		8.0 * delta
	)


func _refresh_prompt(force: bool) -> void:
	if hud == null or player == null:
		return
	var text := ""
	if active:
		if is_victim_in_range():
			if player.in_vehicle:
				text = "Shakedown — step out to pressure the debtor"
			elif player.firearm == null or not player.firearm.is_armed():
				text = "{weapon_pistol} — Draw the pistol"
			elif not player.firearm.is_aiming():
				text = "{block} — Aim at the debtor"
			else:
				text = "Hold at gunpoint — %d%%" % int(round(pressure_ratio() * 100.0))
		elif is_board_in_range():
			text = "Shakedown — the debtor is waiting"
	elif is_board_in_range():
		if player.in_vehicle:
			text = "Shakedown board — step out to start"
		else:
			text = "{interact} — Start shakedown ($%d)" % PAYOUT
	if not force and text == _last_prompt:
		return
	_last_prompt = text
	hud.set_prompt_override(text, self)


func _refresh_objective(force: bool) -> void:
	if hud == null or player == null:
		return
	var text := ""
	if active:
		var timer := int(ceilf(time_left))
		var percent := int(round(pressure_ratio() * 100.0))
		if is_victim_in_range():
			text = "Shakedown — $%d\nHold at gunpoint — %d%%\n%d s left" % [
				PAYOUT,
				percent,
				timer,
			]
		else:
			var distance := int(round(
				player.global_position.distance_to(target_position())
			))
			text = "Shakedown — $%d\nReach the debtor — %d m\n%d s left" % [
				PAYOUT,
				distance,
				timer,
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
	if _marker == null or not is_instance_valid(target):
		return
	_marker.global_position = target.global_position
	_marker.visible = true


func _hide_marker() -> void:
	if _marker != null:
		_marker.visible = false


func _follow_marker(delta: float) -> void:
	if _marker == null or not _marker.visible or not is_instance_valid(target):
		return
	_marker.global_position = target.global_position
	_marker.rotate_y(delta * 1.2)
	var floating := _marker.get_node_or_null("Floating") as Node3D
	if floating:
		floating.position.y = 2.2 + sin(Time.get_ticks_msec() * 0.002) * 0.12


func _build_marker() -> void:
	_marker = Node3D.new()
	_marker.name = "TargetMarker"
	_marker.visible = false
	add_child(_marker)

	var material := _emissive_material(TARGET_COLOR, 3.0)
	var beam := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.05
	cylinder.bottom_radius = 0.05
	cylinder.height = 1.6
	beam.mesh = cylinder
	beam.material_override = material
	beam.position.y = 0.9
	_marker.add_child(beam)

	var floating := MeshInstance3D.new()
	floating.name = "Floating"
	var box := BoxMesh.new()
	box.size = Vector3(0.55, 0.55, 0.55)
	floating.mesh = box
	floating.material_override = material
	floating.position.y = 2.2
	floating.rotation = Vector3(0.6, 0.4, 0.0)
	_marker.add_child(floating)

	var label := Label3D.new()
	label.text = "SHAKEDOWN\n$%d" % PAYOUT
	label.font_size = 40
	label.pixel_size = 0.005
	label.outline_size = 8
	label.modulate = TARGET_COLOR
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 3.0
	_marker.add_child(label)


func _build_board() -> void:
	var frame_material := _emissive_material(BOARD_COLOR, 0.8)
	var face_material := StandardMaterial3D.new()
	face_material.albedo_color = Color("#17131F")
	face_material.roughness = 0.9
	var desk_material := StandardMaterial3D.new()
	desk_material.albedo_color = Color("#2C2438")
	desk_material.metallic = 0.35
	desk_material.roughness = 0.45
	_add_box("Post", Vector3(0.16, 2.5, 0.16), Vector3(0.0, 1.25, 0.0), frame_material)
	# Four bars make a real border; the previous solid frame showed its full
	# emissive back face as a giant violet rectangle from the driveway.
	_add_box("BoardFrameTop", Vector3(2.8, 0.12, 0.16), Vector3(0.0, 3.065, 0.0), frame_material)
	_add_box("BoardFrameBottom", Vector3(2.8, 0.12, 0.16), Vector3(0.0, 1.835, 0.0), frame_material)
	_add_box("BoardFrameLeft", Vector3(0.12, 1.11, 0.16), Vector3(-1.34, 2.45, 0.0), frame_material)
	_add_box("BoardFrameRight", Vector3(0.12, 1.11, 0.16), Vector3(1.34, 2.45, 0.0), frame_material)
	_add_box("BoardFace", Vector3(2.6, 1.15, 0.18), Vector3(0.0, 2.45, 0.02), face_material)
	_add_box("BoardBack", Vector3(2.62, 1.17, 0.04), Vector3(0.0, 2.45, -0.09), face_material)
	_add_box("Desk", Vector3(2.4, 0.16, 0.8), Vector3(0.0, 1.05, 0.15), desk_material)
	_add_box("Ledger", Vector3(0.5, 0.08, 0.36), Vector3(-0.45, 1.17, 0.18), frame_material)
	_add_box("Case", Vector3(0.42, 0.28, 0.3), Vector3(0.48, 1.29, 0.18), desk_material)
	_add_box("Trim", Vector3(2.9, 0.07, 0.2), Vector3(0.0, 3.15, 0.0), frame_material)
	_add_label(
		"SHAKEDOWN\nDebt collection — $%d" % PAYOUT,
		Color("#E4C2FF"),
		Vector3(0.0, 2.45, 0.14)
	)
	_add_light(BOARD_COLOR)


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
	# The board is a fixed sign; billboarding would swing the quad through the
	# face and clip the text at an angle.
	label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	label.position = local_position
	add_child(label)


func _add_light(color: Color) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 0.7
	light.omni_range = 7.0
	light.position = Vector3(0.0, 2.6, 0.4)
	add_child(light)
