class_name CityGenerator
extends Node3D
## Builds a large, district-driven city from primitives with a deterministic seed.
##
## The original 5×5 vertical slice sits at the centre of a 31×31 grid (about
## 1.7 km across). Blocks are grouped into downtown, commercial, residential,
## and industrial districts, with parks and plazas mixed in. Static block
## content (sidewalks, buildings, windows, streetlights, neon, park furniture)
## is described once as immutable block data. [CityStreamer] clips that data
## into 128 m cells and attaches the cells around the player. Ground, lane
## paint, signals, the sidewalk graph, and gameplay actors are global: they are
## never unloaded, so traffic and missions survive cell boundaries.
##
## Gameplay is wired by main.gd.

enum District { DOWNTOWN, COMMERCIAL, RESIDENTIAL, INDUSTRIAL, MERIDIAN }

const GRID_SIZE := 31
## Compatibility aliases for probes and older tools. The real city is not a
## uniform grid any more: each axis has its own block centres and widths, and
## each road has its own carriageway width. These constants stay because a
## synthetic probe still needs a nominal block and pitch.
const BLOCK_SIZE := 40.0
const ROAD_WIDTH := 14.0
## Face height from asphalt to curb top. The sidewalk slab is 0.12 m, leaving
## the curb 4 cm proud so its top face cannot z-fight the slab.
const CURB_HEIGHT := 0.16
const PITCH := BLOCK_SIZE + ROAD_WIDTH

## The authored street plan. X and Z are independent so the city grows like a
## real survey: old arterial roads keep their width, side streets narrow, and
## block depths vary with what was built on them. Index i/j still addresses a
## block, but its centre and size come from these tables instead of i * PITCH.
const BLOCK_CENTERS_X := [
	-808.75, -748.75, -691.00, -639.00, -585.00, -537.00,
	-486.00, -430.00, -372.88, -320.00, -268.62, -213.25,
	-162.00, -108.00, -54.00, 0.00, 54.00, 108.00,
	162.00, 216.00, 267.62, 321.62, 373.38, 423.50,
	475.12, 533.88, 595.25, 653.62, 707.75, 761.12,
	811.38,
]
const BLOCK_WIDTHS_X := [
	42.50, 43.50, 38.50, 37.00, 35.50, 34.00,
	40.00, 44.00, 38.75, 37.00, 35.75, 34.00,
	40.00, 40.00, 40.00, 40.00, 40.00, 40.00,
	40.00, 40.00, 44.25, 40.25, 39.75, 36.00,
	34.25, 40.25, 47.00, 45.25, 42.00, 41.75,
	37.25,
]
const ROAD_CENTERS_X := [
	-779.00, -718.62, -664.62, -611.62, -560.62, -513.00,
	-459.00, -400.12, -346.00, -294.00, -240.50, -189.12,
	-135.00, -81.00, -27.00, 27.00, 81.00, 135.00,
	189.00, 240.75, 295.62, 347.62, 399.38, 449.75,
	503.00, 562.88, 624.88, 681.50, 734.50, 787.38,
]
const ROAD_WIDTHS_X := [
	17.00, 16.75, 14.25, 17.75, 13.25, 14.00,
	14.00, 15.75, 15.00, 15.00, 20.50, 14.25,
	14.00, 14.00, 14.00, 14.00, 14.00, 14.00,
	14.00, 9.50, 11.75, 11.75, 12.25, 16.50,
	21.50, 17.75, 12.25, 10.50, 11.50, 10.75,
]
const BLOCK_CENTERS_Z := [
	-806.88, -745.75, -691.62, -640.25, -586.12, -541.50,
	-495.38, -443.50, -385.50, -328.00, -273.25, -216.25,
	-162.00, -108.00, -54.00, 0.00, 54.00, 108.00,
	166.25, 219.62, 273.25, 326.75, 378.75, 430.62,
	479.25, 531.75, 586.12, 646.12, 703.88, 756.50,
	809.00,
]
const BLOCK_WIDTHS_Z := [
	46.25, 41.50, 37.25, 37.00, 34.25, 34.00,
	39.25, 45.50, 43.00, 39.50, 39.00, 35.00,
	40.00, 40.00, 40.00, 40.00, 40.00, 40.00,
	34.00, 40.75, 45.50, 42.50, 40.50, 39.75,
	34.50, 34.00, 37.75, 43.75, 42.75, 42.00,
	42.00,
]
const ROAD_CENTERS_Z := [
	-775.12, -717.62, -665.88, -612.50, -563.75, -519.75,
	-471.00, -413.88, -355.88, -300.50, -243.75, -190.38,
	-135.00, -81.00, -27.00, 27.00, 81.00, 138.62,
	191.25, 245.25, 300.75, 353.25, 404.88, 456.25,
	505.62, 558.00, 614.62, 675.25, 730.38, 782.75,
]
const ROAD_WIDTHS_Z := [
	17.25, 14.75, 14.25, 18.50, 10.50, 9.50,
	9.50, 13.75, 16.25, 15.50, 20.00, 16.75,
	14.00, 14.00, 14.00, 14.00, 14.00, 21.25,
	16.00, 10.50, 9.50, 10.50, 11.75, 11.50,
	18.25, 18.50, 19.25, 14.50, 10.25, 10.50,
]
## The plan tiles exactly from -830 to +830 on both axes.
const CITY_EXTENT := 830.0
## District boundaries are spatial, not radial rings: downtown grew around the
## old crossing, Ash Row holds the west terraces, industry owns the east and
## south rail belt, and commercial streets fill the seams. One row per Z block,
## one character per X block.
const DISTRICT_ROWS := [
	"RRRRRRRRRRRRRRRRRRRRRRIIIIIIIII",
	"RRRRRRRRRRRRRRRRDDRRRIIIIIIIIII",
	"RRRRRRRRRRRRRRDDDDDDIIIIIIIIIII",
	"RRRRRRRRRRRRDDDDDDDIIIIIIIIIIII",
	"RRRRRRRRRRRRDDDDDDDIIIIIIIIIIII",
	"RRRRRRRRRRRRDDDDDDDDDIIIIIIIIII",
	"RRRRRRRRRRRRRRDDDDDDDDDIIIIIIII",
	"RRRRRRRRRRRRRRDDDDDDDDDIIIIIIII",
	"RRRRRRRRRRRRRDDDDDDDDDDIIIIIIII",
	"RRRRRRRRRRRRRDDDDDDDDDDIIIIIIII",
	"RRRRRRRRRRRRRDDDDDMMMMMDIIIIIII",
	"RRRRRRRRRRRRRRDDDDMMMMMDDIIIIII",
	"RRRRRRRRRRRRRRDDDDMMMMMDDIIIIII",
	"RRRRRRRRRRRRDDDDDDMMMMMIIIIIIII",
	"RRRRRRRRRRDDDDDDDDMMMIIIIIIIIII",
	"RRRRRRRRRRDDDDDDDDDDIIIIIIIIIII",
	"RRRRRRRRRRDDDDDDDDDDIIIIIIIIIII",
	"RRRRRRRRRRRRCCDDCDDDDIIIIIIIIII",
	"RRRRRRRRRRRCCCCCCCCDDIIIIIIIIII",
	"RRRRRRRRRRRCCCCCCCCDIIIIIIIIIII",
	"RRRRRRRRRRRCCCCCCCCCIIIIIIIIIII",
	"RRRRRRRRRRRCCCCCCCCCCCIIIIIIIII",
	"RRRRRRRRRRRRCCCCCCCCCCCCIIIIIII",
	"RRRRRRRRRRRRCCCCCCCCCCCCCCCCIII",
	"RRRRRRRRRRRCCCCCCCCCCCCCCCCCIII",
	"RRRRRRRRRRCCCCCCCCCCCCCCCCCCIII",
	"RRRRRRRRRRCCCCCCCCCCCCCCCCCCIII",
	"RRRRRRRRRRCCCCCCCCCCCCCCCCCCIII",
	"RRRRRRRRRRCCCCCCCCCCCCCCCCCCCII",
	"RRRRRRRRRCCCCCCCCCCCCCCCCCCCCII",
	"RRRRRRCCCCCCCCCCCCCCCCCCCCCCIII",
]
## Ash Row's four home terraces face the clock from the next block in each
## direction, so the authored anchors always resolve inside the district.
const ASH_HOME_BLOCKS := {
	Vector2i(5, 16): 3,
	Vector2i(7, 16): 2,
	Vector2i(6, 15): 1,
	Vector2i(6, 17): 0,
}
## The hand-authored safehouse lot. City plans leave this rectangle clear so a
## procedural facade, tree, bench, or planter cannot grow through the house.
const SAFEHOUSE_LOT := Rect2(-3.5, 34.3, 7.0, 9.0)
## Block (15, 15) is the centre of the grid and sits at world origin. Keeping
## this anchor means the spawn, safehouse, training dummy, and mission markers
## from the original slice do not move when the city grows.
const CENTER_INDEX := 15
const SEED := 20261114
## Ash Row's landmark: a freestanding clock tower on the residential plaza at
## block (6, 16). The block is already a plaza, so forcing its kind and
## swapping the fountain for the tower changes no other block's layout.
const ASH_CLOCK_BLOCK := Vector2i(6, 16)
const ASH_CLOCK_HEIGHT := 43.5
## Mission and capture anchor on the paving south of the clock tower.
const ASH_CLOCK_ANCHOR_OFFSET := Vector3(0.0, 0.14, 9.0)
## Kilnworks' landmark: a brick stack and boiler house on the industrial
## plaza at block (25, 16). The stack is the east-side counterpoint to the
## Lowline tower and the Ash Clock, and its block owns the district's gate.
const KILNWORKS_BLOCK := Vector2i(25, 16)
const KILN_STACK_HEIGHT := 68.0
## Mission and capture anchor on the paving south of the stack.
const KILNWORKS_ANCHOR_OFFSET := Vector3(0.0, 0.14, 9.0)
## Two authored industrial frontages next to the stack guarantee a warehouse
## and a workshop within a short walk of the gate.
const KILNWORKS_WAREHOUSE_BLOCK := Vector2i(24, 16)
const KILNWORKS_WORKSHOP_BLOCK := Vector2i(25, 17)
## Meridian's landmark: a glass-and-steel spire on the plaza at block (20, 12),
## the commercial counterpoint between Lowline and the industrial east belt.
## The plaza is carved into the old downtown edge so the Spire owns a real
## public forecourt instead of standing on a leftover lot.
const MERIDIAN_BLOCK := Vector2i(20, 12)
const MERIDIAN_SPIRE_HEIGHT := 168.0
## Mission and capture anchor on the paving south of the Spire.
const MERIDIAN_ANCHOR_OFFSET := Vector3(0.0, 0.14, 10.0)
## Three authored frontages around the Spire guarantee an exchange, a trading
## floor, and a concourse within the same public address.
const MERIDIAN_EXCHANGE_BLOCK := Vector2i(19, 12)
const MERIDIAN_FLOOR_BLOCK := Vector2i(21, 12)
const MERIDIAN_CONCOURSE_BLOCK := Vector2i(20, 13)
const TRAFFIC_COUNT := 48
## Ambient traffic is recycled like the crowd: a small working set stays around
## the player instead of spreading 48 cars over a 900 m grid where the street
## reads empty. Relocation happens well outside the visible ring.
const TRAFFIC_NEAR_TARGET := 10
const TRAFFIC_NEAR_RADIUS := 170.0
const TRAFFIC_RECYCLE_DISTANCE := 220.0
const TRAFFIC_RECYCLE_BATCH := 2
const TRAFFIC_LOD_INTERVAL := 2.0
const PEDESTRIAN_COUNT := 160
## A handful of carts near the centre keep a vendor behind the counter. They
## are drawn from the same 160-walker pool, so a staffed stall costs no extra
## crowd slot; the spacing keeps the first few carts from clustering.
const STREET_VENDOR_COUNT := 14
const STREET_VENDOR_SPACING := 58.0
## The crowd is a bounded, streamed pool: walkers near the player simulate,
## mid-distance walkers stay drawn but idle, and far walkers are hidden. When
## the local working set drops, hidden walkers are recycled onto sidewalks
## around the player, so every district stays busy without paying for 160
## actors at once.
const PEDESTRIAN_SIM_RADIUS := 115.0
const PEDESTRIAN_SLEEP_RADIUS := 165.0
const PEDESTRIAN_VISIBLE_RADIUS := 220.0
## Thirty-two simulated walkers keep the 24-walker foreground contract while
## cutting the crowd CPU budget by a third versus the old 48-walker working set.
const PEDESTRIAN_NEAR_TARGET := 32
const PEDESTRIAN_RELOCATE_MIN := 90.0
const PEDESTRIAN_RELOCATE_MAX := 112.0
const PEDESTRIAN_RELOCATE_BATCH := 6
const PEDESTRIAN_LOD_INTERVAL := 0.5
## Twenty-four walkers start on the centre block and its neighbours so the
## opening view and the safehouse keep visible street life. The remaining
## pedestrians are distributed across the whole city.
const SPAWN_PEDESTRIAN_NODES := [
	[CENTER_INDEX, CENTER_INDEX, 0],
	[CENTER_INDEX, CENTER_INDEX, 1],
	[CENTER_INDEX, CENTER_INDEX, 2],
	[CENTER_INDEX, CENTER_INDEX, 3],
	[CENTER_INDEX + 1, CENTER_INDEX, 0],
	[CENTER_INDEX + 1, CENTER_INDEX, 3],
	[CENTER_INDEX - 1, CENTER_INDEX, 1],
	[CENTER_INDEX - 1, CENTER_INDEX, 2],
	[CENTER_INDEX, CENTER_INDEX + 1, 0],
	[CENTER_INDEX, CENTER_INDEX + 1, 1],
	[CENTER_INDEX, CENTER_INDEX - 1, 2],
	[CENTER_INDEX, CENTER_INDEX - 1, 3],
	[CENTER_INDEX + 1, CENTER_INDEX, 1],
	[CENTER_INDEX + 1, CENTER_INDEX, 2],
	[CENTER_INDEX - 1, CENTER_INDEX, 0],
	[CENTER_INDEX - 1, CENTER_INDEX, 3],
	[CENTER_INDEX, CENTER_INDEX + 1, 2],
	[CENTER_INDEX, CENTER_INDEX + 1, 3],
	[CENTER_INDEX, CENTER_INDEX - 1, 0],
	[CENTER_INDEX, CENTER_INDEX - 1, 1],
	[CENTER_INDEX + 1, CENTER_INDEX + 1, 1],
	[CENTER_INDEX + 1, CENTER_INDEX + 1, 2],
	[CENTER_INDEX - 1, CENTER_INDEX - 1, 0],
	[CENTER_INDEX - 1, CENTER_INDEX - 1, 3],
]

## Streaming grid. The city footprint is 14×14 cells.
const CELL_SIZE := 128.0
## The asphalt slab only needs to cover the playable grid; natural terrain
## takes over immediately outside it.
const GROUND_SIZE := (CITY_EXTENT + 4.0) * 2.0
const RING_ROAD_OFFSET := 24.0

const CarScene := preload("res://scenes/vehicles/car.tscn")
const TrafficCarScript := preload("res://scripts/ai/traffic_car.gd")
const TrafficDirectorScript := preload("res://scripts/ai/traffic_director.gd")
const TrafficSignalsScript := preload("res://scripts/ai/traffic_signals.gd")
const TrafficDebugScript := preload("res://scripts/ai/traffic_debug.gd")
const SidewalkGraphScript := preload("res://scripts/ai/sidewalk_graph.gd")
const PedestrianScript := preload("res://scripts/ai/pedestrian.gd")
const CityStreamerScript := preload("res://scripts/world/city_streamer.gd")
const CityTerrainScript := preload("res://scripts/world/city_terrain.gd")
const WorldMaterialsScript := preload("res://scripts/world/world_materials.gd")
const WINDOW_SHADER := preload(
	"res://assets/materials/world/window_facade.gdshader"
)
const AWNING_COLORS := [
	Color("#6C2620"),
	Color("#203E36"),
	Color("#26364F"),
	Color("#59451D"),
	Color("#3B263E"),
]

## Street dressing per district: awning and sign palettes, how often a bay gets
## one, and the neon colours. Only colours and thresholds live here, so the
## block RNG keeps the same draw count and the city layout stays stable.
const DISTRICT_STREET_STYLE := {
	District.DOWNTOWN: {
		"awning_colors": [Color("#26364F"), Color("#203E36"), Color("#3B263E")],
		"sign_colors": [Color("#7C9CFF"), Color("#45E0D0"), Color("#FFB25E")],
		"awning_chance": 0.42,
		"sign_chance": 0.62,
		"blade_chance": 0.0,
		"neon_colors": [Color("#7C9CFF"), Color("#45E0D0"), Color("#FFB25E")],
	},
	District.COMMERCIAL: {
		"awning_colors": [
			Color("#6C2620"), Color("#3B263E"), Color("#26364F"), Color("#5A2140"),
		],
		"sign_colors": [
			Color("#FF4FA3"), Color("#45E0D0"), Color("#FFB25E"), Color("#B06CFF"),
		],
		"awning_chance": 0.66,
		"sign_chance": 0.74,
		"blade_chance": 0.50,
		"neon_colors": [
			Color("#FF4FA3"), Color("#45E0D0"), Color("#B06CFF"), Color("#FFB25E"),
		],
	},
	District.RESIDENTIAL: {
		"awning_colors": [Color("#203E36"), Color("#59451D"), Color("#3B263E")],
		"sign_colors": [Color("#FFB25E"), Color("#45E0D0"), Color("#D8A05A")],
		"awning_chance": 0.48,
		"sign_chance": 0.46,
		"blade_chance": 0.0,
		"neon_colors": [Color("#FFB25E"), Color("#45E0D0")],
	},
	District.INDUSTRIAL: {
		"awning_colors": [Color("#26364F"), Color("#203E36")],
		"sign_colors": [Color("#FFB25E"), Color("#7C9CFF")],
		"awning_chance": 0.24,
		"sign_chance": 0.30,
		"blade_chance": 0.0,
		"neon_colors": [Color("#FFB25E"), Color("#7C9CFF")],
	},
	District.MERIDIAN: {
		"awning_colors": [Color("#3F6B7A"), Color("#24404D")],
		"sign_colors": [Color("#8FD3FF"), Color("#E8F4F8"), Color("#E8B04A")],
		"awning_chance": 0.30,
		"sign_chance": 0.58,
		"blade_chance": 0.0,
		"neon_colors": [Color("#8FD3FF"), Color("#E8F4F8"), Color("#E8B04A")],
	},
}

## District street prop kits. Counts and palettes are data so a district can
## adopt the wider furniture set without new planner code. Placement uses its
## own seeded RNG and a hash of the block centre, so the shared block RNG never
## moves and the city layout stays stable. Lowline carries the poster columns
## and shop boards; Ash Row carries the residential kit instead.
const DISTRICT_PROP_STYLE := {
	District.COMMERCIAL: {
		"poster_kiosks": 1,
		"news_boxes": 2,
		"bike_racks": 1,
		"utility_cabinets": 1,
		"sandwich_boards": 2,
		"poster_colors": [
			Color("#FF4FA3"), Color("#45E0D0"), Color("#FFB25E"), Color("#B06CFF"),
		],
		"news_colors": [
			Color("#C43A31"), Color("#2C6E9B"), Color("#D6A22B"), Color("#2E8B74"),
		],
		"board_colors": [Color("#EFE7D6"), Color("#1F2C3A"), Color("#D8C5A0")],
		"chalk_colors": [Color("#F5C451"), Color("#6FE3C1"), Color("#E5484D")],
		"cabinet_color": Color("#586863"),
	},
	District.RESIDENTIAL: {
		"news_boxes": 1,
		"bike_racks": 1,
		"utility_cabinets": 1,
		"wheelie_bins": 2,
		"notice_boards": 1,
		"post_boxes": 1,
		"bike_colors": [
			Color("#7C8B73"), Color("#A26B4F"), Color("#5D7185"), Color("#C2A05C"),
		],
		"news_colors": [
			Color("#8C3B32"), Color("#355E73"), Color("#B08A3E"), Color("#4E7A62"),
		],
		"bin_colors": [
			Color("#3E5A4A"), Color("#4D5560"), Color("#6A4B3A"), Color("#3F5B6B"),
		],
		"notice_colors": [Color("#4E3A2C"), Color("#33463E"), Color("#3A3D52")],
		"notice_paper_colors": [
			Color("#E8DFC8"), Color("#D9CDAF"), Color("#C8D8C1"),
		],
		"post_colors": [Color("#2E5C8A"), Color("#7A3A32"), Color("#3F6B55")],
		"cabinet_color": Color("#56615B"),
	},
	District.INDUSTRIAL: {
		"oil_drums": 3,
		"pallets": 2,
		"tyre_stacks": 1,
		"drum_colors": [
			Color("#3E5A4A"), Color("#7A3A32"), Color("#3F4E63"), Color("#6B5238"),
		],
		"pallet_colors": [Color("#6B5238"), Color("#7C6040"), Color("#8A6A45")],
		"tyre_colors": [Color("#24282B"), Color("#2E3336"), Color("#353B3E")],
	},
	District.MERIDIAN: {
		"planter_boxes": 2,
		"directory_totems": 1,
		"bollard_clusters": 1,
		"planter_colors": [
			Color("#3F6B7A"), Color("#2C4E5C"), Color("#5C8797"), Color("#24404D"),
		],
		"totem_colors": [
			Color("#24404D"), Color("#2C4E5C"), Color("#3F6B7A"),
		],
		"bollard_colors": [
			Color("#3A5F6E"), Color("#2C4E5C"), Color("#5C8797"),
		],
	},
}

const BUILDING_COLORS := [
	Color(0.34, 0.35, 0.39),
	Color(0.28, 0.30, 0.35),
	Color(0.42, 0.38, 0.34),
	Color(0.24, 0.26, 0.31),
	Color(0.33, 0.40, 0.45),
	Color(0.39, 0.33, 0.31),
]
const DOWNTOWN_COLORS := [
	Color("#3B4B5C"),
	Color("#2D3B4A"),
	Color("#4B5867"),
	Color("#24313F"),
	Color("#566374"),
	Color("#35485A"),
]
const COMMERCIAL_COLORS := [
	Color("#5B3C33"),
	Color("#6B4A3A"),
	Color("#4C3C46"),
	Color("#3F4B53"),
	Color("#6E5A42"),
	Color("#53424A"),
]
const RESIDENTIAL_COLORS := [
	Color("#6A5A4A"),
	Color("#7A6A55"),
	Color("#5A5A62"),
	Color("#8A6A52"),
	Color("#4E5A5A"),
	Color("#71604C"),
]
const INDUSTRIAL_COLORS := [
	Color("#7A7E7C"),
	Color("#8A7658"),
	Color("#606A70"),
	Color("#94886F"),
	Color("#5E6462"),
]
const MERIDIAN_COLORS := [
	Color("#3F6B7A"),
	Color("#2C4E5C"),
	Color("#5C8797"),
	Color("#24404D"),
	Color("#7FA6B2"),
	Color("#3A5F6E"),
]
const TRAFFIC_COLORS := [
	Color(0.55, 0.55, 0.58),
	Color(0.30, 0.33, 0.40),
	Color(0.48, 0.15, 0.16),
	Color(0.16, 0.30, 0.36),
	Color(0.58, 0.48, 0.28),
]
const JACKET_COLORS := [
	Color(0.20, 0.24, 0.32),
	Color(0.35, 0.22, 0.20),
	Color(0.22, 0.32, 0.26),
	Color(0.42, 0.36, 0.24),
	Color(0.15, 0.15, 0.18),
	Color(0.30, 0.34, 0.20),
	Color(0.18, 0.34, 0.36),
	Color(0.36, 0.20, 0.34),
]

var rng := RandomNumberGenerator.new()
var road_centers: Array[float] = []
## Axis road lists and per-road carriageway widths. `road_centers` stays as the
## sorted union for legacy probes that only want "is this near any road".
var road_centers_x: Array[float] = []
var road_centers_z: Array[float] = []
var road_widths_x: Array[float] = []
var road_widths_z: Array[float] = []
var sidewalk_graph: SidewalkGraph = null
var building_bounds: Array[AABB] = []
## Street-level interiors generated with the block plan. Each entry carries
## the door's world position and the room rectangle so tests, the screenshot
## tool, and a future map POI layer can find a real enterable shop without
## walking the scene tree.
var enterable_buildings: Array[Dictionary] = []

## Building footprints indexed by streamed cell. The load-time pedestrian
## rescue only has to test the handful of buildings in the cell that just
## arrived instead of every building in the city.
var cell_building_bounds: Dictionary = {}
## Flattened map geometry in world XZ. Built once with the block plan so the
## minimap and full map can draw real footprints without touching cells or
## rebuilding rectangles every redraw.
var map_buildings: Array[Dictionary] = []
var map_parks: Array[Dictionary] = []
var map_plazas: Array[Dictionary] = []
var map_paths: Array[Dictionary] = []
var map_water: Array[Dictionary] = []
var pedestrians: Array[Pedestrian] = []
var traffic_cars: Array[TrafficCar] = []
var crowd_relocations := 0
var traffic_relocations := 0
var _crowd_active := 0
var _crowd_visible := 0
var _crowd_timer := 0.0
var _traffic_timer := 0.0
var _crowd_visible_radius := PEDESTRIAN_VISIBLE_RADIUS
var _world_clock: WorldClock = null
var _player_ref: Node3D = null
var cells: Node3D = null
var streamer: CityStreamer = null
var terrain: CityTerrain = null

