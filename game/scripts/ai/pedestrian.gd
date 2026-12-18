class_name Pedestrian
extends CharacterBody3D
## Ambient pedestrian that walks the shared sidewalk graph.
##
## Routes are A* searches over [SidewalkGraph], so leaving a block always uses a
## painted crosswalk. Local steering walks around the player, nearby cars, and
## other walkers; cars are also solid to pedestrians, so a parked car can never
## be phased through. Each pedestrian owns a seeded RNG so a fixed city seed
## produces the same destinations and pauses every run.

enum State { WALK, IDLE, FLEE, GRABBED, THROWN, DOWN, DEFEATED }
## Why a walker is on the pavement. A commute crosses several blocks, an
## errand ends at a bench, shop doorway, park, or plaza, and a stroll is a
## short neighbourhood loop. The trip label lets debug overlays and tests see
## that a walker is actually going somewhere.
enum Trip { WANDER, COMMUTE, ERRAND }

const PLAYER_AVOID_RADIUS := 2.2
const CAR_AVOID_RADIUS := 3.0
const FAST_CAR_AVOID_RADIUS := 14.0
const PEOPLE_AVOID_RADIUS := 1.25
const MAX_AVOID_OFFSET := 0.8
## Corner pauses are seasoning, not the main event: a walker that stops at
## every node reads as a loop. Most of the life now happens at the destination.
const IDLE_CHANCE := 0.055
const ARRIVE_RADIUS := 0.45
const AVOID_REFRESH := 0.25
const CAR_COLLISION_MASK := 4 | 8
## Buildings live on their own bit so walkers collide with walls without
## snagging on curbs or slabs. The collision shape is 1.2 m tall and floats at
## sidewalk height, so layer 1 would catch the curb lip on every crossing.
const BUILDING_LAYER := 64
const WALK_MASK := CAR_COLLISION_MASK | BUILDING_LAYER
const FLOOR_HEIGHT_RATE := 1.2
const MAX_HEALTH := 30.0
const THROWN_DAMAGE := 8.0
const FLEE_SPEED := 3.8
const FLEE_TIME := 4.5
const DOWN_TIME := 1.2
const RESPAWN_TIME := 8.0
const HIT_FLASH_TIME := 0.18
const THROW_GRAVITY := 22.0
const SOLID_MASK := 1 | WALK_MASK
const WEAPON_PANIC_RADIUS := 11.0
const MIN_ROUTE_DISTANCE := 24.0
const MAX_ROUTE_DISTANCE := 250.0
## Commuters travel across the district; strollers keep to a few blocks.
const COMMUTE_MIN_DISTANCE := 80.0
const COMMUTE_MAX_DISTANCE := 240.0
const STROLL_MIN_DISTANCE := 26.0
const STROLL_MAX_DISTANCE := 72.0
## Errand anchors are picked from real city furniture, not graph corners.
const ERRAND_CHANCE := 0.34
const ERRAND_MIN_DISTANCE := 30.0
const ERRAND_MAX_DISTANCE := 165.0

## Realistic crowd assets. Every tevy civilian shares the same 55-bone rig and
## locomotion clips, so variants cost only their skinned meshes. LOD2 is cheap
## enough to live on every walker; LOD1 is created lazily for the walkers close
## to the camera so the foreground crowd keeps a clean silhouette.
const WALKER_CASUAL_LOD1 := preload(
	"res://assets/third_party/tevy/casual_walker/lod1.glb"
)
const WALKER_CASUAL_LOD2 := preload(
	"res://assets/third_party/tevy/casual_walker/lod2.glb"
)
const WALKER_HIKER_LOD1 := preload(
	"res://assets/third_party/tevy/hiker/lod1.glb"
)
const WALKER_HIKER_LOD2 := preload(
	"res://assets/third_party/tevy/hiker/lod2.glb"
)
const WALKER_WORKER_LOD1 := preload(
	"res://assets/third_party/tevy/road-worker/lod1.glb"
)
const WALKER_WORKER_LOD2 := preload(
	"res://assets/third_party/tevy/road-worker/lod2.glb"
)
const WALKER_MARSHAL_LOD1 := preload(
	"res://assets/third_party/tevy/race-marshal/lod1.glb"
)
const WALKER_MARSHAL_LOD2 := preload(
	"res://assets/third_party/tevy/race-marshal/lod2.glb"
)
const WALKER_DOG_LOD1 := preload(
	"res://assets/third_party/tevy/dog-walker/lod1.glb"
)
const WALKER_DOG_LOD2 := preload(
	"res://assets/third_party/tevy/dog-walker/lod2.glb"
)
const WALKER_VARIANTS := [
	{"label": "casual", "lod1": WALKER_CASUAL_LOD1, "lod2": WALKER_CASUAL_LOD2},
	{"label": "hiker", "lod1": WALKER_HIKER_LOD1, "lod2": WALKER_HIKER_LOD2},
	{"label": "worker", "lod1": WALKER_WORKER_LOD1, "lod2": WALKER_WORKER_LOD2},
	{"label": "marshal", "lod1": WALKER_MARSHAL_LOD1, "lod2": WALKER_MARSHAL_LOD2},
	{"label": "dog", "lod1": WALKER_DOG_LOD1, "lod2": WALKER_DOG_LOD2},
]
const WALKER_NEAR_DISTANCE := 28.0
const WALKER_FAR_DISTANCE := 36.0
const WALKER_LOD_INTERVAL := 0.25
const WALKER_WALK_METRES_PER_SECOND := 1.35
## The walker root tracks slab height at 1.2 m/s, so a curb step briefly leaves
## the feet under the raised slab. This upward-only visual offset closes that
## gap without ever dropping a body through the pavement.
const GROUND_LIFT_RATE := 3.0
## The imported crowd has no run clip. A faster walk cycle plus a small
## forward lean sells a flee without playing the clip at an absurd rate.
const WALKER_RUN_MAX_SCALE := 1.85
const WALKER_RUN_LEAN := 0.11
const WALKER_HIT_LEAN := -0.08

const SKIN_COLORS := [
	Color(0.70, 0.54, 0.43),
	Color(0.55, 0.39, 0.29),
	Color(0.42, 0.29, 0.22),
	Color(0.80, 0.63, 0.50),
]
const TROUSER_COLORS := [
	Color(0.12, 0.14, 0.20),
	Color(0.20, 0.20, 0.23),
	Color(0.28, 0.25, 0.21),
	Color(0.15, 0.19, 0.23),
]
const HAIR_COLORS := [
	Color(0.05, 0.04, 0.04),
	Color(0.14, 0.09, 0.06),
	Color(0.30, 0.19, 0.11),
	Color(0.07, 0.07, 0.08),
]

var graph: SidewalkGraph = null
var city: CityGenerator = null
var walk_speed := 1.4
var idle_chance := IDLE_CHANCE
## Current secondary idle activity and the blend used by the pose modifier.
var activity := PedestrianActivity.Kind.NONE
var activity_label := "none"
## Sampled from the world clock. Rush hour, nightlife, and rain are expressed
## as multipliers so the authored walk speed and idle chance stay readable.
var schedule_speed_scale := 1.0
var schedule_idle_scale := 1.0
var jacket_color := Color(0.2, 0.24, 0.32)
var display_name := "Civilian"
var current_node := -1
var path: Array[int] = []
var path_index := 0
var state := State.WALK
var crossings_made := 0
var avoidance_offset := Vector3.ZERO
var health := MAX_HEALTH
var hit_count := 0
var defeats := 0
## A carjacked driver slides from the seat to the door before the flee state
## takes over, so the exit reads as a person stepping out instead of a body
## teleporting onto the road.
var _emerge_time := 0.0
var _emerge_duration := 0.0
var _emerge_from := Vector3.ZERO
var _emerge_to := Vector3.ZERO

var _rng := RandomNumberGenerator.new()
var _schedule_clock: WorldClock = null
var _schedule_timer := 0.0
var _idle_time := 0.0
var _idle_yaw := 0.0
var _activity_blend := 0.0
var _activity_time := 0.0
var _activity_offset := Vector3.ZERO
var _activity_offset_target := Vector3.ZERO
var _activity_count := 0
var _seeking_shelter := false
var _shelter_node := -1
var _shelter_point := Vector3.ZERO
## Off-graph targets (a bench seat or a sheltered doorway) need a short local
## walk after the sidewalk route ends. The pending fields let the walker enter
## the idle only after it has actually reached the furniture.
var _local_target := Vector3.ZERO
var _pending_activity := PedestrianActivity.Kind.NONE
var _pending_idle_time := 0.0
var _pending_bench: Dictionary = {}
var _prop_nodes: Dictionary = {}
var _avoid_timer := 0.0
var _avoid_phase := 0.0
var _nearby_cars: Array[Node3D] = []
var _nearby_people: Array[Node3D] = []
var _player: Node3D = null
var _visual: Node3D = null
var _body_material: StandardMaterial3D = null
var _flash_materials: Array[StandardMaterial3D] = []
var _collision: CollisionShape3D = null
var _head: Node3D = null
var _hair: Node3D = null
var _leg_l: Node3D = null
var _leg_r: Node3D = null
var _knee_l: Node3D = null
var _knee_r: Node3D = null
var _arm_l: Node3D = null
var _arm_r: Node3D = null
var _panic_label: Label3D = null
var _flash := 0.0
var _flee_time := 0.0
var _flee_tangent := Vector3.ZERO
var _flee_slide_time := 0.0
var _threat_position := Vector3.ZERO
var _down_time := 0.0
var _respawn_time := 0.0
var _anim_phase := 0.0
var _anim_amount := 0.0
var _anim_clock := 0.0
var _anim_state := CharacterAnimState.new()
var _reaction_timer := 0.0
var _last_destination := -1
## Active trip plan. `trip_kind` is public so the debug overlay and the
## acceptance suite can verify that walkers cross blocks toward real places.
var trip_kind := Trip.WANDER
var trip_label := "walk"
var _heading := Vector3.ZERO
var _last_trip_was_errand := false
var _trip_anchor := Vector3.ZERO
var _trip_activity := PedestrianActivity.Kind.NONE
var _trip_bench: Dictionary = {}
var _trip_idle := 0.0
## Errands can carry a prop and a fixed facing (window shoppers and staff on a
## break), and a cart vendor keeps the post it was spawned at.
var _trip_yaw := NAN
var _carry_prop := ""
var _pending_yaw := NAN
var _vendor_duty := false
var _vendor_staff := Vector3.ZERO
var _vendor_yaw := 0.0
var _vendor_stall: Dictionary = {}
## Temporary fixed post used by ambient scenes (a mugging victim, a stranded
## driver). Cleared by release_post(), panic, or death so the walker rejoins
## the normal crowd afterwards.
var _post_duty := false
var _post_yaw := 0.0
var _post_kind := PedestrianActivity.Kind.NONE
var _walker_variant_override := -1
var _population_active := true
var _population_visible := true
## Test seam: a pedestrian placed by the debug helpers stays simulated even if
## the crowd manager would otherwise sleep or recycle it.
var _lod_debug_hold := false

