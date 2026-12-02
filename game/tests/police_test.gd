extends Node3D
## Police heat and patrol acceptance probe for E3-5.
##
## Builds the real city and sidewalk graph, checks the per-district heat math,
## spawns and drives the six foot patrols, then boots the main scene to verify
## crime wiring, the safehouse clear, and the HUD readout. Run:
##   Godot --headless --path game res://tests/police_test.tscn
## Exits non-zero on failure so CI can gate on it.

var failures := 0
var city: CityGenerator = null
var director: PoliceDirector = null
var actor: Node3D = null

var heat_events := 0
var cleared_events := 0
var dispatched_events := 0
var district_events := 0
var investigation_events := 0
var finished_events := 0
var resumed_events := 0


func _ready() -> void:
	SaveManager.use_test_storage()
	SaveManager.autosave_enabled = false
	_check_tier_math()
	_build_world()
	await _wait_physics(3)
	_check_world_mapping()
	_check_officers()
	await _check_heat_reporting()
	await _check_decay()
	await _check_dispatch()
	await _check_officer_states()
	_check_clear()
	await _check_hud()
	await _check_main_wiring()
	_finish()


func _build_world() -> void:
	city = CityGenerator.new()
	city.name = "TestCity"
	add_child(city)
	city.generate()

	actor = Node3D.new()
	actor.name = "TestPlayer"
	add_child(actor)
	actor.global_position = PlayerController.SPAWN_POSITION

	director = PoliceDirector.new()
	director.name = "Police"
	add_child(director)
	director.setup(city, actor)
	director.heat_changed.connect(_on_heat_changed)
	director.heat_cleared.connect(_on_heat_cleared)
	director.district_changed.connect(_on_district_changed)
	director.officer_dispatched.connect(_on_officer_dispatched)
	for officer in director.officers:
		officer.investigation_started.connect(_on_investigation_started)
		officer.investigation_finished.connect(_on_investigation_finished)
		officer.patrol_resumed.connect(_on_patrol_resumed)


func _check_tier_math() -> void:
	_check(PoliceDirector.tier_for_value(0.0) == 0, "zero heat is calm")
	_check(PoliceDirector.tier_for_value(11.99) == 0, "heat below the alert line stays calm")
	_check(PoliceDirector.tier_for_value(12.0) == 1, "heat at the alert line dispatches patrol")
	_check(PoliceDirector.tier_for_value(44.99) == 1, "heat below wanted stays at patrol alert")
	_check(PoliceDirector.tier_for_value(45.0) == 2, "heat at wanted raises the response tier")
	_check(PoliceDirector.tier_for_value(74.99) == 2, "heat below lockdown stays wanted")
	_check(PoliceDirector.tier_for_value(75.0) == 3, "heat at lockdown raises the top tier")
	_check(PoliceDirector.tier_for_value(100.0) == 3, "maximum heat stays at lockdown")
	_check(PoliceDirector.district_name(0) == "DOWNTOWN", "downtown district name resolves")
	_check(PoliceDirector.district_name(3) == "INDUSTRIAL", "industrial district name resolves")
	_check(PoliceDirector.district_name(9) == "UNKNOWN", "invalid district name is rejected")
	_check(PoliceDirector.state_name(0) == "CALM", "calm state name resolves")
	_check(PoliceDirector.state_name(1) == "PATROL ALERT", "alert state name resolves")
	_check(PoliceDirector.state_name(3) == "LOCKDOWN", "lockdown state name resolves")


func _check_world_mapping() -> void:
	_check(city.block_at_world(Vector3.ZERO) == Vector2i(15, 15), "world origin maps to the centre block")
	_check(
		city.block_at_world(Vector3(CityGenerator.PITCH * 2.0, 0.0, -CityGenerator.PITCH * 3.0))
		== Vector2i(17, 12),
		"block mapping follows the city pitch"
	)
	_check(
		city.block_at_world(Vector3(99999.0, 0.0, -99999.0)) == Vector2i(30, 0),
		"block mapping clamps outside the grid"
	)
	var centre_district := city.district_at(15, 15)
	_check(
		city.district_at_world(PlayerController.SPAWN_POSITION) == centre_district,
		"spawn resolves to the same district as its block"
	)
	_check(director.current_district == centre_district, "director starts in the spawn district")