var _materials: Dictionary = {}
var _building_materials: Dictionary = {}
var _blocks: Array[Dictionary] = []
var _block_rects: Array[Rect2] = []
var _cell_coords: Array[Vector2i] = []
var _lane_segment_cache: Array[Vector2] = []
var _lane_segment_cache_x: Array[Vector2] = []
var _lane_segment_cache_z: Array[Vector2] = []
var _traffic_director: TrafficDirector = null
## Crowd-activity lookups built once from the immutable block plan: bench seats
## for idle sitting and doorway thresholds for rain shelter. Pedestrians query
## these arrays instead of walking the streamed scene tree.
var activity_benches: Array[Dictionary] = []
## Café chairs also read as seat anchors, but are kept separately so tests and
## captures can find a table without scanning every bench.
var activity_cafe_seats: Array[Dictionary] = []
## Vendor stalls planned across the city: {position, service, facing, anchor,
## staff, staff_yaw}.
var commerce_vendor_stalls: Array[Dictionary] = []
## Carts that actually have a vendor standing behind them, nearest the centre
## first. Each entry is the stall dictionary plus its walker.
var street_vendors: Array[Dictionary] = []
## Café and cart anchors for captures and tooling: {kind, anchor, outward,
## tangent, seat/table or cart}.
var commerce_sites: Array[Dictionary] = []
var shelter_points: Array[Vector3] = []
## Every place a pedestrian trip can end: bench seats, shop doorways, park
## paths, and plaza paving. The crowd picks errands from this list so walkers
## cross blocks toward real destinations instead of orbiting one kerb.
var activity_errands: Array[Dictionary] = []


## Resolves a semantic mission anchor to a stable world position. Mission JSON
## names a place ("focus_reception") instead of baking coordinates that only
## hold for one city layout; an unknown anchor returns ZERO so the step keeps
## its authored fallback.
func interior_anchor(anchor: String) -> Vector3:
	if anchor == "focus_reception":
		for raw in enterable_buildings:
			var entry := raw as Dictionary
			if bool(entry.get("focus", false)):
				return entry["room_center"] as Vector3
	if anchor == "ash_clock":
		return ash_clock_position()
	if anchor == "ash_clock_north":
		var tower_center := _block_center(ASH_CLOCK_BLOCK.x, ASH_CLOCK_BLOCK.y)
		return tower_center + Vector3(0.0, 0.14, -9.0)
	if anchor == "ash_clock_kerb":
		return ash_clock_position() + Vector3(0.0, 0.0, 4.5)
	if anchor == "kilnworks_gate":
		return kilnworks_position()
	if anchor == "kilnworks_north":
		return kilnworks_tower_center() + Vector3(0.0, 0.14, -9.0)
	if anchor == "kilnworks_kerb":
		return kilnworks_position() + Vector3(0.0, 0.0, 4.5)
	if anchor.begins_with("kilnworks_dock_"):
		return kilnworks_dock(anchor.trim_prefix("kilnworks_dock_"))
	if anchor == "meridian_spire" or anchor == "meridian_gate":
		return meridian_position()
	if anchor == "meridian_north":
		return meridian_tower_center() + Vector3(0.0, 0.14, -10.0)
	if anchor == "meridian_kerb":
		return meridian_position() + Vector3(0.0, 0.0, 4.5)
	# A `_kerb` anchor is the pavement outside the same frontage, so a mission
	# can offer an indoor counter and a kerbside hand-off as two approaches.
	if anchor.ends_with("_kerb"):
		var kerb_entry := _anchor_building(anchor.trim_suffix("_kerb"))
		if not kerb_entry.is_empty():
			var door: Vector3 = kerb_entry["door"]
			var outward: Vector3 = kerb_entry["outward"]
			return Vector3(
				door.x + outward.x * 2.2, door.y, door.z + outward.z * 2.2
			)
	var match_entry := _anchor_building(anchor)
	if not match_entry.is_empty():
		return match_entry["room_center"] as Vector3
	return Vector3.ZERO


## Named interiors for authored missions. Each anchor picks the nearest
## matching building to the safehouse plaza so a fixed seed still produces the
## same location without baking coordinates into mission JSON.
func _anchor_building(anchor: String) -> Dictionary:
	var archetype := ""
	var layout := ""
	var side := ""
	match anchor:
		"office_reception_north":
			archetype = "office"
			layout = "reception"
			side = "north"
		"office_open_east":
			archetype = "office"
			layout = "open"
			side = "east"
		"shop_market_east":
			archetype = "shop"
			layout = "market"
			side = "east"
		"shop_boutique_south":
			archetype = "shop"
			layout = "boutique"
			side = "south"
		"shop_cafe_east":
			archetype = "shop"
			layout = "cafe"
			side = "east"
		"shop_cafe_west":
			archetype = "shop"
			layout = "cafe"
			side = "west"
		"home_ash_row_west":
			archetype = "lobby"
			layout = "home"
			side = "west"
		"home_ash_row_east":
			archetype = "lobby"
			layout = "home"
			side = "east"
		"home_ash_row_north":
			archetype = "lobby"
			layout = "home"
			side = "north"
		"home_ash_row_south":
			archetype = "lobby"
			layout = "home"
			side = "south"
		"kilnworks_warehouse":
			archetype = "industrial"
			layout = "warehouse"
		"kilnworks_workshop":
			archetype = "industrial"
			layout = "workshop"
		"meridian_exchange":
			archetype = "office"
			layout = "reception"
			side = "west"
		"meridian_floor":
			archetype = "office"
			layout = "open"
			side = "east"
		"meridian_concourse":
			archetype = "lobby"
			layout = "concourse"
			side = "south"
		_:
			return {}
	var origin := Vector3(0.0, 0.0, 36.0)
	var district_filter := -1
	var ash_row_anchor := anchor.begins_with("home_ash_row_")
	if ash_row_anchor:
		# Ash Row contracts stage around the clock tower, so their front doors
		# are the nearest terraces to that landmark rather than to the safehouse.
		origin = ash_clock_tower_center()
		district_filter = District.RESIDENTIAL
	var kilnworks_anchor := anchor.begins_with("kilnworks_")
	if kilnworks_anchor:
		# Kilnworks' contracts stage around the stack and its two authored
		# frontages, so distance is measured from the gate rather than spawn.
		origin = kilnworks_tower_center()
		district_filter = District.INDUSTRIAL
	var meridian_anchor := anchor.begins_with("meridian_")
	if meridian_anchor:
		# Meridian contracts stage around the Spire and its three authored
		# frontages, so distance is measured from the tower rather than spawn.
		origin = meridian_tower_center()
		district_filter = District.MERIDIAN
	var best := {}
	var best_distance := INF
	for raw in enterable_buildings:
		var entry := raw as Dictionary
		if String(entry.get("archetype", "")) != archetype:
			continue
		if String(entry.get("layout", "")) != layout:
			continue
		if (
			district_filter >= 0
			and int(entry.get("district", -1)) != district_filter
		):
			continue
		var center: Vector3 = entry["center"]
		if ash_row_anchor or meridian_anchor:
			# Split the ring into four quadrants around the landmark so each
			# named anchor lands on its authored side of the centre.
			var dx := center.x - origin.x
			var dz := center.z - origin.z
			if side == "north" and not (dz < 0.0 and absf(dz) >= absf(dx)):
				continue
			if side == "south" and not (dz > 0.0 and absf(dz) >= absf(dx)):
				continue
			if side == "east" and not (dx > 0.0 and absf(dx) > absf(dz)):
				continue
			if side == "west" and not (dx < 0.0 and absf(dx) > absf(dz)):
				continue
		else:
			# Compass sides follow the map: +X east, +Z south. The 20 m
			# margin keeps a named anchor on the real side of the core.
			if side == "north" and center.z >= -20.0:
				continue
			if side == "south" and center.z <= 20.0:
				continue
			if side == "east" and center.x <= 20.0:
				continue
			if side == "west" and center.x >= -20.0:
				continue
		var distance := center.distance_squared_to(origin)
		if distance < best_distance:
			best_distance = distance
			best = entry
	return best


func generate() -> void:
	add_to_group("city")
	rng.seed = SEED
	_compute_road_centers()
	_cell_coords = _compute_cell_coords()
	_compute_lane_segments()
	_create_materials()
	_build_block_rects()
	_build_block_specs()

	sidewalk_graph = SidewalkGraphScript.new()
	sidewalk_graph.build_layout(_block_rects, GRID_SIZE)

	_create_ground()
	_create_terrain()
	_create_city_edge()
	cells = Node3D.new()
	cells.name = "Cells"
	add_child(cells)

	_traffic_director = TrafficDirectorScript.new()
	_traffic_director.name = "TrafficDirector"
	add_child(_traffic_director)

	var signals: TrafficSignals = TrafficSignalsScript.new()
	signals.name = "TrafficSignals"
	add_child(signals)
	signals.setup_axes(
		_traffic_director,
		road_centers_x,
		road_centers_z,
		road_widths_x,
		road_widths_z
	)

	var traffic_debug: TrafficDebug = TrafficDebugScript.new()
	traffic_debug.name = "TrafficDebug"
	add_child(traffic_debug)
	traffic_debug.setup_axes(
		_traffic_director,
		road_centers_x,
		road_centers_z,
		road_widths_x,
		road_widths_z,
		sidewalk_graph
	)

	_spawn_drivable_cars()
	_spawn_traffic()
	_spawn_pedestrians()
	print(
		"[City] Generated %d×%d blocks across %d cells, %d+%d road lines, %d buildings"
		% [
			GRID_SIZE, GRID_SIZE, _cell_coords.size(),
			road_centers_x.size(), road_centers_z.size(), building_bounds.size()
		]
	)


## Creates the streamer and cold-loads the cells around the spawn point before
## the first frame. Boundary crossings after this are asynchronous.
func start_streaming(player_ref: Node3D) -> CityStreamer:
	streamer = CityStreamerScript.new()
	streamer.name = "Streamer"
	streamer.setup(self, player_ref)
	add_child(streamer)
	if not streamer.cell_loaded.is_connected(_on_cell_loaded):
		streamer.cell_loaded.connect(_on_cell_loaded)
	streamer.load_initial()
	_player_ref = player_ref
	refresh_crowd()
	refresh_traffic(true)
	return streamer


## The crowd manager runs off the render tick; physics actors handle their own
## stepping. Half-second updates are enough for LOD hysteresis and hide the
## pool churn behind the city's fog and blocks.
func _process(delta: float) -> void:
	if _player_ref == null or not is_instance_valid(_player_ref):
		_player_ref = get_tree().get_first_node_in_group("player") as Node3D
		if _player_ref == null:
			return
	_crowd_timer -= delta
	_traffic_timer -= delta
	if _crowd_timer <= 0.0:
		_crowd_timer = PEDESTRIAN_LOD_INTERVAL
		refresh_crowd()
	if _traffic_timer <= 0.0:
		_traffic_timer = TRAFFIC_LOD_INTERVAL
		refresh_traffic()


## Public test and debug hook: apply the simulation/visibility rings now.
func refresh_crowd() -> void:
	if _player_ref == null or not is_instance_valid(_player_ref):
		return
	if _world_clock == null or not is_instance_valid(_world_clock):
		_world_clock = get_tree().get_first_node_in_group("world_clock") as WorldClock
	_crowd_visible_radius = PEDESTRIAN_VISIBLE_RADIUS
	if _world_clock != null:
		_crowd_visible_radius = CitySchedule.crowd_visible_radius(
			PEDESTRIAN_VISIBLE_RADIUS,
			_world_clock.hour,
			_world_clock.wetness
		)
	var center := _player_ref.global_position
	var active := 0
	var visible := 0
	for pedestrian in pedestrians:
		if not is_instance_valid(pedestrian):
			continue
		var distance := pedestrian.global_position.distance_to(center)
		var held := pedestrian.is_population_held()
		if not held:
			if distance <= PEDESTRIAN_SIM_RADIUS:
				pedestrian.set_population_active(true)
			elif distance >= PEDESTRIAN_SLEEP_RADIUS:
				pedestrian.set_population_active(false)
		pedestrian.set_population_visible(
			pedestrian.is_population_active() or distance <= _crowd_visible_radius
		)
		if pedestrian.is_population_active():
			active += 1
		if pedestrian.is_population_visible():
			visible += 1

	# Fill the local working set from walkers that are hidden outside the
	# visual ring. Limiting the batch avoids a teleport spike when the player
	# crosses into a new district.
	var needed := PEDESTRIAN_NEAR_TARGET - active
	var moved := 0
	if needed > 0:
		for pedestrian in pedestrians:
			if needed <= 0 or moved >= PEDESTRIAN_RELOCATE_BATCH:
				break
			if not pedestrian.can_recycle():
				continue
			if pedestrian.is_population_visible():
				continue
			if pedestrian.global_position.distance_to(center) <= PEDESTRIAN_VISIBLE_RADIUS:
				continue
			if _relocate_pedestrian(pedestrian, center):
				needed -= 1
				moved += 1
				active += 1
				visible += 1

	_crowd_active = active
	_crowd_visible = visible


## Keep a handful of cars in the player's district. The base spawn distributes
## 48 vehicles over the whole grid, which is realistic in aggregate but leaves
## any single street nearly empty. Recycling only touches cars far outside the
## visible ring and re-plans their route from the new lane.
func refresh_traffic(bootstrap := false) -> void:
	if _player_ref == null or not is_instance_valid(_player_ref):
		_player_ref = get_tree().get_first_node_in_group("player") as Node3D
		if _player_ref == null:
			return
	var center := _player_ref.global_position
	var near := 0
	for car in traffic_cars:
		if not is_instance_valid(car) or car.is_queued_for_deletion():
			continue
		if car.driver or car.destroyed:
			continue
		if car.global_position.distance_to(center) <= TRAFFIC_NEAR_RADIUS:
			near += 1
	var needed := TRAFFIC_NEAR_TARGET - near
	if needed <= 0:
		return
	var batch := needed if bootstrap else TRAFFIC_RECYCLE_BATCH
	# Recycling exists to refill the near ring. Bootstrap may pull in any car
	# outside the ring; steady state only touches cars past the recycle line,
	# so a visible car never pops out. Moved cars land back inside the ring.
	var candidate_min := (
		TRAFFIC_NEAR_RADIUS if bootstrap else TRAFFIC_RECYCLE_DISTANCE
	)
	var landing_min := 70.0 if bootstrap else 110.0
	var landing_max := TRAFFIC_NEAR_RADIUS - 15.0
	var moved := 0
	for car in traffic_cars:
		if needed <= 0 or moved >= batch:
			break
		if not is_instance_valid(car) or not car.can_recycle():
			continue
		if car.global_position.distance_to(center) < candidate_min:
			continue
		if car.recycle_to(center, rng, landing_min, landing_max):
			needed -= 1
			moved += 1
	traffic_relocations += moved


func _relocate_pedestrian(pedestrian: Pedestrian, center: Vector3) -> bool:
	for _attempt in 10:
		var angle := rng.randf_range(0.0, TAU)
		var radius := rng.randf_range(
			PEDESTRIAN_RELOCATE_MIN,
			PEDESTRIAN_RELOCATE_MAX
		)
		var target := center + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		if absf(target.x) > CITY_EXTENT - 8.0 or absf(target.z) > CITY_EXTENT - 8.0:
			continue
		var node := sidewalk_graph.nearest_node(target)
		if node < 0:
			continue
		var point := sidewalk_graph.point(node)
		var distance := point.distance_to(center)
		if distance < PEDESTRIAN_RELOCATE_MIN - 8.0 or distance > PEDESTRIAN_RELOCATE_MAX + 12.0:
			continue
		if streamer != null and not streamer.is_loaded(cell_coord_at(point)):
			continue
		pedestrian.relocate_to_node(node)
		crowd_relocations += 1
		return true
	return false


## Snapshot used by the smoke test and future debug tooling.
func crowd_stats() -> Dictionary:
	var phase := "DAY"
	if _world_clock != null and is_instance_valid(_world_clock):
		phase = CitySchedule.phase_label(_world_clock.hour, _world_clock.wetness)
	return {
		"total": pedestrians.size(),
		"active": _crowd_active,
		"visible": _crowd_visible,
		"visible_radius": _crowd_visible_radius,
		"phase": phase,
		"relocations": crowd_relocations,
	}


## A walker can wander into a building while its cell is unloaded and has no
## collision. Rescue it onto the graph the moment the cell returns, before the
## player can see it.
func _on_cell_loaded(coord: Vector2i) -> void:
	var bounds_list: Array = cell_building_bounds.get(coord, [])
	if bounds_list.is_empty():
		return
	for pedestrian in pedestrians:
		if not is_instance_valid(pedestrian):
			continue
		var position := pedestrian.global_position
		if cell_coord_at(position) != coord:
			continue
		if not _inside_any_bounds(position, bounds_list, 0.2):
			continue
		var node := sidewalk_graph.nearest_node(position)
		pedestrian.rescue_to_sidewalk(node)


func _compute_road_centers() -> void:
	road_centers_x.assign(ROAD_CENTERS_X)
	road_centers_z.assign(ROAD_CENTERS_Z)
	road_widths_x.assign(ROAD_WIDTHS_X)
	road_widths_z.assign(ROAD_WIDTHS_Z)
	# Sorted union for legacy callers that only ask "is this near a road".
	road_centers.clear()
	for value in road_centers_x:
		if not road_centers.has(value):
			road_centers.append(value)
	for value in road_centers_z:
		if not road_centers.has(value):
			road_centers.append(value)
	road_centers.sort()


func _compute_cell_coords() -> Array[Vector2i]:
	var coords: Array[Vector2i] = []
	var min_cell := floori(-CITY_EXTENT / CELL_SIZE)
	var max_cell := ceili(CITY_EXTENT / CELL_SIZE) - 1
	for x in range(min_cell, max_cell + 1):
		for z in range(min_cell, max_cell + 1):
			coords.append(Vector2i(x, z))
	return coords


func _build_block_rects() -> void:
	_block_rects.clear()
	for i in GRID_SIZE:
		for j in GRID_SIZE:
			_block_rects.append(block_rect(i, j))


func _block_center(i: int, j: int) -> Vector3:
	return Vector3(BLOCK_CENTERS_X[i], 0.0, BLOCK_CENTERS_Z[j])


## World-space footprint of one block. X and Z sizes come from the authored
## plan, so a block can be a narrow side-street lot or a deep rail parcel.
func block_rect(i: int, j: int) -> Rect2:
	if i < 0 or i >= GRID_SIZE or j < 0 or j >= GRID_SIZE:
		return Rect2()
	var width: float = BLOCK_WIDTHS_X[i]
	var depth: float = BLOCK_WIDTHS_Z[j]
	return Rect2(
		float(BLOCK_CENTERS_X[i]) - width * 0.5,
		float(BLOCK_CENTERS_Z[j]) - depth * 0.5,
		width,
		depth
	)


## Every block footprint in row-major order, matching [method block_rect].
func block_rects() -> Array[Rect2]:
	return _block_rects.duplicate()


## Nearest block centre on one axis. The tables are monotonic, so a linear
## scan over 31 entries is cheaper than building a lookup tree.
static func nearest_axis_index(centers: Array, value: float) -> int:
	var best := 0
	var best_distance := INF
	for index in centers.size():
		var distance := absf(float(centers[index]) - value)
		if distance < best_distance:
			best_distance = distance
			best = index
	return best


func road_width_x(index: int) -> float:
	if index < 0 or index >= road_widths_x.size():
		return ROAD_WIDTH
	return road_widths_x[index]


func road_width_z(index: int) -> float:
	if index < 0 or index >= road_widths_z.size():
		return ROAD_WIDTH
	return road_widths_z[index]


## Lane centre offset for a carriageway. Narrow side streets keep a smaller
## offset so mirrors clear the kerb; arterials cap out before the car reads as
## straddling the centre line.
static func lane_offset_for_width(width: float) -> float:
	return clampf(width * 0.214, 2.5, 3.3)


## Public read-only views of the immutable block plan. Screenshots, the map,
## and tests use these instead of reaching into the private block data.
## True when a world position sits inside any building footprint. The
## streamer uses this to rescue walkers when a previously unloaded cell
## arrives; tests use the same rule.
func is_inside_building(position: Vector3, margin := 0.0) -> bool:
	return _inside_any_bounds(position, building_bounds, margin)


func _inside_any_bounds(position: Vector3, bounds_list: Array, margin: float) -> bool:
	for bounds in bounds_list:
		if (position.x >= bounds.position.x - margin
			and position.x <= bounds.position.x + bounds.size.x + margin
			and position.z >= bounds.position.z - margin
			and position.z <= bounds.position.z + bounds.size.z + margin):
			return true
	return false


func block_center(i: int, j: int) -> Vector3:
	return _block_center(i, j)


func block_kind(i: int, j: int) -> String:
	if i < 0 or i >= GRID_SIZE or j < 0 or j >= GRID_SIZE:
		return ""
	return String(_blocks[i * GRID_SIZE + j]["kind"])


## Read-only building specs planned for a block. Screenshot/debug tools use
## this to frame a facade without duplicating any placement logic.
func block_buildings(i: int, j: int) -> Array:
	if i < 0 or i >= GRID_SIZE or j < 0 or j >= GRID_SIZE:
		return []
	return _blocks[i * GRID_SIZE + j]["buildings"]


## Read-only street hardware planned for a block. Screenshot/debug tools use
## this to frame props without duplicating any placement logic.
func block_furniture(i: int, j: int) -> Dictionary:
	if i < 0 or i >= GRID_SIZE or j < 0 or j >= GRID_SIZE:
		return {}
	return _blocks[i * GRID_SIZE + j]["furniture"]


func district_at(i: int, j: int) -> int:
	return _district_for(i, j)


## Block coordinates for a world XZ position, clamped to the city grid.
func block_at_world(position: Vector3) -> Vector2i:
	var i := nearest_axis_index(BLOCK_CENTERS_X, position.x)
	var j := nearest_axis_index(BLOCK_CENTERS_Z, position.z)
	return Vector2i(i, j)


## District containing a world XZ position.
func district_at_world(position: Vector3) -> int:
	var block := block_at_world(position)
	return _district_for(block.x, block.y)


func _block_seed(i: int, j: int, salt := 0) -> int:
	return abs(hash(Vector3i(i, j, SEED + salt)))


func _district_for(i: int, j: int) -> int:
	if i < 0 or i >= GRID_SIZE or j < 0 or j >= GRID_SIZE:
		return District.COMMERCIAL
	var row: String = DISTRICT_ROWS[j]
	match row.unicode_at(i):
		82: # R
			return District.RESIDENTIAL
		68: # D
			return District.DOWNTOWN
		73: # I
			return District.INDUSTRIAL
		77: # M
			return District.MERIDIAN
		_:
			return District.COMMERCIAL


## Street dressing for a district. Unknown values fall back to the Lowline
## palette, which is the mixed-use ring that carries most of the storefronts.
func _street_style(district: int) -> Dictionary:
	return DISTRICT_STREET_STYLE.get(district, DISTRICT_STREET_STYLE[District.COMMERCIAL])


func _district_colors(district: int) -> Array:
	match district:
		District.DOWNTOWN:
			return DOWNTOWN_COLORS
		District.COMMERCIAL:
			return COMMERCIAL_COLORS
		District.RESIDENTIAL:
			return RESIDENTIAL_COLORS
		District.MERIDIAN:
			return MERIDIAN_COLORS
		_:
			return INDUSTRIAL_COLORS


func _district_height_range(district: int) -> Vector2:
	match district:
		District.DOWNTOWN:
			return Vector2(45.0, 110.0)
		District.COMMERCIAL:
			return Vector2(18.0, 55.0)
		District.RESIDENTIAL:
			return Vector2(9.0, 28.0)
		District.MERIDIAN:
			return Vector2(58.0, 140.0)
		_:
			return Vector2(8.0, 18.0)


func _district_window_density(district: int) -> float:
	match district:
		District.DOWNTOWN:
			return 0.72
		District.COMMERCIAL:
			return 0.60
		District.RESIDENTIAL:
			return 0.55
		District.MERIDIAN:
			return 0.78
		_:
			return 0.15


func _district_neon_chance(district: int) -> float:
	match district:
		District.DOWNTOWN:
			return 0.38
		District.COMMERCIAL:
			return 0.55
		District.RESIDENTIAL:
			return 0.12
		District.MERIDIAN:
			return 0.30
		_:
			return 0.05


## Buildings, park furniture, and ambient spawns use a deterministic stream.
## Every random decision happens once here, before any cell can be requested;
## load order therefore cannot change the city.
func _build_block_specs() -> void:
	_blocks.clear()
	building_bounds.clear()
	enterable_buildings.clear()
	cell_building_bounds.clear()
	for i in GRID_SIZE:
		for j in GRID_SIZE:
			_blocks.append(_plan_block(i, j))
	_build_map_layout()
	_build_activity_points()


