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
const SERVICE_RANGE := 2.3
const VEHICLE_RANGE := 4.5
const LAMP_PROMPT_BIAS := 0.8
const SCAN_INTERVAL := 0.12
const COFFEE_HEALTH := 5.0
const SNACK_HEALTH := 3.0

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
const MAIL_FLAVOR := [
	"Bills, a takeaway menu, and a key you do not recognise.",
	"A postcard from the bay. No stamp.",
	"Junk mail for the previous tenant.",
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
	if player.in_vehicle:
		# A theft hand-over or a drive step still owns the prompt while the
		# player is seated; only fall back to the vehicle action when free.
		if (hud != null and hud.has_prompt_override(self)) or _mission_owns_interaction():
			_clear_prompt()
			return
		_kind = "vehicle"
		_set_prompt("{enter_vehicle} — Exit vehicle")
		return
	if player.dead:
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
	var best_service: Dictionary = {}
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
		for entry in cell.interactable_services:
			var service_position: Vector3 = entry.get("position", Vector3.ZERO)
			var distance := player.global_position.distance_to(service_position)
			if distance < SERVICE_RANGE and distance < best_distance:
				best_distance = distance
				best_service = entry
				_kind = "service"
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

	if _kind.is_empty() and _nearest_vehicle() != null:
		_kind = "vehicle"
	_target = (
		best_lamp_entry
		if _kind == "lamp"
		else best_service if _kind == "service" else {"transform": best_transform}
	)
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
		"vehicle":
			_set_prompt("{enter_vehicle} — Enter vehicle")
		"service":
			var service_kind := String(best_service.get("kind", ""))
			if service_kind == "work":
				_set_prompt("{interact} — Ask about work")
			elif service_kind == "mail":
				_set_prompt("{interact} — Check mail")
			else:
				_set_prompt(
					"{interact} — Buy %s ($%d)"
					% [
						String(best_service.get("label", "item")),
						int(best_service.get("price", 0)),
					]
				)
		_:
			_clear_prompt()


## Vehicles keep their own `enter_vehicle` action rather than overloading
## interact, but the prompt still lives here so every contextual action uses
## the same bottom-centre language. Props and services win when both are close.
func _nearest_vehicle() -> Vehicle:
	var nearest: Vehicle = null
	var best := VEHICLE_RANGE
	for group in ["cars", "traffic", "police_cruisers"]:
		for node in get_tree().get_nodes_in_group(group):
			var car := node as Vehicle
			if car == null or not is_instance_valid(car):
				continue
			if not car.can_be_entered():
				continue
			var distance := player.global_position.distance_to(car.global_position)
			if distance < best:
				best = distance
				nearest = car
	return nearest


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
	hud.set_prompt_override(text, self, PromptManager.PRIORITY_CONTEXT)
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
	elif _kind == "service":
		_use_service(_target)
		get_viewport().set_input_as_handled()


func _sit_on(transform: Transform3D) -> void:
	var seat := transform.origin + transform.basis.z * -0.06
	seat.y = transform.origin.y
	var facing := atan2(-transform.basis.z.x, -transform.basis.z.z)
	var stand := seat + transform.basis.z * 0.78
	stand.y = transform.origin.y
	if player.sit_at(seat, facing, stand):
		Sfx.play("ui_confirm", -11.0)
		GameState.show_toast("Resting — catching your breath")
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


## Interior counters share one interaction path. Coffee and snacks restore a
## little health; the front desk opens the contract log; a residential mailbox
## returns a deterministic line of flavour.
func _use_service(entry: Dictionary) -> void:
	var service_kind := String(entry.get("kind", ""))
	if service_kind == "work":
		var job_log := get_tree().get_first_node_in_group("job_log") as JobLog
		if job_log != null:
			job_log.open()
		else:
			GameState.show_toast("The front desk has no work posted.")
		return
	if service_kind == "mail":
		var mail_position: Vector3 = entry.get("position", Vector3.ZERO)
		var mail_seed := int(absf(mail_position.x * 7.0 + mail_position.z * 13.0))
		Sfx.play("ui_click", -12.0)
		GameState.show_toast(str(MAIL_FLAVOR[mail_seed % MAIL_FLAVOR.size()]))
		return
	if player == null or player.melee == null:
		return
	var price := int(entry.get("price", 0))
	var label := String(entry.get("label", "snack"))
	var health_gain := COFFEE_HEALTH if service_kind == "coffee" else SNACK_HEALTH
	if player.health >= PlayerController.MAX_HEALTH - 0.5:
		_deny_service("Already at full health")
		return
	if GameState.money < price:
		_deny_service("Need $%d for %s" % [price, label])
		return
	GameState.set_money(GameState.money - price)
	player.health = minf(PlayerController.MAX_HEALTH, player.health + health_gain)
	if player.hud != null:
		player.hud.set_health(player.health)
	Sfx.play("cash", -6.0, 0.96)
	GameState.show_toast(
		"%s — +%d health ($%d)"
		% [label.capitalize(), int(health_gain), price]
	)


func _deny_service(reason: String) -> void:
	Sfx.play("error", -9.0)
	GameState.show_toast(reason)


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
	var glow := 0.0 if disable else float(entry.get("base_emission", 1.35))
	if material != null:
		material.emission_energy_multiplier = glow
	var batch := entry.get("fixture_batch") as MultiMesh
	if batch != null:
		var index := int(entry.get("fixture_index", -1))
		if index >= 0 and index < batch.instance_count:
			var state := batch.get_instance_custom_data(index)
			state.r = glow
			batch.set_instance_custom_data(index, state)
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
	if _kind == "service":
		_use_service(_target)
		return true
	return false


func current_kind() -> String:
	return _kind
