class_name StreetInteractor
extends Node
## Bench and streetlight interaction for the streamed city.
##
## Cells already batch benches and lamps into MultiMeshes, so this node queries
## their world-space caches instead of creating one Area3D per prop. It yields
## the prompt whenever a board, service, or mission owns it, keeping E/F
## precedence unchanged around the plaza.

const BENCH_RANGE := 2.4
const LAMP_RANGE := 2.8
const BIN_RANGE := 2.1
const HYDRANT_RANGE := 2.1
const LAMP_PROMPT_BIAS := 0.8
const SCAN_INTERVAL := 0.12

const BIN_FLAVOR := [
	"Empty. Someone even lined it.",
	"A flyer for a missing cat, dated last spring.",
	"Cold noodles and regret.",
]
const HYDRANT_FLAVOR := [
	"Paint is chipped, pressure is nominal.",
	"1970s pattern. The cap turns freely.",
	"Stencilled: NIGHTFALL WATER DEPT.",
]

var player: PlayerController = null
var hud: HUD = null

var _kind := ""
var _target: Dictionary = {}
var _scan_timer := 0.0
var _owns_prompt := false


func setup(player_ref: PlayerController, hud_ref: HUD) -> void:
	player = player_ref
	hud = hud_ref


func _process(delta: float) -> void:
	if player == null:
		return
	if player.seated:
		_kind = "seat"
		_target = {}
		_set_prompt("{interact} — Stand up")
		return
	_scan_timer -= delta
	if _scan_timer > 0.0:
		return
	_scan_timer = SCAN_INTERVAL
	_scan()


func _scan() -> void:
	_target = {}
	_kind = ""
	if player.dead or player.in_vehicle:
		_clear_prompt()
		return
	if hud != null and hud.has_prompt_override(self):
		_clear_prompt()
		return
	if _mission_owns_interaction():
		_clear_prompt()
		return

	var best_distance := 1.0e9
	var best_transform := Transform3D()
	var best_lamp_entry: Dictionary = {}
	for node in get_tree().get_nodes_in_group("city_cells"):
		var cell := node as CityCell
		if cell == null:
			continue
		for transform in cell.interactable_benches:
			var distance := player.global_position.distance_to(transform.origin)
			if distance < BENCH_RANGE and distance < best_distance:
				best_distance = distance
				best_transform = transform
				_kind = "bench"
		for transform in cell.interactable_bins:
			var distance := player.global_position.distance_to(transform.origin)
			if distance < BIN_RANGE and distance < best_distance:
				best_distance = distance
				best_transform = transform
				_kind = "bin"
		for transform in cell.interactable_hydrants:
			var distance := player.global_position.distance_to(transform.origin)
			if distance < HYDRANT_RANGE and distance < best_distance:
				best_distance = distance
				best_transform = transform
				_kind = "hydrant"
		for entry in cell.interactable_lamps:
			var light := entry.get("light") as OmniLight3D
			if light == null or not is_instance_valid(light):
				continue
			# Proximity is measured at the pole base, not the light head five
			# metres overhead, so a person on the pavement can reach it.
			var base: Vector3 = entry.get("base", entry.get("position", Vector3.ZERO))
			var distance := player.global_position.distance_to(base)
			# A streetlight shares its corner with the hydrant, and park path
			# lamps stand beside benches. A small comparison bias lets the
			# smaller fixture win when both are in reach without making lamps
			# unreachable from their own pole.
			var effective := distance + LAMP_PROMPT_BIAS
			if distance < LAMP_RANGE and effective < best_distance:
				best_distance = effective
				best_lamp_entry = entry
				_kind = "lamp"

	_target = best_lamp_entry if _kind == "lamp" else {"transform": best_transform}
	match _kind:
		"bench":
			_set_prompt("{interact} — Sit on bench")
		"lamp":
			if bool(best_lamp_entry.get("broken", false)):
				_set_prompt("{interact} — Inspect broken streetlight")
			else:
				_set_prompt("{interact} — Toggle streetlight")
		"bin":
			_set_prompt("{interact} — Search bin")
		"hydrant":
			_set_prompt("{interact} — Inspect hydrant")
		_:
			_clear_prompt()