## Precomputes the two off-graph spots the crowd needs: a world-space bench
## seat with its facing yaw, and the sheltered strip just outside each
## enterable doorway. Both derive from the existing plans without new RNG.
func _build_activity_points() -> void:
	activity_benches.clear()
	activity_cafe_seats.clear()
	commerce_vendor_stalls.clear()
	street_vendors.clear()
	commerce_sites.clear()
	activity_errands.clear()
	for block in _blocks:
		for key in ["benches", "street_benches"]:
			for raw in block.get(key, []):
				var bench: Transform3D = raw
				var facing := bench.basis.z
				var seat := bench.origin + bench.basis * Vector3(0.0, 0.34, 0.0)
				var bench_entry := {
					"seat": seat,
					"yaw": atan2(-facing.x, -facing.z),
					"origin": bench.origin,
				}
				activity_benches.append(bench_entry)
				activity_errands.append({
					"kind": "bench",
					"label": "bench",
					"point": seat,
					"activity": PedestrianActivity.Kind.SIT,
					"bench": bench_entry,
					"min_stay": 8.0,
					"max_stay": 20.0,
				})
	for block in _blocks:
		var commerce: Dictionary = block.get("commerce", {})
		for raw_set in commerce.get("cafe_sets", []):
			var cafe_set := raw_set as Dictionary
			var first_seat := Vector3.ZERO
			for raw_chair in cafe_set.get("chairs", []):
				var chair: Transform3D = raw_chair
				var facing := chair.basis.z
				var seat := chair.origin + Vector3(0.0, 0.34, 0.0)
				if first_seat == Vector3.ZERO:
					first_seat = seat
				var cafe_entry := {
					"seat": seat,
					"yaw": atan2(-facing.x, -facing.z),
					"origin": chair.origin,
					"cafe": true,
				}
				activity_benches.append(cafe_entry)
				activity_cafe_seats.append(cafe_entry)
				activity_errands.append({
					"kind": "cafe",
					"label": "cafe",
					"point": seat,
					"activity": PedestrianActivity.Kind.SIT,
					"bench": cafe_entry,
					"min_stay": 10.0,
					"max_stay": 24.0,
				})
			commerce_sites.append({
				"kind": "cafe",
				"anchor": cafe_set["anchor"],
				"outward": cafe_set["outward"],
				"tangent": cafe_set["tangent"],
				"seat": first_seat,
			})
		for raw_set in commerce.get("vendor_sets", []):
			var vendor_set := raw_set as Dictionary
			var service: Dictionary = vendor_set.get("service", {})
			if service.is_empty():
				continue
			var anchor: Vector3 = vendor_set["anchor"]
			var outward: Vector3 = vendor_set["outward"]
			var staff_point := anchor - outward * 0.62
			staff_point.y = 0.14
			commerce_vendor_stalls.append({
				"anchor": anchor,
				"outward": outward,
				"tangent": vendor_set["tangent"],
				"position": service["position"],
				"service": service,
				"staff": staff_point,
				"staff_yaw": atan2(-outward.x, -outward.z),
			})
			commerce_sites.append({
				"kind": "vendor",
				"anchor": vendor_set["anchor"],
				"outward": vendor_set["outward"],
				"tangent": vendor_set["tangent"],
				"service": service,
			})
			activity_errands.append({
				"kind": "vendor",
				"label": "vendor",
				"point": service["position"],
				"activity": PedestrianActivity.Kind.LOOK,
				"min_stay": 2.5,
				"max_stay": 6.0,
			})
	shelter_points.clear()
	for raw in enterable_buildings:
		var entry := raw as Dictionary
		var door: Vector3 = entry["door"]
		var outward: Vector3 = entry["outward"]
		var tangent: Vector3 = entry["tangent"]
		var threshold := door + outward * 0.95 + Vector3.UP * 0.02
		shelter_points.append(threshold)
		activity_errands.append({
			"kind": "shop",
			"label": "shop",
			"point": threshold,
			"activity": PedestrianActivity.Kind.LOOK,
			"min_stay": 3.5,
			"max_stay": 8.0,
		})
		var activity_seed := absi(hash(Vector3i(
			roundi(door.x * 10.0), roundi(door.z * 10.0), 9137
		)))
		var side := -1.0 if (activity_seed & 1) == 0 else 1.0
		var break_side := side
		var break_tangent := 3.15
		var break_outward := 1.25
		if String(entry.get("archetype", "")) == "shop":
			# Window shopping beside the door, clear of the café tables and
			# vendor carts that sit further along the same frontage. The
			# shopper carries the bag home after the browse.
			var browse_point := door + outward * 1.10
			browse_point += tangent * side * 1.30
			browse_point.y = 0.14
			activity_errands.append({
				"kind": "browse",
				"label": "browse",
				"point": browse_point,
				"activity": PedestrianActivity.Kind.BROWSE,
				"yaw": atan2(outward.x, outward.z),
				"outward": outward,
				"tangent": tangent,
				"side": side,
				"carry": "shopping_bag",
				"min_stay": 4.0,
				"max_stay": 10.0,
			})
			break_side = -side
			break_tangent = 4.35
			break_outward = 1.45
		if (activity_seed & 3) == 0:
			# Staff take a wall-side break with a coffee, clear of the carts
			# and café sets on a shop frontage.
			var break_point := door + outward * break_outward
			break_point += tangent * break_side * break_tangent
			break_point.y = 0.14
			activity_errands.append({
				"kind": "break",
				"label": "break",
				"point": break_point,
				"activity": (
					PedestrianActivity.Kind.SMOKE
					if (activity_seed & 4) == 0
					else PedestrianActivity.Kind.LEAN
				),
				"yaw": atan2(-outward.x, -outward.z),
				"outward": outward,
				"tangent": tangent,
				"side": break_side,
				"carry": "coffee_cup",
				"min_stay": 8.0,
				"max_stay": 18.0,
			})
	# Park paths and plazas are open ground inside the block. The walker
	# routes to the nearest corner and crosses the grass or paving locally.
	for raw in map_paths:
		var rect: Rect2 = (raw as Dictionary)["rect"]
		var center := rect.get_center()
		activity_errands.append({
			"kind": "park",
			"label": "park",
			"point": Vector3(center.x, 0.14, center.y),
			"activity": PedestrianActivity.Kind.LOOK,
			"min_stay": 4.0,
			"max_stay": 11.0,
		})
	for raw in map_plazas:
		var rect: Rect2 = (raw as Dictionary)["rect"]
		var center := rect.get_center()
		activity_errands.append({
			"kind": "plaza",
			"label": "plaza",
			"point": Vector3(center.x, 0.14, center.y),
			"activity": PedestrianActivity.Kind.TALK,
			"min_stay": 3.0,
			"max_stay": 8.0,
		})


## Nearest bench seat within `max_distance`, or an empty dictionary. The bench
## arrays are already in world space, so idle walkers can sit without a query
## against each streamed cell.
func nearest_activity_bench(
	point: Vector3, max_distance := PedestrianActivity.BENCH_REACH
) -> Dictionary:
	var best := max_distance * max_distance
	var pick: Dictionary = {}
	for raw in activity_benches:
		var bench := raw as Dictionary
		var seat: Vector3 = bench["seat"]
		var distance := Vector2(
			seat.x - point.x, seat.z - point.z
		).length_squared()
		if distance < best:
			best = distance
			pick = bench
	return pick


## Doorway threshold near `point` used as rain cover, or ZERO when none is in
## range. The caller routes to the nearest sidewalk node and then idles under
## the awning.
func nearest_shelter(
	point: Vector3, max_distance := PedestrianActivity.SHELTER_REACH
) -> Vector3:
	var best := max_distance * max_distance
	var pick := Vector3.ZERO
	for shelter in shelter_points:
		var distance := Vector2(
			shelter.x - point.x, shelter.z - point.z
		).length_squared()
		if distance < best:
			best = distance
			pick = shelter
	return pick


func _build_map_layout() -> void:
	map_buildings.clear()
	map_parks.clear()
	map_plazas.clear()
	map_paths.clear()
	map_water.clear()
	for block in _blocks:
		var district := int(block["district"])
		match String(block["kind"]):
			"buildings":
				for building in block["buildings"]:
					var size: Vector3 = building["size"]
					var center: Vector3 = building["center"]
					map_buildings.append({
						"rect": Rect2(
							center.x - size.x * 0.5,
							center.z - size.z * 0.5,
							size.x,
							size.z
						),
						"district": district,
						"landmark": bool(building.get("landmark", false)),
					})
			"park":
				for rect in block["grass_rects"]:
					map_parks.append({"rect": rect})
				for rect in block["path_rects"]:
					map_paths.append({"rect": rect})
			_:
				for rect in block["plaza_rects"]:
					map_plazas.append({"rect": rect})
				for rect in block["path_rects"]:
					map_paths.append({"rect": rect})
				for fountain in block["fountains"]:
					var fountain_center: Vector3 = fountain["center"]
					map_water.append({
						"center": Vector2(fountain_center.x, fountain_center.z),
						"radius": float(fountain["radius"]),
					})


func _plan_block(i: int, j: int) -> Dictionary:
	var rect := block_rect(i, j)
	var center := Vector3(rect.get_center().x, 0.0, rect.get_center().y)
	var district := _district_for(i, j)
	var block_rng := RandomNumberGenerator.new()
	block_rng.seed = _block_seed(i, j)

	var kind := _choose_block_kind(i, j, district, block_rng)
	var buildings: Array[Dictionary] = []
	var grass_rects: Array[Rect2] = []
	var plaza_rects: Array[Rect2] = []
	var path_rects: Array[Rect2] = []
	var trees: Array[Dictionary] = []
	var benches: Array[Transform3D] = []
	var street_benches: Array[Transform3D] = []
	var planters: Array[Transform3D] = []
	var fountains: Array[Dictionary] = []
	var clock_tower := {}
	var kiln_stack := {}
	var meridian_spire := {}
	var commerce := {}

	if kind == "buildings":
		buildings = _plan_buildings(rect, i, j, district, block_rng)
		street_benches = _plan_street_benches(rect, i, j)
		commerce = _plan_street_commerce(
			buildings, rect, district, street_benches
		)
	elif kind == "park":
		var park := _plan_park(rect, block_rng)
		grass_rects = park["grass_rects"]
		path_rects = park["path_rects"]
		trees = park["trees"]
		benches = park["benches"]
		planters = park["planters"]
	else:
		var plaza := _plan_plaza(
			rect, block_rng, i == CENTER_INDEX and j == CENTER_INDEX + 1
		)
		plaza_rects = plaza["plaza_rects"]
		path_rects = plaza["path_rects"]
		trees = plaza["trees"]
		benches = plaza["benches"]
		planters = plaza["planters"]
		fountains = plaza["fountains"]
		if i == ASH_CLOCK_BLOCK.x and j == ASH_CLOCK_BLOCK.y:
			# The tower replaces the fountain on the same paving. Trees,
			# benches, and paths stay where the plaza plan put them.
			fountains.clear()
			clock_tower = {
				"center": Vector3(center.x, 0.14, center.z),
				"height": ASH_CLOCK_HEIGHT,
			}
		if i == KILNWORKS_BLOCK.x and j == KILNWORKS_BLOCK.y:
			# Kilnworks' stack rises from the same plaza plan, so the gate
			# keeps its paving, trees, benches, and crossed paths.
			fountains.clear()
			kiln_stack = {
				"center": Vector3(center.x, 0.14, center.z),
				"height": KILN_STACK_HEIGHT,
			}
		if i == MERIDIAN_BLOCK.x and j == MERIDIAN_BLOCK.y:
			# The Spire replaces the fountain on Meridian's public forecourt;
			# the crossed paths, trees, and benches stay put.
			fountains.clear()
			meridian_spire = {
				"center": Vector3(center.x, 0.14, center.z),
				"height": MERIDIAN_SPIRE_HEIGHT,
			}

	# Keep the existing draw order for the shared block RNG. The wider prop
	# kit runs after the shared hardware and uses its own seed, so adding it
	# never reshuffles buildings, signs, or streetlights.
	var streetlights := _plan_streetlights(rect, block_rng)
	var neon := _plan_neon(buildings, district, block_rng)
	var furniture := _plan_street_furniture(rect, i, j, block_rng)
	var props := _plan_street_props(
		rect, district, buildings, commerce, street_benches, streetlights, furniture
	)

	return {
		"center": center,
		"district": district,
		"kind": kind,
		"sidewalk": rect,
		"curbs": _block_curbs(rect),
		"buildings": buildings,
		"streetlights": streetlights,
		"neon": neon,
		"grass_rects": grass_rects,
		"plaza_rects": plaza_rects,
		"path_rects": path_rects,
		"trees": trees,
		"benches": benches,
		"street_benches": street_benches,
		"planters": planters,
		"fountains": fountains,
		"clock_tower": clock_tower,
		"kiln_stack": kiln_stack,
		"meridian_spire": meridian_spire,
		"commerce": commerce,
		"furniture": furniture,
		"props": props,
	}


## Small street hardware that sells the sidewalk scale: hydrants near corners,
## bins and bollards along the curb, and manhole/drain covers on the asphalt.
## Everything is planned here so streaming cells only ever clip transforms.
func _plan_street_furniture(
	rect: Rect2,
	i: int,
	j: int,
	block_rng: RandomNumberGenerator
) -> Dictionary:
	# Curb line sits 0.7 m inside the slab edge. Hydrants, bins, and bollards
	# stay on that curbside strip, well clear of the sidewalk walking line at
	# 1.5 m, so a patrolling officer cannot wedge against them.
	var center := Vector3(rect.get_center().x, 0.0, rect.get_center().y)
	var half_x := rect.size.x * 0.5
	var half_z := rect.size.y * 0.5
	var edge_x := half_x - 0.7
	var edge_z := half_z - 0.7
	var along_x := maxf(4.0, half_x - 5.0)
	var along_z := maxf(4.0, half_z - 5.0)

	var hydrants: Array[Transform3D] = []
	if block_rng.randf() < 0.58:
		hydrants.append(Transform3D(
			Basis(Vector3.UP, block_rng.randf_range(0.0, TAU)),
			center + Vector3(
				edge_x * (1.0 if block_rng.randf() < 0.5 else -1.0),
				0.0,
				edge_z * (1.0 if block_rng.randf() < 0.5 else -1.0)
			)
		))

	var bins: Array[Transform3D] = []
	for index in 2:
		var edge_index := block_rng.randi_range(0, 3)
		var along := block_rng.randf_range(
			-along_z if edge_index < 2 else -along_x,
			along_z if edge_index < 2 else along_x
		)
		var offset: Vector3
		var yaw: float
		match edge_index:
			0:
				offset = Vector3(edge_x, 0.0, along)
				yaw = -PI * 0.5
			1:
				offset = Vector3(-edge_x, 0.0, along)
				yaw = PI * 0.5
			2:
				offset = Vector3(along, 0.0, edge_z)
				yaw = PI
			_:
				offset = Vector3(along, 0.0, -edge_z)
				yaw = 0.0
		bins.append(Transform3D(Basis(Vector3.UP, yaw), center + offset))

	var bollards: Array[Transform3D] = []
	var bollard_edge := block_rng.randi_range(0, 3)
	var anchor := block_rng.randf_range(
		-along_z if bollard_edge < 2 else -along_x,
		along_z if bollard_edge < 2 else along_x
	)
	for index in 3:
		var along := anchor + (float(index) - 1.0) * 1.7
		var offset := Vector3.ZERO
		match bollard_edge:
			0:
				offset = Vector3(edge_x, 0.0, along)
			1:
				offset = Vector3(-edge_x, 0.0, along)
			2:
				offset = Vector3(along, 0.0, edge_z)
			_:
				offset = Vector3(along, 0.0, -edge_z)
		bollards.append(Transform3D(Basis.IDENTITY, center + offset))

	# One cover on the eastbound road and one on the southbound road. The
	# road centre comes from the axis table so the cover lands in the lane,
	# not at a nominal 27 m pitch.
	var road_x := _east_road_center(i)
	var road_z := _south_road_center(j)
	var manholes: Array[Transform3D] = [
		Transform3D(
			Basis.IDENTITY,
			Vector3(
				road_x, 0.012,
				center.z + block_rng.randf_range(-along_z, along_z)
			)
		),
		Transform3D(
			Basis(Vector3.UP, PI * 0.5),
			Vector3(
				center.x + block_rng.randf_range(-along_x, along_x),
				0.012, road_z
			)
		),
	]

	var drains: Array[Transform3D] = []
	for edge_index in 4:
		var jitter := block_rng.randf_range(
			-along_z if edge_index < 2 else -along_x,
			along_z if edge_index < 2 else along_x
		)
		var offset: Vector3
		var yaw: float
		match edge_index:
			0:
				offset = Vector3(half_x + 0.3, 0.0, jitter)
				yaw = PI * 0.5
			1:
				offset = Vector3(-half_x - 0.3, 0.0, -jitter)
				yaw = PI * 0.5
			2:
				offset = Vector3(jitter, 0.0, half_z + 0.3)
				yaw = 0.0
			_:
				offset = Vector3(-jitter, 0.0, -half_z - 0.3)
				yaw = 0.0
		drains.append(Transform3D(Basis(Vector3.UP, yaw), center + offset))

	return {
		"hydrants": hydrants,
		"bins": bins,
		"bollards": bollards,
		"manholes": manholes,
		"drains": drains,
	}


func _east_road_center(i: int) -> float:
	if i >= 0 and i < road_centers_x.size():
		return road_centers_x[i]
	return road_centers_x[road_centers_x.size() - 1]


func _south_road_center(j: int) -> float:
	if j >= 0 and j < road_centers_z.size():
		return road_centers_z[j]
	return road_centers_z[road_centers_z.size() - 1]


