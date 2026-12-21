extends Node3D
## Composition root: builds the environment, city, player, HUD, and mission.

const PlayerScene := preload("res://scenes/player/player.tscn")
const NIGHT_SKY := preload("res://assets/third_party/polyhaven/shanghai_bund_1k.hdr")
const CityGeneratorScript := preload("res://scripts/world/city_generator.gd")
const WorldClockScript := preload("res://scripts/world/world_clock.gd")
const AmbientDirectorScript := preload("res://scripts/world/ambient_director.gd")
const AmbientEventsScript := preload("res://scripts/world/ambient_events.gd")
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
const ArrestPenaltyScript := preload("res://scripts/core/arrest_penalty.gd")
const PoliceDirectorScript := preload("res://scripts/ai/police_director.gd")
const HudScript := preload("res://scripts/ui/hud.gd")
const GuidedStartScript := preload("res://scripts/ui/guided_start.gd")
const PauseMenuScript := preload("res://scripts/ui/pause_menu.gd")
const MinimapScript := preload("res://scripts/ui/minimap.gd")
const MapScreenScript := preload("res://scripts/ui/map_screen.gd")
const JobLogScript := preload("res://scripts/ui/job_log.gd")
const PhoneScript := preload("res://scripts/ui/phone.gd")
const MissionCatalogScript := preload("res://scripts/missions/mission_catalog.gd")
const StoryDirectorScript := preload("res://scripts/story/story_director.gd")
const ShopMenuScript := preload("res://scripts/ui/shop_menu.gd")
const ContactBookScript := preload("res://scripts/world/contact_book.gd")
const StreetInteractorScript := preload("res://scripts/world/street_interactor.gd")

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

## Keep the 3D render buffer at or below true 1080p. A HiDPI window can
## otherwise render 2880×1620 for a 1920×1080 window (2.25x the pixels) and
## halve the frame rate for no visible gain. UI/canvas stays at native size.
const MAX_3D_PIXELS := 1920.0 * 1080.0
const MIN_3D_SCALE := 0.5

var police: PoliceDirector = null
var hud: HUD = null
var guided_start: GuidedStart = null
var player: PlayerController = null
var city: CityGenerator = null
var world_clock: WorldClock = null
var ambience: AmbientDirector = null
var ambient_events: AmbientEvents = null
var vehicle_garage: VehicleGarage = null
var delivery_job: DeliveryJob = null
var theft_job: TheftJob = null
var intimidation_job: IntimidationJob = null
var job_log: JobLog = null
var phone: Phone = null
var mission_catalog: MissionCatalog = null
var story_director: StoryDirector = null
var shop_menu: ShopMenu = null
var contact_book: ContactBook = null
var street_interactor: StreetInteractor = null
var _render_cap_size := Vector2.ZERO