func _check_officers() -> void:
	_check(director.officers.size() == 6, "director spawns six patrol officers")
	_check(get_tree().get_nodes_in_group("police").size() == 6, "officers join the police group")
	var unique_homes := {}
	var all_on_graph := true
	var all_patrolling := true
	var labels_hidden := true
	for officer in director.officers:
		_check(officer.graph == city.sidewalk_graph, "%s shares the sidewalk graph" % officer.name)
		if officer.home_district < 0 or officer.home_district > 3:
			all_on_graph = false
		if officer.patrol_nodes.is_empty():
			all_on_graph = false
		if officer.state != PoliceOfficer.State.PATROL:
			all_patrolling = false
		if officer._status_label != null and officer._status_label.visible:
			labels_hidden = false
		unique_homes[officer.home_node] = true
	_check(all_on_graph, "every officer has a district and patrol nodes")
	_check(unique_homes.size() >= 4, "officers cover several home corners")
	_check(all_patrolling, "officers begin on patrol")
	_check(labels_hidden, "search labels stay hidden during patrol")
	_check(
		director.officers[0].global_position.distance_to(
			city.sidewalk_graph.point(director.officers[0].home_node)
		) < 1.0,
		"officers start on their home sidewalk node"
	)


func _check_heat_reporting() -> void:
	var district := director.current_district
	var start_heat := director.get_heat(district)
	director.report_gunshot(actor.global_position)
	_check(
		director.get_heat(district) == start_heat + PoliceDirector.GUNSHOT_HEAT,
		"a gunshot adds gunshot heat to the current district"
	)
	_check(director.crimes_reported >= 1, "the director counts reported crimes")
	_check(director.tier_for(district) == 1, "one gunshot enters patrol alert")
	_check(heat_events >= 1, "heat changes are broadcast")
	_check(dispatched_events >= 1, "the first crime dispatches an officer")

	director.report_assault(actor.global_position, false)
	_check(
		director.get_heat(district) == start_heat + PoliceDirector.GUNSHOT_HEAT
		+ PoliceDirector.ASSAULT_HEAT,
		"a non-lethal assault adds assault heat"
	)
	director.report_assault(actor.global_position, true)
	_check(director.tier_for(district) == 2, "a lethal assault pushes the district to wanted")

	var capped_before := director.get_heat(district)
	director.report_crime(actor.global_position, 500.0)
	_check(director.get_heat(district) == PoliceDirector.MAX_HEAT, "district heat is capped")
	_check(director.get_heat(district) >= capped_before, "a large crime never lowers heat")
	director.report_crime(actor.global_position, 0.0)
	_check(director.get_heat(district) == PoliceDirector.MAX_HEAT, "zero heat reports are ignored")

	var industrial := city.block_center(30, 15)
	_check(city.district_at_world(industrial) == CityGenerator.District.INDUSTRIAL, "far block is industrial")
	director.clear_heat()
	director.report_gunshot(industrial)
	_check(director.get_heat(district) == 0.0, "a crime elsewhere leaves downtown calm")
	_check(
		director.get_heat(CityGenerator.District.INDUSTRIAL) == PoliceDirector.GUNSHOT_HEAT,
		"heat lands in the district where the crime happened"
	)
	director.clear_heat()
	await _wait_physics(1)


func _check_decay() -> void:
	director.set_process(false)
	director.clear_heat()
	director.report_gunshot(actor.global_position)
	var district := director.current_district
	var heat_after_crime := director.get_heat(district)
	director._process(3.0)
	_check(director.get_heat(district) == heat_after_crime, "heat holds during the quiet delay")
	director._process(3.1)
	_check(director.get_heat(district) == heat_after_crime, "heat holds as the delay expires")
	director._process(2.0)
	_check(
		director.get_heat(district) < heat_after_crime,
		"heat decays after the quiet delay"
	)
	var decayed := director.get_heat(district)
	director._process(60.0)
	_check(director.get_heat(district) == 0.0, "heat decays back to calm")
	_check(decayed > 0.0, "decay was observable before the final tick")
	director.set_process(true)
	director.clear_heat()
	await _wait_physics(1)


func _check_dispatch() -> void:
	director.clear_heat()
	director.dispatched_count = 0
	dispatched_events = 0
	var scene := city.block_center(17, 17)
	director.report_gunshot(scene)
	_check(director.dispatched_count == 1, "a patrol alert dispatches one responder")
	_check(director.active_investigations() >= 1, "at least one officer is investigating")
	var assigned := 0
	for officer in director.officers:
		if officer.is_investigating():
			assigned += 1
	_check(assigned == director.active_investigations(), "the investigation count matches officer states")
	_check(dispatched_events == assigned, "each dispatched officer is announced once")

	director.clear_heat()
	director.report_crime(scene, PoliceDirector.WANTED_THRESHOLD)
	_check(director.tier_for(director.current_district) == 2, "a wanted-tier crime raises the tier")
	_check(director.dispatched_count == 3, "wanted dispatches a second responder")
	director.clear_heat()
	await _wait_physics(1)