## Lowline's wider street prop kit: poster columns, newspaper boxes, bike
## racks, utility cabinets, and shopfront sandwich boards. Placement runs on
## its own seeded RNG after the shared furniture, so the block RNG draw count
## never changes. Returns an empty list for districts without a style entry.
func _plan_street_props(
	rect: Rect2,
	district: int,
	buildings: Array[Dictionary],
	commerce: Dictionary,
	street_benches: Array[Transform3D],
	streetlights: Array[Dictionary],
	furniture: Dictionary
) -> Array[Dictionary]:
	var style: Dictionary = DISTRICT_PROP_STYLE.get(district, {})
	if style.is_empty():
		return []
	var center := Vector3(rect.get_center().x, 0.0, rect.get_center().y)
	var half_x := rect.size.x * 0.5
	var half_z := rect.size.y * 0.5
	var props: Array[Dictionary] = []
	var blocked: Array[Vector3] = []
	for bench in street_benches:
		blocked.append(bench.origin)
	for key in ["hydrants", "bins", "bollards"]:
		for raw in furniture.get(key, []):
			blocked.append((raw as Transform3D).origin)
	for light in streetlights:
		blocked.append(light["position"] as Vector3)
	var shop_blocked: Array[Vector3] = []
	shop_blocked.append_array(blocked)
	for raw_set in commerce.get("cafe_sets", []):
		var cafe_set := raw_set as Dictionary
		for table in cafe_set.get("tables", []):
			shop_blocked.append((table as Transform3D).origin)
		for chair in cafe_set.get("chairs", []):
			shop_blocked.append((chair as Transform3D).origin)
	for raw_set in commerce.get("vendor_sets", []):
		shop_blocked.append(
			((raw_set as Dictionary)["cart"] as Transform3D).origin
		)

	var prop_rng := RandomNumberGenerator.new()
	prop_rng.seed = absi(hash(Vector3i(
		roundi(center.x * 10.0), roundi(center.z * 10.0), 2711
	)))
	var poster_colors: Array = style.get("poster_colors", [Color("#FF4FA3")])
	var bike_colors: Array = style.get(
		"bike_colors", style.get("poster_colors", [Color("#7C8B73")])
	)

	# The first poster column picks the block's busiest curb edge. The shared
	# fixtures (news boxes, bike rack, cabinet) try that edge first, so most
	# blocks read as one street hub instead of four unrelated curbside props.
	var kiosk_edge := -1
	for index in int(style.get("poster_kiosks", 0)):
		var slot := _prop_curb_slot(
			prop_rng, center, half_x, half_z, blocked, 1.05, 1, 0.0, kiosk_edge
		)
		if slot.is_empty():
			continue
		kiosk_edge = int(slot["edge"])
		var points: Array = slot["points"]
		var point: Vector3 = points[0]
		blocked.append(point)
		var color_index := prop_rng.randi_range(0, poster_colors.size() - 1)
		props.append({
			"kind": "poster_kiosk",
			"transform": Transform3D(Basis.IDENTITY, point),
			"color": poster_colors[color_index],
			"accent": poster_colors[(color_index + 1) % poster_colors.size()],
		})

	# Ash Row's community boards face the pavement from the same curb strip as
	# the rest of the kit. One board per block keeps the notice density local.
	for index in int(style.get("notice_boards", 0)):
		var slot := _prop_curb_slot(
			prop_rng, center, half_x, half_z, blocked, 1.05, 1, 0.0, kiosk_edge
		)
		if slot.is_empty():
			continue
		if kiosk_edge < 0:
			kiosk_edge = int(slot["edge"])
		var points: Array = slot["points"]
		var point: Vector3 = points[0]
		blocked.append(point)
		var notice_colors: Array = style.get(
			"notice_colors", [Color("#4E3A2C")]
		)
		var paper_colors: Array = style.get(
			"notice_paper_colors", [Color("#E8DFC8")]
		)
		props.append({
			"kind": "notice_board",
			"transform": Transform3D(
				Basis(Vector3.UP, float(slot["yaw"])), point
			),
			"color": notice_colors[
				prop_rng.randi_range(0, notice_colors.size() - 1)
			],
			"accent": paper_colors[
				prop_rng.randi_range(0, paper_colors.size() - 1)
			],
		})

	var news_count := int(style.get("news_boxes", 0))
	if news_count > 0:
		var news_colors: Array = style.get("news_colors", [Color("#2C6E9B")])
		var slot := _prop_curb_slot(
			prop_rng, center, half_x, half_z, blocked, 0.72, news_count, 0.56, kiosk_edge
		)
		if not slot.is_empty():
			var points: Array = slot["points"]
			var yaw: float = float(slot["yaw"])
			var color_offset := prop_rng.randi_range(0, news_colors.size() - 1)
			for index in points.size():
				var point: Vector3 = points[index]
				blocked.append(point)
				props.append({
					"kind": "news_box",
					"transform": Transform3D(Basis(Vector3.UP, yaw), point),
					"color": news_colors[(color_offset + index) % news_colors.size()],
					"accent": news_colors[
						(color_offset + index + 1) % news_colors.size()
					],
				})

	# Wheelie bins sit in a short run by the kerb, the way a terrace row puts
	# them out the night before collection.
	var bin_count := int(style.get("wheelie_bins", 0))
	if bin_count > 0:
		var bin_colors: Array = style.get("bin_colors", [Color("#3E5A4A")])
		var slot := _prop_curb_slot(
			prop_rng, center, half_x, half_z, blocked, 0.66, bin_count, 0.74, kiosk_edge
		)
		if not slot.is_empty():
			var points: Array = slot["points"]
			var yaw: float = float(slot["yaw"])
			var color_offset := prop_rng.randi_range(0, bin_colors.size() - 1)
			for index in points.size():
				var point: Vector3 = points[index]
				blocked.append(point)
				props.append({
					"kind": "wheelie_bin",
					"transform": Transform3D(Basis(Vector3.UP, yaw), point),
					"color": bin_colors[(color_offset + index) % bin_colors.size()],
					"accent": bin_colors[
						(color_offset + index + 1) % bin_colors.size()
					],
				})

	# Kilnworks keeps its kerbs working: a short drum run, a pallet pair, and a
	# tyre stack sit where a yard would leave them between shifts.
	var drum_count := int(style.get("oil_drums", 0))
	if drum_count > 0:
		var drum_colors: Array = style.get("drum_colors", [Color("#3E5A4A")])
		var slot := _prop_curb_slot(
			prop_rng, center, half_x, half_z, blocked, 0.62, drum_count, 0.72, kiosk_edge
		)
		if not slot.is_empty():
			var points: Array = slot["points"]
			var yaw: float = float(slot["yaw"])
			var color_offset := prop_rng.randi_range(0, drum_colors.size() - 1)
			for index in points.size():
				var point: Vector3 = points[index]
				blocked.append(point)
				props.append({
					"kind": "oil_drum",
					"transform": Transform3D(Basis(Vector3.UP, yaw), point),
					"color": drum_colors[(color_offset + index) % drum_colors.size()],
					"accent": drum_colors[
						(color_offset + index + 1) % drum_colors.size()
					],
				})

	var pallet_count := int(style.get("pallets", 0))
	if pallet_count > 0:
		var pallet_colors: Array = style.get("pallet_colors", [Color("#6B5238")])
		var slot := _prop_curb_slot(
			prop_rng, center, half_x, half_z, blocked, 1.0, pallet_count, 1.25, kiosk_edge
		)
		if not slot.is_empty():
			var points: Array = slot["points"]
			var yaw: float = float(slot["yaw"])
			var color_offset := prop_rng.randi_range(0, pallet_colors.size() - 1)
			for index in points.size():
				var point: Vector3 = points[index]
				blocked.append(point)
				props.append({
					"kind": "pallet_stack",
					"transform": Transform3D(Basis(Vector3.UP, yaw), point),
					"color": pallet_colors[(color_offset + index) % pallet_colors.size()],
					"accent": pallet_colors[
						(color_offset + index + 1) % pallet_colors.size()
					],
				})

	for index in int(style.get("tyre_stacks", 0)):
		var slot := _prop_curb_slot(
			prop_rng, center, half_x, half_z, blocked, 0.78, 1, 0.0, kiosk_edge
		)
		if slot.is_empty():
			continue
		var points: Array = slot["points"]
		var point: Vector3 = points[0]
		blocked.append(point)
		var tyre_colors: Array = style.get("tyre_colors", [Color("#24282B")])
		props.append({
			"kind": "tyre_stack",
			"transform": Transform3D(
				Basis(Vector3.UP, float(slot["yaw"])), point
			),
			"color": tyre_colors[
				prop_rng.randi_range(0, tyre_colors.size() - 1)
			],
			"accent": tyre_colors[
				prop_rng.randi_range(0, tyre_colors.size() - 1)
			],
		})

	for index in int(style.get("post_boxes", 0)):
		var slot := _prop_curb_slot(
			prop_rng, center, half_x, half_z, blocked, 0.62, 1, 0.0, kiosk_edge
		)
		if slot.is_empty():
			continue
		var points: Array = slot["points"]
		var point: Vector3 = points[0]
		blocked.append(point)
		var post_colors: Array = style.get("post_colors", [Color("#2E5C8A")])
		props.append({
			"kind": "post_box",
			"transform": Transform3D(
				Basis(Vector3.UP, float(slot["yaw"])), point
			),
			"color": post_colors[
				prop_rng.randi_range(0, post_colors.size() - 1)
			],
			"accent": Color("#D8C9A4"),
		})

	for index in int(style.get("bike_racks", 0)):
		var slot := _prop_curb_slot(
			prop_rng, center, half_x, half_z, blocked, 1.15, 1, 0.0, kiosk_edge
		)
		if slot.is_empty():
			continue
		var points: Array = slot["points"]
		var point: Vector3 = points[0]
		blocked.append(point)
		var frame_index := prop_rng.randi_range(0, bike_colors.size() - 1)
		props.append({
			"kind": "bike_rack",
			"transform": Transform3D(
				Basis(Vector3.UP, float(slot["yaw"])), point
			),
			"color": bike_colors[frame_index],
			"accent": bike_colors[
				(frame_index + 2) % bike_colors.size()
			],
		})

	for index in int(style.get("utility_cabinets", 0)):
		var slot := _prop_curb_slot(
			prop_rng, center, half_x, half_z, blocked, 0.90, 1, 0.0, kiosk_edge
		)
		if slot.is_empty():
			continue
		var points: Array = slot["points"]
		var point: Vector3 = points[0]
		blocked.append(point)
		var cabinet_color: Color = style.get("cabinet_color", Color("#586863"))
		props.append({
			"kind": "utility_cabinet",
			"transform": Transform3D(
				Basis(Vector3.UP, float(slot["yaw"])), point
			),
			"color": cabinet_color,
			"accent": cabinet_color,
		})

	var board_limit := int(style.get("sandwich_boards", 0))
	if board_limit > 0:
		var board_colors: Array = style.get("board_colors", [Color("#EFE7D6")])
		var chalk_colors: Array = style.get("chalk_colors", [Color("#F5C451")])
		var placed := 0
		for raw in buildings:
			if placed >= board_limit:
				break
			var building := raw as Dictionary
			var interior: Dictionary = building.get("enterable", {})
			if interior.is_empty():
				continue
			var layout := String(interior.get("layout", ""))
			if layout in ["home", "lobby", "reception"]:
				continue
			var base: Vector3 = building["center"]
			var seed_value := absi(hash(Vector3i(
				roundi(base.x * 10.0), roundi(base.z * 10.0), 3319
			)))
			var outward: Vector3 = interior["outward"]
			var tangent: Vector3 = interior["tangent"]
			var door: Vector3 = interior["door_center"]
			var side := -1.0 if (seed_value & 1) == 0 else 1.0
			var board_point: Vector3 = (
				door + tangent * side * 1.35 + outward * 0.80
			)
			board_point.y = 0.12
			if (
				_prop_conflicts(board_point, shop_blocked, 1.15)
				or _prop_conflicts(board_point, blocked, 0.85)
			):
				continue
			shop_blocked.append(board_point)
			blocked.append(board_point)
			placed += 1
			props.append({
				"kind": "sandwich_board",
				"transform": Transform3D(
					Basis(Vector3.UP, atan2(outward.x, outward.z)), board_point
				),
				"color": board_colors[seed_value % board_colors.size()],
				"accent": chalk_colors[(seed_value >> 3) % chalk_colors.size()],
			})

	# Meridian's civic kit: clipped planter boxes, a glowing directory totem,
	# and a short run of bollards. The blocks sit after the shared kit and are
	# gated by their own counts, so other districts keep the exact same draws.
	var planter_count := int(style.get("planter_boxes", 0))
	if planter_count > 0:
		var planter_colors: Array = style.get(
			"planter_colors", [Color("#3F6B7A")]
		)
		var slot := _prop_curb_slot(
			prop_rng, center, half_x, half_z, blocked, 1.05, planter_count, 2.6,
			kiosk_edge
		)
		if not slot.is_empty():
			var points: Array = slot["points"]
			var yaw: float = float(slot["yaw"])
			var color_offset := prop_rng.randi_range(0, planter_colors.size() - 1)
			for index in points.size():
				var point: Vector3 = points[index]
				blocked.append(point)
				props.append({
					"kind": "planter_box",
					"transform": Transform3D(Basis(Vector3.UP, yaw), point),
					"color": planter_colors[
						(color_offset + index) % planter_colors.size()
					],
					"accent": Color("#6FA36B"),
				})

	for index in int(style.get("directory_totems", 0)):
		var slot := _prop_curb_slot(
			prop_rng, center, half_x, half_z, blocked, 0.85, 1, 0.0, kiosk_edge
		)
		if slot.is_empty():
			continue
		var points: Array = slot["points"]
		var point: Vector3 = points[0]
		blocked.append(point)
		var totem_colors: Array = style.get("totem_colors", [Color("#24404D")])
		props.append({
			"kind": "directory_totem",
			"transform": Transform3D(
				Basis(Vector3.UP, float(slot["yaw"])), point
			),
			"color": totem_colors[
				prop_rng.randi_range(0, totem_colors.size() - 1)
			],
			"accent": Color("#8FD3FF"),
		})

	var bollard_count := int(style.get("bollard_clusters", 0))
	if bollard_count > 0:
		var bollard_colors: Array = style.get(
			"bollard_colors", [Color("#3A5F6E")]
		)
		var slot := _prop_curb_slot(
			prop_rng, center, half_x, half_z, blocked, 0.55, 3, 0.9,
			kiosk_edge
		)
		if not slot.is_empty():
			var points: Array = slot["points"]
			var yaw: float = float(slot["yaw"])
			var color_offset := prop_rng.randi_range(0, bollard_colors.size() - 1)
			for index in points.size():
				var point: Vector3 = points[index]
				blocked.append(point)
				props.append({
					"kind": "bollard_cluster",
					"transform": Transform3D(Basis(Vector3.UP, yaw), point),
					"color": bollard_colors[
						(color_offset + index) % bollard_colors.size()
					],
					"accent": Color("#8FD3FF"),
				})
	return props


## Picks a clear slot on one of the four curbside strips and returns evenly
## spaced points along that edge. A single prop and a clustered pair share one
## helper; a zero spacing keeps every point on the same spot.
func _prop_curb_slot(
	rng: RandomNumberGenerator,
	center: Vector3,
	half_x: float,
	half_z: float,
	blocked: Array[Vector3],
	radius: float,
	count: int,
	spacing: float,
	edge_hint := -1
) -> Dictionary:
	var base_edge := edge_hint if edge_hint >= 0 else rng.randi_range(0, 3)
	var anchor_x := rng.randf_range(-maxf(4.0, half_x - 5.0), maxf(4.0, half_x - 5.0))
	var anchor_z := rng.randf_range(-maxf(4.0, half_z - 5.0), maxf(4.0, half_z - 5.0))
	for edge_try in 4:
		var edge_index := (base_edge + edge_try) % 4
		var curb := half_x - 0.62 if edge_index < 2 else half_z - 0.62
		var limit := maxf(4.0, half_z - 5.0) if edge_index < 2 \
			else maxf(4.0, half_x - 5.0)
		var anchor := anchor_z if edge_index < 2 else anchor_x
		for anchor_try in 2:
			var along := anchor if anchor_try == 0 else rng.randf_range(-limit, limit)
			var outward: Vector3 = [
				Vector3(1.0, 0.0, 0.0),
				Vector3(-1.0, 0.0, 0.0),
				Vector3(0.0, 0.0, 1.0),
				Vector3(0.0, 0.0, -1.0),
			][edge_index]
			var tangent := Vector3(-outward.z, 0.0, outward.x)
			var points: Array[Vector3] = []
			var clear := true
			for index in count:
				var offset_along := (
					along + (float(index) - float(count - 1) * 0.5) * spacing
				)
				if absf(offset_along) > limit:
					clear = false
					break
				var point: Vector3 = center + outward * curb + tangent * offset_along
				point.y = 0.12
				if _prop_conflicts(point, blocked, radius):
					clear = false
					break
				points.append(point)
			if clear:
				return {
					"points": points,
					"edge": edge_index,
					"yaw": atan2(outward.x, outward.z),
				}
	return {}


func _prop_conflicts(
	point: Vector3,
	points: Array[Vector3],
	radius: float
) -> bool:
	var limit := radius * radius
	for other in points:
		var dx := other.x - point.x
		var dz := other.z - point.z
		if dx * dx + dz * dz < limit:
			return true
	return false


## Counts the wider street prop kit across the city. Used by acceptance tests
## and available for a future district dressing report.
func street_prop_counts() -> Dictionary:
	var counts := {}
	for block in _blocks:
		for raw in block.get("props", []):
			var kind := String((raw as Dictionary).get("kind", ""))
			counts[kind] = int(counts.get(kind, 0)) + 1
	return counts


## Every planned transform for one prop kind, or all kinds when empty. Used by
## acceptance tests to check placement against the sidewalk walking line.
func street_prop_transforms(kind := "") -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	for block in _blocks:
		for raw in block.get("props", []):
			var entry := raw as Dictionary
			if kind.is_empty() or String(entry.get("kind", "")) == kind:
				result.append(entry["transform"] as Transform3D)
	return result


## World position of the Ash Clock paving where missions and captures stage.
func ash_clock_position() -> Vector3:
	return _block_center(ASH_CLOCK_BLOCK.x, ASH_CLOCK_BLOCK.y) + ASH_CLOCK_ANCHOR_OFFSET


## World position of the Ash Clock tower's centre.
func ash_clock_tower_center() -> Vector3:
	return _block_center(ASH_CLOCK_BLOCK.x, ASH_CLOCK_BLOCK.y)


## World position of the Kilnworks gate where missions and captures stage.
func kilnworks_position() -> Vector3:
	return _block_center(KILNWORKS_BLOCK.x, KILNWORKS_BLOCK.y) + KILNWORKS_ANCHOR_OFFSET


## World position of the Kilnworks stack's centre.
func kilnworks_tower_center() -> Vector3:
	return _block_center(KILNWORKS_BLOCK.x, KILNWORKS_BLOCK.y)


## World position of the Meridian Spire paving where missions stage.
func meridian_position() -> Vector3:
	return _block_center(MERIDIAN_BLOCK.x, MERIDIAN_BLOCK.y) + MERIDIAN_ANCHOR_OFFSET


## World position of the Meridian Spire's centre.
func meridian_tower_center() -> Vector3:
	return _block_center(MERIDIAN_BLOCK.x, MERIDIAN_BLOCK.y)


## Nearest industrial loading bay on one compass side of the stack. The bay
## position is the shed's own authored door, so mission beats stay outside the
## building and under the canopy no matter which block the hash picked.
func kilnworks_dock(side: String) -> Vector3:
	var origin := kilnworks_tower_center()
	var best := Vector3.ZERO
	var best_distance := INF
	for i in GRID_SIZE:
		for j in GRID_SIZE:
			if _district_for(i, j) != District.INDUSTRIAL:
				continue
			for raw in block_buildings(i, j):
				var spec := raw as Dictionary
				var outward: Vector3 = spec.get("outward", Vector3.ZERO)
				var kit: Array = spec.get("industrial", [])
				var door := Vector3.ZERO
				for raw_prop in kit:
					var prop := raw_prop as Dictionary
					if String(prop.get("kind", "")) == "door":
						door = prop["position"] as Vector3
						break
				if door == Vector3.ZERO:
					continue
				var delta := door - origin
				if side == "north" and not (delta.z < 0.0 and absf(delta.z) >= absf(delta.x)):
					continue
				if side == "south" and not (delta.z > 0.0 and absf(delta.z) >= absf(delta.x)):
					continue
				if side == "east" and not (delta.x > 0.0 and absf(delta.x) > absf(delta.z)):
					continue
				if side == "west" and not (delta.x < 0.0 and absf(delta.x) > absf(delta.z)):
					continue
				var distance := door.distance_squared_to(origin)
				if distance < best_distance:
					best_distance = distance
					best = door + outward * 2.6
					best.y = 0.12
	return best


func _choose_block_kind(
	i: int,
	j: int,
	district: int,
	block_rng: RandomNumberGenerator
) -> String:
	# Keep the spawn readable: a plaza around the safehouse and a landmark tower
	# on the block north-east of the player.
	if i == CENTER_INDEX and j == CENTER_INDEX + 1:
		return "plaza"
	if i == CENTER_INDEX + 1 and j == CENTER_INDEX:
		return "buildings"
	if i == CENTER_INDEX and j == CENTER_INDEX:
		return "buildings"
	# Ash Row's clock tower owns its plaza regardless of the district roll, and
	# the four blocks facing it always build terraces so the home anchors exist.
	if i == ASH_CLOCK_BLOCK.x and j == ASH_CLOCK_BLOCK.y:
		return "plaza"
	if ASH_HOME_BLOCKS.has(Vector2i(i, j)):
		return "buildings"
	if i == KILNWORKS_BLOCK.x and j == KILNWORKS_BLOCK.y:
		return "plaza"
	if (
		(i == KILNWORKS_WAREHOUSE_BLOCK.x and j == KILNWORKS_WAREHOUSE_BLOCK.y)
		or (i == KILNWORKS_WORKSHOP_BLOCK.x and j == KILNWORKS_WORKSHOP_BLOCK.y)
	):
		return "buildings"
	if i == MERIDIAN_BLOCK.x and j == MERIDIAN_BLOCK.y:
		return "plaza"
	if (
		(i == MERIDIAN_EXCHANGE_BLOCK.x and j == MERIDIAN_EXCHANGE_BLOCK.y)
		or (i == MERIDIAN_FLOOR_BLOCK.x and j == MERIDIAN_FLOOR_BLOCK.y)
		or (i == MERIDIAN_CONCOURSE_BLOCK.x and j == MERIDIAN_CONCOURSE_BLOCK.y)
	):
		return "buildings"

	var park_chance := 0.03
	var plaza_chance := 0.02
	match district:
		District.COMMERCIAL:
			park_chance = 0.04
			plaza_chance = 0.05
		District.RESIDENTIAL:
			park_chance = 0.08
			plaza_chance = 0.03
		District.INDUSTRIAL:
			park_chance = 0.02
			plaza_chance = 0.01
	var roll := block_rng.randf()
	if roll < park_chance:
		return "park"
	if roll < park_chance + plaza_chance:
		return "plaza"
	return "buildings"


## Block massing. Real blocks are not a fixed set of four corner slots: a
## downtown parcel gets a tower and a rear annex, commercial streets get
## perimeter walls around a service court, residential blocks get attached
## terraces, and industry gets one shed with a working yard.
func _plan_buildings(
	rect: Rect2,
	i: int,
	j: int,
	district: int,
	block_rng: RandomNumberGenerator
) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var center := rect.get_center()
	var landmark := i == CENTER_INDEX + 1 and j == CENTER_INDEX
	if landmark:
		result.append(_make_building(
			Vector3(center.x, 0.12, center.y), 30.0, 30.0, 150.0,
			Color("#3D5268"), District.DOWNTOWN, block_rng, true
		))
		return result

	var force_focus := i == CENTER_INDEX and j == CENTER_INDEX
	var home_edge := int(ASH_HOME_BLOCKS.get(Vector2i(i, j), -1))
	var industrial_layout := ""
	if i == KILNWORKS_WAREHOUSE_BLOCK.x and j == KILNWORKS_WAREHOUSE_BLOCK.y:
		industrial_layout = "warehouse"
	elif i == KILNWORKS_WORKSHOP_BLOCK.x and j == KILNWORKS_WORKSHOP_BLOCK.y:
		industrial_layout = "workshop"
	var meridian_forced := {}
	if i == MERIDIAN_EXCHANGE_BLOCK.x and j == MERIDIAN_EXCHANGE_BLOCK.y:
		meridian_forced = {"archetype": "office", "layout": "reception"}
	elif i == MERIDIAN_FLOOR_BLOCK.x and j == MERIDIAN_FLOOR_BLOCK.y:
		meridian_forced = {"archetype": "office", "layout": "open"}
	elif i == MERIDIAN_CONCOURSE_BLOCK.x and j == MERIDIAN_CONCOURSE_BLOCK.y:
		meridian_forced = {"archetype": "lobby", "layout": "concourse"}
	match district:
		District.DOWNTOWN:
			_plan_downtown_buildings(result, rect, block_rng, force_focus)
		District.COMMERCIAL:
			_plan_commercial_buildings(result, rect, block_rng)
		District.RESIDENTIAL:
			_plan_residential_buildings(result, rect, block_rng, home_edge)
		District.MERIDIAN:
			_plan_meridian_buildings(
				result, rect, block_rng, meridian_forced
			)
		_:
			_plan_industrial_buildings(
				result, rect, block_rng, industrial_layout
			)
	return result


func _plan_downtown_buildings(
	result: Array[Dictionary],
	rect: Rect2,
	rng: RandomNumberGenerator,
	force_focus: bool
) -> void:
	var center := rect.get_center()
	var mx := rect.size.x * 0.5 - 3.4
	var mz := rect.size.y * 0.5 - 3.4
	var colors := DOWNTOWN_COLORS

	if force_focus:
		# A street-level reception podium on the south edge, facing the plaza
		# and the safehouse across the road, with a taller rear tower.
		var depth := clampf(mz * 0.72, 10.5, 14.0)
		var width := clampf(mx * 1.35, 16.0, 24.0)
		_place_building(
			result, rect, center.x, center.y + mz - depth * 0.5,
			width, depth, rng.randf_range(40.0, 68.0),
			colors[rng.randi_range(0, colors.size() - 1)],
			Vector3(0.0, 0.0, 1.0), rng, 0.0, true, false, true, false
		)
		var rear_depth := clampf(mz * 0.52, 8.0, 13.0)
		var rear_width := clampf(mx * 1.05, 14.0, 22.0)
		_place_building(
			result, rect, center.x, center.y - mz + rear_depth * 0.5,
			rear_width, rear_depth, rng.randf_range(55.0, 92.0),
			colors[rng.randi_range(0, colors.size() - 1)],
			Vector3(0.0, 0.0, -1.0), rng, 0.16
		)
		return

	var single := rng.randf() < 0.54 or minf(mx, mz) < 13.5
	if single:
		var width := clampf(minf(mx, mz) * rng.randf_range(1.16, 1.52), 16.0, 27.0)
		var depth := clampf(minf(mx, mz) * rng.randf_range(1.12, 1.48), 16.0, 27.0)
		width = minf(width, mx * 2.0)
		depth = minf(depth, mz * 2.0)
		var ox := clampf(rng.randf_range(-1.8, 1.8), -mx + width * 0.5, mx - width * 0.5)
		var oz := clampf(rng.randf_range(-1.8, 1.8), -mz + depth * 0.5, mz - depth * 0.5)
		_place_building(
			result, rect, center.x + ox, center.y + oz, width, depth,
			rng.randf_range(45.0, 110.0),
			colors[rng.randi_range(0, colors.size() - 1)],
			Vector3(0.0, 0.0, 1.0), rng, 0.22
		)
		return

	# Twin towers split the long axis with a real gap between them.
	var gap := 5.0
	if mx >= mz:
		var width := clampf((2.0 * mx - gap) * 0.46, 11.0, 20.0)
		var depth := clampf(2.0 * mz * 0.74, 16.0, 24.0)
		for side in [-1.0, 1.0]:
			var outward := Vector3(side, 0.0, 0.0)
			_place_building(
				result, rect, center.x + side * (width * 0.5 + gap * 0.5),
				center.y + rng.randf_range(-1.0, 1.0), width, depth,
				rng.randf_range(38.0, 78.0),
				colors[rng.randi_range(0, colors.size() - 1)],
				outward, rng, 0.24
			)
	else:
		var width := clampf(2.0 * mx * 0.74, 16.0, 24.0)
		var depth := clampf((2.0 * mz - gap) * 0.46, 11.0, 20.0)
		for side in [-1.0, 1.0]:
			var outward := Vector3(0.0, 0.0, side)
			_place_building(
				result, rect, center.x + rng.randf_range(-1.0, 1.0),
				center.y + side * (depth * 0.5 + gap * 0.5), width, depth,
				rng.randf_range(38.0, 78.0),
				colors[rng.randi_range(0, colors.size() - 1)],
				outward, rng, 0.24
			)


func _plan_commercial_buildings(
	result: Array[Dictionary],
	rect: Rect2,
	rng: RandomNumberGenerator
) -> void:
	var center := rect.get_center()
	var mx := rect.size.x * 0.5 - 3.2
	var mz := rect.size.y * 0.5 - 3.2
	var colors := COMMERCIAL_COLORS
	var mode := rng.randf()
	var edges: Array[int] = []
	if mode < 0.46:
		if rng.randf() < 0.5:
			edges = [0, 1]
		else:
			edges = [2, 3]
	elif mode < 0.78:
		var drop := rng.randi_range(0, 3)
		for edge in 4:
			if edge != drop:
				edges.append(edge)
	else:
		edges = [0, 1, 2, 3]

	# Two opposite street walls leave a deep rear court. Three or four edges
	# wrap a smaller service court, with the corner bays left to the
	# perpendicular building.
	var ring := edges.size() >= 3
	var ring_depth := clampf(rng.randf_range(9.5, 13.5), 8.0, minf(mx, mz) * 0.78)
	var ring_span_ns := 2.0 * (mx - ring_depth - 0.8)
	var ring_span_ew := 2.0 * (mz - ring_depth - 0.8)
	if ring and (ring_span_ns < 7.0 or ring_span_ew < 7.0):
		if rng.randf() < 0.5:
			edges = [0, 1]
		else:
			edges = [2, 3]
		ring = false

	for edge in edges:
		var height := rng.randf_range(18.0, 55.0)
		if rng.randf() < 0.18:
			height = rng.randf_range(12.0, 19.0)
		var color: Color = colors[rng.randi_range(0, colors.size() - 1)]
		var along_offset := rng.randf_range(-1.0, 1.0)
		if edge < 2:
			var depth := ring_depth if ring else clampf(
				rng.randf_range(10.5, 14.5), 8.0, mz * 0.88
			)
			var width := ring_span_ns if ring else maxf(8.0, 2.0 * mx - 2.0)
			var z := center.y + (-mz + depth * 0.5 if edge == 0 else mz - depth * 0.5)
			var outward := Vector3(0.0, 0.0, -1.0 if edge == 0 else 1.0)
			_place_building(
				result, rect, center.x + along_offset, z, width, depth,
				height, color, outward, rng, 0.32
			)
		else:
			var depth := ring_depth if ring else clampf(
				rng.randf_range(10.5, 14.5), 8.0, mx * 0.88
			)
			var span := ring_span_ew if ring else maxf(8.0, 2.0 * mz - 2.0)
			var x := center.x + (-mx + depth * 0.5 if edge == 2 else mx - depth * 0.5)
			var outward := Vector3(-1.0 if edge == 2 else 1.0, 0.0, 0.0)
			_place_building(
				result, rect, x, center.y + along_offset, depth, span,
				height, color, outward, rng, 0.32
			)