## Debug captures and perf probes must never steal the user's keyboard or
## mouse. Launched with `--debug-isolated`, the window cannot take focus, mouse
## events pass through to the app underneath, and the scene tree stops
## listening for input entirely. Normal play (tools/run_game.sh) is untouched.
func _enter_tree() -> void:
	if "--debug-isolated" not in OS.get_cmdline_user_args():
		return
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH, true)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().root.gui_disable_input = true
	get_tree().root.set_process_input(false)
	get_tree().root.set_process_unhandled_input(false)
	# Tuck the debug window into the bottom-right corner so it cannot cover
	# the app the user is actually working in.
	var screen := DisplayServer.window_get_current_screen()
	var usable := DisplayServer.screen_get_usable_rect(screen)
	var window_size := DisplayServer.window_get_size()
	DisplayServer.window_set_position(Vector2i(
		maxi(usable.position.x, usable.position.x + usable.size.x - window_size.x - 24),
		maxi(usable.position.y, usable.position.y + usable.size.y - window_size.y - 24)
	))
	print("[Main] Debug input isolated")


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
	world_clock.attach_player(player)
	# Layered city beds follow the clock and weather, and schedule off-screen
	# sirens, horns, dogs, and construction clanks around the player.
	ambience = AmbientDirectorScript.new()
	ambience.name = "AmbientDirector"
	add_child(ambience)
	ambience.setup(player, world_clock)
	# Street-level incidents (a race, a mugging, a breakdown) are staged near
	# the player and resolve on their own. They are not missions and never
	# write to the save.
	ambient_events = AmbientEventsScript.new()
	ambient_events.name = "AmbientEvents"
	add_child(ambient_events)
	ambient_events.setup(player, city, world_clock)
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
	world_clock.attach_hud(hud)

	# Per-district heat, six foot patrols, a wanted-level pursuit fleet, arrests,
	# and a lockdown roadblock. The director only reacts to crimes and suspects.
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

	var arrest_penalty: ArrestPenalty = ArrestPenaltyScript.new()
	arrest_penalty.name = "ArrestPenalty"
	add_child(arrest_penalty)
	arrest_penalty.setup(player, hud, police)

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

	# Shared shop panel. Built lazily on first use and wired into every
	# walk-up service below.
	shop_menu = ShopMenuScript.new()
	shop_menu.name = "ShopMenu"
	add_child(shop_menu)
	shop_menu.setup(player)

	GameState.reset()

	var mission: MissionManager = MissionManagerScript.new()
	mission.name = "Mission"
	add_child(mission)
	mission.setup(player, hud, city)

	# First-run coach. It only activates for an explicit title New Game and
	# observes the player and First Job; it never changes either.
	guided_start = GuidedStartScript.new()
	guided_start.name = "GuidedStart"
	add_child(guided_start)
	guided_start.setup(player, mission)

	# Walk-up economy services near the safehouse plaza. They are added after
	# the mission so their interact handler runs first when the player is in
	# range, then consumes the event.
	var ammo_shop: ServicePoint = ServicePointScript.new()
	ammo_shop.name = "AmmoShop"
	ammo_shop.kind = ServicePoint.Kind.AMMO
	add_child(ammo_shop)
	ammo_shop.position = AMMO_SHOP_POSITION
	ammo_shop.setup(player, hud, null, shop_menu)

	# The used-car lot sells one persistent sedan. The manager owns ownership,
	# paint, and condition; the car itself returns to this lot on load.
	vehicle_garage = VehicleGarageScript.new()
	vehicle_garage.name = "VehicleGarage"
	add_child(vehicle_garage)
	vehicle_garage.setup(OWNED_CAR_POSITION, 0.0)

	var garage: ServicePoint = ServicePointScript.new()
	garage.name = "Garage"
	garage.kind = ServicePoint.Kind.GARAGE
	add_child(garage)
	garage.position = GARAGE_POSITION
	garage.setup(player, hud, vehicle_garage, shop_menu)

	var car_lot: ServicePoint = ServicePointScript.new()
	car_lot.name = "CarLot"
	car_lot.kind = ServicePoint.Kind.CAR_LOT
	add_child(car_lot)
	car_lot.position = CAR_LOT_POSITION
	car_lot.setup(player, hud, vehicle_garage, shop_menu)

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

	# The contact book listens to the mission and side-job signals, so it is
	# created after them and before the desk that displays its relationship
	# cards.
	contact_book = ContactBookScript.new()
	contact_book.name = "ContactBook"
	add_child(contact_book)
	contact_book.setup(mission, delivery_job, theft_job, intimidation_job)

	# Ordered authored contracts. The runner still owns the active definition;
	# the catalog owns unlock order and per-mission completion so the phone can
	# offer the next available contract without touching run state itself.
	mission_catalog = MissionCatalogScript.new()
	mission_catalog.name = "MissionCatalog"
	add_child(mission_catalog)
	mission_catalog.setup(mission)

	# Act 1 sits on top of the catalog: it listens to contract starts and
	# completions, narrates chapters, and pays the story reward once. It never
	# starts or completes a contract itself.
	story_director = StoryDirectorScript.new()
	story_director.name = "StoryDirector"
	add_child(story_director)
	story_director.setup(mission, mission_catalog, hud)

	# The contract desk reads the mission and all three side jobs. It is built
	# after them so its first refresh sees real run state.
	job_log = JobLogScript.new()
	job_log.name = "JobLog"
	add_child(job_log)
	job_log.setup(player, mission, contact_book)

	# The phone is a second read-only view over the contract desk, contact
	# book, and notification feed, plus the only place an authored contract is
	# accepted. It is built after the desk so opening it sees current run state.
	phone = PhoneScript.new()
	phone.name = "Phone"
	add_child(phone)
	phone.setup(player, job_log, contact_book, mission_catalog, story_director)

	# Benches and streetlights are batched per cell; one global interactor
	# queries those caches and yields to boards, services, and mission prompts.
	street_interactor = StreetInteractorScript.new()
	street_interactor.name = "StreetInteractor"
	add_child(street_interactor)
	street_interactor.setup(player, hud)

	_prune_decor_shadows()
	# The title screen loads this scene either for a new game or to restore the
	# save chosen with Continue. While a startup load is pending, autosaves
	# were suppressed during construction and the fresh chapter-open feed entry
	# is cleared before the restore so nothing from the blank session leaks in.
	var startup_slot := SaveManager.consume_startup_load()
	var fresh_start := SaveManager.consume_new_game_start()
	if startup_slot >= 0:
		GameState.notifications.clear()
		if not SaveManager.load_game(startup_slot):
			GameState.show_toast("Could not load the saved game")
	else:
		GameState.show_toast("Welcome to Nightfall City")
		if fresh_start and guided_start != null:
			guided_start.begin_if_eligible()
	print("[Main] Sodium ready")