var _walker_variant_index := 0
var _walker_lod2: Node3D = null
var _walker_lod1: Node3D = null
var _walker_anim_lod2: AnimationPlayer = null
var _walker_anim_lod1: AnimationPlayer = null
var _walker_active_anim: AnimationPlayer = null
var _walker_skeleton_lod2: Skeleton3D = null
var _walker_skeleton_lod1: Skeleton3D = null
var _pose_lod2: PedestrianPoseModifier = null
var _pose_lod1: PedestrianPoseModifier = null
var _walker_near := false
var _walker_paused := false
var _walker_clip := ""
var _walker_walk_offset := 0.0
var _walker_lift := 0.0
var _walker_lean := 0.0
var _fall := FallReaction.new()
var _walker_lod_timer := 0.0
var _walker_scale := 1.0
var _walker_materials: Array[StandardMaterial3D] = []


func setup(
	graph_ref: SidewalkGraph,
	start_node: int,
	speed: float,
	color: Color,
	seed_value: int,
	city_ref: CityGenerator = null
) -> void:
	graph = graph_ref
	current_node = start_node
	walk_speed = speed
	jacket_color = color
	city = city_ref
	_rng.seed = seed_value
	_avoid_phase = float(abs(seed_value) % 7) * 0.01
	if graph != null:
		position = graph.point(start_node)


## Places a walker permanently behind a cart. The vendor occupies a seat in the
## same crowd pool as every other walker, but `can_recycle` keeps it from being
## teleported away from the post when the player leaves the district.
func setup_vendor(
	graph_ref: SidewalkGraph,
	stall: Dictionary,
	seed_value: int,
	city_ref: CityGenerator = null
) -> void:
	var staff: Vector3 = stall["staff"]
	graph = graph_ref
	city = city_ref
	walk_speed = 1.35
	jacket_color = Color(0.24, 0.27, 0.30)
	_rng.seed = seed_value
	_avoid_phase = float(abs(seed_value) % 7) * 0.01
	_vendor_duty = true
	_vendor_stall = stall
	_vendor_staff = staff
	_vendor_yaw = float(stall.get("staff_yaw", 0.0))
	# Casual and hiker variants only: a race marshal or road worker in a hard
	# hat behind a snack cart would read as a mistake.
	_walker_variant_override = 1 if (seed_value & 1) != 0 else 0
	position = staff
	rotation.y = _vendor_yaw
	if graph != null:
		current_node = graph.nearest_node(staff)
	# The post is entered from `_ready`, where the walker is in the tree.


## Places a walker on a temporary fixed post at an arbitrary sidewalk point.
## Ambient scenes stage a mugging victim and a stranded driver where the scene
## needs them, not on a graph corner, so this overrides the nearest-node snap
## from [method setup] and holds the idle pose until [method release_post].
func setup_post(
	graph_ref: SidewalkGraph,
	point: Vector3,
	yaw: float,
	activity_kind: int,
	seed_value: int,
	color: Color,
	city_ref: CityGenerator = null
) -> void:
	setup(
		graph_ref,
		graph_ref.nearest_node(point) if graph_ref != null else -1,
		1.35,
		color,
		seed_value,
		city_ref
	)
	position = point
	rotation.y = yaw
	_post_duty = true
	_post_yaw = yaw
	_post_kind = activity_kind
	# Staged scenes read best in plain clothes: never roll the worker, marshal,
	# or dog variants for a mugging victim, mugger, or stranded driver.
	_walker_variant_override = 0 if (seed_value & 1) == 0 else 1


func is_on_post() -> bool:
	return _post_duty


## Ends a temporary post. The next idle tick picks a normal destination, so a
## released walker walks away instead of standing frozen.
func release_post() -> void:
	if not _post_duty:
		return
	_post_duty = false
	state = State.IDLE
	_idle_time = 0.0


## Enters the staged pose from `_ready`, after the visual and collision are
## built. A small random activity phase keeps two posted walkers from breathing
## in lockstep.
func _enter_post() -> void:
	_activity_time = _rng.randf_range(0.0, 5.0)
	rotation.y = _post_yaw
	_enter_idle(_post_kind, 1.0e9, 0.0, {}, _post_yaw)


func _enter_vendor_post() -> void:
	state = State.IDLE
	_idle_time = 1.0e9
	_activity_time = _rng.randf_range(0.0, 12.0)
	rotation.y = _vendor_yaw
	_enter_idle(PedestrianActivity.Kind.VENDOR, _idle_time, 0.0, {}, _vendor_yaw)


func _ready() -> void:
	add_to_group("pedestrians")
	add_to_group("melee_targets")
	collision_layer = 16
	# Cars are solid to pedestrians. Pedestrians are not in the traffic or
	# player masks, so they never block a car or the player; they only steer
	# around both. The mask widens while thrown or fleeing so bodies stop at
	# walls instead of passing through them.
	collision_mask = WALK_MASK
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	_build_visual()
	_build_collision()
	if _vendor_duty:
		_enter_vendor_post()
	elif _post_duty:
		_enter_post()
	elif graph != null and current_node >= 0:
		_choose_destination()


func _build_visual() -> void:
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)

	var look_rng := RandomNumberGenerator.new()
	look_rng.seed = _rng.seed ^ 0x5F3759DF
	var skin_color: Color = SKIN_COLORS[look_rng.randi_range(0, SKIN_COLORS.size() - 1)]
	var trouser_color: Color = TROUSER_COLORS[look_rng.randi_range(0, TROUSER_COLORS.size() - 1)]
	var hair_color: Color = HAIR_COLORS[look_rng.randi_range(0, HAIR_COLORS.size() - 1)]

	var coat := StandardMaterial3D.new()
	coat.albedo_color = jacket_color
	coat.roughness = 0.9
	coat.emission_enabled = true
	coat.emission = Color(1.0, 0.92, 0.7)
	coat.emission_energy_multiplier = 0.0
	_body_material = coat
	_flash_materials.append(coat)

	var accent := StandardMaterial3D.new()
	accent.albedo_color = jacket_color.darkened(0.28)
	accent.roughness = 0.92

	var trousers := StandardMaterial3D.new()
	trousers.albedo_color = trouser_color
	trousers.roughness = 0.92

	var skin := StandardMaterial3D.new()
	skin.albedo_color = skin_color
	skin.roughness = 0.82

	var hair_material := StandardMaterial3D.new()
	hair_material.albedo_color = hair_color
	hair_material.roughness = 0.95

	var shoe_material := StandardMaterial3D.new()
	shoe_material.albedo_color = Color(0.06, 0.06, 0.07)
	shoe_material.roughness = 0.9

	var hips := MeshInstance3D.new()
	var hips_mesh := BoxMesh.new()
	hips_mesh.size = Vector3(0.34, 0.14, 0.24)
	hips.mesh = hips_mesh
	hips.material_override = trousers
	hips.position.y = 0.78
	_visual.add_child(hips)

	var torso := MeshInstance3D.new()
	var torso_mesh := CapsuleMesh.new()
	torso_mesh.radius = 0.245
	torso_mesh.height = 0.64
	torso.mesh = torso_mesh
	torso.material_override = coat
	torso.position.y = 0.99
	_visual.add_child(torso)

	var collar := MeshInstance3D.new()
	var collar_mesh := BoxMesh.new()
	collar_mesh.size = Vector3(0.30, 0.06, 0.24)
	collar.mesh = collar_mesh
	collar.material_override = accent
	collar.position.y = 1.27
	_visual.add_child(collar)

	_head = Node3D.new()
	_head.name = "HeadPivot"
	_head.position.y = 1.35
	_visual.add_child(_head)

	var head_mesh_instance := MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.185
	head_mesh.height = 0.37
	head_mesh_instance.mesh = head_mesh
	head_mesh_instance.material_override = skin
	_head.add_child(head_mesh_instance)

	var face := MeshInstance3D.new()
	var face_mesh := BoxMesh.new()
	face_mesh.size = Vector3(0.13, 0.035, 0.03)
	face.mesh = face_mesh
	face.material_override = shoe_material
	face.position = Vector3(0.0, 0.0, -0.178)
	_head.add_child(face)

	for side in [-1.0, 1.0]:
		var eye := MeshInstance3D.new()
		var eye_mesh := SphereMesh.new()
		eye_mesh.radius = 0.016
		eye_mesh.height = 0.032
		eye.mesh = eye_mesh
		eye.material_override = shoe_material
		eye.position = Vector3(0.055 * side, 0.035, -0.181)
		_head.add_child(eye)

	_hair = MeshInstance3D.new()
	var hair_mesh := SphereMesh.new()
	hair_mesh.radius = 0.192
	hair_mesh.height = 0.384
	_hair.mesh = hair_mesh
	_hair.material_override = hair_material
	_hair.position.y = 0.055
	_hair.scale = Vector3(1.01, 0.60, 1.01)
	_head.add_child(_hair)

	if look_rng.randf() < 0.30:
		var hat_material := StandardMaterial3D.new()
		hat_material.albedo_color = jacket_color.lightened(0.12)
		hat_material.roughness = 0.9
		var hat := MeshInstance3D.new()
		var hat_mesh := CylinderMesh.new()
		hat_mesh.top_radius = 0.18
		hat_mesh.bottom_radius = 0.19
		hat_mesh.height = 0.12
		hat.mesh = hat_mesh
		hat.material_override = hat_material
		hat.position.y = 0.12
		_head.add_child(hat)
		var brim := MeshInstance3D.new()
		var brim_mesh := CylinderMesh.new()
		brim_mesh.top_radius = 0.26
		brim_mesh.bottom_radius = 0.26
		brim_mesh.height = 0.022
		brim.mesh = brim_mesh
		brim.material_override = hat_material
		brim.position.y = 0.065
		_head.add_child(brim)

	_arm_l = _build_arm(-1.0, coat, skin)
	_arm_r = _build_arm(1.0, coat, skin)
	_leg_l = _build_leg(-1.0, trousers, shoe_material)
	_leg_r = _build_leg(1.0, trousers, shoe_material)

	if look_rng.randf() < 0.24:
		var bag := MeshInstance3D.new()
		var bag_mesh := BoxMesh.new()
		bag_mesh.size = Vector3(0.30, 0.36, 0.16)
		bag.mesh = bag_mesh
		var bag_material := StandardMaterial3D.new()
		bag_material.albedo_color = Color(0.16, 0.14, 0.12)
		bag_material.roughness = 0.9
		bag.material_override = bag_material
		bag.position = Vector3(0.0, 1.00, 0.21)
		_visual.add_child(bag)

	# The low-poly capsules remain as a hidden animation proxy. The smoke suite
	# asserts the named pivots exist and swing, while the renderable crowd uses
	# the shared CC0 walker from here on.
	for proxy_mesh in _visual.find_children("*", "MeshInstance3D", true, false):
		(proxy_mesh as MeshInstance3D).visible = false
	_build_realistic_walker()


func _build_arm(side: float, coat: StandardMaterial3D, skin: StandardMaterial3D) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = "ArmPivotL" if side < 0.0 else "ArmPivotR"
	pivot.position = Vector3(0.285 * side, 1.20, 0.0)
	_visual.add_child(pivot)
	var arm := MeshInstance3D.new()
	var arm_mesh := CapsuleMesh.new()
	arm_mesh.radius = 0.066
	arm_mesh.height = 0.36
	arm.mesh = arm_mesh
	arm.material_override = coat
	arm.position.y = -0.18
	pivot.add_child(arm)
	var hand := MeshInstance3D.new()
	var hand_mesh := SphereMesh.new()
	hand_mesh.radius = 0.068
	hand_mesh.height = 0.136
	hand.mesh = hand_mesh
	hand.material_override = skin
	hand.position.y = -0.37
	pivot.add_child(hand)
	return pivot