func _plan_residential_buildings(
	result: Array[Dictionary],
	rect: Rect2,
	rng: RandomNumberGenerator,
	home_edge: int
) -> void:
	var center := rect.get_center()
	var mx := rect.size.x * 0.5 - 3.0
	var mz := rect.size.y * 0.5 - 3.0
	var colors := RESIDENTIAL_COLORS
	var edges: Array[int] = [0, 1]
	if rng.randf() >= 0.5:
		edges = [2, 3]
	if home_edge >= 0:
		if home_edge < 2:
			edges = [0, 1]
		else:
			edges = [2, 3]

	for edge in edges:
		var depth := clampf(
			rng.randf_range(9.0, 12.0), 8.0,
			(mz if edge < 2 else mx) * 0.90
		)
		var house_count := rng.randi_range(3, 4)
		var widths: Array[float] = []
		var total := 0.0
		for house in house_count:
			var house_width := rng.randf_range(5.6, 7.0)
			widths.append(house_width)
			total += house_width
		var span_limit := maxf(10.0, (2.0 * mx if edge < 2 else 2.0 * mz) - 2.0)
		if total > span_limit:
			var scale := span_limit / total
			for index in widths.size():
				widths[index] *= scale
			total = span_limit
		var cursor := -total * 0.5
		for house in house_count:
			var house_width: float = widths[house]
			var along := cursor + house_width * 0.5
			cursor += house_width
			var height := rng.randf_range(9.5, 28.0)
			if house % 2 == 1:
				height *= 0.86
			var color: Color = colors[rng.randi_range(0, colors.size() - 1)]
			var is_home := home_edge == edge and house == 0
			match edge:
				0:
					_place_building(
						result, rect, center.x + along, center.y - mz + depth * 0.5,
						house_width, depth, height, color,
						Vector3(0.0, 0.0, -1.0), rng, 0.26, false, is_home, is_home
					)
				1:
					_place_building(
						result, rect, center.x + along, center.y + mz - depth * 0.5,
						house_width, depth, height, color,
						Vector3(0.0, 0.0, 1.0), rng, 0.26, false, is_home, is_home
					)
				2:
					_place_building(
						result, rect, center.x - mx + depth * 0.5, center.y + along,
						depth, house_width, height, color,
						Vector3(-1.0, 0.0, 0.0), rng, 0.26, false, is_home, is_home
					)
				_:
					_place_building(
						result, rect, center.x + mx - depth * 0.5, center.y + along,
						depth, house_width, height, color,
						Vector3(1.0, 0.0, 0.0), rng, 0.26, false, is_home, is_home
					)


## Meridian's massing: cool glass towers with a low annex, or twin towers that
## leave a public forecourt between them. The three authored frontage blocks
## put their enterable hall on the Spire-facing edge so the door, the marker,
## and the kerb all read from the same approach.
func _plan_meridian_buildings(
	result: Array[Dictionary],
	rect: Rect2,
	rng: RandomNumberGenerator,
	forced_interior := {}
) -> void:
	var center := rect.get_center()
	var mx := rect.size.x * 0.5 - 3.4
	var mz := rect.size.y * 0.5 - 3.4
	var colors := MERIDIAN_COLORS
	var spire := meridian_tower_center()
	var toward := spire - Vector3(center.x, 0.0, center.y)
	var outward := Vector3.ZERO
	if absf(toward.x) >= absf(toward.z):
		outward = Vector3(signf(toward.x), 0.0, 0.0)
	else:
		outward = Vector3(0.0, 0.0, signf(toward.z))
	if outward == Vector3.ZERO:
		outward = Vector3(0.0, 0.0, 1.0)

	if not forced_interior.is_empty():
		# Frontage hall on the Spire-facing edge, then a taller rear tower.
		var front_depth := clampf(rng.randf_range(11.0, 14.0), 10.0, mz * 0.92)
		var front_span := clampf(2.0 * mx * rng.randf_range(0.66, 0.76), 16.0, 2.0 * mx)
		var front_height := rng.randf_range(64.0, 96.0)
		var front_color: Color = colors[rng.randi_range(0, colors.size() - 1)]
		if absf(outward.x) > 0.5:
			_place_building(
				result, rect,
				center.x + outward.x * (mx - front_depth * 0.5),
				center.y + rng.randf_range(-1.2, 1.2),
				front_depth, front_span, front_height, front_color,
				outward, rng, 0.0, false, false, false, false, forced_interior
			)
		else:
			_place_building(
				result, rect,
				center.x + rng.randf_range(-1.2, 1.2),
				center.y + outward.z * (mz - front_depth * 0.5),
				front_span, front_depth, front_height, front_color,
				outward, rng, 0.0, false, false, false, false, forced_interior
			)
		var rear_depth := clampf(rng.randf_range(9.5, 12.5), 8.5, mz * 0.88)
		var rear_span := clampf(front_span * rng.randf_range(0.70, 0.84), 12.0, 2.0 * mx)
		var rear_height := rng.randf_range(92.0, 140.0)
		var rear_color: Color = colors[rng.randi_range(0, colors.size() - 1)]
		if absf(outward.x) > 0.5:
			_place_building(
				result, rect,
				center.x - outward.x * (mx - rear_depth * 0.5),
				center.y + rng.randf_range(-1.5, 1.5),
				rear_depth, rear_span, rear_height, rear_color,
				-outward, rng, 0.0
			)
		else:
			_place_building(
				result, rect,
				center.x + rng.randf_range(-1.5, 1.5),
				center.y - outward.z * (mz - rear_depth * 0.5),
				rear_span, rear_depth, rear_height, rear_color,
				-outward, rng, 0.0
			)
		return

	var twin := rng.randf() < 0.44 and minf(mx, mz) >= 13.0
	if twin:
		var gap := 5.0
		if mx >= mz:
			var width := clampf((2.0 * mx - gap) * 0.44, 11.0, 20.0)
			var depth := clampf(2.0 * mz * 0.70, 14.0, 26.0)
			for side in [-1.0, 1.0]:
				_place_building(
					result, rect,
					center.x + side * (width * 0.5 + gap * 0.5),
					center.y + rng.randf_range(-1.2, 1.2),
					width, depth, rng.randf_range(58.0, 140.0),
					colors[rng.randi_range(0, colors.size() - 1)],
					Vector3(side, 0.0, 0.0), rng, 0.28
				)
		else:
			var width := clampf(2.0 * mx * 0.70, 16.0, 24.0)
			var depth := clampf((2.0 * mz - gap) * 0.44, 11.0, 20.0)
			for side in [-1.0, 1.0]:
				_place_building(
					result, rect,
					center.x + rng.randf_range(-1.2, 1.2),
					center.y + side * (depth * 0.5 + gap * 0.5),
					width, depth, rng.randf_range(58.0, 140.0),
					colors[rng.randi_range(0, colors.size() - 1)],
					Vector3(0.0, 0.0, side), rng, 0.28
				)
		return

	# A single tower on one edge with a low annex across a service court.
	var annex_depth := clampf(rng.randf_range(7.5, 10.5), 7.0, mz * 0.88)
	var annex_span := clampf(2.0 * mx * rng.randf_range(0.32, 0.42), 11.0, 2.0 * mx)
	var tower_depth := clampf(rng.randf_range(11.0, 14.0), 10.0, mz * 0.92)
	var tower_span := clampf(
		2.0 * mx * rng.randf_range(0.52, 0.64), 14.0,
		2.0 * mx - annex_span - 3.0
	)
	var tower_height := rng.randf_range(58.0, 140.0)
	var tower_color: Color = colors[rng.randi_range(0, colors.size() - 1)]
	var annex_color: Color = colors[rng.randi_range(0, colors.size() - 1)]
	if absf(outward.x) > 0.5:
		_place_building(
			result, rect,
			center.x + outward.x * (mx - tower_depth * 0.5),
			center.y + rng.randf_range(-1.5, 1.5),
			tower_depth, tower_span, tower_height, tower_color,
			outward, rng, 0.32
		)
		_place_building(
			result, rect,
			center.x - outward.x * (mx - annex_span * 0.5),
			center.y + rng.randf_range(-1.5, 1.5),
			annex_span, annex_depth, rng.randf_range(14.0, 26.0),
			annex_color, -outward, rng, 0.0
		)
	else:
		_place_building(
			result, rect,
			center.x + rng.randf_range(-1.5, 1.5),
			center.y + outward.z * (mz - tower_depth * 0.5),
			tower_span, tower_depth, tower_height, tower_color,
			outward, rng, 0.32
		)
		_place_building(
			result, rect,
			center.x + rng.randf_range(-1.5, 1.5),
			center.y - outward.z * (mz - annex_depth * 0.5),
			annex_span, annex_depth, rng.randf_range(14.0, 26.0),
			annex_color, -outward, rng, 0.0
		)


func _plan_industrial_buildings(
	result: Array[Dictionary],
	rect: Rect2,
	rng: RandomNumberGenerator,
	forced_layout := ""
) -> void:
	var center := rect.get_center()
	var mx := rect.size.x * 0.5 - 3.2
	var mz := rect.size.y * 0.5 - 3.2
	var colors := INDUSTRIAL_COLORS
	var single := rng.randf() < 0.78 or minf(mx, mz) < 13.0
	if single:
		var width := clampf(2.0 * mx * rng.randf_range(0.68, 0.84), 16.0, 30.0)
		var depth := clampf(2.0 * mz * rng.randf_range(0.62, 0.80), 14.0, 26.0)
		var outward := _cardinal_outward(rng.randi_range(0, 3))
		var ox := rng.randf_range(-1.5, 1.5)
		var oz := rng.randf_range(-1.5, 1.5)
		var forced := (
			{"archetype": "industrial", "layout": forced_layout}
			if not forced_layout.is_empty() else {}
		)
		_place_building(
			result, rect, center.x + ox, center.y + oz, width, depth,
			rng.randf_range(8.0, 18.0),
			colors[rng.randi_range(0, colors.size() - 1)],
			outward, rng, 0.12, false, false, false, true, forced
		)
		return

	var gap := 4.0
	if mx >= mz:
		var width := clampf((2.0 * mx - gap) * 0.46, 10.0, 18.0)
		var depth := clampf(2.0 * mz * 0.70, 12.0, 22.0)
		for side in [-1.0, 1.0]:
			_place_building(
				result, rect, center.x + side * (width * 0.5 + gap * 0.5),
				center.y + rng.randf_range(-1.0, 1.0), width, depth,
				rng.randf_range(7.5, 15.0),
				colors[rng.randi_range(0, colors.size() - 1)],
				Vector3(0.0, 0.0, 1.0), rng, 0.06, false, false, false, false,
				(
					{"archetype": "industrial", "layout": forced_layout}
					if side < 0.0 and not forced_layout.is_empty() else {}
				)
			)
	else:
		var width := clampf(2.0 * mx * 0.70, 12.0, 22.0)
		var depth := clampf((2.0 * mz - gap) * 0.46, 10.0, 18.0)
		for side in [-1.0, 1.0]:
			_place_building(
				result, rect, center.x + rng.randf_range(-1.0, 1.0),
				center.y + side * (depth * 0.5 + gap * 0.5), width, depth,
				rng.randf_range(7.5, 15.0),
				colors[rng.randi_range(0, colors.size() - 1)],
				Vector3(1.0, 0.0, 0.0), rng, 0.06, false, false, false, false,
				(
					{"archetype": "industrial", "layout": forced_layout}
					if side < 0.0 and not forced_layout.is_empty() else {}
				)
			)


func _cardinal_outward(edge: int) -> Vector3:
	match edge:
		0:
			return Vector3(0.0, 0.0, -1.0)
		1:
			return Vector3(0.0, 0.0, 1.0)
		2:
			return Vector3(-1.0, 0.0, 0.0)
		_:
			return Vector3(1.0, 0.0, 0.0)


## Creates one building, attaches its street face and optional interior, and
## appends it to the block plan. Every typology funnels through here so the
## safehouse, landmark, and industrial contracts stay in one place.
func _place_building(
	result: Array[Dictionary],
	rect: Rect2,
	x: float,
	z: float,
	width: float,
	depth: float,
	height: float,
	color: Color,
	outward: Vector3,
	rng: RandomNumberGenerator,
	enterable_chance: float,
	force_focus := false,
	force_home := false,
	force_storefront := false,
	single_lot := false,
	forced_interior := {}
) -> Dictionary:
	var width_clamped := clampf(width, 2.0, rect.size.x - 1.0)
	var depth_clamped := clampf(depth, 2.0, rect.size.y - 1.0)
	var half_x := rect.size.x * 0.5
	var half_z := rect.size.y * 0.5
	x = clampf(x, rect.position.x + width_clamped * 0.5, rect.end.x - width_clamped * 0.5)
	z = clampf(z, rect.position.y + depth_clamped * 0.5, rect.end.y - depth_clamped * 0.5)
	var footprint := Rect2(
		x - width_clamped * 0.5, z - depth_clamped * 0.5,
		width_clamped, depth_clamped
	)
	if footprint.intersects(SAFEHOUSE_LOT):
		return {}
	var district := _district_for(
		nearest_axis_index(BLOCK_CENTERS_X, rect.get_center().x),
		nearest_axis_index(BLOCK_CENTERS_Z, rect.get_center().y)
	)
	# Legacy districts keep their historical Residential style argument so
	# their RNG stream and facades do not change. Meridian is new content and
	# needs the real district so its curtain-wall styling applies.
	var model_district := (
		district if district == District.MERIDIAN else _district_for(0, 0)
	)
	var building := _make_building(
		Vector3(x, 0.12, z), width_clamped, depth_clamped, height,
		color, model_district, rng, false
	)
	building["district"] = district
	building["outward"] = outward
	if force_storefront or force_focus or force_home:
		if (building["storefront"] as Dictionary).is_empty():
			building["storefront"] = {
				"height": rng.randf_range(3.0, 3.9),
				"color": color.darkened(rng.randf_range(0.28, 0.48)),
				"seed": rng.randi(),
			}
	if district == District.INDUSTRIAL:
		_plan_industrial_kit(building, outward, rect, single_lot)
	# Keep the old draw order for every lot so the rest of the block's RNG
	# sequence stays put. Industry only enters through the two authored
	# Kilnworks frontages, never through the generic enterable roll.
	var want_enterable := force_focus or force_home
	var forced := not forced_interior.is_empty()
	if not want_enterable:
		var enterable_roll := rng.randf()
		want_enterable = (
			forced
			or (
				district != District.INDUSTRIAL
				and enterable_roll < enterable_chance
			)
		)
	var storefront := building["storefront"] as Dictionary
	if want_enterable and (district == District.INDUSTRIAL or forced) and storefront.is_empty():
		storefront = {
			"height": rng.randf_range(3.0, 3.9),
			"color": color.darkened(rng.randf_range(0.28, 0.48)),
			"seed": rng.randi(),
		}
		building["storefront"] = storefront
	if want_enterable and not storefront.is_empty():
		if district == District.INDUSTRIAL:
			# The shed's loading bay shares this frontage with the carved
			# personnel entrance, so keep the sawtooth, silo, and fascia but
			# clear the doors, canopies, signs, posts, and crates that would
			# otherwise cut through the room.
			var kept: Array[Dictionary] = []
			var kit: Array = building["industrial"]
			for raw_prop in kit:
				var kind := String((raw_prop as Dictionary).get("kind", ""))
				if kind in ["door", "canopy", "sign", "post", "crate"]:
					continue
				kept.append(raw_prop as Dictionary)
			building["industrial"] = kept
		enterable_buildings.append(_attach_interior(
			building, outward, district, rng, force_focus, force_home,
			forced_interior
		))
	result.append(building)
	return building


## Industrial lots need more than a blank shed wall. Sawtooth roofs, silos, and
## truck doors are hashed from the footprint rather than drawn from the block
## RNG, so the existing city layout and building sequence stay identical.
func _plan_industrial_kit(
	building: Dictionary,
	outward: Vector3,
	block_rect: Rect2,
	single_lot: bool
) -> void:
	var base: Vector3 = building["center"]
	var size: Vector3 = building["size"]
	var height := size.y
	var along_x := absf(outward.x) > 0.5
	var span := size.z if along_x else size.x
	var run := size.x if along_x else size.z
	var tangent := Vector3(outward.z, 0.0, -outward.x)
	var top := base + Vector3(0.0, height, 0.0)
	var seed_value := absi(hash(Vector3i(
		roundi(base.x * 10.0), roundi(base.z * 10.0), 6131
	)))
	var kit: Array[Dictionary] = []

	var sawtooth := (seed_value % 100) < 62 and height >= 7.5 and span >= 11.0
	if sawtooth:
		var count := clampi(int(round(span / 5.2)), 2, 6)
		var tooth_width := span / float(count)
		var tooth_height := clampf(run * 0.09, 1.2, 2.6)
		var yaw := atan2(outward.x, outward.z)
		# A sawtooth roof replaces the generic roof clutter: boxes would poke
		# through the teeth and hide the industrial silhouette.
		var roof_props := building["roof"] as Array[Dictionary]
		roof_props.clear()
		for index in count:
			var offset := -span * 0.5 + tooth_width * (index + 0.5)
			kit.append({
				"kind": "sawtooth",
				"position": top + tangent * offset + Vector3.UP * 0.02,
				"size": Vector3(tooth_width, tooth_height, run),
				"yaw": yaw,
				"color": Color("#5F676C").lightened(0.02 * float(index % 2)),
			})
			# A clerestory strip on each tooth's vertical face reads as the
			# glazed north light of a real sawtooth shed. It is opaque in the
			# welded vertex-colour batch, so it never costs a transparent pass.
			kit.append({
				"kind": "box",
				"position": (
					top
					+ tangent * (offset + tooth_width * 0.5 - 0.09)
					+ Vector3.UP * (tooth_height * 0.12)
				),
				"size": Vector3(0.1, tooth_height * 0.68, run * 0.90),
				"yaw": yaw,
				"color": Color("#5D707C"),
			})

	if (seed_value >> 4) % 100 < 82:
		var bay_count := 1 if span < 24.0 else 2
		var door_width := minf(5.6, span * (0.34 if bay_count == 1 else 0.25))
		var door_height := clampf(height * 0.42, 3.2, 4.2)
		for index in bay_count:
			var offset := 0.0
			if bay_count == 1:
				offset = span * 0.16 * (1.0 if (seed_value & 1) == 0 else -1.0)
			else:
				offset = (-0.23 + 0.46 * index) * span
			var door_center := base
			door_center += outward * (run * 0.5 + 0.08)
			door_center += tangent * offset
			door_center.y = base.y
			var door_size := Vector3(door_width, door_height, 0.16)
			var canopy_size := Vector3(door_width + 1.4, 0.24, 2.1)
			if along_x:
				door_size = Vector3(0.16, door_height, door_width)
				canopy_size = Vector3(2.1, 0.24, door_width + 1.4)
			kit.append(_industrial_box(
				door_center, door_size, Color("#262B30"), "door"
			))

			var canopy_center := base
			canopy_center += outward * (run * 0.5 + 1.05)
			canopy_center += tangent * offset
			canopy_center.y = base.y + door_height + 0.35
			kit.append(_industrial_box(
				canopy_center, canopy_size, Color("#3A4147"), "canopy"
			))

			var sign_center := base
			sign_center += outward * (run * 0.5 + 0.16)
			sign_center += tangent * offset
			sign_center.y = base.y + door_height + 0.62
			var sign_size := Vector3(door_width * 0.78, 0.75, 0.12)
			if along_x:
				sign_size = Vector3(0.12, 0.75, door_width * 0.78)
			kit.append({
				"kind": "sign",
				"position": sign_center,
				"size": sign_size,
				"color": Color("#B08A3E"),
			})

			for side in [-1.0, 1.0]:
				var post_center := base
				post_center += outward * (run * 0.5 + 1.92)
				post_center += tangent * (
					offset + side * (door_width * 0.5 + 0.32)
				)
				post_center.y = base.y
				kit.append(_industrial_box(
					post_center,
					Vector3(0.15, door_height + 0.22, 0.15),
					Color("#C79A32"),
					"post"
				))

			var crate_side := (
				-1.0 if ((seed_value >> (index + 5)) & 1) == 0 else 1.0
			)
			var crate_center := base
			crate_center += outward * (run * 0.5 + 0.95)
			crate_center += tangent * (
				offset + crate_side * (door_width * 0.5 + 0.95)
			)
			crate_center.y = base.y
			kit.append(_industrial_box(
				crate_center, Vector3(0.9, 0.75, 0.9),
				Color("#6B5238"), "crate"
			))
			kit.append(_industrial_box(
				crate_center + Vector3(0.0, 0.73, 0.0),
				Vector3(0.65, 0.55, 0.7), Color("#7C6040"), "crate"
			))

	if single_lot and (seed_value >> 9) % 100 < 46:
		# Keep the silo clear of the 1.5 m walker ring, so the side yard reads
		# as industrial without dropping a solid cylinder across a sidewalk.
		var half_x := block_rect.size.x * 0.5
		var half_z := block_rect.size.y * 0.5
		var radius := clampf(
			(minf(half_x, half_z) - 2.0 - span * 0.5 - 0.45) * 0.5, 0.9, 1.8
		)
		var side := 1.0 if ((seed_value >> 11) & 1) == 0 else -1.0
		var silo_center := base
		# Silos stand in the side yard, where they read from the street as a
		# vertical counterpoint to the low shed instead of hiding behind it.
		silo_center += tangent * side * (span * 0.5 + radius + 0.45)
		silo_center -= outward * (run * 0.18)
		silo_center.y = base.y
		var block_mid := block_rect.get_center()
		var fits := (
			absf(silo_center.x - block_mid.x) + radius <= half_x - 1.8
			and absf(silo_center.z - block_mid.y) + radius <= half_z - 1.8
		)
		if fits:
			var silo_height := clampf(height + 3.2, 11.5, 19.0)
			var diameter := radius * 2.0
			kit.append({
				"kind": "silo",
				"position": silo_center,
				"size": Vector3(diameter, silo_height, diameter),
				"color": Color("#3E4648"),
			})
			kit.append({
				"kind": "silo_cap",
				"position": silo_center + Vector3.UP * silo_height,
				"size": Vector3(diameter, radius * 0.95, diameter),
				"color": Color("#2C3335"),
			})
			for band_fraction in [0.30, 0.55, 0.78]:
				kit.append({
					"kind": "silo_band",
					"position": silo_center + Vector3.UP * (
						silo_height * band_fraction
					),
					"size": Vector3(
						diameter * 1.04, 0.16, diameter * 1.04
					),
					"color": Color("#313A3C"),
				})

	# A pale eaves fascia draws the shed's roofline against the dark wall and
	# echoes the galvanised roof, so the block reads as a warehouse from the
	# street even when the facade itself is in shade.
	var fascia_position := base
	fascia_position += outward * (run * 0.5 + 0.11)
	fascia_position.y = base.y + height - 0.46
	var fascia_size := Vector3(span, 0.45, 0.22)
	if along_x:
		fascia_size = Vector3(0.22, 0.45, span)
	kit.append({
		"kind": "fascia",
		"position": fascia_position,
		"size": fascia_size,
		"color": Color("#D6D4C8"),
	})

	building["industrial"] = kit


func _industrial_box(
	position: Vector3,
	size: Vector3,
	color: Color,
	kind := "box"
) -> Dictionary:
	return {
		"kind": kind,
		"position": position,
		"size": size,
		"color": color,
	}