## Holds the 3D buffer at 1080p even when the window is larger (a maximized
## HiDPI window otherwise multiplies the pixel cost). Re-applies on resize.
func _process(_delta: float) -> void:
	var texture := get_viewport().get_texture()
	if texture == null:
		return
	var render_size := texture.get_size()
	if render_size.x <= 0 or render_size == _render_cap_size:
		return
	_render_cap_size = render_size
	var pixels := float(render_size.x * render_size.y)
	var scale := clampf(
		sqrt(MAX_3D_PIXELS / maxf(pixels, 1.0)), MIN_3D_SCALE, 1.0
	)
	get_viewport().scaling_3d_scale = scale


## Small dressing around the spawn plaza (door panels, dummy limbs, boards,
## rails, crates) does not need its own shadow pass: the silhouette is under
## the player's feet. Large walls and roofs keep their authored shadows.
const DECOR_SHADOW_ROOTS := [
	"ServiceDriveway", "Safehouse", "TrainingDummy", "CoverDrill",
	"AmmoShop", "Garage", "CarLot", "CourierBoard", "ChopShop",
	"ShakedownBoard",
]


func _prune_decor_shadows() -> void:
	for root_name in DECOR_SHADOW_ROOTS:
		var root := get_node_or_null(root_name)
		if root == null:
			continue
		for raw in root.find_children("*", "MeshInstance3D", true, false):
			var mesh_instance := raw as MeshInstance3D
			if mesh_instance.mesh == null:
				continue
			var size := mesh_instance.mesh.get_aabb().size
			if maxf(size.x, maxf(size.y, size.z)) <= 2.5:
				mesh_instance.cast_shadow = (
					GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				)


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
	world_clock = WorldClockScript.new()
	world_clock.name = "WorldClock"
	add_child(world_clock)
	var sky := world_clock.build_sky(NIGHT_SKY)

	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.background_energy_multiplier = 0.58
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_sky_contribution = 1.0
	environment.ambient_light_energy = 0.58
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure = 0.98
	environment.tonemap_white = 1.05

	# A restrained bloom keeps practicals readable without turning every lit
	# window and wet patch into a smear. Screen-space reflections and SSIL are
	# deliberately off: both are noisy at this resolution and the wet-street
	# pass already supplies the reflected-sky look when rain arrives.
	environment.glow_enabled = true
	environment.glow_intensity = 0.34
	environment.glow_strength = 1.0
	environment.glow_bloom = 0.012
	environment.glow_hdr_threshold = 1.24
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN

	environment.ssao_enabled = true
	environment.ssao_radius = 1.7
	environment.ssao_intensity = 0.72
	environment.ssao_power = 1.15
	environment.ssao_detail = 0.32
	environment.ssao_horizon = 0.02
	environment.ssao_sharpness = 0.62
	environment.ssao_light_affect = 0.0

	environment.ssil_enabled = false
	environment.ssr_enabled = false

	environment.fog_enabled = true
	environment.fog_light_color = Color("#1B2434")
	environment.fog_light_energy = 0.45
	environment.fog_sun_scatter = 0.15
	environment.fog_density = 0.0012
	environment.fog_sky_affect = 0.10

	var world_environment := WorldEnvironment.new()
	world_environment.name = "WorldEnvironment"
	world_environment.environment = environment
	add_child(world_environment)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-14.0, -32.0, 0.0)
	sun.light_color = Color("#B9C9F2")
	sun.light_energy = 0.68
	sun.shadow_enabled = true
	# The moon key only needs crisp shadows around the player's block. At
	# 190 m the four-split atlas re-rendered most of the streamed city for
	# shadows the street lighting already hides; 90 m with two splits keeps
	# the near contact shadows and removes roughly two thirds of that pass.
	sun.directional_shadow_max_distance = 90.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.shadow_bias = 0.018
	sun.shadow_normal_bias = 0.9
	add_child(sun)

	# A cool, shadowless fill lifts the sides of buildings that face away from the sun.
	var fill := DirectionalLight3D.new()
	fill.name = "SkyFill"
	fill.rotation_degrees = Vector3(-28.0, 145.0, 0.0)
	fill.light_color = Color("#52698F")
	fill.light_energy = 0.28
	fill.shadow_enabled = false
	add_child(fill)

	world_clock.bind_environment(environment, sun, fill)