func _build_leg(
	side: float,
	trousers: StandardMaterial3D,
	shoe_material: StandardMaterial3D
) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = "LegPivotL" if side < 0.0 else "LegPivotR"
	pivot.position = Vector3(0.105 * side, 0.78, 0.0)
	_visual.add_child(pivot)
	var thigh := MeshInstance3D.new()
	var thigh_mesh := CapsuleMesh.new()
	thigh_mesh.radius = 0.086
	thigh_mesh.height = 0.34
	thigh.mesh = thigh_mesh
	thigh.material_override = trousers
	thigh.position.y = -0.16
	pivot.add_child(thigh)
	var knee := Node3D.new()
	knee.name = "KneeL" if side < 0.0 else "KneeR"
	knee.position.y = -0.35
	pivot.add_child(knee)
	var shin := MeshInstance3D.new()
	var shin_mesh := CapsuleMesh.new()
	shin_mesh.radius = 0.070
	shin_mesh.height = 0.30
	shin.mesh = shin_mesh
	shin.material_override = trousers
	shin.position.y = -0.15
	knee.add_child(shin)
	var shoe := MeshInstance3D.new()
	var shoe_mesh := BoxMesh.new()
	shoe_mesh.size = Vector3(0.13, 0.075, 0.23)
	shoe.mesh = shoe_mesh
	shoe.material_override = shoe_material
	shoe.position = Vector3(0.0, -0.33, -0.035)
	knee.add_child(shoe)
	if side < 0.0:
		_knee_l = knee
	else:
		_knee_r = knee
	return pivot


func _build_collision() -> void:
	# Match the visible walker, whose eye line sits at 1.59 m before the
	# per-walker scale roll. A short proxy let upper-body and head shots pass
	# over pedestrians while the camera was aimed at their chest.
	_collision = CollisionShape3D.new()
	_collision.name = "Collision"
	var shape := CapsuleShape3D.new()
	shape.radius = 0.3
	shape.height = 1.8
	_collision.shape = shape
	_collision.position.y = 0.9
	add_child(_collision)


## Installs the cheap realistic walker on every pedestrian. The source faces
## +Z while the navigation code treats -Z as forward, so the model is yawed.
func _build_realistic_walker() -> void:
	var look_rng := RandomNumberGenerator.new()
	look_rng.seed = _rng.seed ^ 0x2C1B3C6D
	_walker_scale = look_rng.randf_range(0.94, 1.04)
	if _walker_variant_override >= 0:
		_walker_variant_index = _walker_variant_override
	else:
		_walker_variant_index = look_rng.randi_range(0, WALKER_VARIANTS.size() - 1)
	_walker_walk_offset = look_rng.randf()

	_walker_lod2 = (
		WALKER_VARIANTS[_walker_variant_index]["lod2"] as PackedScene
	).instantiate() as Node3D
	if _walker_lod2 == null:
		return
	_walker_lod2.name = "WalkerLOD2"
	_walker_lod2.rotation.y = PI
	_walker_lod2.scale = Vector3.ONE * _walker_scale
	_visual.add_child(_walker_lod2)
	_tint_walker_model(_walker_lod2, look_rng, false)
	_walker_anim_lod2 = _walker_lod2.find_child(
		"AnimationPlayer", true, false
	) as AnimationPlayer
	WalkerClips.configure(_walker_anim_lod2)
	_walker_skeleton_lod2 = _walker_lod2.find_child(
		"Skeleton3D", true, false
	) as Skeleton3D
	if _walker_skeleton_lod2 != null:
		_pose_lod2 = PedestrianPoseModifier.new()
		_pose_lod2.name = "ActivityPose"
		# A staged post (mugging victim, stranded driver) can be visible from
		# beyond the LOD1 switch before the player ever walks close, so its
		# distant pose runs from the first frame. Ordinary walkers wait for the
		# normal near/far switch; the modifier early-outs while weight is zero.
		_pose_lod2.active = _post_duty
		_walker_skeleton_lod2.add_child(_pose_lod2)
	_walker_active_anim = _walker_anim_lod2
	_walker_clip = "idle"
	if _walker_anim_lod2 != null:
		_walker_anim_lod2.play(_walker_clip, 0.0)
		_walker_anim_lod2.seek(_walker_walk_offset * 5.03, true)
		_walker_anim_lod2.speed_scale = 1.0


## LOD1 is only created when this walker first comes near the camera. Both LODs
## share the same skeleton and clips, so switching keeps the current pose time.
func _ensure_walker_lod1() -> void:
	if _walker_lod1 != null:
		return
	_walker_lod1 = (
		WALKER_VARIANTS[_walker_variant_index]["lod1"] as PackedScene
	).instantiate() as Node3D
	if _walker_lod1 == null:
		return
	_walker_lod1.name = "WalkerLOD1"
	_walker_lod1.rotation.y = PI
	_walker_lod1.scale = Vector3.ONE * _walker_scale
	_visual.add_child(_walker_lod1)
	var look_rng := RandomNumberGenerator.new()
	look_rng.seed = _rng.seed ^ 0x51A7B4E3
	_tint_walker_model(_walker_lod1, look_rng, true)
	_walker_anim_lod1 = _walker_lod1.find_child(
		"AnimationPlayer", true, false
	) as AnimationPlayer
	WalkerClips.configure(_walker_anim_lod1)
	_walker_skeleton_lod1 = _walker_lod1.find_child(
		"Skeleton3D", true, false
	) as Skeleton3D
	if _walker_skeleton_lod1 != null:
		_pose_lod1 = PedestrianPoseModifier.new()
		_pose_lod1.name = "ActivityPose"
		_pose_lod1.active = false
		_walker_skeleton_lod1.add_child(_pose_lod1)
	_walker_lod1.visible = false


func _tint_walker_model(
	model: Node3D,
	rng: RandomNumberGenerator,
	cast_shadow: bool
) -> void:
	# A light multiply tint keeps the baked clothing/skin texture intact while
	# breaking up the crowd. It never washes the character out to a flat colour.
	var tint_strength := rng.randf_range(0.04, 0.16)
	var tint := Color.WHITE.lerp(jacket_color.lightened(0.30), tint_strength)
	tint = tint.lerp(Color.WHITE, 0.22)
	tint.a = 1.0
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		mesh_instance.cast_shadow = (
			GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if cast_shadow
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)
		for surface in mesh_instance.mesh.get_surface_count():
			var source := mesh_instance.get_active_material(surface)
			if source is not StandardMaterial3D:
				continue
			var material := source.duplicate() as StandardMaterial3D
			material.albedo_color = tint
			material.emission_enabled = true
			material.emission = Color(1.0, 0.88, 0.68)
			material.emission_energy_multiplier = 0.0
			mesh_instance.set_surface_override_material(surface, material)
			_walker_materials.append(material)
			_flash_materials.append(material)


func _set_walker_near(near: bool) -> void:
	if _walker_near == near:
		return
	if near:
		_ensure_walker_lod1()
	var use_lod1 := near and _walker_lod1 != null
	var old_anim := _walker_active_anim
	var pose_time := 0.0
	var speed_scale := 1.0
	var clip := _walker_clip if _walker_clip != "" else "idle"
	if old_anim != null:
		pose_time = old_anim.current_animation_position
		speed_scale = old_anim.speed_scale
		old_anim.pause()
	_walker_near = use_lod1
	if _walker_lod2 != null:
		_walker_lod2.visible = not use_lod1
	if _walker_lod1 != null:
		_walker_lod1.visible = use_lod1
	if _pose_lod2 != null:
		_pose_lod2.active = not use_lod1
	if _pose_lod1 != null:
		_pose_lod1.active = use_lod1
	_walker_active_anim = _walker_anim_lod1 if use_lod1 else _walker_anim_lod2
	if _walker_active_anim != null:
		_walker_active_anim.play(clip, 0.05)
		_walker_active_anim.seek(pose_time, true)
		_walker_active_anim.speed_scale = speed_scale
	_walker_paused = false


func _pause_walker(should_pause: bool) -> void:
	if _walker_active_anim == null or _walker_paused == should_pause:
		return
	_walker_paused = should_pause
	if should_pause:
		_walker_active_anim.pause()
	else:
		_walker_active_anim.play()


## Speed-matched locomotion plus a distance LOD swap. The hidden procedural rig
## still updates so the existing smoke contract keeps seeing its walk cycle.
func _tick_realistic_walker(delta: float) -> void:
	if _walker_lod2 == null:
		return
	_fall.tick(delta)
	var frozen := (
		state == State.DOWN
		or state == State.DEFEATED
		or state == State.GRABBED
		or state == State.THROWN
	)
	var speed := Vector2(velocity.x, velocity.z).length()
	_anim_state.update(
		delta,
		speed,
		false,
		state == State.THROWN or _flash > 0.2,
		state == State.DEFEATED
	)
	_apply_walker_lean(delta, frozen)
	var lift_target := 0.0
	if not frozen and graph != null:
		lift_target = FootGrounding.ground_lift(
			global_position.y,
			graph.sidewalk_height(global_position)
		)
	_walker_lift = move_toward(
		_walker_lift, lift_target, GROUND_LIFT_RATE * delta
	)
	if _walker_lod2 != null:
		_walker_lod2.position = Vector3(
			_activity_offset.x, _walker_lift + _activity_offset.y, _activity_offset.z
		)
	if _walker_lod1 != null:
		_walker_lod1.position = Vector3(
			_activity_offset.x, _walker_lift + _activity_offset.y, _activity_offset.z
		)
	if frozen or not _population_visible or not _population_active:
		_pause_walker(true)
		return
	_pause_walker(false)

	_walker_lod_timer -= delta
	if _walker_lod_timer <= 0.0:
		_walker_lod_timer = WALKER_LOD_INTERVAL
		var camera := get_viewport().get_camera_3d()
		var distance := 1.0e9
		if camera != null:
			distance = camera.global_position.distance_to(global_position)
		if not _walker_near and distance < WALKER_NEAR_DISTANCE:
			_set_walker_near(true)
		elif _walker_near and distance > WALKER_FAR_DISTANCE:
			_set_walker_near(false)

	var moving := _anim_state.is_moving()
	var clip := "walk" if moving else "idle"
	var anim := _walker_active_anim
	if anim == null:
		return
	if clip != _walker_clip:
		_walker_clip = clip
		anim.play(clip, 0.22)
		anim.seek(_walker_walk_offset * (1.03 if clip == "walk" else 5.03), true)
	anim.speed_scale = (
		CharacterAnimState.speed_scale(
			speed,
			WALKER_WALK_METRES_PER_SECOND,
			0.62,
			WALKER_RUN_MAX_SCALE if _anim_state.is_running() else 1.55
		)
		if moving
		else 1.0
	)