## Carves a street-level room out of the building's ground floor. The block
## data stays pure: CityCell reads this spec to split the tier mesh, build the
## three solid band masses around the opening, and batch the interior dressing.
func _attach_interior(
	building: Dictionary,
	outward: Vector3,
	district: int,
	rng: RandomNumberGenerator,
	is_focus: bool,
	force_home := false,
	forced_interior := {}
) -> Dictionary:
	var size: Vector3 = building["size"]
	var base: Vector3 = building["center"]
	var storefront: Dictionary = building["storefront"]
	var band_height: float = storefront["height"]
	var along_x := absf(outward.x) > 0.5
	var span := size.z if along_x else size.x
	var depth_extent := size.x if along_x else size.z
	var room_width := clampf(span - 3.2, 5.0, 8.0)
	var room_depth := clampf(depth_extent - 2.6, 4.6, 8.0)
	var interior_height := minf(3.05, band_height - 0.45)
	var door_width := 1.8
	var door_height := minf(2.35, interior_height - 0.15)
	var front := base + outward * (depth_extent * 0.5 + 0.25)
	var back := front - outward * room_depth
	var archetype := "shop"
	if district == District.RESIDENTIAL:
		archetype = "lobby"
	elif district == District.DOWNTOWN or district == District.MERIDIAN:
		archetype = "office"
	elif district == District.INDUSTRIAL:
		archetype = "industrial"
	var forced_archetype := String(forced_interior.get("archetype", ""))
	if not forced_archetype.is_empty():
		archetype = forced_archetype
	# Shops get a proper recessed entry alcove; offices, lobbies, and yard
	# rooms a shallower one. The cell builds the reveals and soffit from this.
	var door_recess := 0.55
	if archetype == "shop":
		door_recess = 0.90
	elif archetype == "industrial":
		door_recess = 0.60
	var accent: Color = AWNING_COLORS[rng.randi_range(0, AWNING_COLORS.size() - 1)]
	var interior_seed := rng.randi()
	var layout := "market"
	if archetype == "shop":
		layout = ["market", "boutique", "cafe"][interior_seed % 3]
	elif archetype == "office":
		layout = "reception" if is_focus else ["reception", "open"][interior_seed % 2]
	elif archetype == "industrial":
		layout = String(forced_interior.get("layout", ""))
		if layout.is_empty():
			layout = ["warehouse", "workshop"][interior_seed % 2]
	elif force_home:
		# The authored Ash Row terraces must always read as homes, even though
		# the focus roll would otherwise pick a generic lobby.
		layout = "home"
	else:
		layout = "lobby" if is_focus else ["lobby", "home"][interior_seed % 2]
	# A slice of Lowline's market frontages becomes a nightclub or a hotel.
	# The roll reuses the interior seed, so no extra RNG draw moves the city.
	if archetype == "shop" and district == District.COMMERCIAL and layout == "market":
		# A smaller modulus keeps both venue types present now that the
		# commercial district is a compact wedge instead of a full ring.
		var lowline_roll := interior_seed % 11
		if lowline_roll == 0:
			layout = "club"
		elif lowline_roll == 1:
			layout = "hotel"
	var forced_layout := String(forced_interior.get("layout", ""))
	if not forced_layout.is_empty():
		layout = forced_layout
	# A subset of wide frontages gets a real upper floor. The first tier must
	# carry a stair rise plus a room and its top slab; home halls are skipped
	# because their rear furniture already occupies the stair strip.
	var first_tier: Dictionary = (building["tiers"] as Array)[0]
	var first_tier_height: float = (first_tier["size"] as Vector3).y
	var upper_headroom := first_tier_height - band_height
	var upper := {}
	if (
		layout != "home"
		and layout != "concourse"
		and archetype != "industrial"
		and room_width >= 6.0
		and room_depth >= 6.5
		and upper_headroom >= 3.35
		and (is_focus or interior_seed % 13 == 0)
	):
		# Commercial ground floors get a dwelling above, which is the city's
		# mixed-use case. Offices keep an office upstairs. Lobbies are already
		# residential, so their upper floor is another apartment.
		var upper_kind := "office" if archetype == "office" else "apartment"
		upper = {
			"floor": band_height + 0.12,
			"height": minf(2.55, upper_headroom - 0.45),
			"tier_top": first_tier_height,
			"width": room_width - 0.4,
			"depth": room_depth - 0.4,
			"stair_depth": 1.2,
			"kind": upper_kind,
		}
	var interior := {
		"outward": outward,
		"tangent": Vector3(outward.z, 0.0, -outward.x),
		"front": front,
		"back": back,
		"door_center": Vector3(front.x, base.y, front.z),
		"door_width": door_width,
		"door_height": door_height,
		"door_recess": door_recess,
		"band_height": band_height,
		"room_width": room_width,
		"room_depth": room_depth,
		"interior_height": interior_height,
		"archetype": archetype,
		"layout": layout,
		"accent": accent,
		"seed": interior_seed,
		"upper": upper,
	}
	building["enterable"] = interior
	return {
		"center": base,
		"size": size,
		"district": district,
		"focus": is_focus,
		"door": interior["door_center"],
		"door_width": door_width,
		"door_height": door_height,
		"door_recess": door_recess,
		"outward": outward,
		"tangent": interior["tangent"],
		"archetype": archetype,
		"layout": layout,
		"room_center": (front + back) * 0.5,
		"room_size": Vector3(room_width, interior_height, room_depth),
		"upper": not upper.is_empty(),
		"upper_kind": String(upper.get("kind", "")),
		"mixed_use": archetype == "shop" and String(upper.get("kind", "")) == "apartment",
		"upper_floor": float(upper.get("floor", 0.0)),
		"upper_height": float(upper.get("height", 0.0)),
		"upper_size": Vector3(
			float(upper.get("width", 0.0)),
			float(upper.get("height", 0.0)),
			float(upper.get("depth", 0.0))
		),
	}


func _make_building(
	base_center: Vector3,
	width: float,
	depth: float,
	height: float,
	color: Color,
	district: int,
	block_rng: RandomNumberGenerator,
	landmark: bool
) -> Dictionary:
	var size := Vector3(width, height, depth)
	var tiers: Array[Dictionary] = []
	if height > 32.0:
		# A readable podium and a slimmer tower. Real downtown blocks are a
		# stack of different footprints, not one prism with a stripe.
		var podium_height := clampf(6.0 + block_rng.randf_range(0.0, 4.0), 6.0, 10.0)
		tiers.append({
			"center": base_center + Vector3(0.0, podium_height * 0.5, 0.0),
			"size": Vector3(width, podium_height, depth),
			"podium": true,
		})
		var tower_height := height - podium_height
		var tower_count := 2 if height > 80.0 else 1
		for tower in tower_count:
			var fraction := 0.88 - tower * 0.12
			var tier_height := tower_height / tower_count
			var tier_width := width * fraction
			var tier_depth := depth * fraction
			# A small, bounded offset makes the upper floors feel designed
			# rather than perfectly concentric. It stays inside the footprint.
			var shift := Vector3(
				block_rng.randf_range(-0.5, 0.5) * (width - tier_width),
				0.0,
				block_rng.randf_range(-0.5, 0.5) * (depth - tier_depth)
			)
			tiers.append({
				"center": base_center + shift + Vector3(
					0.0,
					podium_height + tower * tier_height + tier_height * 0.5,
					0.0
				),
				"size": Vector3(tier_width, tier_height, tier_depth),
			})
	else:
		tiers.append({
			"center": base_center + Vector3(0.0, height * 0.5, 0.0),
			"size": size,
		})

	var roof: Array[Dictionary] = []
	var top_tier: Dictionary = tiers[tiers.size() - 1]
	var top_center: Vector3 = top_tier["center"]
	var top_size: Vector3 = top_tier["size"]
	var top := Vector3(top_center.x, base_center.y + height, top_center.z)
	var props := 2 if height < 25.0 else (3 if height < 80.0 else 4)
	for _prop in props:
		var kind := "box"
		if block_rng.randf() < 0.28:
			kind = "vent"
		roof.append({
			"kind": kind,
			"position": top + Vector3(
				block_rng.randf_range(-top_size.x * 0.28, top_size.x * 0.28),
				0.0,
				block_rng.randf_range(-top_size.z * 0.28, top_size.z * 0.28)
			),
			"size": Vector3(
				block_rng.randf_range(1.8, 3.8),
				block_rng.randf_range(0.8, 1.8),
				block_rng.randf_range(1.8, 3.8)
			),
			"color": Color(0.36, 0.38, 0.40),
		})
	if height > 60.0 and block_rng.randf() < 0.72:
		roof.append({
			"kind": "antenna",
			"position": top + Vector3(
				block_rng.randf_range(-top_size.x * 0.18, top_size.x * 0.18),
				0.0,
				block_rng.randf_range(-top_size.z * 0.18, top_size.z * 0.18)
			),
			"height": block_rng.randf_range(8.0, 20.0),
			"color": Color(0.48, 0.50, 0.54),
		})
	elif district == District.RESIDENTIAL and block_rng.randf() < 0.62:
		roof.append({
			"kind": "tank",
			"position": top + Vector3(
				block_rng.randf_range(-top_size.x * 0.18, top_size.x * 0.18),
				0.0,
				block_rng.randf_range(-top_size.z * 0.18, top_size.z * 0.18)
			),
			"size": Vector3(2.2, 2.8, 2.2),
			"color": Color(0.40, 0.34, 0.28),
		})
	if landmark:
		roof.append({
			"kind": "spire",
			"position": top,
			"height": 28.0,
			"color": Color(0.42, 0.50, 0.60),
		})

	# Facade styles keep the skyline from reading as one repeated punched-window
	# grid: glass-curtain towers, horizontal ribbon offices, and smaller
	# residential windows all use the same window batches and shader.
	var window_style := 0
	var window_width := 1.15
	var window_height := 1.45
	var spacing := 2.2 if district == District.DOWNTOWN else 2.8
	var floor_height := 3.1 if district == District.DOWNTOWN else 3.4
	var density := (
		0.0 if district == District.INDUSTRIAL
		else _district_window_density(district)
	)
	var warm_chance := 0.34
	var cool_chance := 0.28
	if district == District.MERIDIAN:
		# Meridian reads as a glass-and-steel business quarter: tight curtain
		# wall bays, a cool interior light mix, and no residential balconies.
		window_style = 2
		window_width = 1.45
		window_height = 1.95
		spacing = 1.8
		floor_height = 3.3
		density = minf(0.92, density + 0.06)
		warm_chance = 0.20
		cool_chance = 0.52
	if district == District.DOWNTOWN or district == District.COMMERCIAL:
		var style_roll := block_rng.randf()
		if style_roll < 0.30:
			window_style = 2
			spacing = 1.55
			window_width = 1.30
			window_height = 2.05
			floor_height = 3.35
			density = minf(0.94, density + 0.14)
			warm_chance = 0.24
			cool_chance = 0.44
		elif style_roll < 0.62:
			window_style = 1
			spacing = 1.8
			window_width = 1.55
			window_height = 1.18
			floor_height = 3.15
			density = minf(0.90, density + 0.08)
			warm_chance = 0.30
			cool_chance = 0.36
	elif district == District.RESIDENTIAL and block_rng.randf() < 0.5:
		window_width = 1.02
		window_height = 1.32
		spacing = 2.95

	var balcony_chance := 0.0
	match district:
		District.RESIDENTIAL:
			balcony_chance = 0.24
		District.COMMERCIAL:
			balcony_chance = 0.10
		District.DOWNTOWN:
			balcony_chance = 0.02
		District.MERIDIAN:
			balcony_chance = 0.0

	var windows := {
		"seed": block_rng.randi(),
		"spacing": spacing,
		"floor_height": floor_height,
		"density": density,
		"warm_chance": warm_chance,
		"cool_chance": cool_chance,
		"width": window_width,
		"height": window_height,
		"style": window_style,
		"balcony_chance": balcony_chance,
	}

	# Street-level storefronts break up the tower bases and give the sidewalk
	# something to read at eye level. Industrial blocks keep their plain sheds.
	var storefront := {}
	if district != District.INDUSTRIAL and block_rng.randf() < 0.78:
		storefront = {
			"height": block_rng.randf_range(3.0, 3.9),
			"color": color.darkened(block_rng.randf_range(0.28, 0.48)),
			"seed": block_rng.randi(),
		}
	elif district == District.DOWNTOWN:
		storefront = {
			"height": 4.2,
			"color": color.darkened(0.42),
			"seed": block_rng.randi(),
		}
	if district == District.INDUSTRIAL and block_rng.randf() < 0.5:
		windows["density"] = 0.18

	var bounds := AABB(
		base_center - Vector3(width * 0.5, 0.0, depth * 0.5),
		Vector3(width, height, depth)
	)
	building_bounds.append(bounds)
	var min_cell := cell_coord_at(bounds.position)
	var max_cell := cell_coord_at(bounds.end)
	for cell_x in range(min_cell.x, max_cell.x + 1):
		for cell_z in range(min_cell.y, max_cell.y + 1):
			var cell := Vector2i(cell_x, cell_z)
			if not cell_building_bounds.has(cell):
				cell_building_bounds[cell] = []
			(cell_building_bounds[cell] as Array).append(bounds)

	# Brick is a presentation style for low-rise frontages, not a new layout
	# draw: hashing the footprint keeps the existing block RNG sequence intact,
	# so adding masonry cannot reshuffle buildings, windows, or street props.
	var brick := false
	if not landmark and height <= 32.0:
		var brick_chance := 0.0
		match district:
			District.RESIDENTIAL:
				brick_chance = 0.44
			District.INDUSTRIAL:
				brick_chance = 0.34
			District.COMMERCIAL:
				brick_chance = 0.16
		if brick_chance > 0.0:
			var style_roll := float(
				absi(hash(Vector3i(
					roundi(base_center.x * 10.0),
					roundi(base_center.z * 10.0),
					739
				))) % 1000
			) / 1000.0
			brick = style_roll < brick_chance

	return {
		"center": base_center,
		"size": size,
		"color": color,
		"brick": brick,
		"tiers": tiers,
		"roof": roof,
		"windows": windows,
		"storefront": storefront,
		"district": district,
		"landmark": landmark,
	}


## Two benches on the sidewalk ring of a building block. The corner choice is
## hashed from the block coordinate rather than drawn from the block RNG, so
## adding street seating does not reshuffle buildings, trees, or lights.
func _plan_street_benches(rect: Rect2, i: int, j: int) -> Array[Transform3D]:
	var center := Vector3(rect.get_center().x, 0.0, rect.get_center().y)
	var half_x := rect.size.x * 0.5
	var half_z := rect.size.y * 0.5
	var edge := absi(i * 92821 + j * 68917) % 4
	var edge_offset_x := half_x - 1.05
	var edge_offset_z := half_z - 1.05
	var along_x := maxf(2.0, half_x - 3.2)
	var along_z := maxf(2.0, half_z - 3.2)
	var result: Array[Transform3D] = []
	for side in [-1.0, 1.0]:
		var offset := Vector3.ZERO
		var yaw := 0.0
		match edge:
			0:
				offset = Vector3(edge_offset_x, 0.0, side * along_z)
				yaw = PI * 0.5
			1:
				offset = Vector3(-edge_offset_x, 0.0, side * along_z)
				yaw = -PI * 0.5
			2:
				offset = Vector3(side * along_x, 0.0, edge_offset_z)
				yaw = 0.0
			_:
				offset = Vector3(side * along_x, 0.0, -edge_offset_z)
				yaw = PI
		result.append(_bench(center + Vector3(offset.x, 0.14, offset.z), yaw))
	return result


## Café sets and vendor carts on the sidewalk in front of shop frontages.
## Placement uses a hash of the building footprint and frontage, never
## block_rng, so adding commerce cannot reshuffle buildings or street props.
func _plan_street_commerce(
	buildings: Array[Dictionary],
	rect: Rect2,
	district: int,
	street_benches: Array[Transform3D]
) -> Dictionary:
	var center := Vector3(rect.get_center().x, 0.0, rect.get_center().y)
	var half_x := rect.size.x * 0.5
	var half_z := rect.size.y * 0.5
	var cafe_sets: Array[Dictionary] = []
	var vendor_sets: Array[Dictionary] = []
	var cafe_limit := 2
	var vendor_limit := 0
	if district == District.COMMERCIAL:
		vendor_limit = 2
	elif district == District.DOWNTOWN:
		vendor_limit = 1
	# Vendor carts stay on commercial frontage; cafés can appear wherever a
	# shop unit was carved out, including residential corner blocks.
	for raw in buildings:
		if cafe_sets.size() >= cafe_limit and vendor_sets.size() >= vendor_limit:
			break
		var building := raw as Dictionary
		var interior: Dictionary = building.get("enterable", {})
		if interior.is_empty():
			continue
		var layout := String(interior.get("layout", ""))
		var base: Vector3 = building["center"]
		var seed_value := absi(hash(Vector3i(
			roundi(base.x * 10.0), roundi(base.z * 10.0), 1471
		)))
		var outward: Vector3 = interior["outward"]
		var tangent: Vector3 = interior["tangent"]
		var door: Vector3 = interior["door_center"]
		var front_offset := Vector2(
			door.x - center.x, door.z - center.z
		).dot(Vector2(outward.x, outward.z))
		var half_toward := half_x if absf(outward.x) > 0.5 else half_z
		var available := (half_toward - 1.3) - front_offset
		var side := -1.0 if (seed_value & 1) == 0 else 1.0
		if layout == "cafe" and cafe_sets.size() < cafe_limit and available >= 1.5:
			var out_dist := clampf(available - 1.10, 1.35, 2.10)
			var tables: Array[Transform3D] = []
			var chairs: Array[Transform3D] = []
			var umbrellas: Array[Transform3D] = []
			var accent: Color = interior["accent"]
			var table_yaw := atan2(outward.x, outward.z)
			for table_side in [-1.0, 1.0]:
				var table_center: Vector3 = door + tangent * table_side * 2.05
				table_center += outward * out_dist
				table_center.y = 0.14
				if _commerce_conflicts(table_center, street_benches, 2.1):
					continue
				tables.append(Transform3D(Basis(Vector3.UP, table_yaw), table_center))
				for chair_side in [-1.0, 1.0]:
					var facing: Vector3 = -tangent * chair_side
					var chair_center: Vector3 = (
						table_center + tangent * chair_side * 0.68
					)
					chairs.append(Transform3D(
						Basis(Vector3.UP, atan2(facing.x, facing.z)),
						chair_center
					))
				if table_side < 0.0 or (seed_value & 4) != 0:
					umbrellas.append(Transform3D(
						Basis(Vector3.UP, table_yaw), table_center
					))
			if not tables.is_empty():
				cafe_sets.append({
					"anchor": door,
					"outward": outward,
					"tangent": tangent,
					"tables": tables,
					"chairs": chairs,
					"umbrellas": umbrellas,
					"umbrella_color": accent,
				})
		elif (
			layout in ["market", "boutique"]
			and vendor_sets.size() < vendor_limit
			and available >= 1.5
			and (seed_value & 7) < 5
		):
			var out_dist := clampf(available - 1.55, 1.25, 2.0)
			var cart_center := door + tangent * side * 3.15
			cart_center += outward * out_dist
			cart_center.y = 0.14
			if _commerce_conflicts(cart_center, street_benches, 2.3):
				continue
			var cart_basis := Basis(Vector3.UP, atan2(outward.x, outward.z))
			var cart := Transform3D(cart_basis, cart_center)
			var canopy := Transform3D(
				cart_basis, cart_center + Vector3(0.0, 2.30, 0.0)
			)
			var service_position := cart_center + outward * 0.78
			service_position.y = 0.32
			var accent: Color = interior["accent"]
			vendor_sets.append({
				"anchor": cart_center,
				"outward": outward,
				"tangent": tangent,
				"cart": cart,
				"canopy": canopy,
				"canopy_color": accent,
				"service": {
					"position": service_position,
					"facing": -outward,
					"kind": "vendor",
					"price": 3,
					"label": "street snack",
				},
			})
	return {"cafe_sets": cafe_sets, "vendor_sets": vendor_sets}


## Keeps new commerce from landing on an existing street bench. The bench
## planner runs first, so this is a deterministic overlap test, not retry RNG.
func _commerce_conflicts(
	point: Vector3,
	street_benches: Array[Transform3D],
	radius: float
) -> bool:
	var limit := radius * radius
	for bench in street_benches:
		var dx := bench.origin.x - point.x
		var dz := bench.origin.z - point.z
		if dx * dx + dz * dz < limit:
			return true
	return false


func _plan_park(rect: Rect2, block_rng: RandomNumberGenerator) -> Dictionary:
	var grass := Rect2(
		rect.position + Vector2(4.0, 4.0),
		rect.size - Vector2(8.0, 8.0)
	)
	var grass_center := grass.get_center()
	var grass_half_x := grass.size.x * 0.5
	var grass_half_z := grass.size.y * 0.5
	var grass_rects: Array[Rect2] = [grass]
	var path_rects: Array[Rect2] = [
		Rect2(grass.position.x, grass_center.y - 1.5, grass.size.x, 3.0),
		Rect2(grass_center.x - 1.5, grass.position.y, 3.0, grass.size.y),
	]
	var trees: Array[Dictionary] = []
	for gx in [-0.625, 0.0, 0.625]:
		for gz in [-0.625, 0.0, 0.625]:
			if absf(gx) < 0.13 or absf(gz) < 0.13:
				continue
			if block_rng.randf() < 0.22:
				continue
			trees.append({
				"position": Vector3(
					grass_center.x + gx * grass_half_x, 0.13,
					grass_center.y + gz * grass_half_z
				),
				"scale": block_rng.randf_range(0.8, 1.35),
			})

	var benches: Array[Transform3D] = [
		_bench(Vector3(grass_center.x - grass_half_x * 0.375, 0.14, grass_center.y + grass_half_z * 0.20), PI),
		_bench(Vector3(grass_center.x + grass_half_x * 0.375, 0.14, grass_center.y - grass_half_z * 0.20), 0.0),
		_bench(Vector3(grass_center.x + grass_half_x * 0.20, 0.14, grass_center.y + grass_half_z * 0.375), -PI * 0.5),
		_bench(Vector3(grass_center.x - grass_half_x * 0.20, 0.14, grass_center.y - grass_half_z * 0.375), PI * 0.5),
	]
	var planters: Array[Transform3D] = []
	for offset in [Vector2(-0.875, -0.875), Vector2(0.875, 0.875)]:
		planters.append(Transform3D(Basis.IDENTITY, Vector3(
			grass_center.x + offset.x * grass_half_x, 0.14,
			grass_center.y + offset.y * grass_half_z
		)))
	return {
		"grass_rects": grass_rects,
		"path_rects": path_rects,
		"trees": trees,
		"benches": benches,
		"planters": planters,
	}


func _plan_plaza(
	rect: Rect2,
	block_rng: RandomNumberGenerator,
	clear_north: bool
) -> Dictionary:
	var plaza := Rect2(
		rect.position + Vector2(3.0, 3.0),
		rect.size - Vector2(6.0, 6.0)
	)
	var plaza_center := plaza.get_center()
	var half_x := plaza.size.x * 0.5
	var half_z := plaza.size.y * 0.5
	var plaza_rects: Array[Rect2] = [plaza]
	var path_rects: Array[Rect2] = [
		Rect2(plaza.position.x, plaza_center.y - 1.2, plaza.size.x, 2.4),
		Rect2(plaza_center.x - 1.2, plaza.position.y, 2.4, plaza.size.y),
	]
	var fountains: Array[Dictionary] = [{
		"center": Vector3(plaza_center.x, 0.14, plaza_center.y),
		"radius": block_rng.randf_range(2.6, 3.6),
	}]

	var trees: Array[Dictionary] = []
	for offset in [
		Vector2(-0.706, -0.706), Vector2(0.706, -0.706),
		Vector2(-0.706, 0.706), Vector2(0.706, 0.706),
	]:
		if clear_north and offset.y < 0.0:
			continue
		if block_rng.randf() < 0.2:
			continue
		var tree_position := Vector3(
			plaza_center.x + offset.x * half_x, 0.14,
			plaza_center.y + offset.y * half_z
		)
		if SAFEHOUSE_LOT.has_point(Vector2(tree_position.x, tree_position.z)):
			continue
		trees.append({
			"position": tree_position,
			"scale": block_rng.randf_range(0.85, 1.2),
		})

	var benches: Array[Transform3D] = []
	for offset in [
		Vector2(-0.382, 0.353),
		Vector2(0.382, 0.353),
		Vector2(-0.382, -0.353),
		Vector2(0.382, -0.353),
	]:
		if clear_north and offset.y < 0.0:
			continue
		var bench_position := Vector3(
			plaza_center.x + offset.x * half_x, 0.14,
			plaza_center.y + offset.y * half_z
		)
		if SAFEHOUSE_LOT.has_point(Vector2(bench_position.x, bench_position.z)):
			continue
		var yaw := PI if offset.y > 0.0 else 0.0
		benches.append(_bench(bench_position, yaw))

	var planters: Array[Transform3D] = []
	for offset in [
		Vector2(-0.853, 0.853),
		Vector2(0.853, 0.853),
		Vector2(-0.853, -0.853),
		Vector2(0.853, -0.853),
	]:
		if clear_north and offset.y < 0.0:
			continue
		var planter_position := Vector3(
			plaza_center.x + offset.x * half_x, 0.14,
			plaza_center.y + offset.y * half_z
		)
		if SAFEHOUSE_LOT.has_point(Vector2(planter_position.x, planter_position.z)):
			continue
		planters.append(Transform3D(Basis.IDENTITY, planter_position))

	return {
		"plaza_rects": plaza_rects,
		"path_rects": path_rects,
		"trees": trees,
		"benches": benches,
		"planters": planters,
		"fountains": fountains,
	}


func _bench(position: Vector3, yaw: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), position)


func _plan_streetlights(rect: Rect2, block_rng: RandomNumberGenerator) -> Array[Dictionary]:
	# One pole at each block corner. Every street edge then has a practical
	# close enough to lay a readable pool on the curb, while the diagonal
	# arrangement keeps intersections from stacking four lights in one spot.
	# Poles sit on the curbside strip, 0.8 m outside the sidewalk walking line,
	# so a patrolling officer never spawns or pauses inside one.
	var center := Vector3(rect.get_center().x, 0.0, rect.get_center().y)
	var edge_x := rect.size.x * 0.5 - 0.7
	var edge_z := rect.size.y * 0.5 - 0.7
	var lights: Array[Dictionary] = []
	for index in 4:
		var corner: Vector3 = [
			Vector3(-edge_x, 0.0, edge_z),
			Vector3(edge_x, 0.0, -edge_z),
			Vector3(edge_x, 0.0, edge_z),
			Vector3(-edge_x, 0.0, -edge_z),
		][index]
		var position: Vector3 = center + corner
		# One roll keeps the block RNG sequence stable: 3.5% broken, 8%
		# flickering, 2.5% switched off, and the rest working. Derive the
		# flicker phase from the pole position instead of consuming more RNG.
		var roll := block_rng.randf()
		var condition := "working"
		if roll < 0.035:
			condition = "broken"
		elif roll < 0.115:
			condition = "flicker"
		var lit := condition == "flicker" or (condition == "working" and roll >= 0.14)
		lights.append({
			"position": position,
			"lit": lit,
			"condition": condition,
			"flicker_seed": fposmod(position.x * 0.37 + position.z * 0.71, 97.0),
			# Two diagonal corners carry the real practical. The other two
			# keep a glowing fixture for the silhouette but no OmniLight, so a
			# cell stays inside the 18-practical budget without dark gaps.
			"practical": index < 2,
		})
	return lights


