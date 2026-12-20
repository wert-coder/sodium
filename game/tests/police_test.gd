extends Node3D
## Police heat, patrol, pursuit, PIT, arrests, and persistence acceptance probe
## for E3-5/E3-6/E6-6.
##
## Builds the real city and sidewalk graph, checks the per-district heat math,
## spawns and drives the six foot patrols, dispatches pursuit cruisers and a
## lockdown roadblock, exercises PITs, compliance arrests and save/load, then
## boots the main scene to verify crime wiring, the arrest penalty, the
## safehouse clear, and the HUD readout. Run:
##   Godot --headless --path game res://tests/police_test.tscn
## Exits non-zero on failure so CI can gate on it.

var failures := 0
var check_count := 0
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
var engaged_events := 0
var downed_events := 0
var cruiser_events := 0
var roadblock_events := 0
var pit_events := 0
var arrest_events := 0
var last_arrest_district := -1
var last_arrest_fine := -1


func _ready() -> void:
	SaveManager.use_test_storage()
	SaveManager.autosave_enabled = false
	_build_world()
	await _wait_physics(3)
	_check_tier_math()
	_check_world_mapping()
	_check_officers()
	await _check_heat_reporting()
	await _check_decay()
	await _check_dispatch()
	await _check_response_gating()
	await _check_cruisers()
	await _check_cruiser_damage()
	await _check_pit()
	await _check_arrest()
	await _check_persistence()
	await _check_officer_states()
	await _check_grab_guards()
	await _check_combat()
	await _check_pursuit()
	await _check_accuracy()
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
	director.officer_engaged.connect(_on_officer_engaged)
	director.officer_down.connect(_on_officer_down)
	director.cruiser_dispatched.connect(_on_cruiser_dispatched)
	director.roadblock_deployed.connect(_on_roadblock_deployed)
	director.pit_attempted.connect(_on_pit_attempted)
	director.player_arrested.connect(_on_player_arrested)
	for officer in director.officers:
		officer.investigation_started.connect(_on_investigation_started)
		officer.investigation_finished.connect(_on_investigation_finished)
		officer.patrol_resumed.connect(_on_patrol_resumed)


func _check_tier_math() -> void:
	_check(PoliceDirector.tier_for_value(0.0) == 0, "zero heat is calm")
	_check(PoliceDirector.tier_for_value(19.99) == 0, "heat below the alert line stays calm")
	_check(PoliceDirector.tier_for_value(20.0) == 1, "heat at the alert line starts an investigation")
	_check(PoliceDirector.tier_for_value(49.99) == 1, "heat below wanted stays at alert")
	_check(PoliceDirector.tier_for_value(50.0) == 2, "heat at wanted raises the response tier")
	_check(PoliceDirector.tier_for_value(79.99) == 2, "heat below lockdown stays wanted")
	_check(PoliceDirector.tier_for_value(80.0) == 3, "heat at lockdown raises the top tier")
	_check(PoliceDirector.tier_for_value(100.0) == 3, "maximum heat stays at lockdown")
	_check(PoliceDirector.district_name(0) == "DOWNTOWN", "downtown district name resolves")
	_check(PoliceDirector.district_name(2) == "ASH ROW", "Ash Row district name resolves")
	_check(PoliceDirector.district_name(3) == "KILNWORKS", "Kilnworks district name resolves")
	_check(PoliceDirector.district_name(4) == "MERIDIAN", "Meridian district name resolves")
	_check(PoliceDirector.district_name(9) == "UNKNOWN", "invalid district name is rejected")
	_check(
		PoliceDirector.DISTRICT_NAMES.size() == 5
		and PoliceDirector.RESPONDER_COUNTS.size() == 5
		and PoliceDirector.CRUISER_COUNTS.size() == 5,
		"every district table carries a Meridian entry"
	)
	_check(director.heat.size() == 5, "the director tracks heat in all five districts")
	_check(PoliceDirector.state_name(0) == "CALM", "calm state name resolves")
	_check(PoliceDirector.state_name(1) == "INVESTIGATING", "alert state name resolves")
	_check(PoliceDirector.state_name(3) == "LOCKDOWN", "lockdown state name resolves")