## The model root leans into a run and rocks back on an impact. A knockdown
## composes its directional fall with that lean on the same pivot, so the body
## never snaps between an authored fall and the walk cycle.
func _apply_walker_lean(delta: float, frozen: bool) -> void:
	if _visual == null:
		return
	var target := 0.0
	if not frozen and _population_visible:
		target = (
			WALKER_RUN_LEAN * _anim_state.run_blend
			+ WALKER_HIT_LEAN * _anim_state.hit_blend
		)
	var blend := 1.0 - exp(-12.0 * delta)
	_walker_lean = lerpf(_walker_lean, target, blend)
	_visual.quaternion = _fall.quaternion() * Quaternion(
		Vector3.RIGHT, _walker_lean
	)
	_visual.position.y = _fall.lift


## Read helpers for the acceptance suite and the debug overlay.
func animation_state_name() -> String:
	return _anim_state.state_name()


func animation_locomotion_name() -> String:
	return _anim_state.locomotion_name()


func animation_speed_scale() -> float:
	return _walker_active_anim.speed_scale if _walker_active_anim != null else 1.0


## Upward visual correction applied to the realistic walker on a delayed curb
## step. Zero means the root and slab agree.
func ground_lift() -> float:
	return _walker_lift


## Current authored fall angle in radians. Zero is upright, 1.47 is grounded.
func fall_angle() -> float:
	return _fall.angle


## Convert a world-space impulse into the body's local fall direction.
func _local_knockdown(impulse: Vector3) -> Vector3:
	var local := global_basis.inverse() * impulse
	local.y = 0.0
	if local.length_squared() < 0.000001:
		local = Vector3.FORWARD
	return local.normalized()


func _physics_process(delta: float) -> void:
	_tick_flash(delta)
	if _emerge_time > 0.0:
		_emerge_time = maxf(0.0, _emerge_time - delta)
		var progress := 1.0 - _emerge_time / maxf(_emerge_duration, 0.001)
		global_position = _emerge_from.lerp(
			_emerge_to, smoothstep(0.0, 1.0, progress)
		)
		velocity = Vector3.ZERO
		_animate_visual(delta)
		_tick_realistic_walker(delta)
		return
	_tick_schedule(delta)
	_tick_realistic_activity(delta)
	_animate_visual(delta)
	_tick_realistic_walker(delta)
	if state == State.WALK or state == State.IDLE:
		_tick_reactions(delta)
	if state == State.DEFEATED:
		_tick_defeated(delta)
		return
	if state == State.GRABBED:
		return
	if state == State.THROWN:
		_tick_thrown(delta)
		return
	if state == State.DOWN:
		_tick_down(delta)
		return
	if state == State.FLEE:
		_tick_flee(delta)
		return
	if graph == null:
		return

	if state == State.IDLE:
		_tick_idle(delta)
		return

	if _local_target != Vector3.ZERO:
		_tick_local_approach(delta)
		return

	if path.is_empty() or path_index >= path.size():
		_choose_destination()
		if path.is_empty():
			return

	var target := graph.point(path[path_index])
	var to_target := target - global_position
	to_target.y = 0.0
	if to_target.length() <= ARRIVE_RADIUS:
		_arrive_at_node()
		return

	var desired := to_target.normalized()
	avoidance_offset = _compute_avoidance(desired, delta)
	var direction := desired
	if avoidance_offset.length_squared() > 0.0001:
		direction = (desired + avoidance_offset).normalized()

	var speed := walk_speed * schedule_speed_scale
	if avoidance_offset.length() > 0.05:
		speed *= 0.85
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	velocity.y = 0.0
	move_and_slide()
	global_position.y = move_toward(
		global_position.y,
		graph.sidewalk_height(global_position),
		FLOOR_HEIGHT_RATE * delta
	)
	if direction.length_squared() > 0.001:
		rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), 8.0 * delta)


## Time-and-weather response is sampled twice a second off the shared clock.
## The micromanagement stays out of the movement loop: one multiplier speeds a
## commuter up, one keeps a nightlife loiterer standing, and heavy rain cuts
## the loitering down while the streamer shelters distant walkers indoors.
func _tick_schedule(delta: float) -> void:
	_schedule_timer -= delta
	if _schedule_timer > 0.0:
		return
	_schedule_timer = 0.5
	if _schedule_clock == null or not is_instance_valid(_schedule_clock):
		_schedule_clock = get_tree().get_first_node_in_group("world_clock") as WorldClock
	if _schedule_clock == null:
		return
	schedule_speed_scale = CitySchedule.pedestrian_speed_multiplier(
		_schedule_clock.hour,
		_schedule_clock.wetness
	)
	schedule_idle_scale = CitySchedule.pedestrian_idle_multiplier(
		_schedule_clock.hour,
		_schedule_clock.wetness
	)


## Pedestrians notice a drawn and aimed pistol before it fires. The check runs
## a few times a second per walker so a crowd reacts as the player sweeps the
## street instead of waiting for the first gunshot.
func _tick_reactions(delta: float) -> void:
	_reaction_timer = maxf(0.0, _reaction_timer - delta)
	if _reaction_timer > 0.0:
		return
	_reaction_timer = 0.35 + _avoid_phase
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
	if _player == null:
		return
	var firearm: Variant = _player.get("firearm")
	if firearm == null or not (firearm is FirearmController):
		return
	if not firearm.is_armed() or not firearm.is_aiming():
		return
	if global_position.distance_to(_player.global_position) > WEAPON_PANIC_RADIUS:
		return
	panic_from(_player.global_position, FLEE_TIME)


func _tick_idle(delta: float) -> void:
	velocity = Vector3.ZERO
	_idle_time -= delta
	rotation.y = lerp_angle(rotation.y, _idle_yaw, 2.0 * delta)
	if _idle_time > 0.0:
		return
	state = State.WALK
	_activity_offset_target = Vector3.ZERO
	_set_activity(PedestrianActivity.Kind.NONE)
	_carry_prop = ""
	if path_index >= path.size():
		_choose_destination()


## Runs away from a threat. Used by carjacking, gunfire, and aimed weapons.
func panic_from(threat: Vector3, duration := FLEE_TIME) -> void:
	# A body already on the ground stays there for its knockdown beat; it
	# scrambles up into FLEE when the timer expires.
	if (state == State.DEFEATED or state == State.GRABBED
		or state == State.THROWN or state == State.DOWN):
		return
	_threat_position = threat
	_flee_time = maxf(duration, 0.5)
	_flee_slide_time = 0.0
	state = State.FLEE
	_post_duty = false
	_clear_trip()
	path.clear()
	path_index = 0
	velocity = Vector3.ZERO
	_carry_prop = ""
	collision_mask = SOLID_MASK
	_set_panic_mark(true)


## Moves the body from the seat line to the door over a short beat. Physics
## motion pauses while this plays so the exit reads as a deliberate step out.
func emerge_from_car(seat_position: Vector3, door_position: Vector3, duration := 0.28) -> void:
	_emerge_from = seat_position
	_emerge_to = door_position
	_emerge_duration = maxf(duration, 0.05)
	_emerge_time = _emerge_duration
	global_position = seat_position
	velocity = Vector3.ZERO


## True while the body is still sliding from the seat to the door.
func is_emerging() -> bool:
	return _emerge_time > 0.0


## A city-wide reaction hook: only walkers inside the radius are affected.
func panic_near(origin: Vector3, radius: float, duration := FLEE_TIME) -> bool:
	if (state == State.DEFEATED or state == State.GRABBED
		or state == State.THROWN or state == State.DOWN):
		return false
	if global_position.distance_to(origin) > radius:
		return false
	panic_from(origin, duration)
	return true


func _tick_flee(delta: float) -> void:
	_flee_time = maxf(0.0, _flee_time - delta)
	var away := global_position - _threat_position
	away.y = 0.0
	if away.length_squared() < 0.01:
		away = -global_transform.basis.z
	var direction := away.normalized()
	# A wall directly behind the runner would otherwise pin them for the whole
	# panic timer. Once a slide collision is detected, blend along the wall so
	# they clear the lane instead of standing in front of a responding car.
	if _flee_slide_time > 0.0:
		_flee_slide_time = maxf(0.0, _flee_slide_time - delta)
		direction = (direction * 0.35 + _flee_tangent * 0.94).normalized()
	velocity.x = direction.x * FLEE_SPEED
	velocity.z = direction.z * FLEE_SPEED
	velocity.y = 0.0
	move_and_slide()
	if get_slide_collision_count() > 0:
		var normal := get_slide_collision(0).get_normal()
		normal.y = 0.0
		if normal.length_squared() > 0.01:
			normal = normal.normalized()
			var tangent := normal.cross(Vector3.UP).normalized()
			if tangent.dot(direction) < 0.0:
				tangent = -tangent
			if _flee_slide_time <= 0.0:
				_flee_tangent = tangent
			_flee_slide_time = 0.6
			velocity.x = tangent.x * FLEE_SPEED
			velocity.z = tangent.z * FLEE_SPEED
			direction = tangent
	if graph != null:
		global_position.y = move_toward(
			global_position.y,
			graph.sidewalk_height(global_position),
			FLOOR_HEIGHT_RATE * delta
		)
	rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), 10.0 * delta)
	if _flee_time > 0.0:
		return
	_flee_slide_time = 0.0
	collision_mask = WALK_MASK
	state = State.WALK
	_set_panic_mark(false)
	_clear_trip()
	if _vendor_duty:
		_walk_to_local(
			_vendor_staff, PedestrianActivity.Kind.VENDOR, 1.0e9, {},
			_vendor_yaw
		)
		return
	if graph != null:
		current_node = graph.nearest_node(global_position)
		_choose_destination()


func _tick_thrown(delta: float) -> void:
	velocity.y -= THROW_GRAVITY * delta
	move_and_slide()
	if global_position.y > 0.18 or velocity.y > 0.0:
		return
	var landing_velocity := velocity
	var floor_y := 0.0
	if graph != null:
		floor_y = graph.sidewalk_height(global_position)
	global_position.y = maxf(global_position.y, floor_y)
	velocity = Vector3.ZERO
	collision_mask = WALK_MASK
	health = maxf(0.0, health - THROWN_DAMAGE)
	_flash = 1.0
	_down_time = DOWN_TIME
	state = State.DOWN
	_fall.begin(_local_knockdown(landing_velocity))
	if health <= 0.0:
		_defeat(landing_velocity)


func _tick_down(delta: float) -> void:
	_down_time = maxf(0.0, _down_time - delta)
	if _down_time > 0.0:
		return
	if not _fall.is_upright():
		_fall.recover()
		return
	state = State.FLEE
	_flee_time = FLEE_TIME
	var threat := get_tree().get_first_node_in_group("player") as Node3D
	if threat != null:
		_threat_position = threat.global_position
	collision_mask = SOLID_MASK
	_set_panic_mark(true)


func _tick_defeated(delta: float) -> void:
	_respawn_time = maxf(0.0, _respawn_time - delta)
	if _respawn_time > 0.0:
		return
	health = MAX_HEALTH
	_flash = 0.0
	state = State.WALK
	_clear_trip()
	_carry_prop = ""
	_fall.reset()
	_walker_lean = 0.0
	if _visual != null:
		_visual.quaternion = Quaternion.IDENTITY
		_visual.position.y = 0.0
	_collision.disabled = false
	collision_layer = 16
	collision_mask = WALK_MASK
	_set_panic_mark(false)
	if _vendor_duty:
		_walk_to_local(
			_vendor_staff, PedestrianActivity.Kind.VENDOR, 1.0e9, {},
			_vendor_yaw
		)
		return
	if graph != null:
		current_node = graph.nearest_node(global_position)
		if current_node >= 0:
			global_position = graph.point(current_node)
		_choose_destination()