## Counts the planned streetlight conditions across the whole city. Used by
## acceptance tests and available for a future maintenance job.
func streetlight_condition_counts() -> Dictionary:
	var counts := {"working": 0, "flicker": 0, "broken": 0}
	for block in _blocks:
		for light in block["streetlights"]:
			var condition := String(light.get("condition", "working"))
			counts[condition] = int(counts.get(condition, 0)) + 1
	return counts


func _plan_neon(
	buildings: Array[Dictionary],
	district: int,
	block_rng: RandomNumberGenerator
) -> Array[Dictionary]:
	if buildings.is_empty() or block_rng.randf() > _district_neon_chance(district):
		return []

	var tallest: Dictionary = buildings[0]
	for building in buildings:
		if (building["size"] as Vector3).y > (tallest["size"] as Vector3).y:
			tallest = building

	var building_size: Vector3 = tallest["size"]
	var center: Vector3 = tallest["center"]
	var neon_palette: Array = _street_style(district)["neon_colors"]
	var color: Color = neon_palette[block_rng.randi_range(0, neon_palette.size() - 1)]
	var bands: Array[Dictionary] = [{
		"center": center + Vector3(0, building_size.y - 0.8, 0),
		"size": Vector3(building_size.x + 0.3, 0.4, building_size.z + 0.3),
		"color": color,
	}]

	if (
		district == District.DOWNTOWN
		or district == District.COMMERCIAL
		or district == District.MERIDIAN
	):
		var strips := block_rng.randi_range(1, 2)
		for strip in strips:
			var side := -1.0 if strip % 2 == 0 else 1.0
			bands.append({
				"center": center + Vector3(
					side * (building_size.x * 0.5 + 0.18),
					building_size.y * 0.45,
					block_rng.randf_range(-building_size.z * 0.3, building_size.z * 0.3)
				),
				"size": Vector3(0.25, building_size.y * 0.55, 0.25),
				"color": color,
			})
	return bands


## Materials

func _create_materials() -> void:
	_materials = WorldMaterialsScript.build()
	_materials["lane"] = _make_material(Color("#DCD8CB"), 0.75, 0.0)
	_materials["centerline"] = _make_material(Color("#D8A63A"), 0.75, 0.0)
	_materials["metal"] = _make_material(Color("#43505A"), 0.4, 0.7)
	_materials["trunk"] = _make_material(Color("#4A3728"), 0.95, 0.0)
	_materials["canopy"] = _make_material(Color("#2A3D22"), 0.95, 0.0)
	_materials["bench_wood"] = _make_material(Color("#6A4A32"), 0.9, 0.0)
	_materials["planter"] = _make_material(Color("#6A6258"), 0.9, 0.0)
	_materials["foliage"] = _make_material(Color("#39532E"), 0.95, 0.0)
	_materials["hydrant"] = _make_material(Color("#9E2B22"), 0.5, 0.3)
	_materials["bin"] = _make_material(Color("#2C3A31"), 0.55, 0.45)
	_materials["grate"] = _make_material(Color("#23282B"), 0.45, 0.8)
	_materials["window_warm"] = _make_window_material(
		Color("#FFD7A0"), 1.35, 0.60, false
	)
	_materials["window_cool"] = _make_window_material(
		Color("#A8D8FF"), 1.15, 0.52, false
	)
	_materials["window_dark"] = _make_window_material(
		Color("#0D1824"), 0.02, 0.30, false
	)
	_materials["window_shop"] = _make_window_material(
		Color("#FFD09A"), 0.68, 0.0, true
	)
	# One facade material for the whole city. Per-instance custom data picks
	# the warm/cool/dark/shopfront preset, so a cell submits one window draw
	# instead of four. The procedural shader is unchanged.
	var merged_window := _make_window_material(
		Color("#FFD7A0"), 1.35, 0.60, false
	)
	merged_window.set_shader_parameter("variant_mode", 1.0)
	_materials["window_merged"] = merged_window

	var water := _make_material(Color("#2F6F86"), 0.2, 0.1)
	water.emission_enabled = true
	water.emission = Color("#2F8FA6")
	water.emission_energy_multiplier = 0.25
	_materials["water"] = water

	# Pre-create every district colour so cells only ever share materials.
	for colors in [
		DOWNTOWN_COLORS, COMMERCIAL_COLORS, RESIDENTIAL_COLORS,
		INDUSTRIAL_COLORS, MERIDIAN_COLORS,
	]:
		for color in colors:
			_building_material(color)


func get_materials() -> Dictionary:
	return _materials


func get_building_materials() -> Dictionary:
	return _building_materials


func _make_material(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material


func _make_window_material(
	color: Color,
	emission_energy: float,
	blind_strength: float,
	shop: bool
) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = WINDOW_SHADER
	material.set_shader_parameter("pane_color", color)
	material.set_shader_parameter("pane_energy", emission_energy)
	material.set_shader_parameter("frame_color", Color("#20242B"))
	material.set_shader_parameter("frame_width", 0.038 if shop else 0.075)
	material.set_shader_parameter("blinds_strength", blind_strength)
	material.set_shader_parameter("shopfront", 1.0 if shop else 0.0)
	return material


func _building_material(color: Color) -> StandardMaterial3D:
	var key := color.to_html()
	if _building_materials.has(key):
		return _building_materials[key]
	var material := WorldMaterialsScript.facade(color)
	_building_materials[key] = material
	return material


## Block data

func _block_curbs(rect: Rect2) -> Array[Rect2]:
	var thickness := 0.3
	var edge_x := rect.size.x * 0.5 - thickness * 0.5
	var edge_z := rect.size.y * 0.5 - thickness * 0.5
	var center := rect.get_center()
	var rects: Array[Rect2] = []
	rects.append(Rect2(rect.position.x, center.y - edge_z - thickness * 0.5, rect.size.x, thickness))
	rects.append(Rect2(rect.position.x, center.y + edge_z - thickness * 0.5, rect.size.x, thickness))
	rects.append(Rect2(center.x - edge_x - thickness * 0.5, rect.position.y, thickness, rect.size.y))
	rects.append(Rect2(center.x + edge_x - thickness * 0.5, rect.position.y, thickness, rect.size.y))
	return rects


## Cell planning

func cell_rect(coord: Vector2i) -> Rect2:
	return Rect2(
		Vector2(coord.x * CELL_SIZE, coord.y * CELL_SIZE),
		Vector2(CELL_SIZE, CELL_SIZE)
	)


func cell_coord_at(position: Vector3) -> Vector2i:
	return Vector2i(
		floori(position.x / CELL_SIZE),
		floori(position.z / CELL_SIZE)
	)


## Distance from a world XZ point to a cell's axis-aligned bounds. Zero when
## the point is inside the cell.
func cell_distance(coord: Vector2i, point: Vector2) -> float:
	var rect := cell_rect(coord)
	var closest := Vector2(
		clampf(point.x, rect.position.x, rect.end.x),
		clampf(point.y, rect.position.y, rect.end.y)
	)
	return point.distance_to(closest)


func city_cell_coords() -> Array[Vector2i]:
	return _cell_coords


## Pure, thread-safe clip of the immutable block data to one cell. Called on
## worker threads by [CityStreamer]; creates no nodes or resources.
func plan_cell(coord: Vector2i) -> CityCellPlan:
	var plan := CityCellPlan.new()
	plan.coord = coord
	plan.rect = cell_rect(coord)

	for block in _blocks:
		var sidewalk: Rect2 = block["sidewalk"]
		var slab := sidewalk.intersection(plan.rect)
		if slab.has_area():
			plan.slabs.append(slab)

		for grass in block["grass_rects"]:
			var clipped: Rect2 = (grass as Rect2).intersection(plan.rect)
			if clipped.has_area():
				plan.grass_rects.append(clipped)
		for plaza in block["plaza_rects"]:
			var clipped: Rect2 = (plaza as Rect2).intersection(plan.rect)
			if clipped.has_area():
				plan.plaza_rects.append(clipped)
		for path in block["path_rects"]:
			var clipped: Rect2 = (path as Rect2).intersection(plan.rect)
			if clipped.has_area():
				plan.path_rects.append(clipped)

		var curbs: Array = block["curbs"]
		for curb in curbs:
			var curb_rect: Rect2 = curb
			var clipped := curb_rect.intersection(plan.rect)
			if clipped.has_area():
				plan.curbs.append(_curb_transform(clipped))

		var buildings: Array = block["buildings"]
		for building in buildings:
			var base: Vector3 = building["center"]
			if plan.rect.has_point(Vector2(base.x, base.z)):
				plan.buildings.append(building)
				_append_windows(plan, building)
				if bool(building.get("landmark", false)):
					_append_landmark_sign(plan, building)

		for streetlight in block["streetlights"]:
			var light_position: Vector3 = streetlight["position"]
			if plan.rect.has_point(Vector2(light_position.x, light_position.z)):
				plan.streetlights.append(streetlight)

		for band in block["neon"]:
			var neon_center: Vector3 = band["center"]
			if plan.rect.has_point(Vector2(neon_center.x, neon_center.z)):
				plan.neon.append(band)

		for tree in block["trees"]:
			var tree_position: Vector3 = tree["position"]
			if plan.rect.has_point(Vector2(tree_position.x, tree_position.z)):
				plan.trees.append(Transform3D(
					Basis.IDENTITY.scaled(Vector3.ONE * float(tree["scale"])),
					tree_position
				))
		for bench in block["benches"]:
			var bench_transform: Transform3D = bench
			if plan.rect.has_point(Vector2(bench_transform.origin.x, bench_transform.origin.z)):
				plan.benches.append(bench_transform)
		for bench in block.get("street_benches", []):
			var street_bench: Transform3D = bench
			if plan.rect.has_point(Vector2(street_bench.origin.x, street_bench.origin.z)):
				plan.street_benches.append(street_bench)
		var commerce: Dictionary = block.get("commerce", {})
		for raw_set in commerce.get("cafe_sets", []):
			var cafe_set := raw_set as Dictionary
			var cafe_anchor: Vector3 = cafe_set["anchor"]
			if not plan.rect.has_point(Vector2(cafe_anchor.x, cafe_anchor.z)):
				continue
			for table in cafe_set.get("tables", []):
				plan.cafe_tables.append(table as Transform3D)
			for chair in cafe_set.get("chairs", []):
				plan.cafe_chairs.append(chair as Transform3D)
			var umbrella_color: Color = cafe_set.get(
				"umbrella_color", Color(0.9, 0.9, 0.9)
			)
			for umbrella in cafe_set.get("umbrellas", []):
				plan.cafe_umbrellas.append(umbrella as Transform3D)
				plan.cafe_umbrella_colors.append(umbrella_color)
		for raw_set in commerce.get("vendor_sets", []):
			var vendor_set := raw_set as Dictionary
			var vendor_anchor: Vector3 = vendor_set["anchor"]
			if not plan.rect.has_point(Vector2(vendor_anchor.x, vendor_anchor.z)):
				continue
			plan.vendor_carts.append(vendor_set["cart"] as Transform3D)
			plan.vendor_canopies.append(vendor_set["canopy"] as Transform3D)
			plan.vendor_canopy_colors.append(
				vendor_set["canopy_color"] as Color
			)
			var service: Dictionary = vendor_set.get("service", {})
			if not service.is_empty():
				plan.vendor_services.append(service)
		for planter in block["planters"]:
			var planter_transform: Transform3D = planter
			if plan.rect.has_point(Vector2(planter_transform.origin.x, planter_transform.origin.z)):
				plan.planters.append(planter_transform)
		for fountain in block["fountains"]:
			var fountain_center: Vector3 = fountain["center"]
			if plan.rect.has_point(Vector2(fountain_center.x, fountain_center.z)):
				plan.fountains.append(fountain)
		var clock_tower: Dictionary = block.get("clock_tower", {})
		if not clock_tower.is_empty():
			var tower_center: Vector3 = clock_tower["center"]
			if plan.rect.has_point(Vector2(tower_center.x, tower_center.z)):
				plan.clock_tower = clock_tower
		var kiln_stack: Dictionary = block.get("kiln_stack", {})
		if not kiln_stack.is_empty():
			var stack_center: Vector3 = kiln_stack["center"]
			if plan.rect.has_point(Vector2(stack_center.x, stack_center.z)):
				plan.kiln_stack = kiln_stack
		var meridian_spire: Dictionary = block.get("meridian_spire", {})
		if not meridian_spire.is_empty():
			var spire_center: Vector3 = meridian_spire["center"]
			if plan.rect.has_point(Vector2(spire_center.x, spire_center.z)):
				plan.meridian_spire = meridian_spire

		var furniture: Dictionary = block["furniture"]
		_clip_furniture(plan.hydrants, furniture["hydrants"], plan.rect)
		_clip_furniture(plan.bins, furniture["bins"], plan.rect)
		_clip_furniture(plan.bollards, furniture["bollards"], plan.rect)
		_clip_furniture(plan.manholes, furniture["manholes"], plan.rect)
		_clip_furniture(plan.drains, furniture["drains"], plan.rect)
		for raw_prop in block.get("props", []):
			var prop := raw_prop as Dictionary
			var prop_transform := prop["transform"] as Transform3D
			if plan.rect.has_point(Vector2(
				prop_transform.origin.x, prop_transform.origin.z
			)):
				plan.street_props.append(prop)

	_append_paint(plan)
	_append_puddles(plan)
	plan.build_buffers()
	return plan


## Appends every furniture transform whose anchor falls inside the cell. Each
## item belongs to exactly one block, so clipped cells never duplicate props.
func _clip_furniture(
	target: Array[Transform3D],
	source: Array,
	clip: Rect2
) -> void:
	for raw_transform in source:
		var transform: Transform3D = raw_transform
		if clip.has_point(Vector2(transform.origin.x, transform.origin.z)):
			target.append(transform)


## The Lowline landmark is the tower the skyline reads from the spawn plaza.
## Two oversized boards on the faces that overlook the plaza, plus a neon crown
## band, give it an identity without a texture or a font. The sign shader draws
## the frame and letter rhythm procedurally, so the whole tower still batches.
func _append_landmark_sign(plan: CityCellPlan, building: Dictionary) -> void:
	var tiers: Array = building.get("tiers", [])
	if tiers.is_empty():
		return
	# The board sits on the first tower tier, above the podium and below the
	# crown, so the low-rise frontage across the road cannot hide it.
	var tier: Dictionary = tiers[mini(1, tiers.size() - 1)]
	var tier_center: Vector3 = tier["center"]
	var tier_size: Vector3 = tier["size"]
	var sign_y := tier_center.y - tier_size.y * 0.5 + 18.0
	var gold := Color("#E8B04A")
	var teal := Color("#5AD7C0")
	for facing in [Vector3(0.0, 0.0, 1.0), Vector3(-1.0, 0.0, 0.0)]:
		var outward: Vector3 = facing
		var along_x := absf(outward.z) > 0.5
		var half_depth := (tier_size.z if along_x else tier_size.x) * 0.5
		var board_color := gold if along_x else teal
		plan.shop_signs.append({
			"transform": Transform3D(
				_scaled_basis(
					Basis(Vector3.UP, _outward_yaw(outward)),
					Vector3(14.0, 3.4, 0.30)
				),
				Vector3(
					tier_center.x + outward.x * (half_depth + 0.20),
					sign_y,
					tier_center.z + outward.z * (half_depth + 0.20)
				)
			),
			"color": board_color,
		})
		# A neon underline makes the lit board read at night, when the painted
		# face sits in shadow and only the lettering glows.
		plan.neon.append({
			"center": Vector3(
				tier_center.x + outward.x * (half_depth + 0.24),
				sign_y - 1.95,
				tier_center.z + outward.z * (half_depth + 0.24)
			),
			"size": (
				Vector3(13.6, 0.20, 0.14) if along_x else Vector3(0.14, 0.20, 13.6)
			),
			"color": board_color,
		})
	# A crown band: four thin neon runs around the top of the tower.
	var top_tier: Dictionary = tiers[tiers.size() - 1]
	var top_center: Vector3 = top_tier["center"]
	var top_size: Vector3 = top_tier["size"]
	var crown_y := top_center.y + top_size.y * 0.5 - 3.0
	for axis in 4:
		var along_x := axis < 2
		var side := 1.0 if axis % 2 == 0 else -1.0
		var offset := Vector3.ZERO
		var band_size := Vector3.ZERO
		if along_x:
			offset = Vector3(0.0, 0.0, side * (top_size.z * 0.5 + 0.18))
			band_size = Vector3(top_size.x * 0.94, 0.36, 0.22)
		else:
			offset = Vector3(side * (top_size.x * 0.5 + 0.18), 0.0, 0.0)
			band_size = Vector3(0.22, 0.36, top_size.z * 0.94)
		plan.neon.append({
			"center": Vector3(
				top_center.x + offset.x, crown_y, top_center.z + offset.z
			),
			"size": band_size,
			"color": gold,
		})


func _append_windows(plan: CityCellPlan, building: Dictionary) -> void:
	var window: Dictionary = building.get("windows", {})
	if window.is_empty():
		return
	var density: float = window["density"]
	if density <= 0.0:
		return

	var window_rng := RandomNumberGenerator.new()
	window_rng.seed = int(window["seed"])
	var spacing: float = window["spacing"]
	var floor_height: float = window["floor_height"]
	var warm_chance: float = window["warm_chance"]
	var cool_chance: float = window["cool_chance"]
	var window_width: float = window.get("width", 1.15)
	var window_height: float = window.get("height", 1.45)

	for tier in building["tiers"]:
		var center: Vector3 = tier["center"]
		var size: Vector3 = tier["size"]
		var half_w := size.x * 0.5
		var half_d := size.z * 0.5
		var floors := maxi(1, int((size.y - 1.6) / floor_height))
		var cols_x := maxi(1, int((size.x - 2.4) / spacing))
		var cols_z := maxi(1, int((size.z - 2.4) / spacing))
		var start_y := center.y - size.y * 0.5 + floor_height * 0.75
		for floor in floors:
			var y := start_y + floor * floor_height
			if y > center.y + size.y * 0.5 - 1.0:
				break
			for column in cols_x:
				var x := center.x - half_w + 1.2 + (column + 0.5) * ((size.x - 2.4) / cols_x)
				for side: float in [-1.0, 1.0]:
					if window_rng.randf() > density:
						continue
					# Facade panes are single quads, so every window carries a
					# canonical yaw with its width on local X and its normal
					# pointing out of the wall. Sills read that rotation back.
					var z := center.z + side * (half_d + 0.006)
					var transform := Transform3D(
						Basis(Vector3.UP, 0.0 if side > 0.0 else PI)
						* Basis.IDENTITY.scaled(
							Vector3(window_width, window_height, 0.06)
						),
						Vector3(x, y, z)
					)
					_add_window(plan, transform, window_rng, warm_chance, cool_chance)
			for column in cols_z:
				var z := center.z - half_d + 1.2 + (column + 0.5) * ((size.z - 2.4) / cols_z)
				for side: float in [-1.0, 1.0]:
					if window_rng.randf() > density:
						continue
					var x := center.x + side * (half_w + 0.006)
					var transform := Transform3D(
						Basis(Vector3.UP, side * PI * 0.5)
						* Basis.IDENTITY.scaled(
							Vector3(window_width, window_height, 0.06)
						),
						Vector3(x, y, z)
					)
					_add_window(plan, transform, window_rng, warm_chance, cool_chance)

	_append_shop_windows(plan, building)


func _append_shop_windows(plan: CityCellPlan, building: Dictionary) -> void:
	var storefront: Dictionary = building.get("storefront", {})
	if storefront.is_empty():
		return
	var size: Vector3 = building["size"]
	var base: Vector3 = building["center"]
	var band_height: float = storefront["height"]
	var shop_rng := RandomNumberGenerator.new()
	shop_rng.seed = int(storefront["seed"])
	var y := base.y + band_height * 0.56
	var half_w := size.x * 0.5
	var half_d := size.z * 0.5
	var style := _street_style(int(building.get("district", District.COMMERCIAL)))
	var enterable: Dictionary = building.get("enterable", {})
	var facing: Vector3 = building.get("outward", Vector3(0.0, 0.0, 1.0))
	var facing_x := absf(facing.x) > 0.5
	var facing_z := absf(facing.z) > 0.5
	var outward := facing
	var door_span := 0.0
	if not enterable.is_empty():
		outward = enterable["outward"]
		door_span = float(enterable["door_width"]) * 0.5 + 1.25
	if float(style.get("blade_chance", 0.0)) > 0.0:
		# A continuous band above the shop signs, at the height a club or
		# hotel would run its name. It is the strongest street-level cue that
		# this is Lowline rather than the downtown core. The gate is hashed
		# from the footprint so the block RNG keeps its draw sequence.
		var band_roll := float(
			absi(hash(Vector3i(
				roundi(base.x * 10.0),
				roundi(base.z * 10.0),
				977
			))) % 1000
		) / 1000.0
		if band_roll < 0.62:
			var along_x := absf(outward.x) < 0.5
			var band_length := (size.x if along_x else size.z) * 0.92
			var band_palette: Array = style["neon_colors"]
			var band_color: Color = band_palette[
				absi(hash(Vector3i(
					roundi(base.x * 10.0),
					roundi(base.z * 10.0),
					991
				))) % band_palette.size()
			]
			plan.neon.append({
				"center": (
					base
					+ outward * ((size.z * 0.5 if along_x else size.x * 0.5) + 0.2)
					+ Vector3(0.0, 4.6, 0.0)
				),
				"size": (
					Vector3(band_length, 0.22, 0.18)
					if along_x
					else Vector3(0.18, 0.22, band_length)
				),
				"color": band_color,
			})
		# A lit sign board over the recessed entrance. The door itself stays
		# clear of glazing, awnings, and sign boxes. Buildings without a
		# street-level room still get the band, but no entrance board.
		if not enterable.is_empty():
			plan.shop_signs.append({
				"transform": Transform3D(
					_scaled_basis(
						Basis(Vector3.UP, _outward_yaw(outward)),
						Vector3(2.4, 0.5, 0.14)
					),
					Vector3(
						(base.x + outward.x * (size.x * 0.5 + 0.34)),
						base.y + float(enterable["door_height"]) + 0.32,
						(base.z + outward.z * (size.z * 0.5 + 0.34))
					)
				),
				"color": (enterable["accent"] as Color).lightened(0.10),
			})

	# Two to four windows per face, sized like shop glazing rather than rooms.
	var cols_x := maxi(2, int(size.x / 4.2))
	var cols_z := maxi(2, int(size.z / 4.2))
	for side: float in [-1.0, 1.0]:
		if not facing_z or side != signf(facing.z):
			continue
		for column in cols_x:
			if shop_rng.randf() < 0.18:
				continue
			var x := -half_w + 1.6 + (column + 0.5) * ((size.x - 3.2) / cols_x)
			if (
				absf(outward.z) > 0.5
				and side == signf(outward.z)
				and absf(x) < door_span
			):
				continue
			var shop_position := Vector3(
				base.x + x,
				y,
				base.z + side * (half_d + 0.29)
			)
			plan.windows_shop.append(Transform3D(
				Basis(Vector3.UP, 0.0 if side > 0.0 else PI)
				* Basis.IDENTITY.scaled(Vector3(2.1, 1.5, 0.08)),
				shop_position
			))
			_maybe_add_awning(
				plan,
				shop_position,
				Vector3(0.0, 0.0, side),
				2.1,
				style,
				shop_rng
			)
			_maybe_add_shop_sign(
				plan,
				shop_position,
				Vector3(0.0, 0.0, side),
				style,
				shop_rng
			)
			_maybe_add_blade_sign(plan, shop_position, Vector3(0.0, 0.0, side), style)
	for side: float in [-1.0, 1.0]:
		if not facing_x or side != signf(facing.x):
			continue
		for column in cols_z:
			if shop_rng.randf() < 0.18:
				continue
			var z := -half_d + 1.6 + (column + 0.5) * ((size.z - 3.2) / cols_z)
			if (
				absf(outward.x) > 0.5
				and side == signf(outward.x)
				and absf(z) < door_span
			):
				continue
			var shop_position := Vector3(
				base.x + side * (half_w + 0.29),
				y,
				base.z + z
			)
			plan.windows_shop.append(Transform3D(
				Basis(Vector3.UP, side * PI * 0.5)
				* Basis.IDENTITY.scaled(Vector3(2.1, 1.5, 0.08)),
				shop_position
			))
			_maybe_add_awning(
				plan,
				shop_position,
				Vector3(side, 0.0, 0.0),
				2.1,
				style,
				shop_rng
			)
			_maybe_add_shop_sign(
				plan,
				shop_position,
				Vector3(side, 0.0, 0.0),
				style,
				shop_rng
			)
			_maybe_add_blade_sign(plan, shop_position, Vector3(side, 0.0, 0.0), style)


## Yaw that maps a facade plane's local X to the street tangent.
func _outward_yaw(outward: Vector3) -> float:
	if absf(outward.z) > 0.5:
		return 0.0 if outward.z > 0.0 else PI
	return PI * 0.5 if outward.x > 0.0 else -PI * 0.5


## Scales a rotated facade basis on its own axes rather than the world axes.
func _scaled_basis(basis: Basis, size: Vector3) -> Basis:
	return Basis(
		basis.x * size.x,
		basis.y * size.y,
		basis.z * size.z
	)


## Adds a sloped canvas awning over roughly half of the shop bays. The awning
## shades the glazing, gives the storefront a real shadow line, and breaks the
## uniform band that made the ground floor read as a texture strip.
func _maybe_add_awning(
	plan: CityCellPlan,
	window_center: Vector3,
	outward: Vector3,
	width: float,
	style: Dictionary,
	rng: RandomNumberGenerator
) -> void:
	if rng.randf() > float(style["awning_chance"]):
		return
	var yaw := 0.0
	if absf(outward.z) > 0.5:
		yaw = 0.0 if outward.z > 0.0 else PI
	else:
		yaw = PI * 0.5 if outward.x > 0.0 else -PI * 0.5
	var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, 0.13)
	basis = _scaled_basis(basis, Vector3(width + 0.5, 0.09, 1.25))
	var center := window_center + outward * 0.33 + Vector3(0.0, 0.88, 0.0)
	var palette: Array = style["awning_colors"]
	plan.awnings.append({
		"transform": Transform3D(basis, center),
		"color": palette[rng.randi_range(0, palette.size() - 1)],
	})


