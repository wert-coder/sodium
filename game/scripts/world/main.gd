extends Node3D
## Composition root: builds the environment, city, player, HUD, and mission.

const PlayerScene := preload("res://scenes/player/player.tscn")
const CityGeneratorScript := preload("res://scripts/world/city_generator.gd")
const SafehouseScript := preload("res://scripts/world/safehouse.gd")
const ServiceDrivewayScript := preload("res://scripts/world/service_driveway.gd")
const ServicePointScript := preload("res://scripts/world/service_point.gd")
const VehicleGarageScript := preload("res://scripts/vehicles/vehicle_garage.gd")
const DeliveryJobScript := preload("res://scripts/jobs/delivery_job.gd")
const TheftJobScript := preload("res://scripts/jobs/theft_job.gd")
const IntimidationJobScript := preload("res://scripts/jobs/intimidation_job.gd")
const TrainingDummyScript := preload("res://scripts/combat/training_dummy.gd")
const CoverDrillScript := preload("res://scripts/combat/cover_drill.gd")
const MissionManagerScript := preload("res://scripts/missions/mission_manager.gd")
const DeathPenaltyScript := preload("res://scripts/core/death_penalty.gd")
const PoliceDirectorScript := preload("res://scripts/ai/police_director.gd")
const HudScript := preload("res://scripts/ui/hud.gd")
const PauseMenuScript := preload("res://scripts/ui/pause_menu.gd")
const MinimapScript := preload("res://scripts/ui/minimap.gd")
const MapScreenScript := preload("res://scripts/ui/map_screen.gd")

const SAFEHOUSE_POSITION := Vector3(0.0, 0.13, 36.0)
const TRAINING_DUMMY_POSITION := Vector3(7.0, 0.13, 36.0)
const COVER_DRILL_POSITION := Vector3(12.0, 0.13, 42.0)
const AMMO_SHOP_POSITION := Vector3(-8.0, 0.13, 36.0)
const SERVICE_DRIVEWAY_POSITION := Vector3(-20.0, 0.0, 45.0)
const GARAGE_POSITION := Vector3(-8.0, 0.13, 44.0)
const CAR_LOT_POSITION := Vector3(-15.5, 0.13, 47.5)
const OWNED_CAR_POSITION := Vector3(-15.5, 0.15, 43.0)
const COURIER_BOARD_POSITION := Vector3(8.0, 0.13, 48.0)
const CHOP_SHOP_POSITION := Vector3(18.5, 0.13, 60.0)
const SHAKEDOWN_BOARD_POSITION := Vector3(-18.5, 0.13, 60.0)

var police: PoliceDirector = null
var hud: HUD = null
var player: PlayerController = null
var city: CityGenerator = null
var vehicle_garage: VehicleGarage = null
var delivery_job: DeliveryJob = null
var theft_job: TheftJob = null
var intimidation_job: IntimidationJob = null