## Streaming rescue: a cell can unload while a walker is standing in a
## building footprint. When the cell comes back, put the walker on the nearest
## sidewalk node before the geometry is ever rendered.
func rescue_to_sidewalk(node: int) -> void:
	if graph == null or node < 0:
		return
	health = MAX_HEALTH
	state = State.WALK
	_clear_trip()
	_carry_prop = ""
	path.clear()
	path_index = 0
	current_node = node
	velocity = Vector3.ZERO
	avoidance_offset = Vector3.ZERO
	_flash = 0.0
	_flee_time = 0.0
	_down_time = 0.0
	_respawn_time = 0.0
	_collision.disabled = not _population_active
	collision_layer = 16
	collision_mask = WALK_MASK
	_fall.reset()
	_walker_lean = 0.0
	_reset_activity_state()
	if _visual != null:
		_visual.quaternion = Quaternion.IDENTITY
		_visual.position.y = 0.0
	_set_panic_mark(false)
	global_position = graph.point(node)
	if _vendor_duty:
		_walk_to_local(
			_vendor_staff, PedestrianActivity.Kind.VENDOR, 1.0e9, {},
			_vendor_yaw
		)
		return
	_choose_destination()


## True while the crowd manager runs movement, animation, reactions, and
## collision for this walker. Dormant walkers keep their route and node so
## they resume in place when the player returns.
func is_population_active() -> bool:
	return _population_active


func is_population_visible() -> bool:
	return _population_visible


## Debug-placed walkers stay simulated regardless of the distance rings.
func is_population_held() -> bool:
	return _lod_debug_hold


## Dormant walkers beyond the visual ring are skipped entirely. Mid-distance
## walkers stay drawn but stop simulating, which removes their physics cost
## without a visible pop at the edge of the fog.
func set_population_active(active: bool) -> void:
	if _population_active == active:
		return
	_population_active = active
	set_physics_process(active)
	if _collision != null:
		_collision.disabled = not active
	if not active:
		velocity = Vector3.ZERO
		avoidance_offset = Vector3.ZERO
		_nearby_cars.clear()
		_nearby_people.clear()
		_pause_walker(true)
		# Posted vendors and staged walkers keep their duty state while the
		# crowd is asleep; waking them as ordinary walkers would send a
		# vendor off the cart the moment the player comes into range.
		if not _vendor_duty and not _post_duty:
			if state == State.WALK or state == State.IDLE or state == State.FLEE:
				state = State.WALK
			_set_panic_mark(false)
	elif state == State.WALK and (path.is_empty() or path_index >= path.size()):
		if _vendor_duty:
			_enter_vendor_post()
		elif _post_duty:
			_enter_post()
		else:
			_choose_destination()


func set_population_visible(visible_now: bool) -> void:
	if _population_visible == visible_now:
		return
	_population_visible = visible_now
	if _visual != null:
		_visual.visible = visible_now
	if not visible_now:
		_pause_walker(true)
		_set_panic_mark(false)


## A walker can be moved into the local pool only when it is not held by a
## player action, knocked down, or being debugged.
func can_recycle() -> bool:
	if _lod_debug_hold or _vendor_duty or _post_duty:
		return false
	return state == State.WALK or state == State.IDLE or state == State.FLEE


## Teleports a dormant walker onto a new sidewalk node and wakes it with a
## fresh route. Used to keep a bounded crowd alive around the player instead
## of paying for every pedestrian in the 1.66 km city at once.
func relocate_to_node(node: int) -> void:
	if graph == null or node < 0:
		return
	health = MAX_HEALTH
	state = State.WALK
	_clear_trip()
	_carry_prop = ""
	path.clear()
	path_index = 0
	current_node = node
	velocity = Vector3.ZERO
	avoidance_offset = Vector3.ZERO
	_flash = 0.0
	_flee_time = 0.0
	_down_time = 0.0
	_respawn_time = 0.0
	# A pooled walker may have been walking to an errand when it was recycled.
	# Clear that stale world target or it heads back to the old shop instead of
	# following the fresh route from its new node.
	_reset_activity_state()
	_anim_amount = 0.0
	_population_active = true
	_population_visible = true
	set_physics_process(true)
	if _collision != null:
		_collision.disabled = false
	if _visual != null:
		_visual.visible = true
	collision_layer = 16
	collision_mask = WALK_MASK
	_set_panic_mark(false)
	global_position = graph.point(node)
	_choose_destination()


func _tick_flash(delta: float) -> void:
	if _flash <= 0.0:
		return
	_flash = maxf(0.0, _flash - delta / HIT_FLASH_TIME)
	for material in _flash_materials:
		material.emission_energy_multiplier = _flash * 1.6


func _defeat(direction := Vector3.ZERO) -> void:
	health = 0.0
	state = State.DEFEATED
	_post_duty = false
	defeats += 1
	_respawn_time = RESPAWN_TIME
	velocity = Vector3.ZERO
	_carry_prop = ""
	_collision.disabled = true
	collision_layer = 0
	collision_mask = 0
	_fall.begin(_local_knockdown(direction))
	_set_panic_mark(false)


## Melee target contract. Pedestrians are light targets: they can be punched,
## grabbed, thrown, and knocked out, then recover after a short timer.
func take_melee_hit(damage: float, impulse: Vector3, _hit_point: Vector3) -> bool:
	if state == State.DEFEATED or state == State.GRABBED:
		return false
	var knockdown := _local_knockdown(impulse)
	health = maxf(0.0, health - damage)
	hit_count += 1
	_flash = 1.0
	_threat_position = global_position - impulse.normalized() * 2.0
	_flee_time = FLEE_TIME
	velocity = Vector3(impulse.x, 0.0, impulse.z)
	path.clear()
	path_index = 0
	collision_mask = SOLID_MASK
	if health <= 0.0:
		_defeat(impulse)
		return true
	if state == State.DOWN:
		# A kick lands on a body already on the ground: keep it down and let
		# the directional fall react again instead of popping it upright.
		_fall.begin(knockdown)
		_down_time = maxf(_down_time, 0.55)
		_set_panic_mark(false)
		return true
	state = State.FLEE
	_set_panic_mark(true)
	return true


## Firearm contract. A surviving civilian is knocked off their feet for a
## moment, then scrambles up and flees; a lethal hit uses the normal defeat
## state. Headshots are resolved by the shooter from `firearm_head_height`.
func take_firearm_hit(damage: float, impulse: Vector3, _hit_point: Vector3) -> bool:
	if state == State.DEFEATED or state == State.GRABBED:
		return false
	var knockdown := _local_knockdown(impulse)
	health = maxf(0.0, health - damage)
	hit_count += 1
	_flash = 1.0
	_threat_position = global_position - impulse.normalized() * 3.0
	_flee_time = FLEE_TIME
	path.clear()
	path_index = 0
	velocity = Vector3(impulse.x, 0.0, impulse.z)
	collision_mask = SOLID_MASK
	if health <= 0.0:
		_defeat(impulse)
		return true
	state = State.DOWN
	_down_time = 0.55
	_fall.begin(knockdown)
	_set_panic_mark(false)
	return true


## Vehicle impact contract. A hard bumper hit knocks the walker down and can
## be lethal; a low-speed touch is left to the car's own impact threshold.
func take_vehicle_hit(damage: float, impulse: Vector3, _hit_point: Vector3) -> bool:
	if state == State.DEFEATED or state == State.GRABBED:
		return false
	var knockdown := _local_knockdown(impulse)
	health = maxf(0.0, health - damage)
	hit_count += 1
	_flash = 1.0
	_threat_position = global_position - impulse.normalized() * 2.0
	_flee_time = FLEE_TIME
	path.clear()
	path_index = 0
	collision_mask = SOLID_MASK
	if health <= 0.0:
		_defeat(impulse)
		Sfx.play("impact", -2.0, 0.82)
		return true
	state = State.DOWN
	_down_time = clampf(0.9 + damage * 0.035, 1.0, 2.8)
	velocity = Vector3(impulse.x, 0.0, impulse.z).limit_length(5.0)
	_fall.begin(knockdown)
	_set_panic_mark(false)
	Sfx.play("impact", -3.0, 0.88)
	return true


func firearm_head_height() -> float:
	# Head bone sits at 1.54 m in the walk clip and the eye at 1.59 m. Start
	# the head band above the shoulders so chest hits stay body damage.
	return 1.45


func melee_health() -> float:
	return health


func melee_max_health() -> float:
	return MAX_HEALTH


func melee_display_name() -> String:
	return display_name


func melee_target_radius() -> float:
	return 0.35


func is_grabbable() -> bool:
	return state != State.GRABBED and state != State.DEFEATED and health > 0.0


func begin_grab(_holder: Node3D) -> void:
	state = State.GRABBED
	velocity = Vector3.ZERO
	collision_mask = 0
	path.clear()
	path_index = 0
	_fall.reset()
	_walker_lean = 0.0
	if _visual != null:
		_visual.quaternion = Quaternion.IDENTITY
		_visual.position.y = 0.0
	_set_panic_mark(false)


func release_from_grab(release_velocity: Vector3) -> void:
	if state == State.DEFEATED:
		return
	if release_velocity.length() > 0.5:
		state = State.THROWN
		self.velocity = release_velocity
		collision_mask = SOLID_MASK
		return
	state = State.FLEE
	_flee_time = FLEE_TIME
	collision_mask = SOLID_MASK
	var threat := get_tree().get_first_node_in_group("player") as Node3D
	if threat != null:
		_threat_position = threat.global_position
	_set_panic_mark(true)


func _arrive_at_node() -> void:
	var arrived: int = path[path_index]
	if graph.is_crossing(current_node, arrived):
		crossings_made += 1
	current_node = arrived
	path_index += 1
	velocity = Vector3.ZERO

	if arrived == _shelter_node:
		_seeking_shelter = false
		_shelter_node = -1
		# The doorway sits inside the block, off the sidewalk ring; a short
		# local walk puts the walker under the awning instead of at the corner.
		_walk_to_local(
			Vector3(
				_shelter_point.x,
				graph.sidewalk_height(_shelter_point),
				_shelter_point.z
			),
			PedestrianActivity.Kind.SHELTER,
			6.0 + _rng.randf_range(0.0, 3.0)
		)
		return

	if path_index < path.size():
		if _rng.randf() < idle_chance * schedule_idle_scale:
			_begin_idle(_rng.randf_range(1.0, 3.2), _rng.randf_range(-0.9, 0.9))
		return

	# Destination reached. An errand ends at its real place: the last graph
	# node is only the nearest kerb, so the walker finishes with a short
	# off-graph walk to the bench, doorway, or path before settling in.
	if trip_kind == Trip.ERRAND and _trip_anchor != Vector3.ZERO:
		var anchor := _trip_anchor
		var activity := _trip_activity
		var bench := _trip_bench
		var stay := _trip_idle
		var fixed_yaw := _trip_yaw
		_clear_trip()
		_walk_to_local(
			Vector3(anchor.x, graph.sidewalk_height(anchor), anchor.z),
			activity, stay, bench, fixed_yaw
		)
		return

	# Ordinary travel: a short pause, then the next trip. Commuters barely
	# stop; rain shortens every pause and nightlife stretches it.
	var pause := _rng.randf_range(0.6, 2.2)
	if trip_kind == Trip.COMMUTE:
		pause = _rng.randf_range(0.35, 1.3)
	_clear_trip()
	_carry_prop = ""
	_begin_idle(
		pause * clampf(schedule_idle_scale, 0.5, 1.5),
		_rng.randf_range(-0.6, 0.6)
	)


