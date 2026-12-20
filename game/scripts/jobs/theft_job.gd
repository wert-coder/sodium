class_name TheftJob
extends Node3D
## Repeatable car theft for the safehouse district.
##
## A shutter fence on the east side of the plaza hands out one marked car at a
## time. The player steals it, drives it back to the lock-up, and hands it over
## for cash; entering the car trips its alarm and reports the theft to the
## police. The job owns the target car, timer, marker, and HUD overrides. Active
## runs are saved so a reload resumes the same car and timer instead of paying
## or cancelling it silently.

signal accepted
signal delivered(payout: int)
signal interaction_denied(reason: String)
signal run_expired
signal alarm_triggered

const PAYOUT := 350
const TIME_LIMIT := 240.0
const BOARD_RADIUS := 3.0
const DROP_RADIUS := 7.0
const ALARM_HEAT := 25.0
const TARGET_NAME := "Vulture GT"
const TARGET_COLOR := Color("#E8B33A")
const LOCKUP_COLOR := Color("#F0A93B")
const CarScene := preload("res://scenes/vehicles/car.tscn")

## Curb spots on the roads around the centre. Each is a real trip from the
## lock-up and leaves the target visible from a distance without hiding it in a
## building. Yaw follows the road so the car looks parked rather than dropped.
const TARGET_SPAWNS := [
	{"position": Vector3(27.0, 0.05, 33.0), "yaw": 0.0},
	{"position": Vector3(-27.0, 0.05, 33.0), "yaw": PI},
	{"position": Vector3(27.0, 0.05, 87.0), "yaw": 0.0},
	{"position": Vector3(-27.0, 0.05, -21.0), "yaw": PI},
	{"position": Vector3(81.0, 0.05, 33.0), "yaw": 0.0},
	{"position": Vector3(-81.0, 0.05, 33.0), "yaw": PI},
]

var player: PlayerController = null
var hud: HUD = null
var police: PoliceDirector = null
var active := false
var target_index := -1
var time_left := 0.0
var completed_runs := 0
var expired_runs := 0
var alarm := false

var target_car: Car = null
## The default job hands out the sedan, so the published $350 payout and the
## existing target name stay exact. A future contract can raise the class and
## inherit the class bonus without touching the hand-over code.
var target_class := VehicleClass.DEFAULT_ID

var _marker: Node3D = null
var _rng := RandomNumberGenerator.new()
var _last_prompt := ""
var _last_objective := ""


func _ready() -> void:
	add_to_group("theft_job")
	_rng.randomize()
	_build_lockup()
	_build_marker()


func setup(player_ref: PlayerController, hud_ref: HUD, police_ref: PoliceDirector) -> void:
	player = player_ref
	hud = hud_ref
	police = police_ref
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
		if not is_instance_valid(target_car):
			expired_runs += 1
			_cancel_active(
				"The target car is gone",
				"Theft failed — the car was lost",
				true
			)
			run_expired.emit()
			return
		time_left = maxf(0.0, time_left - delta)
		if time_left <= 0.0:
			expired_runs += 1
			_cancel_active(
				"Out of time",
				"Theft window closed — the car is gone",
				true
			)
			run_expired.emit()
			return
		if not alarm and player.in_vehicle and player.current_car == target_car:
			_trigger_alarm()
		_follow_marker(delta)
	_refresh_prompt(false)
	_refresh_objective(false)


func _unhandled_input(event: InputEvent) -> void:
	if player == null or player.dead or not event.is_action_pressed("interact"):
		return
	if active:
		if can_hand_over():
			if _complete_theft():
				get_viewport().set_input_as_handled()
		elif is_board_in_range() and player.in_vehicle:
			_deny("Bring the %s here" % TARGET_NAME)
			get_viewport().set_input_as_handled()
		elif is_board_in_range():
			_deny("Steal the marked car first")
			get_viewport().set_input_as_handled()
		return
	if player.in_vehicle or not is_board_in_range():
		return
	if start_job():
		get_viewport().set_input_as_handled()


## Starts a run and spawns the marked car. Public so tests and the screenshot
## harness can set up a run without faking input; the shutter still owns the
## duplicate-run and on-foot rules in normal play.
func start_job() -> bool:
	if player == null or player.dead:
		return false
	if player.in_vehicle:
		_deny("Step out to take the job")
		return false
	if active:
		_deny("Deliver the %s first" % TARGET_NAME)
		return false
	if _job_active("delivery_job"):
		_deny("Finish the courier run first")
		return false
	if _job_active("intimidation_job"):
		_deny("Finish the shakedown first")
		return false
	active = true
	target_index = _choose_target()
	time_left = TIME_LIMIT
	alarm = false
	if _spawn_target(target_index) == null:
		active = false
		target_index = -1
		_deny("No car is available")
		return false
	_place_marker()
	_refresh_prompt(true)
	_refresh_objective(true)
	Sfx.play("ui_confirm", -7.0)
	GameState.show_toast("Theft job — steal the %s" % TARGET_NAME)
	accepted.emit()
	SaveManager.autosave("theft start")
	return true