func _ready() -> void:
	_setup_environment()

	var city_generator: CityGenerator = CityGeneratorScript.new()
	city_generator.name = "City"
	add_child(city_generator)
	city_generator.generate()
	city = city_generator

	player = PlayerScene.instantiate() as PlayerController
	add_child(player)
	player.global_position = PlayerController.SPAWN_POSITION
	# Look east down the street so the first frame shows the city, not a wall.
	player.camera_rig.rotation.y = -PI * 0.5

	# Static block content is streamed per 128 m cell; the initial resident set
	# loads synchronously so the first frame is never empty.
	city.start_streaming(player)

	# The plaza is a raised pedestrian slab. A marked curb cut on the west road
	# is the vehicle entrance to the garage and used-car lot; the rest of the
	# plaza edge stays a solid curb.
	var service_driveway: ServiceDriveway = ServiceDrivewayScript.new()
	service_driveway.name = "ServiceDriveway"
	add_child(service_driveway)
	service_driveway.position = SERVICE_DRIVEWAY_POSITION

	var safehouse: Safehouse = SafehouseScript.new()
	safehouse.name = "Safehouse"
	add_child(safehouse)
	safehouse.global_position = SAFEHOUSE_POSITION

	# A light melee target within sight of spawn: punch, block, grab, and throw
	# can be tried without starting a mission.
	var dummy: TrainingDummy = TrainingDummyScript.new()
	dummy.name = "TrainingDummy"
	dummy.position = TRAINING_DUMMY_POSITION
	dummy.rotation.y = PI
	add_child(dummy)

	# A nearby cover bay: shoot and the trainee runs behind the barriers.
	var cover_drill: CoverDrill = CoverDrillScript.new()
	cover_drill.name = "CoverDrill"
	cover_drill.position = COVER_DRILL_POSITION
	add_child(cover_drill)
	cover_drill.setup(player)

	hud = HudScript.new()
	hud.name = "HUD"
	add_child(hud)
	player.attach_hud(hud)
	hud.set_health(player.health)

	# Per-district heat, six foot patrols, and the wanted-level pursuit fleet.
	# The director only reacts to crimes; arrests remain out of scope.
	police = PoliceDirectorScript.new()
	police.name = "Police"
	add_child(police)
	police.setup(city, player)
	_wire_police(safehouse, player)
	hud.set_police_district(police.current_district)
	hud.set_police_heat(
		police.current_district,
		police.get_heat(police.current_district),
		police.tier_for(police.current_district)
	)

	var death_penalty: DeathPenalty = DeathPenaltyScript.new()
	death_penalty.name = "DeathPenalty"
	add_child(death_penalty)
	death_penalty.setup(player, hud)

	var minimap: Minimap = MinimapScript.new()
	minimap.name = "Minimap"
	hud.add_child(minimap)
	minimap.setup(player)

	var pause_menu: PauseMenu = PauseMenuScript.new()
	pause_menu.name = "PauseMenu"
	add_child(pause_menu)

	var map_screen: MapScreen = MapScreenScript.new()
	map_screen.name = "MapScreen"
	add_child(map_screen)
	map_screen.setup(player)

	GameState.reset()

	var mission: MissionManager = MissionManagerScript.new()
	mission.name = "Mission"
	add_child(mission)
	mission.setup(player, hud)

	# Walk-up economy services near the safehouse plaza. They are added after
	# the mission so their interact handler runs first when the player is in
	# range, then consumes the event.
	var ammo_shop: ServicePoint = ServicePointScript.new()
	ammo_shop.name = "AmmoShop"
	ammo_shop.kind = ServicePoint.Kind.AMMO
	add_child(ammo_shop)
	ammo_shop.position = AMMO_SHOP_POSITION
	ammo_shop.setup(player, hud)

	var garage: ServicePoint = ServicePointScript.new()
	garage.name = "Garage"
	garage.kind = ServicePoint.Kind.GARAGE
	add_child(garage)
	garage.position = GARAGE_POSITION
	garage.setup(player, hud)

	# The used-car lot sells one persistent sedan. The manager owns ownership,
	# paint, and condition; the car itself returns to this lot on load.
	vehicle_garage = VehicleGarageScript.new()
	vehicle_garage.name = "VehicleGarage"
	add_child(vehicle_garage)
	vehicle_garage.setup(OWNED_CAR_POSITION, 0.0)

	var car_lot: ServicePoint = ServicePointScript.new()
	car_lot.name = "CarLot"
	car_lot.kind = ServicePoint.Kind.CAR_LOT
	add_child(car_lot)
	car_lot.position = CAR_LOT_POSITION
	car_lot.setup(player, hud, vehicle_garage)

	# A repeatable courier run sits on the east side of the plaza. Added after
	# the service points so its interact handler wins when its radius overlaps
	# the mission prompt; the board owns the whole run, not the mission runner.
	delivery_job = DeliveryJobScript.new()
	delivery_job.name = "CourierBoard"
	add_child(delivery_job)
	delivery_job.position = COURIER_BOARD_POSITION
	delivery_job.setup(player, hud)

	# The chop-shop shutter on the east sidewalk sells one car theft at a time.
	# It is a side job like the courier board, not a mission definition.
	theft_job = TheftJobScript.new()
	theft_job.name = "ChopShop"
	add_child(theft_job)
	theft_job.position = CHOP_SHOP_POSITION
	theft_job.setup(player, hud, police)

	# The collection board on the west sidewalk sends the player to lean on a
	# debtor. Like the other side jobs it owns its run, marker, and HUD text.
	intimidation_job = IntimidationJobScript.new()
	intimidation_job.name = "ShakedownBoard"
	add_child(intimidation_job)
	intimidation_job.position = SHAKEDOWN_BOARD_POSITION
	intimidation_job.setup(player, hud, police)

	hud.toast("Welcome to Nightfall City")
	print("[Main] Sodium ready")


## Routes crimes and city state into the police director, and its state into
## the HUD. Keeping the wiring here leaves both systems independently testable.
func _wire_police(safehouse: Safehouse, player_controller: PlayerController) -> void:
	if police == null or hud == null:
		return
	if not police.district_changed.is_connected(_on_police_district_changed):
		police.district_changed.connect(_on_police_district_changed)
	if not police.heat_changed.is_connected(hud.set_police_heat):
		police.heat_changed.connect(hud.set_police_heat)
	if not player_controller.firearm.shot_fired.is_connected(_on_police_gunshot):
		player_controller.firearm.shot_fired.connect(_on_police_gunshot)
	if not player_controller.firearm.hit_landed.is_connected(_on_police_firearm_hit):
		player_controller.firearm.hit_landed.connect(_on_police_firearm_hit)
	if not player_controller.melee.hit_landed.is_connected(_on_police_melee_hit):
		player_controller.melee.hit_landed.connect(_on_police_melee_hit)
	if not player_controller.respawned.is_connected(_on_player_respawned_clear_heat):
		player_controller.respawned.connect(_on_player_respawned_clear_heat)
	if safehouse != null and not safehouse.player_entered.is_connected(_on_safehouse_entered):
		safehouse.player_entered.connect(_on_safehouse_entered)
	if not police.officer_down.is_connected(_on_officer_down):
		police.officer_down.connect(_on_officer_down)
	for officer in police.officers:
		if not officer.shot_fired.is_connected(_on_officer_shot_fired):
			officer.shot_fired.connect(_on_officer_shot_fired.bind(officer))