func _begin_idle(duration: float, yaw_offset: float) -> void:
	# Heavy rain overrides the ordinary idle: head for the nearest doorway and
	# wait under the awning. The route search runs only when an idle begins.
	if _try_seek_shelter(duration):
		return
	var bench := _nearest_bench()
	var pick := PedestrianActivity.Kind.LOOK
	if duration >= PedestrianActivity.MIN_ACTIVITY_SECONDS:
		_activity_count += 1
		pick = PedestrianActivity.choose(
			_rng.seed + _activity_count * 7919,
			_weather_wetness(),
			_is_night(),
			not bench.is_empty(),
			_nearest_shelter_point() != Vector3.ZERO
		)
	# A seated pose is only convincing when the walker is actually on the bench.
	# The bench sits a step off the sidewalk ring, so approach it locally first.
	if pick == PedestrianActivity.Kind.SIT and not bench.is_empty():
		var seat: Vector3 = bench["seat"]
		var target := Vector3(seat.x, graph.sidewalk_height(seat), seat.z)
		if global_position.distance_to(target) > 0.45:
			_walk_to_local(target, pick, duration, bench)
			return
		_enter_idle(pick, duration, yaw_offset, bench)
		return
	_enter_idle(pick, duration, yaw_offset)


## Commits to an idle pose and, for a bench, folds the seated body down onto the
## seat. The collision capsule stays on the sidewalk so the player can still
## bump the walker; only the renderable body moves.
func _enter_idle(
	kind: int,
	duration: float,
	yaw_offset: float,
	bench: Dictionary = {},
	fixed_yaw := NAN
) -> void:
	state = State.IDLE
	_idle_time = duration
	_activity_time = 0.0
	_activity_offset_target = Vector3.ZERO
	_set_activity(kind)
	if not is_nan(fixed_yaw):
		_idle_yaw = fixed_yaw
	elif kind == PedestrianActivity.Kind.SIT and not bench.is_empty():
		_idle_yaw = float(bench.get("yaw", rotation.y))
		var seat: Vector3 = bench["seat"]
		var local := Basis(Vector3.UP, _idle_yaw).inverse() * (
			seat - global_position
		)
		local.y -= PedestrianActivity.HIP_HEIGHT * _walker_scale
		_activity_offset_target = local
	elif kind == PedestrianActivity.Kind.SHELTER:
		_seeking_shelter = false
		_shelter_node = -1
		_idle_yaw = rotation.y + yaw_offset
	else:
		_idle_yaw = rotation.y + yaw_offset


## Short walk from the sidewalk ring to furniture or a doorway that the A*
## graph does not cover. `fixed_yaw` turns the walker to face a window or
## counter on arrival instead of keeping the last travel heading.
func _walk_to_local(
	target: Vector3,
	kind: int,
	duration: float,
	bench: Dictionary = {},
	fixed_yaw := NAN
) -> void:
	_local_target = target
	_pending_activity = kind
	_pending_idle_time = duration
	_pending_bench = bench
	_pending_yaw = fixed_yaw
	state = State.WALK
	path.clear()
	path_index = 0
	velocity = Vector3.ZERO


func _tick_local_approach(delta: float) -> void:
	var to_target := _local_target - global_position
	to_target.y = 0.0
	if to_target.length() <= 0.4:
		_local_target = Vector3.ZERO
		var kind := _pending_activity
		var duration := _pending_idle_time
		var bench := _pending_bench
		var fixed_yaw := _pending_yaw
		_pending_activity = PedestrianActivity.Kind.NONE
		_pending_idle_time = 0.0
		_pending_bench = {}
		_pending_yaw = NAN
		if kind == PedestrianActivity.Kind.NONE:
			kind = PedestrianActivity.Kind.LOOK
		_enter_idle(
			kind, maxf(duration, 1.0), 0.0, bench, fixed_yaw
		)
		return
	var direction := to_target.normalized()
	var speed := walk_speed * schedule_speed_scale
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	velocity.y = 0.0
	move_and_slide()
	global_position.y = move_toward(
		global_position.y,
		graph.sidewalk_height(global_position),
		FLOOR_HEIGHT_RATE * delta
	)
	rotation.y = lerp_angle(
		rotation.y, atan2(-direction.x, -direction.z), 8.0 * delta
	)


## Route toward a doorway when the street is properly wet. Returns false when
## the weather is dry or no shelter is in range, leaving the normal idle roll.
func _try_seek_shelter(duration: float) -> bool:
	if _seeking_shelter or city == null or graph == null:
		return false
	if _weather_wetness() < PedestrianActivity.RAIN_WETNESS:
		return false
	var point := _nearest_shelter_point()
	if point == Vector3.ZERO:
		return false
	var node := graph.nearest_node(point)
	if node < 0:
		return false
	if node == current_node:
		_shelter_point = point
		_seeking_shelter = true
		_walk_to_local(
			Vector3(point.x, graph.sidewalk_height(point), point.z),
			PedestrianActivity.Kind.SHELTER,
			duration
		)
		return true
	var route := graph.find_path(current_node, node)
	if route.size() < 2:
		return false
	path = route
	path_index = 1
	_shelter_node = node
	_shelter_point = point
	_seeking_shelter = true
	state = State.WALK
	return true


func _nearest_bench() -> Dictionary:
	if city == null:
		return {}
	return city.nearest_activity_bench(global_position)


func _nearest_shelter_point() -> Vector3:
	if city == null:
		return Vector3.ZERO
	return city.nearest_shelter(global_position)


func _weather_wetness() -> float:
	if _schedule_clock != null and is_instance_valid(_schedule_clock):
		return _schedule_clock.wetness
	return 0.0


func _is_night() -> bool:
	if _schedule_clock != null and is_instance_valid(_schedule_clock):
		return CitySchedule.is_night(_schedule_clock.hour)
	return false


## Secondary idle behaviour: layered pose weight, the seated/furniture offset,
## and a hand prop for a phone or cigarette. Runs before the walker animation so
## the pose modifier and the LOD root both see this frame's activity.
func _tick_realistic_activity(delta: float) -> void:
	if state != State.IDLE and state != State.WALK:
		_local_target = Vector3.ZERO
		_pending_activity = PedestrianActivity.Kind.NONE
		_pending_idle_time = 0.0
		_pending_bench = {}
		_seeking_shelter = false
		_shelter_node = -1
		_set_activity(PedestrianActivity.Kind.NONE)
	var wants_pose := (
		state == State.IDLE
		and PedestrianActivity.needs_pose(activity)
	)
	var target := 1.0 if wants_pose else 0.0
	var rate := 2.4 if target > _activity_blend else 3.8
	_activity_blend = move_toward(_activity_blend, target, rate * delta)
	if _activity_blend <= 0.001:
		_activity_blend = 0.0
	if activity == PedestrianActivity.Kind.NONE:
		_activity_time = 0.0
	else:
		_activity_time += delta
	if _pose_lod2 != null:
		_pose_lod2.activity = activity
		_pose_lod2.phase = _activity_time
		_pose_lod2.weight = _activity_blend
	if _pose_lod1 != null:
		_pose_lod1.activity = activity
		_pose_lod1.phase = _activity_time
		_pose_lod1.weight = _activity_blend
	if state != State.IDLE:
		_activity_offset_target = Vector3.ZERO
	_activity_offset = _activity_offset.lerp(
		_activity_offset_target, 1.0 - exp(-5.0 * delta)
	)
	_update_activity_props()


func _set_activity(kind: int) -> void:
	if activity == kind:
		return
	activity = kind
	activity_label = PedestrianActivity.label(kind)


func _reset_activity_state() -> void:
	_local_target = Vector3.ZERO
	_pending_activity = PedestrianActivity.Kind.NONE
	_pending_idle_time = 0.0
	_pending_bench = {}
	_seeking_shelter = false
	_shelter_node = -1
	_shelter_point = Vector3.ZERO
	_set_activity(PedestrianActivity.Kind.NONE)
	_activity_blend = 0.0
	_activity_time = 0.0
	_activity_offset = Vector3.ZERO
	_activity_offset_target = Vector3.ZERO
	if _pose_lod2 != null:
		_pose_lod2.weight = 0.0
	if _pose_lod1 != null:
		_pose_lod1.weight = 0.0


## Props are only built for the foreground LOD: a distant phone is sub-pixel
## and the node budget is protected by keeping sixty walkers prop-free. A
## carried errand prop stays visible while walking, so a shopper's bag or a
## worker's toolbox reads before the walker stops.
func _update_activity_props() -> void:
	for raw in _prop_nodes.values():
		var entry := raw as Dictionary
		for key in entry:
			(entry[key] as Node3D).visible = false
	var prop := ""
	if _walker_near:
		if _carry_prop != "":
			prop = _carry_prop
		elif state == State.IDLE and _activity_blend >= 0.25:
			prop = PedestrianActivity.prop_kind(activity)
	if prop == "":
		return
	var skeleton := _walker_skeleton_lod1
	if skeleton == null:
		return
	var entry: Dictionary = _prop_nodes.get(skeleton, {})
	if not entry.has(prop):
		var created := _create_activity_prop(skeleton, prop)
		if created == null:
			return
		entry[prop] = created
		_prop_nodes[skeleton] = entry
	(entry[prop] as Node3D).visible = true