func _check_world_mapping() -> void:
	_check(city.block_at_world(Vector3.ZERO) == Vector2i(15, 15), "world origin maps to the centre block")
	_check(
		city.block_at_world(city.block_center(20, 20)) == Vector2i(20, 20)
		and city.block_rect(20, 20).size != Vector2(40.0, 40.0),
		"block mapping follows the surveyed block centres and footprints"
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
	var rigged := true
	for officer in director.officers:
		_check(officer.graph == city.sidewalk_graph, "%s shares the sidewalk graph" % officer.name)
		if (
			officer.home_district < 0
			or officer.home_district > CityGenerator.District.MERIDIAN
		):
			all_on_graph = false
		if officer.patrol_nodes.is_empty():
			all_on_graph = false
		if officer.state != PoliceOfficer.State.PATROL:
			all_patrolling = false
		if officer._status_label != null and officer._status_label.visible:
			labels_hidden = false
		if (officer.get_node_or_null("Visual/LegPivotL/KneeL") == null
			or officer.get_node_or_null("Visual/LegPivotR/KneeR") == null
			or officer.get_node_or_null("Visual/HeadPivot") == null
			or officer.get_node_or_null("Visual/ArmPivotR/Pistol") == null):
			rigged = false
		unique_homes[officer.home_node] = true
	_check(all_on_graph, "every officer has a district and patrol nodes")
	_check(unique_homes.size() >= 4, "officers cover several home corners")
	_check(all_patrolling, "officers begin on patrol")
	_check(labels_hidden, "search labels stay hidden during patrol")
	_check(rigged, "every officer has an articulated rig and a sidearm")

	# R4-3: all three liveries, full duty kit, and rank trim that reads at
	# patrol distance. The director fixes the mix so one scene shows each one.
	var liveries := {}
	var dressed := true
	var traffic_bands := 0
	var sergeant_trim := false
	var patrol_color := Color.BLACK
	var sergeant_color := Color.BLACK
	for officer in director.officers:
		liveries[officer.livery_name()] = true
		for part in [
			"Visual/VestFront",
			"Visual/VestBack",
			"Visual/Badge",
			"Visual/Nameplate",
			"Visual/Radio",
			"Visual/RadioAntenna",
			"Visual/Bodycam",
			"Visual/Holster",
			"Visual/BatonHolster",
			"Visual/HeadPivot/CapBadge",
			"Visual/HeadPivot/CapCrown",
			"Visual/BackLabel",
			"Visual/FrontLabel",
		]:
			if officer.get_node_or_null(part) == null:
				dressed = false
		if officer.livery_name() == "patrol":
			patrol_color = officer._uniform.albedo_color
		elif officer.livery_name() == "sergeant":
			sergeant_color = officer._uniform.albedo_color
		elif officer.livery_name() == "traffic":
			if (officer.get_node_or_null("Visual/ReflectiveStripeA") != null
				and officer.get_node_or_null("Visual/ReflectiveStripeB") != null
				and officer.get_node_or_null(
					"Visual/LegPivotL/KneeL/ReflectiveStripeCalf"
				) != null):
				traffic_bands += 1
		if officer.livery_name() == "sergeant":
			var epaulette := officer.get_node_or_null(
				"Visual/EpauletteL"
			) as MeshInstance3D
			if epaulette != null:
				var accent := epaulette.material_override as StandardMaterial3D
				if accent != null:
					var color := accent.albedo_color
					sergeant_trim = (
						color.r > 0.7
						and color.g > 0.55
						and color.b < 0.5
					)
	_check(liveries.size() == 3, "officers wear patrol, traffic, and sergeant liveries")
	_check(dressed, "every officer wears a full duty kit with badge, radio, and holster")
	_check(traffic_bands == 1, "the traffic livery carries reflective vest, arm, and calf bands")
	_check(sergeant_trim, "the sergeant livery carries gold rank trim")
	_check(patrol_color != sergeant_color, "liveries change the shirt colour")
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
	_check(
		director.pending_response_count() >= 1,
		"the first crime queues a radio response instead of teleporting an officer"
	)
	_check(dispatched_events == 0, "the radio response waits for its delay")
	director.advance_pending_responses(PoliceDirector.RESPONSE_DELAY_MAX + 1.0)
	_check(dispatched_events >= 1, "the first crime dispatches an officer after the call")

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
	var meridian := city.block_center(20, 12)
	_check(
		city.district_at_world(meridian) == CityGenerator.District.MERIDIAN,
		"the Spire block resolves to Meridian"
	)
	director.clear_heat()
	director.report_gunshot(meridian)
	_check(
		director.get_heat(CityGenerator.District.MERIDIAN)
		== PoliceDirector.GUNSHOT_HEAT,
		"heat lands in Meridian when the crime happens there"
	)
	_check(
		director.tier_for(CityGenerator.District.MERIDIAN) == 1,
		"a Meridian gunshot enters patrol alert"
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
	director._process(4.0)
	_check(director.get_heat(district) == heat_after_crime, "heat holds as the delay expires")
	director._process(1.2)
	director._process(0.5)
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
	_check(
		director.pending_response_count() == 2,
		"an alert queues two responders"
	)
	_check(director.dispatched_count == 0, "responders are not on scene in the same frame")
	director.advance_pending_responses(PoliceDirector.RESPONSE_DELAY_MAX + 1.0)
	_check(director.dispatched_count == 2, "an alert dispatches two responders")
	_check(director.active_investigations() >= 2, "both responders investigate the scene")
	var assigned := 0
	for officer in director.officers:
		if officer.is_investigating():
			assigned += 1
	_check(assigned == director.active_investigations(), "the investigation count matches officer states")
	_check(dispatched_events == assigned, "each dispatched officer is announced once")

	director.clear_heat()
	director.report_crime(scene, PoliceDirector.WANTED_THRESHOLD)
	_check(director.tier_for(director.current_district) == 2, "a wanted-tier crime raises the tier")
	director.advance_pending_responses(PoliceDirector.RESPONSE_DELAY_MAX + 1.0)
	_check(director.dispatched_count == 5, "wanted adds three more responders")
	_check(director.engaged_officers() >= 2, "wanted officers pursue instead of searching")
	director.clear_heat()
	await _wait_physics(1)


func _check_response_gating() -> void:
	director.set_process(false)
	director.clear_heat()
	director.dispatched_count = 0
	var scene := city.block_center(17, 17)
	director.report_gunshot(scene)
	_check(
		director.pending_response_count() == 2,
		"a burst of gunfire opens one radio response"
	)
	director.advance_pending_responses(PoliceDirector.RESPONSE_DELAY_MAX + 1.0)
	_check(director.dispatched_count == 2, "one burst of gunfire dispatches one response")
	# One radio window per district: a second burst at the same scene must not
	# summon another wave, even after the window reopens.
	director._process(PoliceDirector.RESPONSE_COOLDOWN + 0.1)
	director.report_gunshot(scene)
	_check(director.dispatched_count == 2, "the same firefight does not re-dispatch")
	# A crime elsewhere in the district is a new call and refreshes the response.
	# Block (17, 15) is two blocks from the centre, so it is still downtown, and
	# it is far enough away to count as a different scene.
	var elsewhere := city.block_center(17, 15)
	var district := city.district_at_world(scene)
	_check(
		city.district_at_world(elsewhere) == district,
		"the second scene stays in the same district"
	)
	# Five heat keeps the district at the same alert tier; only the new location
	# can justify another call.
	director.report_crime(elsewhere, 5.0)
	_check(
		director.pending_response_count() == 2,
		"a crime elsewhere queues a fresh response"
	)
	director.advance_pending_responses(PoliceDirector.RESPONSE_DELAY_MAX + 1.0)
	_check(
		director.dispatched_count == 4,
		"a crime elsewhere in the district sends a fresh response"
	)
	director.clear_heat()
	director.set_process(true)
	await _wait_physics(2)


func _check_cruiser_damage() -> void:
	director.set_process(false)
	director.clear_heat()
	await _wait_physics(2)
	director.report_crime(actor.global_position, PoliceDirector.WANTED_THRESHOLD)
	await _wait_physics(3)
	if director.cruisers.is_empty():
		_check(false, "a cruiser is available for the damage probe")
		director.set_process(true)
		return

	var wreck := director.cruisers[0]
	var health_before := wreck._vehicle_health
	wreck.take_firearm_hit(40.0, Vector3.FORWARD, wreck.global_position + Vector3.UP)
	_check(wreck._vehicle_health < health_before, "cruisers take firearm damage")
	_check(not wreck.destroyed, "one burst does not wreck a cruiser")
	wreck.take_firearm_hit(1000.0, Vector3.FORWARD, wreck.global_position + Vector3.UP)
	_check(wreck.destroyed, "enough damage explodes a cruiser")
	_check(not wreck.is_in_group("police_cruisers"), "a wreck leaves the police fleet")
	_check(not wreck.is_in_group("traffic"), "a wreck stops acting as traffic")
	await _wait_physics(2)
	_check(is_instance_valid(wreck), "the burnt shell stays as a persistent wreck")
	_check(
		not wreck.is_queued_for_deletion(),
		"the cruiser wreck is not queued for deletion"
	)
	director._prune_cruisers()
	_check(not director.cruisers.has(wreck), "the director drops a destroyed cruiser")
	_check(
		is_instance_valid(wreck) and not wreck.is_queued_for_deletion(),
		"fleet pruning leaves the burnt shell in the street"
	)
	director.clear_heat()

	# A fresh cruiser: hijacking it must put its driver on the pavement.
	await _wait_physics(2)
	director.report_crime(actor.global_position, PoliceDirector.WANTED_THRESHOLD)
	await _wait_physics(3)
	if director.cruisers.is_empty():
		_check(false, "a second cruiser is available for the carjack probe")
		director.set_process(true)
		return

	var stolen := director.cruisers[0]
	var officers_before := director.officers.size()
	# A carjack only happens at arm's length, so put the cruiser beside the
	# player before taking the wheel; otherwise a car spawned over 100 m away
	# would dismount an officer outside its chase leash.
	stolen.global_position = actor.global_position + Vector3(2.4, 0.1, 0.0)
	await _wait_physics(1)
	stolen.set_driver(true)
	await _wait_physics(2)
	_check(
		director.officers.size() == officers_before + 1,
		"hijacking a cruiser dismounts its driver"
	)
	var dismount: PoliceOfficer = null
	if director.officers.size() > officers_before:
		dismount = director.officers[director.officers.size() - 1]
	_check(dismount != null and dismount.is_engaged(), "the dismounted officer joins the pursuit")
	_check(
		dismount != null
		and dismount.global_position.distance_to(stolen.global_position) < 4.0,
		"the dismounted officer steps out at the cruiser door"
	)
	stolen.set_driver(false)
	director.clear_heat()
	# The car was teleported beside the player for the hijack. Free it so its
	# body cannot sit in the line of fire of the later pursuit probe.
	if is_instance_valid(stolen):
		stolen.queue_free()
	director.set_process(true)
	await _wait_physics(2)


func _check_cruisers() -> void:
	director.set_process(false)
	director.clear_heat()
	cruiser_events = 0
	roadblock_events = 0
	await _wait_physics(2)
	var officers_before := director.officers.size()

	director.report_crime(actor.global_position, PoliceDirector.WANTED_THRESHOLD)
	await _wait_physics(3)
	_check(director.cruisers.size() == 1, "wanted dispatches one pursuit cruiser")
	_check(cruiser_events == 1, "a pursuit cruiser dispatch is announced")
	if director.cruisers.is_empty():
		director.set_process(true)
		return
	var cruiser := director.cruisers[0]
	_check(cruiser.pursuing, "the wanted cruiser enters pursuit mode")
	_check(cruiser.pursuit_target == actor, "the cruiser targets the player")
	_check(cruiser.is_in_group("police_cruisers"), "cruisers join the police cruiser group")
	_check(not cruiser.is_in_group("traffic"), "cruisers leave the civilian traffic group")
	_check(
		cruiser.global_position.distance_to(actor.global_position) >= 100.0,
		"a cruiser enters from a distant street instead of the next block"
	)
	_check(_near_road(cruiser.global_position), "a cruiser spawns on a marked lane")
	_check(cruiser.cruise_speed == PoliceCruiser.PURSUIT_SPEED, "cruisers run faster than traffic")
	_check(
		cruiser._signal_state_for_approach() == TrafficDirector.LIGHT_GREEN,
		"a pursuit cruiser ignores red lights"
	)
	_check(
		cruiser._light_red != null and cruiser._light_blue != null,
		"cruisers carry a red and blue light bar"
	)
	_check(Sfx.siren_active(cruiser), "a dispatched cruiser runs its siren")
	if cruiser._light_red != null and cruiser._light_blue != null:
		_check(
			maxf(
				cruiser._light_red.emission_energy_multiplier,
				cruiser._light_blue.emission_energy_multiplier
			) > 1.0,
			"the cruiser light bar is lit"
		)

	# Targeting is only real if the car actually closes in. The probe enters
	# 110-170 m out; give it time to navigate several intersections and yield
	# to a panicking walker crossing the lane.
	var gap_before := cruiser.global_position.distance_to(actor.global_position)
	await _wait_physics(780)
	var gap_after := cruiser.global_position.distance_to(actor.global_position)
	_check(
		gap_after < gap_before - 20.0,
		"a pursuit cruiser closes the distance to the player"
	)
	_check(gap_after < 16.0, "a pursuit cruiser pulls up instead of circling")
	# Holding is a short state reached when the nose is already on the player;
	# poll a few seconds so a car that is still braking into the hold is not
	# failed. It may have to slow behind a panicking walker first.
	for index in 240:
		if cruiser.holding:
			break
		await _wait_physics(1)
	_check(cruiser.pursuit_holds >= 1, "a close cruiser sets up a hold")
	_check(cruiser.holding, "a reachable cruiser holds the player")
	var to_actor := actor.global_position - cruiser.global_position
	to_actor.y = 0.0
	if to_actor.length_squared() > 0.01:
		_check(
			(-cruiser.global_transform.basis.z).dot(to_actor.normalized()) > 0.6,
			"the holding cruiser keeps its nose on the player"
		)
	_check(cruiser.officers_deployed, "a holding cruiser puts its crew on the street")
	var crew_added := director.officers.size() - officers_before
	_check(crew_added == 2, "a cruiser deploys two officers")
	var crew_engaged := crew_added == 2
	var crew_near := crew_added == 2
	for index in range(officers_before, director.officers.size()):
		var officer := director.officers[index]
		if not officer.is_engaged():
			crew_engaged = false
		if officer.global_position.distance_to(cruiser.global_position) > 10.0:
			crew_near = false
	_check(crew_engaged, "deployed crew join the foot pursuit")
	_check(crew_near, "deployed crew stay with the cruiser")

	# The roster is bounded: extra dismounts stop at MAX_OFFICERS and a full
	# roster deploys no more crew from the next arriving car.
	var extras: Array[PoliceOfficer] = []
	while director.officers.size() < PoliceDirector.MAX_OFFICERS:
		var extra := director.spawn_dismount(cruiser.global_position, actor)
		if extra == null:
			break
		extras.append(extra)
	var overflow := director.deploy_from_cruiser(cruiser)
	_check(
		director.officers.size() == PoliceDirector.MAX_OFFICERS,
		"the police roster caps at twelve officers"
	)
	_check(overflow == 0, "a full roster deploys no more crew")
	for extra in extras:
		director.officers.erase(extra)
		extra.queue_free()
	await _wait_physics(1)

	# A shunted cruiser still takes a yaw nudge but never spins like a compact.
	var shunted := PoliceCruiser.new()
	shunted.name = "ShuntProbe"
	shunted.siren_on = false
	add_child(shunted)
	shunted.set_physics_process(false)
	shunted.global_position = Vector3(0.0, 0.5, -200.0)
	shunted.receive_car_crash(
		15.0,
		shunted.global_position + Vector3(1.0, 0.0, 0.0),
		Vector3(0.0, 0.0, 1.0)
	)
	_check(
		absf(shunted.crash_yaw_rate) <= PoliceCruiser.POLICE_MAX_SPIN + 0.001,
		"a shunted cruiser caps its spin"
	)
	_check(
		absf(shunted.crash_yaw_rate) > 0.01,
		"a shunted cruiser still takes a yaw nudge"
	)
	shunted.queue_free()
	await _wait_physics(1)

	director.report_crime(actor.global_position, PoliceDirector.LOCKDOWN_THRESHOLD)
	await _wait_physics(2)
	_check(
		director.cruisers.size() < 3,
		"lockdown staggers its fleet instead of popping it in at once"
	)
	director.advance_cruiser_spawns(7.0)
	await _wait_physics(2)
	_check(director.cruisers.size() == 3, "lockdown fields two pursuits and one roadblock")
	var pursuits := 0
	var roadblocks := 0
	var block: PoliceCruiser = null
	for entry in director.cruisers:
		if entry.roadblock_mode:
			roadblocks += 1
			block = entry
		elif entry.pursuing:
			pursuits += 1
	_check(pursuits == 2, "two cruisers keep chasing at lockdown")
	_check(roadblocks == 1, "lockdown adds exactly one roadblock")
	_check(roadblock_events == 1, "the roadblock deployment is announced")
	if block != null:
		_check(not block.is_physics_processing(), "a roadblock stops its physics")
		_check(block.speed == 0.0 and block.velocity.length() < 0.01, "a roadblock is parked")
		var forward_yaw := PoliceCruiser.yaw_for(block.direction)
		var delta := wrapf(block.rotation.y - forward_yaw, -PI, PI)
		_check(absf(absf(delta) - PI * 0.5) < 0.2, "a roadblock parks across the lane")
		_check(_near_road(block.global_position), "a roadblock sits on the lane it seals")
		_check(Sfx.siren_active(block), "a roadblock keeps its siren running")
		_check(block.is_in_group("police_cruisers"), "a roadblock is parked in the police fleet")
		block.set_driver(true)
		_check(not Sfx.siren_active(block), "carjacking a cruiser silences its siren")
		_check(block.is_physics_processing(), "a carjacked roadblock wakes its physics")
		_check(block.is_in_group("cars"), "a carjacked cruiser becomes a drivable car")
		_check(
			not block.is_in_group("police_cruisers"),
			"a carjacked cruiser leaves the police fleet group"
		)
		director._prune_cruisers()
		_check(
			not director.cruisers.has(block),
			"the director drops a carjacked cruiser from its roster"
		)
		block.set_driver(false)

	director.clear_heat()
	await _wait_physics(2)
	_check(director.cruisers.is_empty(), "clearing heat retires every cruiser")
	_check(
		get_tree().get_nodes_in_group("police_cruisers").is_empty(),
		"retired cruisers leave the scene"
	)
	director.set_process(true)


func _near_road(world_position: Vector3) -> bool:
	for road in city.road_centers_x:
		if absf(world_position.x - road) <= 4.5:
			return true
	for road in city.road_centers_z:
		if absf(world_position.z - road) <= 4.5:
			return true
	return false


func _check_pit() -> void:
	director.set_process(false)
	director.clear_heat()
	director.player = actor
	await _wait_physics(1)
	var car := Vehicle.new()
	car.name = "PitTarget"
	add_child(car)
	car.set_physics_process(false)
	car.global_position = PlayerController.SPAWN_POSITION
	car.rotation.y = 0.0
	car.speed = 2.0
	var cruiser := PoliceCruiser.new()
	cruiser.name = "PitCruiser"
	add_child(cruiser)
	cruiser.set_physics_process(false)
	cruiser.set_process(false)
	cruiser.pursuing = true
	cruiser.speed = 14.0
	cruiser.global_position = car.global_position + Vector3(0.9, 0.0, 4.0)
	await _wait_physics(1)

	var condition_before := car.condition
	_check(cruiser.try_pit(car), "a cruiser closing from behind lands a PIT")
	_check(absf(car.crash_yaw_rate) > 0.05, "a PIT yaws the suspect car out of line")
	_check(car.condition < condition_before, "a PIT transfers impact damage")
	_check(cruiser.pit_attempts == 1, "a landed PIT is counted on the cruiser")
	_check(not cruiser.try_pit(car), "the PIT cooldown blocks an immediate second hit")

	cruiser.pit_cooldown = 0.0
	cruiser.global_position = car.global_position + Vector3(0.0, 0.0, -4.0)
	_check(not cruiser.try_pit(car), "a cruiser ahead of the suspect cannot PIT")
	cruiser.global_position = car.global_position + Vector3(0.9, 0.0, 4.0)
	cruiser.speed = 3.0
	_check(not cruiser.try_pit(car), "a slow cruiser cannot PIT")
	cruiser.speed = 11.0
	car.speed = 10.0
	_check(not cruiser.try_pit(car), "a cruiser without a speed advantage cannot PIT")
	cruiser.speed = 14.0
	car.speed = 2.0

	# The director only issues PITs on wanted or lockdown response tiers.
	var driver := DriverStub.new()
	driver.name = "PitDriver"
	add_child(driver)
	driver.global_position = car.global_position
	driver.current_car = car
	director.player = driver
	director.current_district = city.district_at_world(driver.global_position)
	director.cruisers = [cruiser]
	cruiser.pit_cooldown = 0.0
	director._tick_pit()
	_check(director.pit_count == 0, "a calm director does not call for a PIT")
	director.heat[director.current_district] = PoliceDirector.WANTED_THRESHOLD
	pit_events = 0
	director._tick_pit()
	_check(director.pit_count == 1, "a wanted director counts a landed PIT")
	_check(pit_events == 1, "a landed PIT emits the chase signal")

	director.player = actor
	director.cruisers.clear()
	director.clear_heat()
	cruiser.queue_free()
	car.queue_free()
	driver.queue_free()
	await _wait_physics(2)
	director.set_process(true)


func _check_arrest() -> void:
	director.set_process(false)
	director.clear_heat()
	await _wait_physics(1)
	var suspect := CharacterBody3D.new()
	suspect.name = "ArrestSuspect"
	add_child(suspect)
	suspect.global_position = PlayerController.SPAWN_POSITION
	director.player = suspect
	var officer := director.officers[0]
	officer.set_physics_process(false)
	officer.recall()
	for other in director.officers:
		other.set_physics_process(false)
		other.recall()
		other.global_position = suspect.global_position + Vector3(60.0, 0.0, 60.0)
	officer.global_position = suspect.global_position + Vector3(1.2, 0.0, 0.0)
	director.advance_arrest(3.0)
	_check(director.arrests == 0, "calm officers do not arrest a suspect")

	director.report_crime(suspect.global_position, PoliceDirector.WANTED_THRESHOLD)
	arrest_events = 0
	last_arrest_fine = -1
	last_arrest_district = -1
	# Run away: the compliance hold resets.
	suspect.velocity = Vector3(3.0, 0.0, 0.0)
	director.advance_arrest(2.5)
	_check(director.arrests == 0, "a running suspect is not arrested")
	suspect.velocity = Vector3.ZERO
	# An officer out of reach cannot take the suspect in either.
	officer.global_position = suspect.global_position + Vector3(6.0, 0.0, 0.0)
	director.advance_arrest(2.5)
	_check(director.arrests == 0, "a distant officer cannot arrest")
	officer.global_position = suspect.global_position + Vector3(1.2, 0.0, 0.0)
	director.advance_arrest(1.0)
	_check(director.arrests == 0, "an arrest requires the full compliance hold")
	director.advance_arrest(0.7)
	_check(director.arrests == 1, "a compliant suspect near an officer is arrested")
	_check(director.total_heat() == 0.0, "an arrest clears the district heat")
	_check(arrest_events == 1, "an arrest emits player_arrested once")
	_check(
		last_arrest_district == city.district_at_world(suspect.global_position),
		"the arrest reports the district where it happened"
	)
	var expected_fine := mini(
		PoliceDirector.ARREST_FINE_CAP,
		int(floor(float(GameState.money) * PoliceDirector.ARREST_FINE_RATE))
	)
	_check(last_arrest_fine == expected_fine, "the arrest fine is 15% of cash on hand")
	_check(director.arrest_fine() == expected_fine, "the director previews the arrest fine")
	director.advance_arrest(3.0)
	_check(director.arrests == 1, "one arrest cannot repeat after heat clears")

	director.player = actor
	director.clear_heat()
	suspect.queue_free()
	for other in director.officers:
		other.set_physics_process(true)
	await _wait_physics(2)
	director.set_process(true)


func _check_persistence() -> void:
	director.set_process(false)
	director.clear_heat()
	await _wait_physics(1)
	var district := director.current_district
	director.heat[district] = 60.0
	director.pit_count = 2
	director.arrests = 3
	var saved := director.get_save_data()
	_check((saved.get("heat", []) as Array).size() == 5, "the police save carries five districts of heat")
	_check(int(saved.get("arrests", 0)) == 3, "the police save records arrests")
	_check(int(saved.get("pits", 0)) == 2, "the police save records PITs")
	director.clear_heat()
	_check(director.total_heat() == 0.0, "the probe clears heat before restoring")
	director.load_save_data(saved)
	_check(
		is_equal_approx(director.get_heat(district), 60.0),
		"loading restores per-district heat"
	)
	_check(director.tier_for(district) == 2, "restored wanted heat raises the response tier")
	_check(director.arrests == 3 and director.pit_count == 2, "loading restores chase counters")
	_check(
		director.pending_response_count() >= 1 or director.cruisers.size() >= 1,
		"loading a wanted save reopens the police response"
	)

	var clamped := saved.duplicate(true)
	clamped["heat"] = [-5.0, 999.0, "bad", null, 20.0]
	director.load_save_data(clamped)
	_check(director.get_heat(0) == 0.0 and director.get_heat(1) == PoliceDirector.MAX_HEAT,
		"loaded heat clamps into range")
	_check(director.get_heat(2) == 0.0 and director.get_heat(4) == 20.0,
		"malformed loaded heat falls back to zero")
	director.load_save_data({})
	_check(director.total_heat() == 0.0, "a missing police block loads calm")
	director.clear_heat()
	director.set_process(true)
	await _wait_physics(1)


class DriverStub:
	extends Node3D
	var in_vehicle := true
	var current_car: Vehicle = null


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


func _check_grab_guards() -> void:
	director.set_process(false)
	director.clear_heat()
	var officer := director.officers[3]
	if officer.state == PoliceOfficer.State.DOWN:
		officer.revive()
	officer.set_physics_process(false)
	officer.global_position = city.sidewalk_graph.point(officer.home_node)
	officer.current_node = officer.home_node
	await _wait_physics(1)

	_check(officer.is_grabbable(), "a standing officer can be grabbed")
	officer.begin_grab(actor)
	_check(
		officer.state == PoliceOfficer.State.GRABBED,
		"a grabbed officer enters the grabbed state"
	)
	_check(officer.collision_mask == 0, "a grabbed officer stops colliding")
	var path_before := officer.path.size()
	var tier_before := officer.engagement_tier

	# The director keeps broadcasting tasks while an officer is held. None of
	# them may pull the body out of the player's grab.
	officer.investigate(city.block_center(3, 3))
	_check(
		officer.state == PoliceOfficer.State.GRABBED,
		"a grabbed officer ignores an investigation call"
	)
	_check(
		officer.path.size() == path_before,
		"a grabbed officer keeps its cleared path"
	)
	officer.pursue(actor, 3)
	_check(
		officer.state == PoliceOfficer.State.GRABBED,
		"a grabbed officer ignores a pursuit call"
	)
	_check(
		officer.engagement_tier == tier_before,
		"a grabbed officer keeps its engagement tier"
	)
	officer.recall()
	_check(
		officer.state == PoliceOfficer.State.GRABBED,
		"a grabbed officer ignores a recall call"
	)

	officer.release_from_grab(Vector3.ZERO)
	_check(
		officer.state == PoliceOfficer.State.STAGGER,
		"releasing a grabbed officer staggers it"
	)
	_check(
		officer.collision_mask == PoliceOfficer.SOLID_MASK,
		"a released officer blocks the world again"
	)
	officer.set_physics_process(true)
	await _wait_physics(30)
	_check(
		officer.state != PoliceOfficer.State.GRABBED,
		"a released officer leaves the grabbed state"
	)
	director.set_process(true)
	director.clear_heat()
	await _wait_physics(1)


func _check_combat() -> void:
	director.set_process(false)
	director.clear_heat()
	var officer := director.officers[1]
	officer.set_physics_process(false)
	officer.global_position = city.sidewalk_graph.point(officer.home_node)
	await _wait_physics(1)
	_check(officer.is_in_group("police"), "officers remain in the police group")
	_check(officer.is_in_group("melee_targets"), "officers can be punched and grabbed")
	_check(
		FirearmController.HIT_MASK & PoliceOfficer.BODY_LAYER != 0,
		"the pistol hitscan includes the police collision layer"
	)
	_check(
		officer.firearm_head_height() > 1.0,
		"officers expose a head height for headshot checks"
	)
	_check(
		officer.melee_display_name() == "Police Officer",
		"officers expose a target name for the HUD"
	)
	_check(
		is_equal_approx(officer.health, PoliceOfficer.MAX_HEALTH),
		"officers start at full health"
	)

	var first := officer.take_firearm_hit(
		FirearmController.BODY_DAMAGE,
		Vector3.FORWARD,
		officer.global_position + Vector3.UP
	)
	_check(first, "a body shot registers on an officer")
	_check(
		is_equal_approx(officer.health, PoliceOfficer.MAX_HEALTH - FirearmController.BODY_DAMAGE),
		"a body shot removes the pistol's damage"
	)
	_check(officer.is_engaged(), "a shot officer turns to pursue the attacker")
	_check(officer._pistol != null and officer._pistol.visible, "an engaged officer draws a pistol")
	_check(officer._health_root.visible, "a wounded officer shows a health strip")

	var down_before := downed_events
	var loot_before := get_tree().get_nodes_in_group("loot").size()
	var loot_dropped_before := officer.loot_dropped
	var second := officer.take_firearm_hit(
		FirearmController.BODY_DAMAGE,
		Vector3.FORWARD,
		officer.global_position + Vector3.UP
	)
	_check(second, "the second body shot registers")
	_check(officer.health == 0.0, "two body shots put an officer down")
	_check(officer.is_down(), "a downed officer leaves the fight")
	_check(officer.collision_layer == 0, "a downed officer stops blocking bullets")
	_check(downed_events == down_before + 1, "downing an officer is announced once")
	_check(
		director.get_heat(director.current_district) >= PoliceDirector.OFFICER_DOWN_HEAT,
		"downing an officer spikes district heat"
	)
	_check(
		officer.loot_dropped == loot_dropped_before + 1,
		"a downed officer drops exactly one pickup"
	)
	var loot_nodes := get_tree().get_nodes_in_group("loot")
	_check(
		loot_nodes.size() == loot_before + 1,
		"the dropped pickup joins the loot group"
	)
	var pickup: LootPickup = null
	if loot_nodes.size() > loot_before:
		pickup = loot_nodes[loot_nodes.size() - 1] as LootPickup
	_check(pickup != null, "police loot is a collectible pickup")
	if pickup != null:
		_check(
			pickup.global_position.distance_to(officer.global_position) < 1.5,
			"police loot drops at the officer"
		)
		_check(
			pickup.kind == LootPickup.Kind.AMMO or pickup.kind == LootPickup.Kind.PISTOL,
			"police loot is a sidearm or ammo"
		)

	var down_angle := officer.fall_angle()
	for _frame in 24:
		officer.call("_animate_visual", 1.0 / 60.0)
	_check(
		down_angle < 0.05 and officer.fall_angle() > 1.2,
		"a downed officer falls over instead of snapping flat"
	)

	officer.revive()
	if pickup != null and is_instance_valid(pickup):
		pickup.queue_free()
	_check(not officer.is_down(), "an officer gets back up after the down timer")
	_check(
		absf(officer.fall_angle()) < 0.001,
		"reviving an officer clears the authored fall"
	)
	_check(
		is_equal_approx(officer.health, PoliceOfficer.MAX_HEALTH),
		"a revived officer has full health"
	)
	_check(officer.collision_layer == PoliceOfficer.BODY_LAYER, "a revived officer blocks bullets again")
	var punched := officer.take_melee_hit(
		12.0,
		Vector3.FORWARD,
		officer.global_position + Vector3.UP
	)
	_check(punched, "an officer can be punched")
	_check(
		is_equal_approx(officer.health, PoliceOfficer.MAX_HEALTH - 12.0),
		"melee damage removes officer health"
	)
	officer.set_physics_process(true)
	director.clear_heat()
	director.set_process(true)
	await _wait_physics(2)


## The heading probes fire across the road at the spawn, where a retiring
## cruiser that resumed civilian driving can sit between muzzle and target.
## Remove leftover cars so the hit, miss, and cover probes only see the world
## and the cover wall they place themselves.
func _clear_lane_traffic() -> void:
	for node in find_children("*", "", true, false):
		if node is TrafficCar:
			node.queue_free()
	await _wait_physics(2)


func _check_pursuit() -> void:
	director.set_process(false)
	director.clear_heat()
	await _clear_lane_traffic()
	var officer := director.officers[2]
	officer.set_physics_process(true)
	officer.global_position = PlayerController.SPAWN_POSITION + Vector3(0.0, 0.0, 6.0)
	var target := CombatTarget.new()
	target.name = "CombatTarget"
	add_child(target)
	target.global_position = PlayerController.SPAWN_POSITION
	await _wait_physics(2)

	officer.debug_accuracy_override = 1.0
	var shots_before := officer.shots_fired
	officer.pursue(target, 2)
	_check(officer.state == PoliceOfficer.State.CHASE, "pursue enters the chase state")
	_check(officer._pistol != null and officer._pistol.visible, "wanted officers show a drawn pistol")
	var start_distance := officer.global_position.distance_to(target.global_position)
	await _wait_physics(6)
	for pose in 6:
		officer._animate_visual(0.2)
	var officer_body := officer.find_child("OfficerBody", true, false) as Node3D
	_check(
		officer_body != null and officer_body.visible,
		"an engaged officer shows the shared walker body"
	)
	var hand_index := officer._walker_skeleton.find_bone("hand_R")
	var hand_point: Vector3 = (
		officer._walker_skeleton.global_transform
		* officer._walker_skeleton.get_bone_global_pose(hand_index).origin
	)
	_check(
		hand_point.y - officer.global_position.y > 1.15,
		"the two-handed aim raises the firing hand to chest height"
	)
	var barrel := (
		officer._pistol_prop.global_transform.basis * Vector3(0.0, 0.0, -1.0)
	).normalized()
	_check(
		barrel.dot(-officer.global_basis.z) > 0.55,
		"the drawn pistol points down the officer's sight line"
	)
	_check(officer.shots_fired == shots_before, "officers aim before the first shot")
	# Traffic can pass between a chasing officer and the target; a real officer
	# waits for the lane to clear instead of firing through a car. Give the
	# probe a few seconds to find that gap.
	var shots_waited := 0
	while officer.shots_fired <= shots_before and shots_waited < 60:
		await _wait_physics(3)
		shots_waited += 1
	_check(
		officer.global_position.distance_to(target.global_position) < start_distance,
		"a chasing officer closes the distance"
	)
	_check(officer.shots_fired > shots_before, "a wanted officer fires at the target")
	_check(officer.shots_hit >= 1, "a police shot lands on the target")
	_check(target.health < 100.0, "police fire removes target health")
	officer.debug_accuracy_override = -1.0

	officer.recall()
	await _wait_physics(1)
	officer.global_position = target.global_position + Vector3(0.0, 0.0, 1.5)
	officer.pursue(target, 1)
	officer.engagement_tier = 1
	var health_before := target.health
	var swings_before := officer.baton_swings
	var swings_waited := 0
	while officer.baton_swings <= swings_before and swings_waited < 30:
		await _wait_physics(3)
		swings_waited += 1
	_check(officer.baton_swings >= 1, "an alert officer swings a baton at close range")
	_check(officer.baton_hits >= 1, "a baton swing connects")
	_check(target.health < health_before, "a baton hit removes target health")

	target.queue_free()
	officer.recall()
	director.clear_heat()
	director.set_process(true)
	await _wait_physics(2)


## Police fire is not a guaranteed hit. This block checks the distance/speed
## accuracy curve, deterministic miss and hit branches, and muzzle-cover
## blocking without involving the director's live chase.
func _check_accuracy() -> void:
	director.set_process(false)
	director.clear_heat()
	await _clear_lane_traffic()
	var officer := director.officers[2]
	officer.revive()
	officer.set_physics_process(false)
	officer.global_position = PlayerController.SPAWN_POSITION
	officer.rotation.y = 0.0
	var target := CombatTarget.new()
	target.name = "AccuracyTarget"
	add_child(target)
	target.global_position = PlayerController.SPAWN_POSITION + Vector3(0.0, 0.0, -6.0)
	await _wait_physics(2)

	officer.debug_accuracy_override = -1.0
	var close := officer._hit_chance(target, 4.0)
	var far := officer._hit_chance(target, 20.0)
	_check(close > far, "police accuracy falls off with distance")
	target.velocity = Vector3(8.0, 0.0, 0.0)
	var moving := officer._hit_chance(target, 12.0)
	target.velocity = Vector3.ZERO
	var still := officer._hit_chance(target, 12.0)
	_check(moving < still, "a moving target is harder for police to hit")
	_check(
		close >= PoliceOfficer.MIN_ACCURACY and close <= PoliceOfficer.MAX_ACCURACY,
		"police accuracy stays inside its bounds"
	)

	var health_before := target.health
	var missed_before := officer.shots_missed
	officer.debug_accuracy_override = 0.0
	officer._shoot_timer = 0.0
	officer._try_shoot(target, 6.0)
	_check(target.health == health_before, "a police miss deals no damage")
	_check(officer.shots_missed == missed_before + 1, "police misses are counted")

	var health_after := target.health
	officer.debug_accuracy_override = 1.0
	officer._shoot_timer = 0.0
	officer._try_shoot(target, 6.0)
	_check(target.health < health_after, "a police hit removes target health")

	var wall := StaticBody3D.new()
	wall.name = "PoliceCover"
	wall.collision_layer = 1
	wall.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.0, 3.0, 0.4)
	shape.shape = box
	wall.add_child(shape)
	add_child(wall)
	var from := officer._muzzle.global_position
	var to := target.global_position + Vector3.UP * 1.1
	wall.global_position = (from + to) * 0.5
	await _wait_physics(2)
	var cover_health := target.health
	officer._shoot_timer = 0.0
	officer._try_shoot(target, 6.0)
	_check(target.health == cover_health, "cover blocks a police shot")
	_check(
		officer.shots_missed == missed_before + 2,
		"a blocked police shot counts as a miss"
	)
	wall.queue_free()
	await _wait_physics(2)

	officer.debug_accuracy_override = -1.0
	target.queue_free()
	officer.recall()
	director.clear_heat()
	director.set_process(true)
	await _wait_physics(2)


class CombatTarget:
	extends Node3D
	var health := 100.0
	var hit_count := 0
	var velocity := Vector3.ZERO

	func take_firearm_hit(damage: float, _impulse: Vector3, _hit_point: Vector3) -> float:
		health = maxf(0.0, health - damage)
		hit_count += 1
		return damage

	func take_melee_hit(damage: float, _impulse: Vector3, _hit_point: Vector3) -> float:
		health = maxf(0.0, health - damage)
		hit_count += 1
		return damage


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
		hud.police_label.text == "LOWLINE · WANTED",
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
	hud.flash_hit()
	_check(hud.hitmarker.visible, "HUD shows a hitmarker on a confirmed hit")
	hud.flash_headshot()
	_check(
		hud._hitmarker_lines[0].default_color == HUD.DANGER_COLOR,
		"the hitmarker turns red for a headshot"
	)
	await _wait_physics(25)
	_check(not hud.hitmarker.visible, "the hitmarker fades after the flash")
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

	# Carjack the response fleet through the same group search the player uses.
	# A roadblock sleeps with physics off, so this also proves entry wakes it.
	var stolen := PoliceCruiser.new()
	stolen.name = "StolenRoadblock"
	stolen.setup_road_axes(
		main_police.city.road_centers_x,
		main_police.city.road_centers_z,
		main_police.city.road_widths_x,
		main_police.city.road_widths_z
	)
	stolen.setup_roadblock(
		main_police.city.road_centers,
		main_police.city.sidewalk_graph,
		main_player.global_position + Vector3(1.6, 0.1, 0.0),
		Vector3.RIGHT,
		0.0,
		CityGenerator.CITY_EXTENT
	)
	main.add_child(stolen)
	await _wait_physics(2)
	stolen.global_position = main_player.global_position + Vector3(1.6, 0.1, 0.0)
	await _wait_physics(1)
	main_player.try_enter_vehicle()
	await _wait_physics(1)
	_check(main_player.in_vehicle, "the player can enter a police cruiser")
	_check(main_player.current_car == stolen, "the entered cruiser becomes the current car")
	_check(stolen.driver, "the stolen cruiser hands over the wheel")
	_check(stolen.is_physics_processing(), "the stolen cruiser wakes its roadblock physics")
	if main_player.in_vehicle:
		main_player.exit_vehicle()
	await _wait_physics(3)
	stolen.queue_free()

	var before := main_police.crimes_reported
	var dispatched_before := main_police.dispatched_count
	main_player.firearm.shot_fired.emit(false, false)
	await _wait_physics(2)
	_check(main_police.crimes_reported == before + 1, "main wires gunshots into the director")
	_check(
		main_police.get_heat(CityGenerator.District.DOWNTOWN) == PoliceDirector.GUNSHOT_HEAT,
		"main reports the gunshot in downtown"
	)
	_check(main_hud.police_label.text.contains("INVESTIGATING"), "main HUD shows the investigation tier")
	_check(
		main_police.pending_response_count() >= 1,
		"main queues officers instead of spawning them on the player"
	)
	main_police.advance_pending_responses(PoliceDirector.RESPONSE_DELAY_MAX + 1.0)
	_check(
		main_police.dispatched_count == dispatched_before + 2,
		"main dispatches two investigators after the radio call"
	)
	_check(
		main_police.active_investigations() >= 1,
		"a dispatched officer enters an investigation state"
	)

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

	main_police.clear_heat()
	var officer := main_police.officers[0]
	var officer_heat := main_police.get_heat(CityGenerator.District.DOWNTOWN)
	var officer_crimes := main_police.crimes_reported
	main_player.firearm.hit_landed.emit(officer, 26.0, officer.global_position, false)
	_check(
		main_police.crimes_reported == officer_crimes + 1,
		"main wires officer hits into the director"
	)
	_check(
		main_police.get_heat(CityGenerator.District.DOWNTOWN)
		== officer_heat + PoliceDirector.OFFICER_ASSAULT_HEAT,
		"shooting an officer adds officer-assault heat"
	)
	main_police.clear_heat()

	var health_before := main_player.health
	var removed := main_player.take_firearm_hit(
		PoliceOfficer.POLICE_DAMAGE,
		Vector3(0.0, 0.0, -12.0),
		main_player.global_position
	)
	_check(is_equal_approx(removed, PoliceOfficer.POLICE_DAMAGE), "player accepts police bullet damage")
	_check(
		is_equal_approx(main_player.health, health_before - PoliceOfficer.POLICE_DAMAGE),
		"police fire lowers player health"
	)
	_check(main_hud.damage_overlay.color.a > 0.0, "taking a bullet flashes the HUD damage overlay")
	_check(
		is_equal_approx(main_player.velocity.length(), PlayerController.FIREARM_KNOCKBACK_SPEED),
		"police fire applies a capped flinch instead of a launch"
	)
	main_player.restore_health()

	var baton_officer := main_police.officers[1]
	baton_officer._baton_timer = 0.0
	var baton_health := main_player.health
	baton_officer._try_baton(main_player, Vector3(0.0, 0.0, -12.0))
	_check(main_player.health < baton_health, "a police baton damages the player")
	_check(
		is_equal_approx(main_player.velocity.length(), PlayerController.MELEE_KNOCKBACK_SPEED),
		"a police baton applies a capped flinch instead of a launch"
	)
	main_player.restore_health()

	# Arrest: a compliant suspect is taken in, fined, returned to the safehouse,
	# and the active contract fails.
	main_player.firearm.set_armed(false)
	var main_mission := get_tree().get_first_node_in_group("mission") as MissionManager
	var arrest_penalty := main.get_node_or_null("ArrestPenalty") as ArrestPenalty
	_check(main_mission != null, "main scene owns its mission runner")
	_check(arrest_penalty != null, "main scene creates the arrest penalty")
	if main_mission != null:
		main_mission.start_mission(MissionManager.DEFAULT_MISSION_PATH, true)
		main_player.firearm.set_armed(false)
	var arrest_pos := PlayerController.SPAWN_POSITION + Vector3(0.0, 0.0, 4.0)
	main_player.global_position = arrest_pos
	main_player.velocity = Vector3.ZERO
	main_police.current_district = main_police.city.district_at_world(arrest_pos)
	var arresting := main_police.officers[2]
	arresting.set_physics_process(false)
	arresting.recall()
	arresting.global_position = arrest_pos + Vector3(1.1, 0.0, 0.0)
	main_police.clear_heat()
	main_police.report_gunshot(arrest_pos)
	var cash_before_arrest := GameState.money
	var fine_expected := main_police.arrest_fine()
	main_police.advance_arrest(1.0)
	_check(main_police.arrests == 0, "the arrest hold does not fire early")
	main_police.advance_arrest(1.0)
	_check(main_police.arrests == 1, "the wanted director takes a compliant suspect in")
	_check(GameState.money == cash_before_arrest - fine_expected, "an arrest deducts the fine")
	_check(
		arrest_penalty != null and arrest_penalty.last_fine == fine_expected,
		"the arrest penalty records the fine it charged"
	)
	_check(
		main_player.global_position.distance_to(PlayerController.RESPAWN_POSITION) < 0.05,
		"an arrest returns the player to the safehouse"
	)
	_check(
		main_hud.death_overlay.visible and main_hud.death_title_label.text == "BUSTED",
		"an arrest flashes the BUSTED overlay"
	)
	_check(
		main_hud.death_hint_label.text.contains("safehouse")
		and not main_hud.death_hint_label.text.contains("wake up"),
		"the arrest overlay says the player is released, not knocked out"
	)
	_check(main_police.total_heat() == 0.0, "an arrest clears the district heat")
	_check(
		main_mission != null and main_mission.is_failed()
		and main_mission.failure_reason == "You were arrested",
		"an arrest fails the active contract"
	)
	if arrest_penalty != null:
		arrest_penalty.dismiss_overlay()
	arresting.set_physics_process(true)

	# Wanted state persists through a full SaveManager slot round-trip.
	main_police.clear_heat()
	var save_district := main_police.city.district_at_world(main_player.global_position)
	main_police.report_crime(main_player.global_position, 55.0)
	var crimes_saved := main_police.crimes_reported
	_check(SaveManager.save_game(3, true), "a wanted-state save writes slot 3")
	var saved_text := FileAccess.get_file_as_string(SaveManager.get_slot_path(3))
	var saved_parsed: Variant = JSON.parse_string(saved_text)
	if typeof(saved_parsed) == TYPE_DICTIONARY:
		var police_value: Variant = (saved_parsed as Dictionary).get("police", {})
		_check(typeof(police_value) == TYPE_DICTIONARY, "the save carries a police block")
		if typeof(police_value) == TYPE_DICTIONARY:
			var police_save := police_value as Dictionary
			_check(
				(police_save.get("heat", []) as Array).size() == 5,
				"the saved police block covers all five districts"
			)
			_check(
				int(police_save.get("arrests", -1)) == main_police.arrests,
				"the saved police block records arrests"
			)
	main_police.clear_heat()
	_check(main_police.total_heat() == 0.0, "the probe clears heat before loading")
	_check(SaveManager.load_game(3), "the wanted-state save loads")
	_check(
		is_equal_approx(main_police.get_heat(save_district), 55.0),
		"loading restores the wanted district heat"
	)
	_check(main_police.tier_for(save_district) == 2, "loading restores the wanted tier")
	_check(main_police.crimes_reported == crimes_saved, "loading restores the crime count")
	main_police.clear_heat()

	main.queue_free()
	await _wait_physics(6)


func _on_heat_changed(_district: int, _value: float, _tier: int) -> void:
	heat_events += 1


func _on_heat_cleared() -> void:
	cleared_events += 1


func _on_officer_dispatched(_district: int, _officer: PoliceOfficer) -> void:
	dispatched_events += 1


func _on_officer_engaged(_district: int, _officer: PoliceOfficer) -> void:
	engaged_events += 1


func _on_officer_down(_district: int, _officer: PoliceOfficer) -> void:
	downed_events += 1


func _on_cruiser_dispatched(_district: int, _cruiser: PoliceCruiser) -> void:
	cruiser_events += 1


func _on_roadblock_deployed(_district: int, _cruiser: PoliceCruiser) -> void:
	roadblock_events += 1


func _on_pit_attempted(_district: int, _cruiser: PoliceCruiser, _target: Vehicle) -> void:
	pit_events += 1


func _on_player_arrested(district: int, fine: int) -> void:
	arrest_events += 1
	last_arrest_district = district
	last_arrest_fine = fine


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
	check_count += 1
	if condition:
		print("[PASS] %s" % label)
	else:
		_fail(label)


func _fail(label: String) -> void:
	failures += 1
	push_error("[FAIL] %s" % label)


func _finish() -> void:
	if failures == 0:
		print("[POLICE] %d checks passed." % check_count)
		get_tree().quit(0)
	else:
		push_error("[POLICE] %d check(s) failed." % failures)
		get_tree().quit(1)