func _check_officer_states() -> void:
	var officer := director.officers[0]
	director.clear_heat()
	await _wait_physics(1)
	var start := officer.global_position
	var scene := city.block_center(17, 17)
	officer.investigate(scene)
	_check(officer.investigations >= 1, "an officer records its investigation")
	_check(
		officer.state == PoliceOfficer.State.INVESTIGATE
		or officer.state == PoliceOfficer.State.SEARCH,
		"an officer enters the investigate state"
	)
	await _wait_physics(15)
	_check(officer.global_position.distance_to(start) > 0.05, "an investigating officer walks toward the scene")
	_check(officer.is_investigating(), "a walking officer still counts as investigating")

	officer._begin_search()
	_check(officer.state == PoliceOfficer.State.SEARCH, "arrival starts a search")
	_check(officer.velocity.length() < 0.01, "a searching officer stands still")
	_check(
		officer._status_label != null and officer._status_label.visible,
		"a searching officer shows a search label"
	)
	var started_before := investigation_events
	officer._begin_search()
	_check(investigation_events == started_before + 1, "search starts are announced")

	officer._tick_search(PoliceOfficer.SEARCH_SECONDS * 0.5)
	_check(officer.state == PoliceOfficer.State.SEARCH, "the search runs for its full timer")
	officer._tick_search(PoliceOfficer.SEARCH_SECONDS)
	_check(finished_events >= 1, "the search ends with a signal")
	_check(not officer.is_investigating(), "a finished search is no longer an investigation")
	_check(
		officer.state == PoliceOfficer.State.PATROL or officer.state == PoliceOfficer.State.RETURN,
		"a finished search heads home"
	)
	_check(
		officer._status_label == null or not officer._status_label.visible,
		"the search label hides on the way home"
	)

	officer.global_position = city.sidewalk_graph.point(officer.home_node)
	officer.current_node = officer.home_node
	officer.recall()
	_check(officer.state == PoliceOfficer.State.PATROL, "recalling from home returns to patrol")
	_check(resumed_events >= 1, "returning home is announced")

	officer._patrol_pause = 0.0
	officer._choose_patrol_path()
	_check(officer.path.size() >= 2, "patrol picks a multi-node route")
	var patrol_start := officer.global_position
	await _wait_physics(20)
	_check(officer.global_position.distance_to(patrol_start) > 0.05, "a patrol officer walks its route")

	officer.global_position = city.sidewalk_graph.point(officer.home_node)
	officer.current_node = officer.home_node
	var same_node := officer.home_node
	officer.investigate(city.sidewalk_graph.point(same_node))
	_check(
		officer.state == PoliceOfficer.State.SEARCH,
		"a crime on the current node starts an immediate search"
	)

	director.clear_heat()
	await _wait_physics(1)


func _check_clear() -> void:
	director.report_gunshot(actor.global_position)
	director.report_gunshot(city.block_center(16, 16))
	_check(director.total_heat() > 0.0, "heat accumulates across districts before a clear")
	var before := cleared_events
	director.clear_heat()
	_check(cleared_events == before + 1, "clearing heat is announced once")
	_check(director.total_heat() == 0.0, "clearing heat resets every district")
	_check(director.active_investigations() == 0, "clearing heat recalls every investigator")
	var cleared_states := true
	for officer in director.officers:
		if officer.is_investigating():
			cleared_states = false
	_check(cleared_states, "recalled officers leave the investigation states")


func _check_hud() -> void:
	var hud := HUD.new()
	hud.name = "TestHUD"
	add_child(hud)
	_check(hud.police_panel != null, "HUD builds a police panel")
	_check(hud.police_label != null and hud.police_bar != null, "HUD builds police state widgets")
	hud.set_police_district(CityGenerator.District.COMMERCIAL)
	hud.set_police_heat(CityGenerator.District.COMMERCIAL, 50.0, 2)
	_check(
		hud.police_label.text == "COMMERCIAL · WANTED",
		"HUD names the current district and state"
	)
	_check(hud.police_bar.value == 50.0, "HUD heat bar follows the district heat")
	_check(hud.police_detail_label.text == "50 / 100 HEAT", "HUD shows the numeric heat")
	hud.set_police_heat(CityGenerator.District.DOWNTOWN, 99.0, 3)
	_check(hud.police_bar.value == 50.0, "HUD ignores heat from other districts")
	hud.set_police_district(CityGenerator.District.DOWNTOWN)
	_check(
		hud.police_label.text == "DOWNTOWN · WANTED",
		"HUD keeps its heat tier until the new district reports"
	)
	hud.set_police_heat(CityGenerator.District.DOWNTOWN, 0.0, 0)
	_check(hud.police_bar.value == 0.0, "HUD can return to calm")
	hud.queue_free()
	await _wait_physics(1)