func _create_activity_prop(skeleton: Skeleton3D, prop: String) -> Node3D:
	var binder := skeleton.get_node_or_null("ActivityHand") as BoneAttachment3D
	if binder == null:
		binder = BoneAttachment3D.new()
		binder.name = "ActivityHand"
		binder.bone_name = "hand_R"
		skeleton.add_child(binder)
	var prop_node := Node3D.new()
	prop_node.name = prop.to_pascal_case()
	match prop:
		"phone":
			prop_node.position = Vector3(0.0, 0.03, 0.0)
			var phone_mesh := MeshInstance3D.new()
			var phone_box := BoxMesh.new()
			phone_box.size = Vector3(0.055, 0.105, 0.012)
			phone_mesh.mesh = phone_box
			var phone_material := StandardMaterial3D.new()
			phone_material.albedo_color = Color(0.03, 0.035, 0.045)
			phone_material.roughness = 0.28
			phone_material.emission_enabled = true
			phone_material.emission = Color(0.42, 0.68, 1.0)
			phone_material.emission_energy_multiplier = 1.6
			phone_mesh.material_override = phone_material
			prop_node.add_child(phone_mesh)
		"cigarette":
			prop_node.position = Vector3(0.0, 0.045, 0.0)
			var stick := MeshInstance3D.new()
			var stick_mesh := CylinderMesh.new()
			stick_mesh.top_radius = 0.005
			stick_mesh.bottom_radius = 0.005
			stick_mesh.height = 0.07
			stick.mesh = stick_mesh
			var paper := StandardMaterial3D.new()
			paper.albedo_color = Color(0.92, 0.9, 0.84)
			paper.roughness = 0.85
			stick.material_override = paper
			prop_node.add_child(stick)
			var ember := MeshInstance3D.new()
			var ember_mesh := SphereMesh.new()
			ember_mesh.radius = 0.006
			ember_mesh.height = 0.012
			ember.mesh = ember_mesh
			var ember_material := StandardMaterial3D.new()
			ember_material.albedo_color = Color(1.0, 0.45, 0.15)
			ember_material.emission_enabled = true
			ember_material.emission = Color(1.0, 0.35, 0.08)
			ember_material.emission_energy_multiplier = 2.4
			ember.material_override = ember_material
			ember.position.y = 0.038
			prop_node.add_child(ember)
		"shopping_bag":
			prop_node.position = Vector3(0.0, -0.10, 0.02)
			var bag := MeshInstance3D.new()
			var bag_mesh := BoxMesh.new()
			bag_mesh.size = Vector3(0.20, 0.26, 0.11)
			bag.mesh = bag_mesh
			var bag_material := StandardMaterial3D.new()
			bag_material.albedo_color = Color(0.62, 0.48, 0.30)
			bag_material.roughness = 0.94
			bag.material_override = bag_material
			bag.position.y = -0.11
			prop_node.add_child(bag)
			var band := MeshInstance3D.new()
			var band_mesh := BoxMesh.new()
			band_mesh.size = Vector3(0.205, 0.035, 0.115)
			band.mesh = band_mesh
			var band_material := StandardMaterial3D.new()
			band_material.albedo_color = Color(0.38, 0.28, 0.16)
			band_material.roughness = 0.95
			band.material_override = band_material
			band.position.y = 0.005
			prop_node.add_child(band)
		"toolbox":
			prop_node.position = Vector3(0.0, -0.06, 0.03)
			var box := MeshInstance3D.new()
			var box_mesh := BoxMesh.new()
			box_mesh.size = Vector3(0.30, 0.18, 0.16)
			box.mesh = box_mesh
			var box_material := StandardMaterial3D.new()
			box_material.albedo_color = Color(0.58, 0.06, 0.05)
			box_material.roughness = 0.45
			box_material.metallic = 0.35
			box.material_override = box_material
			box.position.y = -0.09
			prop_node.add_child(box)
			var handle := MeshInstance3D.new()
			var handle_mesh := BoxMesh.new()
			handle_mesh.size = Vector3(0.16, 0.018, 0.018)
			handle.mesh = handle_mesh
			var handle_material := StandardMaterial3D.new()
			handle_material.albedo_color = Color(0.10, 0.10, 0.11)
			handle_material.roughness = 0.5
			handle_material.metallic = 0.5
			handle.material_override = handle_material
			handle.position.y = 0.01
			prop_node.add_child(handle)
		"briefcase":
			prop_node.position = Vector3(0.0, -0.08, 0.03)
			var case := MeshInstance3D.new()
			var case_mesh := BoxMesh.new()
			case_mesh.size = Vector3(0.31, 0.24, 0.08)
			case.mesh = case_mesh
			var case_material := StandardMaterial3D.new()
			case_material.albedo_color = Color(0.20, 0.12, 0.07)
			case_material.roughness = 0.55
			case.material_override = case_material
			case.position.y = -0.12
			prop_node.add_child(case)
			var clasp := MeshInstance3D.new()
			var clasp_mesh := BoxMesh.new()
			clasp_mesh.size = Vector3(0.10, 0.02, 0.014)
			clasp.mesh = clasp_mesh
			var clasp_material := StandardMaterial3D.new()
			clasp_material.albedo_color = Color(0.72, 0.58, 0.28)
			clasp_material.metallic = 0.7
			clasp_material.roughness = 0.32
			clasp.material_override = clasp_material
			clasp.position.y = 0.01
			prop_node.add_child(clasp)
		"coffee_cup":
			prop_node.position = Vector3(0.0, 0.01, 0.02)
			var cup := MeshInstance3D.new()
			var cup_mesh := CylinderMesh.new()
			cup_mesh.top_radius = 0.038
			cup_mesh.bottom_radius = 0.031
			cup_mesh.height = 0.095
			cup.mesh = cup_mesh
			var cup_material := StandardMaterial3D.new()
			cup_material.albedo_color = Color(0.92, 0.90, 0.84)
			cup_material.roughness = 0.72
			cup.material_override = cup_material
			cup.position.y = 0.02
			prop_node.add_child(cup)
			var lid := MeshInstance3D.new()
			var lid_mesh := CylinderMesh.new()
			lid_mesh.top_radius = 0.041
			lid_mesh.bottom_radius = 0.041
			lid_mesh.height = 0.012
			lid.mesh = lid_mesh
			var lid_material := StandardMaterial3D.new()
			lid_material.albedo_color = Color(0.25, 0.17, 0.12)
			lid_material.roughness = 0.8
			lid.material_override = lid_material
			lid.position.y = 0.074
			prop_node.add_child(lid)
		_:
			prop_node.free()
			return null
	prop_node.visible = false
	binder.add_child(prop_node)
	return prop_node


## Read helpers for the acceptance suite.
func activity_name() -> String:
	return activity_label


func activity_blend() -> float:
	return _activity_blend


func activity_offset() -> Vector3:
	return _activity_offset


func is_seeking_shelter() -> bool:
	return _seeking_shelter


func prop_visible(prop: String) -> bool:
	for raw in _prop_nodes.values():
		var entry := raw as Dictionary
		if entry.has(prop):
			return (entry[prop] as Node3D).visible
	return false


func carry_prop() -> String:
	return _carry_prop


func is_street_vendor() -> bool:
	return _vendor_duty


func vendor_stall() -> Dictionary:
	return _vendor_stall


## The direction the walker faces on the horizontal plane. Tests use it to
## prove cart vendors and window shoppers look at the right thing.
func facing() -> Vector3:
	var forward := -global_transform.basis.z
	forward.y = 0.0
	return forward.normalized()


## Test and screenshot seam: hold a carried prop on the foreground LOD.
func debug_carry(prop: String) -> void:
	_carry_prop = prop


## Test and screenshot seam: commit straight to a secondary idle activity.
func debug_activity(kind: int, bench: Dictionary = {}) -> void:
	_lod_debug_hold = true
	_enter_idle(kind, 60.0, 0.0, bench)


## Plans the next trip. Walkers choose a real errand (a bench, a shop door, a
## park path, or a plaza) about a third of the time; the rest are commutes
## across several blocks or short strolls. Every destination sits on a
## different block, and the heading bias keeps the crowd flowing across the
## city instead of orbiting one kerb.
func _choose_destination() -> void:
	if _vendor_duty:
		return
	if graph == null or graph.node_count() < 2:
		return
	if current_node < 0:
		current_node = graph.nearest_node(global_position)
	if current_node < 0:
		return
	var origin := graph.point(current_node)

	if not _last_trip_was_errand and _rng.randf() < ERRAND_CHANCE:
		var errand := _pick_errand(origin)
		if not errand.is_empty():
			var anchor: Vector3 = errand["point"]
			var destination := graph.nearest_node(anchor)
			if (destination >= 0
				and graph.block_of_node(destination) != graph.block_of_node(current_node)):
				var found := graph.find_path(current_node, destination)
				if found.size() >= 2:
					_begin_trip(found, destination, Trip.ERRAND, errand)
					return

	var commute := _rng.randf() < 0.62
	var plan := {}
	var kind := Trip.COMMUTE
	if commute:
		plan = _plan_path(
			origin, COMMUTE_MIN_DISTANCE, COMMUTE_MAX_DISTANCE
		)
	if plan.is_empty():
		kind = Trip.WANDER
		plan = _plan_path(
			origin, STROLL_MIN_DISTANCE, STROLL_MAX_DISTANCE
		)
	if plan.is_empty():
		kind = Trip.WANDER
		plan = _plan_path(
			origin, MIN_ROUTE_DISTANCE, MAX_ROUTE_DISTANCE
		)
	if not plan.is_empty():
		_begin_trip(
			plan["path"], int(plan["destination"]), kind, {}
		)
		return

	# Fallback: walk to a neighbour so a pedestrian never stands route-less.
	# A crosswalk neighbour crosses the street and keeps the trip off-block.
	var fallback_neighbor := -1
	for neighbor in graph.astar.get_point_connections(current_node):
		var candidate := int(neighbor)
		if fallback_neighbor < 0:
			fallback_neighbor = candidate
		if graph.block_of_node(candidate) != graph.block_of_node(current_node):
			fallback_neighbor = candidate
			break
	if fallback_neighbor >= 0:
		var fallback: Array[int] = [current_node, fallback_neighbor]
		_begin_trip(fallback, fallback_neighbor, Trip.WANDER, {})


## Picks a reachable destination in a distance band. Unreachable picks are
## retried instead of silently falling back to a same-block neighbour, so a
## walker that commits to a trip always arrives somewhere new.
func _plan_path(origin: Vector3, low: float, high: float) -> Dictionary:
	for attempt in 6:
		var destination := _pick_route_node(origin, low, high)
		if destination < 0:
			break
		var found := graph.find_path(current_node, destination)
		if found.size() >= 2:
			return {"path": found, "destination": destination}
	return {}


## Picks a graph node in a distance band on another block. A heading dot
## product keeps consecutive trips moving the same way; candidates behind the
## walker are only used when the band has nothing else.
func _pick_route_node(origin: Vector3, low: float, high: float) -> int:
	var fallback := -1
	var block := graph.block_of_node(current_node)
	for attempt in 24:
		var candidate := _rng.randi_range(0, graph.node_count() - 1)
		if candidate == current_node or candidate == _last_destination:
			continue
		if graph.block_of_node(candidate) == block:
			continue
		var target := graph.point(candidate)
		var distance := target.distance_to(origin)
		if distance < low or distance > high:
			continue
		if fallback < 0:
			fallback = candidate
		if _heading.length_squared() > 0.0001:
			var direction := target - origin
			direction.y = 0.0
			if direction.normalized().dot(_heading) < -0.15:
				continue
		return candidate
	return fallback


## Chooses a real place to go: a bench seat, an enterable shop doorway, a park
## path, or a plaza centre. The returned dictionary carries the off-graph
## anchor, the pose to hold, and how long to stay.
func _pick_errand(origin: Vector3) -> Dictionary:
	if city == null or city.activity_errands.is_empty():
		return {}
	var candidates: Array[Dictionary] = []
	for raw in city.activity_errands:
		var errand := raw as Dictionary
		var point: Vector3 = errand["point"]
		var distance := Vector2(
			point.x - origin.x, point.z - origin.z
		).length()
		if distance < ERRAND_MIN_DISTANCE or distance > ERRAND_MAX_DISTANCE:
			continue
		if graph.block_of_position(point) == graph.block_of_position(origin):
			continue
		candidates.append(errand)
	if candidates.is_empty():
		return {}
	var pick: Dictionary = candidates[_rng.randi_range(0, candidates.size() - 1)].duplicate()
	pick["duration"] = _rng.randf_range(
		float(pick.get("min_stay", 3.0)), float(pick.get("max_stay", 7.0))
	)
	return pick