## A shallow illuminated sign box over the shop glazing. It gives the street
## wall a second scale of detail and a few coloured points at night without a
## texture or a per-sign node.
func _maybe_add_shop_sign(
	plan: CityCellPlan,
	window_center: Vector3,
	outward: Vector3,
	style: Dictionary,
	rng: RandomNumberGenerator
) -> void:
	if rng.randf() > float(style["sign_chance"]):
		return
	var yaw := 0.0
	if absf(outward.z) > 0.5:
		yaw = 0.0 if outward.z > 0.0 else PI
	else:
		yaw = PI * 0.5 if outward.x > 0.0 else -PI * 0.5
	var basis := _scaled_basis(
		Basis(Vector3.UP, yaw), Vector3(2.0, 0.52, 0.14)
	)
	var center := window_center + outward * 0.10 + Vector3(0.0, 1.12, 0.0)
	var palette: Array = style["sign_colors"]
	plan.shop_signs.append({
		"transform": Transform3D(basis, center),
		"color": palette[rng.randi_range(0, palette.size() - 1)].lightened(0.10),
	})


## Lowline's layered signage: a tall board hung off the facade beside the bay.
## The decision is hashed from the footprint rather than drawn from the block
## RNG, so the deterministic city keeps its existing draw sequence.
func _maybe_add_blade_sign(
	plan: CityCellPlan,
	window_center: Vector3,
	outward: Vector3,
	style: Dictionary
) -> void:
	var chance: float = style.get("blade_chance", 0.0)
	if chance <= 0.0:
		return
	var roll := float(
		absi(hash(Vector3i(
			roundi(window_center.x * 10.0),
			roundi(window_center.y * 10.0),
			roundi(window_center.z * 10.0) + 613
		))) % 1000
	) / 1000.0
	if roll >= chance:
		return
	var tangent := Vector3(-outward.z, 0.0, outward.x)
	var side := 1.45 if roll < chance * 0.5 else -1.45
	var center := (
		window_center
		+ outward * 0.75
		+ tangent * side
		+ Vector3(0.0, 1.55, 0.0)
	)
	var palette: Array = style["neon_colors"]
	var color: Color = palette[absi(hash(center)) % palette.size()]
	# Neon batches are axis-aligned boxes, so the board's long side follows
	# the facade it hangs from.
	var board := (
		Vector3(0.16, 2.3, 1.25)
		if absf(outward.z) > 0.5
		else Vector3(1.25, 2.3, 0.16)
	)
	plan.neon.append({
		"center": center,
		"size": board,
		"color": color.lightened(0.16),
	})


func _add_window(
	plan: CityCellPlan,
	transform: Transform3D,
	window_rng: RandomNumberGenerator,
	warm_chance: float,
	cool_chance: float
) -> void:
	var roll := window_rng.randf()
	if roll < warm_chance:
		plan.windows_warm.append(transform)
	elif roll < warm_chance + cool_chance:
		plan.windows_cool.append(transform)
	else:
		plan.windows_dark.append(transform)


func _append_paint(plan: CityCellPlan) -> void:
	for index in road_centers_z.size():
		var z: float = road_centers_z[index]
		if z < plan.rect.position.y or z >= plan.rect.end.y:
			continue
		var width := road_width_z(index)
		var edge_offset := width * 0.5 - 0.85
		for segment in _lane_segment_cache_x:
			var start := maxf(segment.x, plan.rect.position.x)
			var end := minf(segment.y, plan.rect.end.x)
			if end - start <= 1.0:
				continue
			var middle := (start + end) * 0.5
			var length := end - start
			for offset in [-0.14, 0.14]:
				plan.paint_center.append(_box_transform(
					Vector3(middle, 0.018, z + offset),
					Vector3(length, 0.02, 0.12)
				))
			for side: float in [-1.0, 1.0]:
				plan.paint_edge.append(_box_transform(
					Vector3(middle, 0.016, z + side * edge_offset),
					Vector3(length, 0.02, 0.1)
				))

	for index in road_centers_x.size():
		var x: float = road_centers_x[index]
		if x < plan.rect.position.x or x >= plan.rect.end.x:
			continue
		var width := road_width_x(index)
		var edge_offset := width * 0.5 - 0.85
		for segment in _lane_segment_cache_z:
			var start := maxf(segment.x, plan.rect.position.y)
			var end := minf(segment.y, plan.rect.end.y)
			if end - start <= 1.0:
				continue
			var middle := (start + end) * 0.5
			var length := end - start
			for offset in [-0.14, 0.14]:
				plan.paint_center.append(_box_transform(
					Vector3(x + offset, 0.018, middle),
					Vector3(0.12, 0.02, length)
				))
			for side: float in [-1.0, 1.0]:
				plan.paint_edge.append(_box_transform(
					Vector3(x + side * edge_offset, 0.016, middle),
					Vector3(0.1, 0.02, length)
				))

	var stripe_size := Vector3(2.2, 0.02, 0.45)
	for xi in road_centers_x.size():
		var x: float = road_centers_x[xi]
		if x < plan.rect.position.x - 4.0 or x >= plan.rect.end.x + 4.0:
			continue
		var x_half := road_width_x(xi) * 0.5
		for zi in road_centers_z.size():
			var z: float = road_centers_z[zi]
			if not plan.rect.has_point(Vector2(x, z)):
				continue
			var z_half := road_width_z(zi) * 0.5
			for side: float in [-1.0, 1.0]:
				var band_x: float = x + side * (x_half + 1.2)
				var z_reach := int(floor(maxf(1.0, z_half - 1.0)))
				for step in range(-z_reach, z_reach + 1):
					plan.paint_crosswalk.append(_box_transform(
						Vector3(band_x, 0.02, z + step * 1.0),
						stripe_size
					))
				var band_z: float = z + side * (z_half + 1.2)
				var x_reach := int(floor(maxf(1.0, x_half - 1.0)))
				for step in range(-x_reach, x_reach + 1):
					plan.paint_crosswalk.append(_box_transform(
						Vector3(x + step * 1.0, 0.02, band_z),
						stripe_size,
						PI * 0.5
					))


## Scatters shallow puddles along the gutters and wheel ruts of every road
## segment in the cell. Planning is deterministic per cell, so streaming a cell
## back in always produces the same puddles. Visibility is weather-driven at
## attach time; the geometry itself never changes.
func _append_puddles(plan: CityCellPlan) -> void:
	var puddle_rng := RandomNumberGenerator.new()
	puddle_rng.seed = (
		(plan.coord.x * 73856093)
		^ (plan.coord.y * 19349663)
		^ SEED
	)

	for index in road_centers_z.size():
		var z: float = road_centers_z[index]
		if z < plan.rect.position.y or z >= plan.rect.end.y:
			continue
		var half := road_width_z(index) * 0.5
		for segment in _lane_segment_cache_x:
			var start := maxf(segment.x, plan.rect.position.x)
			var end := minf(segment.y, plan.rect.end.x)
			var length := end - start
			if length <= 5.0:
				continue
			for _index in clampi(int(length / 12.0) + 1, 1, 4):
				if puddle_rng.randf() < 0.18:
					continue
				var x := puddle_rng.randf_range(start + 1.0, end - 1.0)
				var side := -1.0 if puddle_rng.randf() < 0.5 else 1.0
				var gutter := puddle_rng.randf() < 0.72
				var offset := side * (
					maxf(0.8, half - puddle_rng.randf_range(1.1, 2.1))
					if gutter
					else puddle_rng.randf_range(1.0, 2.0)
				)
				var along := puddle_rng.randf_range(1.0, 2.0)
				var across := (
					puddle_rng.randf_range(0.55, 1.0)
					if gutter
					else puddle_rng.randf_range(0.35, 0.7)
				)
				plan.puddles.append(_puddle_transform(
					Vector3(x, 0.026, z + offset),
					along,
					across,
					0.0
				))

	for index in road_centers_x.size():
		var x: float = road_centers_x[index]
		if x < plan.rect.position.x or x >= plan.rect.end.x:
			continue
		var half := road_width_x(index) * 0.5
		for segment in _lane_segment_cache_z:
			var start := maxf(segment.x, plan.rect.position.y)
			var end := minf(segment.y, plan.rect.end.y)
			var length := end - start
			if length <= 5.0:
				continue
			for _index in clampi(int(length / 12.0) + 1, 1, 4):
				if puddle_rng.randf() < 0.18:
					continue
				var z := puddle_rng.randf_range(start + 1.0, end - 1.0)
				var side := -1.0 if puddle_rng.randf() < 0.5 else 1.0
				var gutter := puddle_rng.randf() < 0.72
				var offset := side * (
					maxf(0.8, half - puddle_rng.randf_range(1.1, 2.1))
					if gutter
					else puddle_rng.randf_range(1.0, 2.0)
				)
				var along := puddle_rng.randf_range(1.0, 2.0)
				var across := (
					puddle_rng.randf_range(0.55, 1.0)
					if gutter
					else puddle_rng.randf_range(0.35, 0.7)
				)
				plan.puddles.append(_puddle_transform(
					Vector3(x + offset, 0.026, z),
					along,
					across,
					PI * 0.5
				))


func _puddle_transform(
	position: Vector3,
	along: float,
	across: float,
	yaw: float
) -> Transform3D:
	var basis := Basis(Vector3.UP, yaw).scaled(Vector3(along, 1.0, across))
	return Transform3D(basis, position)


func _curb_transform(rect: Rect2) -> Transform3D:
	var size := Vector3(rect.size.x, CURB_HEIGHT, rect.size.y)
	var center := Vector3(
		rect.get_center().x,
		CURB_HEIGHT * 0.5,
		rect.get_center().y
	)
	return Transform3D(Basis.IDENTITY.scaled(size), center)


## Static world

func _create_terrain() -> void:
	terrain = CityTerrainScript.new()
	terrain.name = "Terrain"
	add_child(terrain)
	terrain.build(_materials, CITY_EXTENT)


## The flat city ends at a grass verge, but the street grid does not dead-end
## into it. Short stubs carry each avenue to a perimeter boulevard, which also
## gives the streaming boundary a plausible piece of civil engineering.
func _create_city_edge() -> void:
	var edge := CITY_EXTENT
	var ring := edge + RING_ROAD_OFFSET
	var ring_width := ROAD_WIDTH
	var half_width := ring_width * 0.5
	var stub_length := ring - edge
	var strip_length := (ring + half_width) * 2.0
	var strips: Array[Transform3D] = [
		_box_transform(Vector3(0.0, 0.02, ring), Vector3(strip_length, 0.04, ring_width)),
		_box_transform(Vector3(0.0, 0.02, -ring), Vector3(strip_length, 0.04, ring_width)),
		_box_transform(Vector3(ring, 0.02, 0.0), Vector3(ring_width, 0.04, strip_length)),
		_box_transform(Vector3(-ring, 0.02, 0.0), Vector3(ring_width, 0.04, strip_length)),
	]
	var stubs: Array[Transform3D] = []
	var dashes: Array[Transform3D] = []
	for index in road_centers_x.size():
		var center: float = road_centers_x[index]
		if absf(center) > edge:
			continue
		var width := road_width_x(index)
		var stub_center := edge + stub_length * 0.5
		stubs.append(_box_transform(
			Vector3(center, 0.02, stub_center),
			Vector3(width, 0.04, stub_length)
		))
		stubs.append(_box_transform(
			Vector3(center, 0.02, -stub_center),
			Vector3(width, 0.04, stub_length)
		))
		for side in [-1.0, 1.0]:
			for step in range(0, 3):
				var along := edge + 4.0 + step * 8.0
				dashes.append(_box_transform(
					Vector3(center, 0.045, side * along),
					Vector3(0.14, 0.02, 3.0)
				))
	for index in road_centers_z.size():
		var center: float = road_centers_z[index]
		if absf(center) > edge:
			continue
		var width := road_width_z(index)
		var stub_center := edge + stub_length * 0.5
		stubs.append(_box_transform(
			Vector3(stub_center, 0.02, center),
			Vector3(stub_length, 0.04, width)
		))
		stubs.append(_box_transform(
			Vector3(-stub_center, 0.02, center),
			Vector3(stub_length, 0.04, width)
		))
		for side in [-1.0, 1.0]:
			for step in range(0, 3):
				var along := edge + 4.0 + step * 8.0
				dashes.append(_box_transform(
					Vector3(side * along, 0.045, center),
					Vector3(3.0, 0.02, 0.14)
				))
	for side in [-1.0, 1.0]:
		for along in range(-int(ring) + 8, int(ring) - 4, 8):
			dashes.append(_box_transform(
				Vector3(float(along), 0.045, side * ring),
				Vector3(3.0, 0.02, 0.14)
			))
			dashes.append(_box_transform(
				Vector3(side * ring, 0.045, float(along)),
				Vector3(0.14, 0.02, 3.0)
			))
	_add_world_multimesh(strips, BoxMesh.new(), _materials["asphalt"], "RingRoad")
	_add_world_multimesh(stubs, BoxMesh.new(), _materials["asphalt"], "EdgeRoadStubs")
	_add_world_multimesh(dashes, BoxMesh.new(), _materials["centerline"], "RingRoadDashes")


func _add_world_multimesh(
	transforms: Array[Transform3D],
	mesh: Mesh,
	material: Material,
	node_name: String
) -> void:
	if transforms.is_empty():
		return
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for index in transforms.size():
		multimesh.set_instance_transform(index, transforms[index])
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multimesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(instance)


func _create_ground() -> void:
	var body := StaticBody3D.new()
	body.name = "Ground"
	body.position = Vector3(0, -0.1, 0)
	body.collision_layer = 1
	body.collision_mask = 0

	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	# Keep the visual top at y=0, matching the collision shape.
	box.size = Vector3(GROUND_SIZE, 0.2, GROUND_SIZE)
	mesh.mesh = box
	mesh.material_override = _materials["asphalt"]
	body.add_child(mesh)

	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(GROUND_SIZE, 0.2, GROUND_SIZE)
	collision.shape = shape
	body.add_child(collision)

	add_child(body)
	body.add_to_group("world")


func _compute_lane_segments() -> void:
	_lane_segment_cache_x = _segments_blocked_by(road_centers_x, road_widths_x)
	_lane_segment_cache_z = _segments_blocked_by(road_centers_z, road_widths_z)
	_lane_segment_cache.clear()
	for segment in _lane_segment_cache_x:
		if not _lane_segment_cache.has(segment):
			_lane_segment_cache.append(segment)
	for segment in _lane_segment_cache_z:
		if not _lane_segment_cache.has(segment):
			_lane_segment_cache.append(segment)


## Painted lane runs between the clear zones of crossing roads. `centers` and
## `widths` describe the crossing axis, so a wider arterial clears a wider gap.
func _segments_blocked_by(centers: Array[float], widths: Array[float]) -> Array[Vector2]:
	var result: Array[Vector2] = []
	var edges: Array[float] = [-CITY_EXTENT]
	for index in centers.size():
		var half := 0.0
		if index < widths.size():
			half = widths[index] * 0.5
		else:
			half = ROAD_WIDTH * 0.5
		edges.append(centers[index] - half - 2.3)
		edges.append(centers[index] + half + 2.3)
	edges.append(CITY_EXTENT)
	for index in range(0, edges.size() - 1, 2):
		var start := edges[index]
		var end := edges[index + 1]
		if end - start > 1.0:
			result.append(Vector2(start, end))
	return result


func _lane_segments() -> Array[Vector2]:
	return _lane_segment_cache


func _box_transform(position: Vector3, size: Vector3, yaw := 0.0) -> Transform3D:
	var basis := Basis(Vector3.UP, yaw).scaled(size)
	return Transform3D(basis, position)


## Actors

func _spawn_drivable_cars() -> void:
	var specs := [
		{"position": Vector3(-8, 0.05, 27), "rotation": PI * 0.5, "color": Color("#8E2F33"), "class": "sedan"},
		{"position": Vector3(27, 0.05, -40), "rotation": 0.0, "color": Color("#2E4A5C"), "class": "coupe"},
		{"position": Vector3(-27, 0.05, 60), "rotation": PI, "color": Color("#B08A3E"), "class": "van"},
		{"position": Vector3(90, 0.05, 21), "rotation": PI * 0.5, "color": Color("#3E5E4A"), "class": "bike"},
		{"position": Vector3(-90, 0.05, -33), "rotation": PI * 0.5, "color": Color("#5A3E62"), "class": "muscle"},
		{"position": Vector3(33, 0.05, 90), "rotation": 0.0, "color": Color("#8A5A2E"), "class": "van"},
		{"position": Vector3(-21, 0.05, -90), "rotation": PI, "color": Color("#2E5A62"), "class": "coupe"},
		{"position": Vector3(135, 0.05, 33), "rotation": PI * 0.5, "color": Color("#6A2E3E"), "class": "muscle"},
	]

	for spec in specs:
		var car: Car = CarScene.instantiate() as Car
		if car == null:
			continue
		car.vehicle_class = String(spec.get("class", VehicleClass.DEFAULT_ID))
		car.position = spec["position"]
		car.rotation.y = spec["rotation"]
		car.body_color = spec["color"]
		add_child(car)


## Deterministic class mix for the 48-car ambient fleet. Most cars stay sedans
## so the lane graph behaves exactly as tuned; coupes, muscle cars, vans, and a
## couple of bikes break up the silhouette without flooding the streets with a
## single novelty body.
static func traffic_class_for(index: int) -> String:
	match posmod(index, 20):
		11, 12, 19:
			return "coupe"
		13:
			return "muscle"
		14, 15:
			return "van"
		16:
			return "bike"
		_:
			return "sedan"


func _spawn_traffic() -> void:
	for index in TRAFFIC_COUNT:
		var horizontal := index % 2 == 0
		var road_index := (index >> 1)
		var road: float
		var lane_offset: float
		if horizontal:
			road_index = road_index % road_centers_z.size()
			road = road_centers_z[road_index]
			lane_offset = lane_offset_for_width(road_width_z(road_index))
		else:
			road_index = road_index % road_centers_x.size()
			road = road_centers_x[road_index]
			lane_offset = lane_offset_for_width(road_width_x(road_index))
		var direction_sign := 1.0 if rng.randf() < 0.5 else -1.0
		var along := clampf(
			rng.randfn(0.0, CITY_EXTENT * 0.45),
			-CITY_EXTENT + 24.0,
			CITY_EXTENT - 24.0
		)
		var direction: Vector3
		var start: Vector3

		if horizontal:
			start = Vector3(along, 0.05, road + lane_offset * direction_sign)
			direction = Vector3(direction_sign, 0, 0)
		else:
			start = Vector3(road - lane_offset * direction_sign, 0.05, along)
			direction = Vector3(0, 0, direction_sign)

		var color: Color = TRAFFIC_COLORS[rng.randi_range(0, TRAFFIC_COLORS.size() - 1)]
		var driver_color: Color = JACKET_COLORS[rng.randi_range(0, JACKET_COLORS.size() - 1)]
		var car: TrafficCar = TrafficCarScript.new()
		car.road_centers = road_centers
		car.setup_road_axes(
			road_centers_x, road_centers_z, road_widths_x, road_widths_z
		)
		car.director = _traffic_director
		car.sidewalk_graph = sidewalk_graph
		car.driver_color = driver_color
		car.setup(
			direction,
			start,
			rng.randf_range(9.0, 13.0),
			color,
			CITY_EXTENT + 12.0,
			traffic_class_for(index)
		)
		add_child(car)
		traffic_cars.append(car)


func _spawn_pedestrians() -> void:
	var foreground_count := SPAWN_PEDESTRIAN_NODES.size()
	for index in foreground_count:
		var entry: Array = SPAWN_PEDESTRIAN_NODES[index]
		var start_node := sidewalk_graph.block_node(entry[0], entry[1], entry[2])
		_add_pedestrian(start_node, index)

	var vendor_count := _spawn_street_vendors()

	var used: Dictionary = {}
	var central_radius := 9
	var random_count := PEDESTRIAN_COUNT - foreground_count - vendor_count
	for random_index in random_count:
		var cell := Vector2i(-1, -1)
		var central := random_index < int(random_count * 0.45)
		for _attempt in 24:
			var i: int
			var j: int
			if central:
				i = rng.randi_range(CENTER_INDEX - central_radius, CENTER_INDEX + central_radius)
				j = rng.randi_range(CENTER_INDEX - central_radius, CENTER_INDEX + central_radius)
			else:
				i = rng.randi_range(0, GRID_SIZE - 1)
				j = rng.randi_range(0, GRID_SIZE - 1)
			if not used.has(Vector2i(i, j)):
				cell = Vector2i(i, j)
				used[cell] = true
				break
		if cell.x < 0:
			continue

		var corner := rng.randi_range(0, 3)
		var start_node := sidewalk_graph.block_node(cell.x, cell.y, corner)
		_add_pedestrian(start_node, foreground_count + random_index)


func _add_pedestrian(start_node: int, index: int) -> void:
	var color: Color = JACKET_COLORS[rng.randi_range(0, JACKET_COLORS.size() - 1)]
	var pedestrian: Pedestrian = PedestrianScript.new()
	pedestrian.setup(
		sidewalk_graph,
		start_node,
		rng.randf_range(1.2, 1.8),
		color,
		SEED + index * 7919 + start_node * 131,
		self
	)
	add_child(pedestrian)
	pedestrians.append(pedestrian)


## Staffs a bounded set of carts near the centre. These walkers come out of the
## same population budget as the crowd, but stay on their post behind the
## counter instead of wandering, so a player who walks up to a snack cart finds
## a vendor working it rather than an unattended crate.
func _spawn_street_vendors() -> int:
	var candidates: Array[Dictionary] = []
	for raw in commerce_vendor_stalls:
		candidates.append(raw as Dictionary)
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa: Vector3 = a["staff"]
		var pb: Vector3 = b["staff"]
		return Vector2(pa.x, pa.z).length_squared() \
			< Vector2(pb.x, pb.z).length_squared()
	)
	var chosen: Array[Dictionary] = []
	for raw in candidates:
		if chosen.size() >= STREET_VENDOR_COUNT:
			break
		var stall := raw as Dictionary
		var staff: Vector3 = stall["staff"]
		var clear := true
		for raw_taken in chosen:
			var taken := raw_taken as Dictionary
			var other: Vector3 = taken["staff"]
			if Vector2(staff.x, staff.z).distance_to(
				Vector2(other.x, other.z)
			) < STREET_VENDOR_SPACING:
				clear = false
				break
		if clear:
			chosen.append(stall)
	for index in chosen.size():
		var stall := chosen[index]
		var pedestrian: Pedestrian = PedestrianScript.new()
		pedestrian.setup_vendor(
			sidewalk_graph,
			stall,
			SEED + 14159 + index * 6553,
			self
		)
		add_child(pedestrian)
		pedestrians.append(pedestrian)
		var staffed := stall.duplicate()
		staffed["walker"] = pedestrian
		street_vendors.append(staffed)
	return chosen.size()


## Sends every walker inside the radius running from `origin`. Main wires this
## to gunfire and assaults so the street reacts to a crime as a crowd.
func scare_pedestrians(origin: Vector3, radius: float) -> int:
	var scared := 0
	for pedestrian in pedestrians:
		if not is_instance_valid(pedestrian):
			continue
		if pedestrian.panic_near(origin, radius):
			scared += 1
	return scared