func _check_main_wiring() -> void:
	city.queue_free()
	director.queue_free()
	actor.queue_free()
	await _wait_physics(4)

	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	add_child(main)
	await _wait_physics(10)

	var main_police := main.get_node_or_null("Police") as PoliceDirector
	var main_player := main.get_node_or_null("Player") as PlayerController
	var main_hud := main.get_node_or_null("HUD") as HUD
	var safehouse := main.get_node_or_null("Safehouse") as Safehouse
	_check(main_police != null, "main scene creates the police director")
	_check(main_player != null and main_hud != null, "main scene keeps its player and HUD")
	if main_police == null or main_player == null or main_hud == null:
		main.queue_free()
		await _wait_physics(3)
		return
	_check(main_police.officers.size() == 6, "main scene spawns six officers")
	_check(main_police.current_district == CityGenerator.District.DOWNTOWN, "main starts in downtown")
	_check(main_police.total_heat() == 0.0, "main starts with no heat")
	_check(main_hud.police_label.text == "DOWNTOWN · CALM", "main HUD starts calm")

	var before := main_police.crimes_reported
	main_player.firearm.shot_fired.emit(false, false)
	await _wait_physics(2)
	_check(main_police.crimes_reported == before + 1, "main wires gunshots into the director")
	_check(
		main_police.get_heat(CityGenerator.District.DOWNTOWN) == PoliceDirector.GUNSHOT_HEAT,
		"main reports the gunshot in downtown"
	)
	_check(main_hud.police_label.text.contains("PATROL ALERT"), "main HUD shows the alert tier")
	_check(main_police.active_investigations() >= 1, "main dispatches a patrol after a shot")

	var pedestrian: Node3D = null
	for node in get_tree().get_nodes_in_group("pedestrians"):
		pedestrian = node as Node3D
		break
	if pedestrian != null:
		main_police.clear_heat()
		var assault_before := main_police.crimes_reported
		main_player.melee.hit_landed.emit(pedestrian, 12.0, pedestrian.global_position)
		_check(
			main_police.crimes_reported == assault_before + 1,
			"main wires pedestrian assaults into the director"
		)
		_check(
			main_police.get_heat(CityGenerator.District.DOWNTOWN) == PoliceDirector.ASSAULT_HEAT,
			"a non-lethal assault adds the assault heat"
		)

	main_police.report_gunshot(main_player.global_position)
	var heat_before_safehouse := main_police.total_heat()
	if safehouse != null:
		safehouse.player_entered.emit()
		_check(heat_before_safehouse > 0.0, "there is heat to clear at the safehouse")
		_check(main_police.total_heat() == 0.0, "entering the safehouse clears heat")
		_check(main_hud.police_label.text.contains("CALM"), "the HUD clears with the safehouse")
	else:
		_check(false, "main scene includes the safehouse")

	main.queue_free()
	await _wait_physics(6)


func _on_heat_changed(_district: int, _value: float, _tier: int) -> void:
	heat_events += 1


func _on_heat_cleared() -> void:
	cleared_events += 1


func _on_officer_dispatched(_district: int, _officer: PoliceOfficer) -> void:
	dispatched_events += 1


func _on_district_changed(_district: int) -> void:
	district_events += 1


func _on_investigation_started() -> void:
	investigation_events += 1


func _on_investigation_finished() -> void:
	finished_events += 1


func _on_patrol_resumed() -> void:
	resumed_events += 1


func _wait_physics(count: int) -> void:
	for index in count:
		await get_tree().physics_frame


func _check(condition: bool, label: String) -> void:
	if condition:
		print("[PASS] %s" % label)
	else:
		_fail(label)


func _fail(label: String) -> void:
	failures += 1
	push_error("[FAIL] %s" % label)


func _finish() -> void:
	if failures == 0:
		print("[POLICE] All checks passed.")
		get_tree().quit(0)
	else:
		push_error("[POLICE] %d check(s) failed." % failures)
		get_tree().quit(1)