func _begin_trip(
	route: Array[int], destination: int, kind: int, errand: Dictionary
) -> void:
	path = route
	path_index = 1
	_last_destination = destination
	trip_kind = kind
	_last_trip_was_errand = kind == Trip.ERRAND
	_trip_anchor = errand.get("point", Vector3.ZERO)
	_trip_activity = int(errand.get("activity", PedestrianActivity.Kind.NONE))
	_trip_bench = errand.get("bench", {})
	_trip_idle = float(errand.get("duration", 0.0))
	_trip_yaw = float(errand.get("yaw", NAN))
	_carry_prop = String(errand.get("carry", ""))
	if kind != Trip.ERRAND:
		_carry_prop = _default_carry(destination)
	var end := graph.point(destination)
	var heading := end - graph.point(current_node)
	heading.y = 0.0
	if heading.length_squared() > 0.0001:
		_heading = heading.normalized()
	match kind:
		Trip.COMMUTE:
			trip_label = "commute"
		Trip.ERRAND:
			trip_label = String(errand.get("label", "errand"))
		_:
			trip_label = "stroll"


func _clear_trip() -> void:
	trip_kind = Trip.WANDER
	trip_label = "walk"
	_trip_anchor = Vector3.ZERO
	_trip_activity = PedestrianActivity.Kind.NONE
	_trip_bench = {}
	_trip_idle = 0.0
	_trip_yaw = NAN


## Commuters carry the tools of their day: a briefcase for office clothes, a
## toolbox for the worker variant. The roll is stable per walker and
## destination and draws no RNG, so routes and pauses stay reproducible.
func _default_carry(destination: int) -> String:
	var roll := absi(_rng.seed + destination * 131) % 100
	match _walker_variant_index:
		0:
			if roll < 16:
				return "briefcase"
		2:
			if roll < 45:
				return "toolbox"
	return ""


func _compute_avoidance(desired: Vector3, delta: float) -> Vector3:
	_avoid_timer -= delta
	if _avoid_timer <= 0.0:
		_avoid_timer = AVOID_REFRESH + _avoid_phase
		_nearby_cars.clear()
		for group in ["cars", "traffic"]:
			for node in get_tree().get_nodes_in_group(group):
				var car := node as Node3D
				if car == null or car == self:
					continue
				var dx := car.global_position.x - global_position.x
				var dz := car.global_position.z - global_position.z
				var radius := CAR_AVOID_RADIUS
				if car is Vehicle and absf((car as Vehicle).speed) > 2.0:
					radius = FAST_CAR_AVOID_RADIUS
				if dx * dx + dz * dz < radius * radius:
					_nearby_cars.append(car)
		_nearby_people.clear()
		for node in get_tree().get_nodes_in_group("pedestrians"):
			var person := node as Node3D
			if person == null or person == self:
				continue
			var dx := person.global_position.x - global_position.x
			var dz := person.global_position.z - global_position.z
			if dx * dx + dz * dz < PEOPLE_AVOID_RADIUS * PEOPLE_AVOID_RADIUS:
				_nearby_people.append(person)

	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D

	var push := Vector3.ZERO
	if _player != null:
		push += obstacle_push(
			global_position,
			desired,
			_player.global_position,
			PLAYER_AVOID_RADIUS,
			1.2
		)
	for car in _nearby_cars:
		if not is_instance_valid(car):
			continue
		var avoid_radius := CAR_AVOID_RADIUS
		if car is Vehicle:
			var vehicle := car as Vehicle
			var car_speed := absf(vehicle.speed)
			if car_speed > 2.0:
				avoid_radius = 5.0
				var car_forward := -vehicle.global_transform.basis.z * signf(vehicle.speed)
				var to_ped := global_position - vehicle.global_position
				to_ped.y = 0.0
				var forward_distance := to_ped.dot(car_forward)
				var lateral_distance := (to_ped - car_forward * forward_distance).length()
				if forward_distance > 0.0 \
					and forward_distance < 12.0 + car_speed * 0.5 \
					and lateral_distance < 2.4:
					avoid_radius = 6.5
					if car_speed > 6.0 and forward_distance < 9.0 \
						and state == State.WALK:
						panic_from(vehicle.global_position, 1.8)
		push += obstacle_push(
			global_position,
			desired,
			car.global_position,
			avoid_radius,
			2.0 if car is Vehicle and absf((car as Vehicle).speed) > 2.0 else 1.6
		)
	for person in _nearby_people:
		if not is_instance_valid(person):
			continue
		push += obstacle_push(
			global_position,
			desired,
			person.global_position,
			PEOPLE_AVOID_RADIUS,
			0.9
		)
	return push.limit_length(MAX_AVOID_OFFSET)


## Steers sideways around an obstacle ahead, with a small radial shove so a
## pedestrian blocked on all sides still backs away. Pure so tests can exercise
## the rule without standing up a scene.
static func obstacle_push(
	origin: Vector3,
	desired: Vector3,
	obstacle: Vector3,
	radius: float,
	weight: float
) -> Vector3:
	var offset := origin - obstacle
	offset.y = 0.0
	var distance := offset.length()
	if distance >= radius or distance < 0.001:
		return Vector3.ZERO

	var strength := (radius - distance) / radius
	var lateral := desired.cross(Vector3.UP)
	if lateral.length_squared() < 0.0001:
		lateral = Vector3.RIGHT
	lateral = lateral.normalized()
	var side := signf(lateral.dot(-offset))
	if is_zero_approx(side):
		side = 1.0

	var push := -lateral * side * strength * weight
	push += offset.normalized() * strength * 0.35
	return push.limit_length(MAX_AVOID_OFFSET)


func _animate_visual(delta: float) -> void:
	if _visual == null or _leg_l == null or _leg_r == null:
		return
	_anim_clock += delta
	if state == State.DOWN or state == State.DEFEATED or state == State.GRABBED:
		return
	var speed := Vector2(velocity.x, velocity.z).length()
	var moving := speed > 0.15
	if moving:
		_anim_phase += speed * delta * 2.35
		_anim_amount = move_toward(
			_anim_amount,
			clampf(speed / maxf(walk_speed, 0.4), 0.0, 1.35),
			delta * 8.0
		)
	else:
		_anim_amount = move_toward(_anim_amount, 0.0, delta * 8.0)

	var swing := sin(_anim_phase) * 0.58 * _anim_amount
	var blend := 1.0 - exp(-16.0 * delta)
	_leg_l.rotation.x = lerpf(_leg_l.rotation.x, swing, blend)
	_leg_r.rotation.x = lerpf(_leg_r.rotation.x, -swing, blend)
	if _knee_l != null:
		_knee_l.rotation.x = lerpf(
			_knee_l.rotation.x,
			maxf(0.0, -sin(_anim_phase)) * 0.75 * _anim_amount,
			blend
		)
	if _knee_r != null:
		_knee_r.rotation.x = lerpf(
			_knee_r.rotation.x,
			maxf(0.0, sin(_anim_phase)) * 0.75 * _anim_amount,
			blend
		)

	var fleeing := state == State.FLEE
	var arm_swing := sin(_anim_phase) * 0.46 * _anim_amount
	if _arm_l != null:
		var left_target := -arm_swing if not fleeing else 1.15 + arm_swing * 0.25
		_arm_l.rotation.x = lerpf(_arm_l.rotation.x, left_target, blend)
	if _arm_r != null:
		var right_target := arm_swing if not fleeing else 1.15 - arm_swing * 0.25
		_arm_r.rotation.x = lerpf(_arm_r.rotation.x, right_target, blend)

	var bob := absf(sin(_anim_phase * 2.0)) * 0.026 * _anim_amount
	_visual.position.y = lerpf(_visual.position.y, bob, blend)
	if _head != null:
		var look := sin(_anim_clock * 0.7) * 0.24 * (1.0 - _anim_amount)
		_head.rotation.y = lerpf(_head.rotation.y, look, blend)
		_head.rotation.z = sin(_anim_clock * 1.1) * 0.015 * (1.0 - _anim_amount)


func _set_panic_mark(visible_mark: bool) -> void:
	if visible_mark:
		if _panic_label == null:
			_panic_label = Label3D.new()
			_panic_label.text = "!"
			_panic_label.font_size = 34
			_panic_label.pixel_size = 0.005
			_panic_label.outline_size = 8
			_panic_label.modulate = Color("#FFB25E")
			_panic_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			_panic_label.no_depth_test = true
			_panic_label.position.y = 1.78
			add_child(_panic_label)
		_panic_label.visible = true
	elif _panic_label != null:
		_panic_label.visible = false


## Debug-facing snapshot of the remaining route. The F3 overlay reads this at
## 10 Hz while enabled; normal play never calls it.
func debug_path() -> Array[Vector3]:
	var result: Array[Vector3] = []
	if graph == null:
		return result
	for index in range(path_index, path.size()):
		result.append(graph.point(path[index]))
	return result


## Screenshot and test helper: put this pedestrian on a known edge.
func debug_place(start_node: int, destination_node: int) -> void:
	if graph == null:
		return
	_lod_debug_hold = true
	_population_active = true
	_population_visible = true
	set_physics_process(true)
	health = MAX_HEALTH
	state = State.WALK
	_collision.disabled = false
	collision_layer = 16
	collision_mask = WALK_MASK
	_fall.reset()
	_walker_lean = 0.0
	_clear_trip()
	_reset_activity_state()
	if _visual != null:
		_visual.visible = true
		_visual.quaternion = Quaternion.IDENTITY
		_visual.position.y = 0.0
	current_node = start_node
	path = graph.find_path(start_node, destination_node)
	path_index = 1 if path.size() >= 2 else path.size()
	velocity = Vector3.ZERO
	avoidance_offset = Vector3.ZERO
	global_position = graph.point(start_node)


## Test helper: stand a civilian at an exact spot with full health and no route,
## then let the caller decide whether physics should run.
func debug_reset_at(target: Vector3) -> void:
	_lod_debug_hold = true
	_population_active = true
	_population_visible = true
	health = MAX_HEALTH
	hit_count = 0
	defeats = 0
	state = State.WALK
	_carry_prop = ""
	path.clear()
	path_index = 0
	current_node = -1
	velocity = Vector3.ZERO
	avoidance_offset = Vector3.ZERO
	_flash = 0.0
	_flee_time = 0.0
	_down_time = 0.0
	_respawn_time = 0.0
	_anim_amount = 0.0
	_collision.disabled = false
	collision_layer = 16
	collision_mask = WALK_MASK
	_fall.reset()
	_walker_lean = 0.0
	_reset_activity_state()
	if _visual != null:
		_visual.visible = true
		_visual.quaternion = Quaternion.IDENTITY
		_visual.position.y = 0.0
	for material in _flash_materials:
		material.emission_energy_multiplier = 0.0
	_set_panic_mark(false)
	global_position = target


func is_idle() -> bool:
	return state == State.IDLE