func is_board_in_range() -> bool:
	if player == null or player.dead:
		return false
	return player.global_position.distance_to(global_position) <= BOARD_RADIUS


func is_player_in_lockup() -> bool:
	if player == null or player.dead:
		return false
	return player.global_position.distance_to(global_position) <= DROP_RADIUS


func is_target_in_lockup() -> bool:
	if not active or not is_instance_valid(target_car):
		return false
	return target_car.global_position.distance_to(global_position) <= DROP_RADIUS


func can_hand_over() -> bool:
	if not active or not is_player_in_lockup() or not is_target_in_lockup():
		return false
	# A player sitting in a different car cannot hand the target over remotely.
	return not player.in_vehicle or player.current_car == target_car


## Contract-desk view of the theft run.
func get_job_entry() -> Dictionary:
	var target := global_position
	var summary := "Steal a marked car and hand it over at the lock-up."
	if active:
		if is_instance_valid(target_car):
			target = target_car.global_position
		summary = "Steal the %s and return to the lock-up — %ds left" % [
			TARGET_NAME, int(ceil(time_left))
		]
	var distance := -1
	if player != null:
		distance = int(round(player.global_position.distance_to(target)))
	return {
		"id": "theft",
		"title": "Car Theft",
		"category": "THEFT",
		"group": "SIDE JOB",
		"status": "ACTIVE" if active else "READY",
		"summary": summary,
		"detail": "The marked car trips an alarm when entered. Deliver it to the shutter fence.",
		"reward": payout(),
		"completed": completed_runs,
		"failed": expired_runs,
		"distance": distance,
		"position": target,
		"color": Color("#F0A93B"),
		"tracked": active,
	}


## Active target marker for HUD maps. The marker follows the car, so an active
## theft stays visible whether the player is on foot or driving.
func get_active_marker() -> Dictionary:
	if not active or not is_instance_valid(target_car):
		return {}
	return {
		"id": "theft_target",
		"position": target_car.global_position,
		"color": TARGET_COLOR,
	}


func get_save_data() -> Dictionary:
	var car_position := []
	var car_yaw := 0.0
	var condition := Vehicle.MAX_CONDITION
	if active and is_instance_valid(target_car):
		car_position = [
			target_car.global_position.x,
			target_car.global_position.y,
			target_car.global_position.z,
		]
		car_yaw = target_car.rotation.y
		condition = target_car.condition
	return {
		"active": active,
		"target": target_index,
		"target_class": target_class,
		"time_left": time_left,
		"completed": completed_runs,
		"expired": expired_runs,
		"alarm": alarm,
		"condition": condition,
		"car_position": car_position,
		"car_yaw": car_yaw,
	}


func load_save_data(data: Dictionary) -> void:
	_despawn_target()
	active = false
	target_index = -1
	time_left = 0.0
	alarm = false
	target_class = VehicleClass.resolve(
		str(data.get("target_class", VehicleClass.DEFAULT_ID))
	)
	completed_runs = maxi(0, int(data.get("completed", 0)))
	expired_runs = maxi(0, int(data.get("expired", 0)))
	var saved_target := int(data.get("target", -1))
	var saved_time := clampf(float(data.get("time_left", 0.0)), 0.0, TIME_LIMIT)
	if (
		bool(data.get("active", false))
		and saved_target >= 0
		and saved_target < TARGET_SPAWNS.size()
		and saved_time > 0.0
	):
		active = true
		target_index = saved_target
		time_left = saved_time
		alarm = bool(data.get("alarm", false))
		var saved_position := _read_position(data.get("car_position", []))
		var spawn: Dictionary = TARGET_SPAWNS[target_index]
		if saved_position == Vector3.ZERO:
			saved_position = spawn["position"] as Vector3
		var yaw := float(data.get("car_yaw", spawn["yaw"]))
		# A save taken while driving restores the player on foot at the car's
		# position. Nudge the car aside so the two bodies do not overlap, while
		# keeping it close enough to enter immediately.
		if (
			player != null
			and player.global_position.distance_to(saved_position) < 1.2
		):
			saved_position += Vector3.RIGHT.rotated(Vector3.UP, yaw) * 2.8
		var condition := clampf(
			float(data.get("condition", Vehicle.MAX_CONDITION)),
			0.0,
			Vehicle.MAX_CONDITION
		)
		if _spawn_target(target_index, saved_position, yaw, condition) == null:
			active = false
			target_index = -1
			time_left = 0.0
		else:
			_place_marker()
	if not active:
		_hide_marker()
	_refresh_prompt(true)
	_refresh_objective(true)


