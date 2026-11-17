class_name MissionManager
extends Node
## "First Job": pick up the package, deliver it, get paid.
## A deliberately small state machine; production replaces this with data-driven missions.

const INTERACT_RANGE := 3.0
const REWARD := 500
const PICKUP_POSITION := Vector3(18.0, 0.13, 18.0)
const DELIVERY_POSITION := Vector3(72.0, 0.13, 18.0)

var state := "pickup"
var player: CharacterBody3D = null
var hud: HUD = null
var pickup_marker: Node3D = null
var delivery_marker: Node3D = null


func _ready() -> void:
	add_to_group("mission")


func setup(player_ref: CharacterBody3D, hud_ref: HUD) -> void:
	player = player_ref
	hud = hud_ref
	pickup_marker = _create_marker(PICKUP_POSITION, Color("#FFC857"))
	delivery_marker = _create_marker(DELIVERY_POSITION, Color("#45E0D0"))
	_refresh_markers()
	_refresh_objective()


func _process(delta: float) -> void:
	if player == null or hud == null:
		return

	_animate_marker(pickup_marker, delta)
	_animate_marker(delivery_marker, delta)
	_refresh_objective()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("interact") or player == null:
		return

	match state:
		"pickup":
			if _is_near(PICKUP_POSITION):
				state = "deliver"
				_refresh_markers()
				Sfx.play("ui_confirm", -6.0)
				GameState.show_toast("Package secured")
				_refresh_objective()
		"deliver":
			if _is_near(DELIVERY_POSITION):
				_complete()


func _complete() -> void:
	if state == "done":
		return
	state = "done"
	_refresh_markers()
	GameState.add_money(REWARD)
	Sfx.play("cash", -4.0)
	GameState.show_toast("+$500 — job complete")
	if hud:
		hud.set_prompt("")
		hud.set_objective("Mission complete\nExplore Nightfall City.")


func _is_near(target: Vector3) -> bool:
	return player.global_position.distance_to(target) <= INTERACT_RANGE


func _refresh_objective() -> void:
	if hud == null or player == null:
		return

	match state:
		"pickup":
			var distance := int(round(player.global_position.distance_to(PICKUP_POSITION)))
			hud.set_objective("First Job\nPick up the package — %d m" % distance)
			hud.set_prompt("E — Pick up package" if distance <= INTERACT_RANGE else "")
		"deliver":
			var distance := int(round(player.global_position.distance_to(DELIVERY_POSITION)))
			hud.set_objective("First Job\nDeliver the package — %d m" % distance)
			hud.set_prompt("E — Deliver package" if distance <= INTERACT_RANGE else "")
		"done":
			hud.set_objective("Mission complete\nExplore Nightfall City.")


func _refresh_markers() -> void:
	if pickup_marker:
		pickup_marker.visible = state == "pickup"
	if delivery_marker:
		delivery_marker.visible = state == "deliver"


func _animate_marker(marker: Node3D, delta: float) -> void:
	if marker == null or not marker.visible:
		return
	marker.rotate_y(delta * 1.4)
	var floating := marker.get_node_or_null("Floating") as Node3D
	if floating:
		floating.position.y = 1.2 + sin(Time.get_ticks_msec() * 0.002) * 0.12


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
	return {"state": state}


func load_save_data(data: Dictionary) -> void:
	var loaded := str(data.get("state", "pickup"))
	if loaded != "pickup" and loaded != "deliver" and loaded != "done":
		loaded = "pickup"
	state = loaded
	_refresh_markers()
	_refresh_objective()