func _on_police_district_changed(district: int) -> void:
	if hud == null or police == null:
		return
	hud.set_police_district(district)
	hud.set_police_heat(district, police.get_heat(district), police.tier_for(district))


func _on_police_gunshot(_hit: bool, _headshot: bool) -> void:
	if police != null and player != null:
		police.report_gunshot(player.global_position)
	if player != null and city != null:
		city.scare_pedestrians(player.global_position, 45.0)


func _on_officer_shot_fired(officer: PoliceOfficer) -> void:
	if officer == null or city == null:
		return
	city.scare_pedestrians(officer.global_position, 35.0)


func _on_officer_down(_district: int, officer: PoliceOfficer) -> void:
	if officer == null or city == null:
		return
	city.scare_pedestrians(officer.global_position, 22.0)


func _on_police_firearm_hit(
	target: Node3D,
	_damage: float,
	hit_point: Vector3,
	_headshot: bool
) -> void:
	if police == null or target == null:
		return
	if target.is_in_group("police"):
		if not _is_lethal_target(target):
			police.report_officer_attacked(hit_point)
		return
	if target.is_in_group("pedestrians"):
		police.report_assault(hit_point, _is_lethal_target(target))
		if city != null:
			city.scare_pedestrians(hit_point, 24.0 if _is_lethal_target(target) else 16.0)


func _on_police_melee_hit(target: Node3D, _damage: float, hit_point: Vector3) -> void:
	if police == null or target == null:
		return
	if target.is_in_group("police"):
		if not _is_lethal_target(target):
			police.report_officer_attacked(hit_point)
		return
	if target.is_in_group("pedestrians"):
		police.report_assault(hit_point, _is_lethal_target(target))
		if city != null:
			city.scare_pedestrians(hit_point, 24.0 if _is_lethal_target(target) else 16.0)


func _is_lethal_target(target: Node3D) -> bool:
	if not target.has_method("melee_health"):
		return false
	return float(target.call("melee_health")) <= 0.0


func _on_player_respawned_clear_heat() -> void:
	if police != null:
		police.clear_heat()


func _on_safehouse_entered() -> void:
	var healed := false
	if player != null and player.health < PlayerController.MAX_HEALTH:
		player.restore_health()
		healed = true
	var cleared := false
	if police != null and police.total_heat() > 0.0:
		police.clear_heat()
		cleared = true
	if healed or cleared:
		# Deferred so the rest summary wins over the safehouse autosave toast.
		_show_safehouse_summary.call_deferred(healed, cleared)


func _show_safehouse_summary(healed: bool, cleared: bool) -> void:
	if healed and cleared:
		GameState.show_toast("Safehouse — rested, heat cleared")
	elif healed:
		GameState.show_toast("Safehouse — rested")
	elif cleared:
		GameState.show_toast("Heat cleared — safehouse")


func _setup_environment() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("#101A2B")
	sky_material.sky_horizon_color = Color("#C4623B")
	sky_material.ground_bottom_color = Color("#0B0E13")
	sky_material.ground_horizon_color = Color("#3A2C45")
	sky_material.sun_angle_max = 18.0
	sky_material.sun_curve = 0.12

	var sky := Sky.new()
	sky.sky_material = sky_material

	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 2.0
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 1.2
	environment.glow_enabled = true
	environment.glow_intensity = 0.9
	environment.glow_strength = 1.1
	environment.glow_bloom = 0.08
	environment.glow_hdr_threshold = 0.85
	environment.fog_enabled = true
	environment.fog_light_color = Color("#3A2C45")
	environment.fog_light_energy = 0.7
	environment.fog_density = 0.003
	environment.fog_sky_affect = 0.3

	var world_environment := WorldEnvironment.new()
	world_environment.name = "WorldEnvironment"
	world_environment.environment = environment
	add_child(world_environment)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-18.0, -35.0, 0.0)
	sun.light_color = Color("#FFB27A")
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	add_child(sun)

	# A cool, shadowless fill lifts the sides of buildings that face away from the sun.
	var fill := DirectionalLight3D.new()
	fill.name = "SkyFill"
	fill.rotation_degrees = Vector3(-28.0, 145.0, 0.0)
	fill.light_color = Color("#6C7FA8")
	fill.light_energy = 0.55
	fill.shadow_enabled = false
	add_child(fill)