func target_position() -> Vector3:
	if not is_instance_valid(target_car):
		return Vector3.ZERO
	return target_car.global_position


func payout() -> int:
	return VehicleClass.payout_for(target_class, PAYOUT)


func _job_active(group_name: String) -> bool:
	for node in get_tree().get_nodes_in_group(group_name):
		if node != self and bool(node.get("active")):
			return true
	return false


func _choose_target() -> int:
	var index := _rng.randi_range(0, TARGET_SPAWNS.size() - 1)
	if TARGET_SPAWNS.size() > 1 and index == target_index:
		index = (index + 1) % TARGET_SPAWNS.size()
	return index


func _spawn_target(
	index: int,
	position_override := Vector3.ZERO,
	yaw_override := NAN,
	condition := Vehicle.MAX_CONDITION
) -> Car:
	if index < 0 or index >= TARGET_SPAWNS.size():
		return null
	_despawn_target()
	var spec: Dictionary = TARGET_SPAWNS[index]
	var car := CarScene.instantiate() as Car
	if car == null:
		return null
	car.name = "TheftTarget"
	car.vehicle_class = target_class
	car.body_color = TARGET_COLOR
	car.condition = condition
	add_child(car)
	car.global_position = (
		position_override
		if position_override != Vector3.ZERO
		else spec["position"] as Vector3
	)
	var car_yaw := float(spec["yaw"])
	if not is_nan(yaw_override):
		car_yaw = yaw_override
	car.rotation.y = car_yaw
	target_car = car
	return car


func _despawn_target() -> void:
	if not is_instance_valid(target_car):
		target_car = null
		return
	remove_child(target_car)
	target_car.queue_free()
	target_car = null


func _complete_theft() -> bool:
	if not can_hand_over():
		return false
	if player.in_vehicle:
		player.exit_vehicle()
	active = false
	time_left = 0.0
	alarm = false
	_despawn_target()
	_hide_marker()
	completed_runs += 1
	var reward := payout()
	GameState.add_money(reward)
	Sfx.play("cash", -6.0, 0.94)
	GameState.show_toast("Car handed over — $%d" % reward)
	delivered.emit(reward)
	_refresh_prompt(true)
	_refresh_objective(true)
	SaveManager.autosave("theft complete")
	return true


## Clears a live run without paying. Expiry and loss use this; death also drops
## the car so a knockout never resumes a run.
func _cancel_active(reason: String, toast: String, autosave: bool) -> void:
	active = false
	time_left = 0.0
	alarm = false
	_despawn_target()
	_hide_marker()
	GameState.show_toast(toast)
	interaction_denied.emit(reason)
	_refresh_prompt(true)
	_refresh_objective(true)
	if autosave:
		SaveManager.autosave("theft dropped")


func _trigger_alarm() -> void:
	alarm = true
	if police != null:
		police.report_crime(player.global_position, ALARM_HEAT)
	Sfx.play("error", -5.0, 1.35)
	GameState.show_toast("Car alarm — police alerted")
	alarm_triggered.emit()


func _on_player_died() -> void:
	if not active:
		return
	_cancel_active(
		"You were knocked out",
		"Theft dropped — you were knocked out",
		false
	)


func _on_player_arrested() -> void:
	if not active:
		return
	_cancel_active(
		"You were arrested",
		"Theft dropped — you were arrested",
		false
	)