## The mission runner handles `interact` directly and does not publish a HUD
## prompt, so a bench beside a pickup would otherwise steal the button. Yield
## whenever an active step is inside its own trigger radius.
func _mission_owns_interaction() -> bool:
	if player == null:
		return false
	var mission_node := get_tree().get_first_node_in_group("mission")
	if mission_node == null or not mission_node.has_method("current_step"):
		return false
	var step: Dictionary = mission_node.current_step()
	if step.is_empty():
		return false
	var target: Vector3 = step.get("position", Vector3.ZERO)
	var radius := float(step.get("radius", 3.0)) + 0.5
	return player.global_position.distance_to(target) <= radius


func _set_prompt(text: String) -> void:
	if hud == null:
		return
	hud.set_prompt_override(text, self)
	_owns_prompt = true


func _clear_prompt() -> void:
	if hud != null and _owns_prompt:
		hud.set_prompt_override("", self)
	_owns_prompt = false


func _unhandled_input(event: InputEvent) -> void:
	if get_viewport().is_input_handled():
		return
	if player == null or player.dead or not event.is_action_pressed("interact"):
		return
	if hud != null and hud.has_prompt_override(self):
		return
	if _mission_owns_interaction():
		return
	if player.seated:
		player.stand_up()
		Sfx.play("ui_click", -10.0)
		get_viewport().set_input_as_handled()
		return
	if _kind == "bench":
		var transform: Transform3D = _target.get("transform", Transform3D())
		_sit_on(transform)
		get_viewport().set_input_as_handled()
	elif _kind == "lamp":
		_toggle_lamp(_target)
		get_viewport().set_input_as_handled()
	elif _kind == "bin" or _kind == "hydrant":
		_inspect(_kind, _target.get("transform", Transform3D()))
		get_viewport().set_input_as_handled()


func _sit_on(transform: Transform3D) -> void:
	var seat := transform.origin + transform.basis.z * -0.06
	seat.y = transform.origin.y
	var facing := atan2(-transform.basis.z.x, -transform.basis.z.z)
	var stand := seat + transform.basis.z * 0.78
	stand.y = transform.origin.y
	if player.sit_at(seat, facing, stand):
		Sfx.play("ui_confirm", -11.0)
		GameState.show_toast("Resting — stamina recovering")
		_kind = "seat"
		_target = {}
		_set_prompt("{interact} — Stand up")


## Searching a bin or reading a hydrant is deliberately low-stakes: a short
## line of environmental flavour, no inventory or money mutation. The pick is
## derived from the prop's position so it stays stable between visits.
func _inspect(kind: String, transform: Transform3D) -> void:
	var lines: Array = BIN_FLAVOR if kind == "bin" else HYDRANT_FLAVOR
	var seed_value := int(absf(transform.origin.x * 7.0 + transform.origin.z * 13.0))
	var line := str(lines[seed_value % lines.size()])
	Sfx.play("ui_click", -12.0)
	GameState.show_toast(line)


func _toggle_lamp(entry: Dictionary) -> void:
	var light := entry.get("light") as OmniLight3D
	if light == null or not is_instance_valid(light):
		return
	if bool(entry.get("broken", false)):
		Sfx.play("ui_click", -12.0)
		GameState.show_toast("The bulb is dead.")
		return
	var disable := not bool(light.get_meta("user_disabled", false))
	light.set_meta("user_disabled", disable)
	light.light_energy = 0.0 if disable else float(entry.get("base_energy", 3.3))
	light.visible = not disable
	var material := entry.get("material") as StandardMaterial3D
	if material != null:
		material.emission_energy_multiplier = (
			0.0 if disable else float(entry.get("base_emission", 1.35))
		)
	Sfx.play("ui_click", -10.0)
	GameState.show_toast("Streetlight %s" % ("off" if disable else "on"))


## Test and screenshot hook: scan immediately and act on the nearest prop.
func interact_with_nearest() -> bool:
	_scan()
	if player == null or player.dead:
		return false
	if player.seated:
		player.stand_up()
		return true
	if _kind == "bench":
		_sit_on(_target.get("transform", Transform3D()))
		return true
	if _kind == "lamp":
		_toggle_lamp(_target)
		return true
	if _kind == "bin" or _kind == "hydrant":
		_inspect(_kind, _target.get("transform", Transform3D()))
		return true
	return false


func current_kind() -> String:
	return _kind
