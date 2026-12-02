extends Node3D
## Composition root: builds the environment, city, player, HUD, and mission.

const PlayerScene := preload("res://scenes/player/player.tscn")
const CityGeneratorScript := preload("res://scripts/world/city_generator.gd")
const SafehouseScript := preload("res://scripts/world/safehouse.gd")
const TrainingDummyScript := preload("res://scripts/combat/training_dummy.gd")
const CoverDrillScript := preload("res://scripts/combat/cover_drill.gd")
const MissionManagerScript := preload("res://scripts/missions/mission_manager.gd")
const DeathPenaltyScript := preload("res://scripts/core/death_penalty.gd")
const HudScript := preload("res://scripts/ui/hud.gd")
const PauseMenuScript := preload("res://scripts/ui/pause_menu.gd")
const MinimapScript := preload("res://scripts/ui/minimap.gd")
const MapScreenScript := preload("res://scripts/ui/map_screen.gd")

const SAFEHOUSE_POSITION := Vector3(0.0, 0.13, 36.0)
const TRAINING_DUMMY_POSITION := Vector3(7.0, 0.13, 36.0)
const COVER_DRILL_POSITION := Vector3(12.0, 0.13, 42.0)


func _ready() -> void:
	_setup_environment()

	var city: CityGenerator = CityGeneratorScript.new()
	city.name = "City"
	add_child(city)
	city.generate()

	var player: PlayerController = PlayerScene.instantiate() as PlayerController
	add_child(player)
	player.global_position = PlayerController.SPAWN_POSITION
	# Look east down the street so the first frame shows the city, not a wall.
	player.camera_rig.rotation.y = -PI * 0.5

	# Static block content is streamed per 128 m cell; the initial resident set
	# loads synchronously so the first frame is never empty.
	city.start_streaming(player)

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

	var hud: HUD = HudScript.new()
	hud.name = "HUD"
	add_child(hud)
	player.attach_hud(hud)
	hud.set_health(player.health)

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

	hud.toast("Welcome to Nightfall City")
	print("[Main] Nightfall City ready")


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