func _refresh_prompt(force: bool) -> void:
	if hud == null or player == null:
		return
	var text := ""
	if active:
		if can_hand_over():
			text = "{interact} — Hand over %s ($%d)" % [TARGET_NAME, payout()]
		elif is_board_in_range() and player.in_vehicle:
			text = "Lock-up — bring the %s here" % TARGET_NAME
		elif is_board_in_range():
			text = "Lock-up — steal the marked car first"
	elif is_board_in_range() and not player.in_vehicle:
		text = "{interact} — Start theft job ($%d)" % payout()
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
		if player.in_vehicle and player.current_car == target_car:
			var distance := int(round(
				player.global_position.distance_to(global_position)
			))
			text = "Theft — $%d\nDeliver the %s — %d m\n%d s left" % [
				payout(),
				TARGET_NAME,
				distance,
				timer,
			]
		elif can_hand_over():
			text = "Theft — $%d\nHand over the %s\n%d s left" % [
				payout(),
				TARGET_NAME,
				timer,
			]
		else:
			var distance := int(round(
				player.global_position.distance_to(target_position())
			))
			text = "Theft — $%d\nSteal the %s — %d m\n%d s left" % [
				payout(),
				TARGET_NAME,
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
	if _marker == null or not is_instance_valid(target_car):
		return
	_marker.global_position = target_car.global_position
	_marker.visible = true


func _hide_marker() -> void:
	if _marker != null:
		_marker.visible = false


func _follow_marker(delta: float) -> void:
	if _marker == null or not _marker.visible or not is_instance_valid(target_car):
		return
	_marker.global_position = target_car.global_position
	_marker.rotate_y(delta * 1.2)
	var floating := _marker.get_node_or_null("Floating") as Node3D
	if floating:
		floating.position.y = 2.2 + sin(Time.get_ticks_msec() * 0.002) * 0.12


func _read_position(value: Variant) -> Vector3:
	if typeof(value) != TYPE_ARRAY:
		return Vector3.ZERO
	var values := value as Array
	if values.size() < 3:
		return Vector3.ZERO
	return Vector3(
		float(values[0]),
		maxf(0.0, float(values[1])),
		float(values[2])
	)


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
	label.text = "STEAL\n$%d" % payout()
	label.font_size = 40
	label.pixel_size = 0.005
	label.outline_size = 8
	label.modulate = TARGET_COLOR
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 3.0
	_marker.add_child(label)


func _build_lockup() -> void:
	var frame_material := _emissive_material(LOCKUP_COLOR, 0.7)
	var door_material := StandardMaterial3D.new()
	door_material.albedo_color = Color("#232B36")
	door_material.metallic = 0.35
	door_material.roughness = 0.5
	var slat_material := StandardMaterial3D.new()
	slat_material.albedo_color = Color("#39424F")
	slat_material.metallic = 0.45
	slat_material.roughness = 0.42
	var sign_material := StandardMaterial3D.new()
	sign_material.albedo_color = Color("#141A22")
	sign_material.metallic = 0.25
	sign_material.roughness = 0.6
	_add_box("PostNorth", Vector3(0.6, 3.4, 0.5), Vector3(0.0, 1.7, -3.5), frame_material)
	_add_box("PostSouth", Vector3(0.6, 3.4, 0.5), Vector3(0.0, 1.7, 3.5), frame_material)
	_add_box("Shutter", Vector3(0.34, 2.9, 6.4), Vector3(0.0, 1.5, 0.0), door_material)
	for slat in range(7):
		_add_box(
			"Slat%d" % slat,
			Vector3(0.38, 0.05, 6.2),
			Vector3(0.02, 0.42 + slat * 0.36, 0.0),
			slat_material
		)
	_add_box("Lintel", Vector3(0.7, 0.45, 7.4), Vector3(0.0, 3.5, 0.0), frame_material)
	_add_box("SignBoard", Vector3(0.2, 1.35, 7.2), Vector3(0.0, 4.42, 0.0), sign_material)
	_add_box("SignTrim", Vector3(0.26, 0.08, 7.2), Vector3(0.02, 5.12, 0.0), frame_material)
	_add_box("Step", Vector3(1.1, 0.12, 7.0), Vector3(0.45, 0.08, 0.0), frame_material)
	_add_label(
		"CHOP SHOP\nSteal a car — $%d" % PAYOUT,
		Color("#FFD27A"),
		Vector3(0.42, 4.42, 0.0),
		false
	)
	_add_light(LOCKUP_COLOR)
	# Shutter, slats, posts, and sign become one vertex-coloured mesh, keeping
	# their palette and emissive sign for one lit and one shadow draw. The
	# active target marker is hidden at build time and stays separate.
	MeshBatch.merge_vertex_colored(self, "ChopShopBatch")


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


func _add_label(
	text: String,
	color: Color,
	local_position: Vector3,
	billboard := true
) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 60
	label.pixel_size = 0.0065
	label.outline_size = 14
	label.modulate = color
	label.billboard = (
		BaseMaterial3D.BILLBOARD_ENABLED
		if billboard
		else BaseMaterial3D.BILLBOARD_DISABLED
	)
	if not billboard:
		# The shop sign faces the street instead of the camera: a billboard
		# angled away would clip through its own mounting board.
		label.rotation.y = PI * 0.5
	label.position = local_position
	add_child(label)


func _add_light(color: Color) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 0.7
	light.omni_range = 8.0
	light.position = Vector3(1.5, 3.0, 0.0)
	add_child(light)
