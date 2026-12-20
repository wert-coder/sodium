class_name CityCell
extends Node3D
## Static geometry for one 128 m city cell.
##
## A cell is built from a [CityCellPlan] while detached from the scene tree,
## then attached as a whole by [CityStreamer]. That keeps a partially built
## cell from ever being visible. Gameplay actors, ground, signals, and the
## sidewalk graph are global and never owned by a cell.

var coord := Vector2i.ZERO
var rect := Rect2()

const WorldMaterialsScript := preload("res://scripts/world/world_materials.gd")
const MeshBatchScript := preload("res://scripts/world/mesh_batch.gd")
const SHOP_SIGN_SHADER := preload(
	"res://assets/materials/world/shop_sign.gdshader"
)
## Top of the raised block slab. Kept in sync with SidewalkGraph.SIDEWALK_Y;
## pedestrians and the player spawn on this plane.
const SIDEWALK_HEIGHT := 0.12
## Puddles appear once the road has taken real rain, not on a merely overcast
## day. The cell toggles one MultiMesh instead of rebuilding geometry.
const PUDDLE_WETNESS := 0.45

var _materials: Dictionary = {}
var _building_materials: Dictionary = {}
var _emissive_materials: Dictionary = {}
var _facade_trims: Array[Transform3D] = []
var _awning_transforms: Array[Transform3D] = []
var _awning_colors: Array[Color] = []
## World-space furniture the street interactor can query without walking the
## scene tree or adding one node per bench/lamp. Benches store the same
## transform used to place the MultiMesh; lamps keep their live light and
## per-fixture material so one toggle cannot darken a whole cell.
var interactable_benches: Array[Transform3D] = []
var interactable_lamps: Array[Dictionary] = []
var interactable_bins: Array[Transform3D] = []
var interactable_hydrants: Array[Transform3D] = []
## Walk-up counters inside enterable rooms. Each entry stores a world-space
## position plus its service kind, price, and label, so the global interactor
## can offer coffee, snacks, the front desk, or mail without per-room nodes.
var interactable_services: Array[Dictionary] = []
## Interior dressing is accumulated while buildings are created and emitted as
## a handful of MultiMeshes per cell. A shop therefore costs collision shapes
## and a light, not twenty draw calls of shelving and stock.
var _int_plaster: Array[Transform3D] = []
var _int_wood: Array[Transform3D] = []
var _int_metal: Array[Transform3D] = []
var _int_glass: Array[Transform3D] = []
var _int_floor_wood: Array[Transform3D] = []
var _int_floor_tile: Array[Transform3D] = []
var _int_emissive: Array[Transform3D] = []
var _int_accent: Array[Transform3D] = []
var _int_accent_colors: Array[Color] = []
var _int_lights: Array[Dictionary] = []
var _interior_materials: Dictionary = {}
var _puddles: MultiMeshInstance3D = null
var _puddle_visible := false
## Building masses are accumulated across the whole cell and flushed as one
## coloured MultiMesh, plus one for roof caps. The instance colour carries the
## building tint, so a dozen palette colours no longer cost a node each while
## silhouette and collision stay identical.
var _building_boxes: Dictionary = {}
## Low-rise brick masses split from the shared concrete batch so the same
## per-cell draw call can carry a real masonry scan instead of a tinted box.
var _brick_boxes: Dictionary = {}
var _building_roofs: Dictionary = {}
## Flat ground pieces (sidewalk slabs, grass, plaza, park paths) were one
## MeshInstance3D each, which made a cell pay ~100 draw calls for boxes that
## share one material. They accumulate here and flush as one MultiMesh per
## material; the sidewalk collision bodies stay individual.
var _flat_batches: Dictionary = {}
## Street furniture is plain-coloured and shadow-free. Unit boxes batch into
## one colour-per-instance MultiMesh; the remaining non-box kit welds into one
## vertex-coloured mesh, keeping a cell's furniture to two draws.
var _prop_entries: Array = []
## Industrial yards weld sawtooth roofs, silos, truck doors, and crates into
## one shadow-casting mesh per cell. The kit is rare enough that the extra
## draw never appears in the downtown spawn view, but it gives the outer ring
## a working silhouette instead of a plain shed.
var _industrial_entries: Array = []
var _industrial_meshes: Dictionary = {}
## Unit-box props go to one colour-per-instance MultiMesh. Welding hundreds
## of identical boxes through SurfaceTool cost several milliseconds per attach;
## instancing keeps the draw count at one while moving only the box transforms.
var _box_prop_transforms: Array[Transform3D] = []
var _box_prop_colors: Array[Color] = []
## Practical streetlight heads all share one vertex-coloured, per-instance
## emissive batch per cell. Each lamp still owns an OmniLight and a proxy
## material for interaction, while the batch carries the visible glow.
var _lamp_fixtures: Array[Dictionary] = []
var _lamp_batch_shader_material: ShaderMaterial = null
## Facade relief, sills, and curbs share the two concrete materials. They queue
## here so a cell submits one trim draw and one curb draw instead of four.
var _concrete_batches: Dictionary = {}
## Roof plant queues by shape for the whole cell. One tower used to emit its own
## batch per kind, so a block of towers paid that draw count once per building.
var _roof_batches: Dictionary = {}
var _roof_spire_tips: Array[Transform3D] = []
## Road paint is flat colour, so centreline, lane edges, and crosswalks weld
## into one vertex-coloured MultiMesh per cell.
var _paint_transforms: Array[Transform3D] = []
var _paint_colors: Array[Color] = []
## Fountain water and crown share a material but different primitives; they
## queue as merge entries so a plaza pays one water draw, not one per piece.
var _fountain_water_entries: Array = []
## Street furniture is batched into MultiMeshes for drawing, so it used to be
## visual-only. One shared static body carries cheap primitive colliders for
## trunks, poles, hydrants, bins, bollards, benches, and planters; shapes are
## cached per size, so hundreds of props add physics proxies without extra
## draw calls or per-prop bodies.
var _prop_body: StaticBody3D = null
var _prop_box_shapes: Dictionary = {}
var _prop_cylinder_shapes: Dictionary = {}


func setup(
	coord_ref: Vector2i,
	rect_ref: Rect2,
	materials: Dictionary,
	building_materials: Dictionary
) -> void:
	coord = coord_ref
	rect = rect_ref
	_materials = materials
	_building_materials = building_materials
	name = "Cell_%d_%d" % [coord.x, coord.y]
	add_to_group("city_cells")


func build(plan: CityCellPlan) -> void:
	_create_paint(plan.paint_center, "paint_center", "centerline")
	_create_paint(plan.paint_edge, "paint_edge", "lane")
	_create_paint(plan.paint_crosswalk, "paint_crosswalk", "lane")
	_flush_paint()
	_create_puddles(plan.puddles)

	for slab in plan.slabs:
		_create_slab(slab)
	for grass in plan.grass_rects:
		_create_surface(grass, "grass", 0.125, 0.02)
	for plaza in plan.plaza_rects:
		_create_surface(plaza, "plaza", 0.125, 0.02)
	for path in plan.path_rects:
		_create_surface(path, "path", 0.14, 0.02)
	_flush_flat_batches()

	var building_body := StaticBody3D.new()
	building_body.name = "Buildings"
	# Bit 1 keeps actors solid; bit 64 is the pedestrian-only building mask so
	# walkers do not catch on curb lips. All buildings share one static body;
	# their collision shapes stay individual.
	building_body.collision_layer = 1 | 64
	building_body.collision_mask = 0
	add_child(building_body)
	for building in plan.buildings:
		_create_building(building, building_body)
	_create_clock_tower(plan.clock_tower, building_body)
	_create_kiln_stack(plan.kiln_stack, building_body)
	_create_meridian_spire(plan.meridian_spire, building_body)
	_flush_building_boxes(_building_boxes, "BuildingMasses", _batch_material())
	_flush_building_boxes(_brick_boxes, "BrickMasses", _brick_batch_material())
	_create_interiors()
	_create_facade_trims()
	_create_window_sills(plan)
	_create_awnings(plan.awnings)
	_create_shop_signs(plan.shop_signs)
	_create_facade_service(plan.buildings)
	_create_industrial(plan.buildings, building_body)
	_create_windows_merged(plan)

	if not plan.curbs.is_empty():
		_create_curbs(plan.curbs)
	_create_street_furniture(plan)
	_create_street_commerce(plan)
	_create_streetlights(plan.streetlights)
	for band in plan.neon:
		_create_neon(band)
	_create_trees(plan.trees)
	var all_benches: Array[Transform3D] = plan.benches.duplicate()
	all_benches.append_array(plan.street_benches)
	_create_benches(all_benches)
	_create_path_lights(plan.benches)
	_create_planters(plan.planters)
	for fountain in plan.fountains:
		_create_fountain(fountain)
	_flush_fountain_water()
	_flush_lamp_fixtures()
	_flush_prop_batch()
	_flush_industrial_kit()
	_flush_concrete_batches()
	_flush_roof_batches()


## Queues concrete relief by material so trims, sills, and curb faces weld into
## one MultiMesh per material inside this cell.
func _queue_concrete(material_key: String, transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
	if not _concrete_batches.has(material_key):
		_concrete_batches[material_key] = []
	(_concrete_batches[material_key] as Array).append_array(transforms)


func _flush_concrete_batches() -> void:
	# Trims and curbs share the concrete scan, so colour per instance lets one
	# cell submit both as a single draw. Sills keep their flat quad mesh and a
	# separate draw; swapping them back to boxes would cost ten triangles a
	# window for a face nobody can see.
	var welded: Array[Transform3D] = []
	var welded_colors: Array[Color] = []
	for key in ["trim", "curb"]:
		if not _concrete_batches.has(key):
			continue
		var material := _materials[key] as StandardMaterial3D
		for raw in _concrete_batches[key]:
			welded.append(raw as Transform3D)
			welded_colors.append(material.albedo_color)
	if not welded.is_empty():
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = true
		multimesh.mesh = BoxMesh.new()
		multimesh.instance_count = welded.size()
		for index in welded.size():
			multimesh.set_instance_transform(index, welded[index])
			multimesh.set_instance_color(index, welded_colors[index])
		var instance := MultiMeshInstance3D.new()
		instance.name = "ConcreteBatch_weld"
		instance.multimesh = multimesh
		instance.material_override = _concrete_weld_material()
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)
	if _concrete_batches.has("sills"):
		var sills: Array[Transform3D] = []
		for raw in _concrete_batches["sills"]:
			sills.append(raw as Transform3D)
		_add_multimesh(
			sills,
			_window_sill_mesh(),
			_materials["curb"],
			"ConcreteBatch_sills",
			false
		)


func _concrete_weld_material() -> StandardMaterial3D:
	if _materials.has("concrete_weld"):
		return _materials["concrete_weld"] as StandardMaterial3D
	var material := (_materials["curb"] as StandardMaterial3D).duplicate()
	material.albedo_color = Color.WHITE
	material.vertex_color_use_as_albedo = true
	_materials["concrete_weld"] = material
	return material


func _create_slab(slab: Rect2) -> void:
	var body := StaticBody3D.new()
	body.name = "Sidewalk"
	body.position = Vector3(
		slab.get_center().x,
		SIDEWALK_HEIGHT * 0.5,
		slab.get_center().y
	)
	body.collision_layer = 1
	body.collision_mask = 0

	var size := Vector3(slab.size.x, SIDEWALK_HEIGHT, slab.size.y)
	_add_flat_box(
		"sidewalk",
		Transform3D(Basis.IDENTITY.scaled(size), body.position)
	)

	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)

	add_child(body)
	body.add_to_group("sidewalks")


## Visual-only raised surface: grass, plaza paving, or a park path. The
## sidewalk body underneath already owns collision.
func _create_surface(surface: Rect2, material_key: String, y: float, height: float) -> void:
	_add_flat_box(
		material_key,
		Transform3D(
			Basis.IDENTITY.scaled(Vector3(surface.size.x, height, surface.size.y)),
			Vector3(surface.get_center().x, y, surface.get_center().y)
		)
	)


func _add_flat_box(material_key: String, transform: Transform3D) -> void:
	if not _flat_batches.has(material_key):
		_flat_batches[material_key] = []
	(_flat_batches[material_key] as Array).append(transform)


func _flush_flat_batches() -> void:
	for raw_key in _flat_batches:
		var key := String(raw_key)
		var transforms: Array[Transform3D] = []
		for raw in _flat_batches[key]:
			transforms.append(raw as Transform3D)
		_add_multimesh(
			transforms,
			BoxMesh.new(),
			_materials[key],
			"Surface_%s" % key,
			false
		)


func _create_building(spec: Dictionary, body: StaticBody3D) -> void:
	var base_center: Vector3 = spec["center"]
	var size: Vector3 = spec["size"]
	var color: Color = spec["color"]
	# The shared cell body sits at the cell origin, so every mesh, trim, and
	# collision below is placed in cell-local world space.
	var body_center := base_center + Vector3(0, size.y * 0.5, 0)

	var material := _building_material(color)
	var brick := bool(spec.get("brick", false))
	var mass_batch := _brick_boxes if brick else _building_boxes
	var mass_material := _brick_batch_material() if brick else material
	var tiers: Array = spec.get("tiers", [])
	var interior: Dictionary = spec.get("enterable", {})
	var upper: Dictionary = interior.get("upper", {})
	var band_height: float = float(interior.get("band_height", 0.0))
	if tiers.is_empty():
		if interior.is_empty():
			_batch_box(mass_batch, mass_material, body_center, size)
		else:
			_batch_box(
				mass_batch, mass_material,
				body_center + Vector3(0, band_height * 0.5, 0),
				Vector3(size.x, size.y - band_height, size.z)
			)
	else:
		var split_ground := not interior.is_empty()
		for tier in tiers:
			var tier_center: Vector3 = tier["center"]
			var tier_size: Vector3 = tier["size"]
			var offset := tier_center - body_center
			if split_ground and tier_center.y - tier_size.y * 0.5 <= base_center.y + 0.01:
				# The street-level room replaces the bottom of the first tier.
				# Keep the same top and footprint, but start the mass above the
				# shopfront band so the doorway is a real hole. Stair buildings
				# rebuild the whole tier as solid masses around the upper room.
				split_ground = false
				if not upper.is_empty():
					continue
				var remaining := tier_size.y - band_height
				if remaining <= 0.4:
					continue
				tier_size.y = remaining
				offset.y += band_height * 0.5
			_batch_box(mass_batch, mass_material, body_center + offset, tier_size)

	# A thin roof parapet gives the skyline a hard, believable edge instead of
	# letting every tower end on a perfectly flat box.
	var top_tier: Dictionary = tiers[tiers.size() - 1] if not tiers.is_empty() else {}
	if not top_tier.is_empty():
		var top_size: Vector3 = top_tier["size"]
		var top_center: Vector3 = top_tier["center"]
		var parapet_y := top_center.y + top_size.y * 0.5 + 0.36
		_add_building_trim(
			material,
			Vector3(top_center.x, parapet_y, top_center.z + top_size.z * 0.5),
			Vector3(top_size.x + 0.4, 0.72, 0.32)
		)
		_add_building_trim(
			material,
			Vector3(top_center.x, parapet_y, top_center.z - top_size.z * 0.5),
			Vector3(top_size.x + 0.4, 0.72, 0.32)
		)
		_add_building_trim(
			material,
			Vector3(top_center.x + top_size.x * 0.5, parapet_y, top_center.z),
			Vector3(0.32, 0.72, top_size.z + 0.4)
		)
		_add_building_trim(
			material,
			Vector3(top_center.x - top_size.x * 0.5, parapet_y, top_center.z),
			Vector3(0.32, 0.72, top_size.z + 0.4)
		)
		# A dark roof cap separates the top of the wall from the sky and gives
		# rooftop plant something to sit on.
		var roof_position := Vector3(
			top_center.x,
			top_center.y + top_size.y * 0.5 + 0.08,
			top_center.z
		)
		_batch_box(
			_building_roofs,
			_roof_material(color.darkened(0.42)),
			roof_position,
			Vector3(top_size.x + 0.16, 0.16, top_size.z + 0.16)
		)

	var storefront: Dictionary = spec.get("storefront", {})
	if not storefront.is_empty():
		var band_material := _building_material(storefront["color"])
		if interior.is_empty():
			_batch_box(
				_building_boxes, band_material,
				body_center + Vector3(0.0, -size.y * 0.5 + band_height * 0.5, 0.0),
				Vector3(size.x + 0.5, band_height, size.z + 0.5)
			)
		else:
			_create_enterable_ground_floor(
				body, spec, interior, storefront, material
			)
		# Projecting cornice over the shopfront glazing.
		_batch_box(
			_building_boxes,
			_building_material(color.darkened(0.22)),
			body_center + Vector3(0.0, -size.y * 0.5 + band_height + 0.18, 0.0),
			Vector3(size.x + 0.9, 0.34, size.z + 0.9)
		)

	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	var add_collision := true
	if interior.is_empty():
		shape.size = size
		collision.position = body_center
	elif not upper.is_empty():
		# The first tier is rebuilt as masses around the upper room; this box
		# keeps the rest of the building solid above that tier.
		var tier_top := float(upper.get("tier_top", band_height))
		if size.y - tier_top <= 0.1:
			add_collision = false
		else:
			shape.size = Vector3(size.x, size.y - tier_top, size.z)
			collision.position = Vector3(
				body_center.x,
				body_center.y + tier_top * 0.5,
				body_center.z
			)
	else:
		# Ground-floor collision comes from the three solid band masses. This
		# shape keeps the tower solid from the shopfront band upward.
		shape.size = Vector3(size.x, size.y - band_height, size.z)
		collision.position = Vector3(
			body_center.x,
			body_center.y + band_height * 0.5,
			body_center.z
		)
	if add_collision:
		collision.shape = shape
		body.add_child(collision)

	_append_facade_relief(base_center, size, tiers, spec)
	_create_roof(spec)


## Ash Row's clock tower: a brick shaft, a four-faced clock stage, and a
## pyramidal slate roof. The massing batches with the cell's other masonry;
## the faces, hands, roof, and finial are direct meshes because the landmark
## is unique and needs its own emissive clock material.
func _create_clock_tower(spec: Dictionary, body: StaticBody3D) -> void:
	if spec.is_empty():
		return
	var center: Vector3 = spec["center"]
	var height := float(spec.get("height", 43.5))
	var landmark := Node3D.new()
	landmark.name = "AshClock"
	add_child(landmark)

	var brick := _brick_batch_material()
	var stone := _building_material(Color("#5A5148"))
	var slate := _roof_material(Color("#2E3338"))
	var metal := _materials["metal"] as StandardMaterial3D
	var face_material := _neon_material(Color("#F2E2BC"), 0.9)
	var hand_material := _materials["grate"] as StandardMaterial3D

	# Plinth, shaft, cornice, clock stage, and upper cornice. The 43.5 m total
	# keeps the tower readable over Ash Row's 9–28 m terraces without competing
	# with the 150 m Lowline landmark; the 8.4 m plinth keeps the shaft at a
	# believable five-to-one proportion instead of a chimney.
	_batch_box(
		_brick_boxes, brick,
		center + Vector3(0.0, 0.9, 0.0), Vector3(8.4, 1.8, 8.4)
	)
	_batch_box(
		_brick_boxes, brick,
		center + Vector3(0.0, 13.3, 0.0), Vector3(6.4, 23.0, 6.4)
	)
	_batch_box(
		_building_boxes, stone,
		center + Vector3(0.0, 25.15, 0.0), Vector3(7.4, 0.7, 7.4)
	)
	_batch_box(
		_brick_boxes, brick,
		center + Vector3(0.0, 28.8, 0.0), Vector3(6.8, 6.6, 6.8)
	)
	_batch_box(
		_building_boxes, stone,
		center + Vector3(0.0, 32.45, 0.0), Vector3(7.6, 0.7, 7.6)
	)
	# Four corner pinnacles soften the hand-off from masonry to roof.
	for corner_x in [-3.3, 3.3]:
		for corner_z in [-3.3, 3.3]:
			_batch_box(
				_building_boxes, stone,
				center + Vector3(corner_x, 33.55, corner_z),
				Vector3(0.52, 1.5, 0.52)
			)

	# Clock faces on all four sides. The cream discs glow softly at night, so
	# the tower works as a navigation landmark after dark as well as by day.
	var faces := [
		{"normal": Vector3(0.0, 0.0, 1.0), "basis": Basis(Vector3.RIGHT, PI * 0.5)},
		{"normal": Vector3(0.0, 0.0, -1.0), "basis": Basis(Vector3.RIGHT, -PI * 0.5)},
		{"normal": Vector3(1.0, 0.0, 0.0), "basis": Basis(Vector3.BACK, PI * 0.5)},
		{"normal": Vector3(-1.0, 0.0, 0.0), "basis": Basis(Vector3.BACK, -PI * 0.5)},
	]
	var face_center_y := 29.3
	for raw_face in faces:
		var face: Dictionary = raw_face
		var normal: Vector3 = face["normal"]
		var face_basis: Basis = face["basis"]
		var face_center := center + Vector3(0.0, face_center_y, 0.0) + normal * 3.43

		var rim := MeshInstance3D.new()
		var rim_mesh := CylinderMesh.new()
		rim_mesh.top_radius = 1.98
		rim_mesh.bottom_radius = 1.98
		rim_mesh.height = 0.08
		rim_mesh.radial_segments = 24
		rim.mesh = rim_mesh
		rim.material_override = metal
		rim.transform = Transform3D(face_basis, face_center - normal * 0.03)
		landmark.add_child(rim)

		var disc := MeshInstance3D.new()
		var disc_mesh := CylinderMesh.new()
		disc_mesh.top_radius = 1.78
		disc_mesh.bottom_radius = 1.78
		disc_mesh.height = 0.06
		disc_mesh.radial_segments = 24
		disc.mesh = disc_mesh
		disc.material_override = face_material
		disc.transform = Transform3D(face_basis, face_center + normal * 0.02)
		landmark.add_child(disc)

		# Minute hand points up, hour hand sits at roughly four o'clock. Both
		# are thin boxes in the face plane, so the face reads at street level.
		var minute := MeshInstance3D.new()
		var minute_mesh := BoxMesh.new()
		minute_mesh.size = Vector3(0.12, 0.05, 1.20)
		minute.mesh = minute_mesh
		minute.material_override = hand_material
		minute.transform = Transform3D(
			face_basis,
			face_center + normal * 0.08 + face_basis * Vector3(0.0, 0.0, -0.56)
		)
		landmark.add_child(minute)

		var hour_rotation := Basis(Vector3.UP, 2.15)
		var hour := MeshInstance3D.new()
		var hour_mesh := BoxMesh.new()
		hour_mesh.size = Vector3(0.16, 0.05, 0.82)
		hour.mesh = hour_mesh
		hour.material_override = hand_material
		hour.transform = Transform3D(
			face_basis * hour_rotation,
			face_center + normal * 0.09
			+ face_basis * hour_rotation * Vector3(0.0, 0.0, -0.38)
		)
		landmark.add_child(hour)

		var hub := MeshInstance3D.new()
		var hub_mesh := CylinderMesh.new()
		hub_mesh.top_radius = 0.11
		hub_mesh.bottom_radius = 0.11
		hub_mesh.height = 0.09
		hub_mesh.radial_segments = 10
		hub.mesh = hub_mesh
		hub.material_override = hand_material
		hub.transform = Transform3D(face_basis, face_center + normal * 0.11)
		landmark.add_child(hub)

	var roof := MeshInstance3D.new()
	var roof_mesh := CylinderMesh.new()
	roof_mesh.top_radius = 0.0
	roof_mesh.bottom_radius = 5.2
	roof_mesh.height = 8.0
	roof_mesh.radial_segments = 4
	roof.mesh = roof_mesh
	roof.material_override = slate
	roof.transform = Transform3D(
		Basis(Vector3.UP, PI * 0.25),
		center + Vector3(0.0, 36.8, 0.0)
	)
	landmark.add_child(roof)

	var finial := MeshInstance3D.new()
	var finial_mesh := CylinderMesh.new()
	finial_mesh.top_radius = 0.06
	finial_mesh.bottom_radius = 0.10
	finial_mesh.height = 3.0
	finial_mesh.radial_segments = 8
	finial.mesh = finial_mesh
	finial.material_override = metal
	finial.position = center + Vector3(0.0, 42.3, 0.0)
	landmark.add_child(finial)

	var finial_cap := MeshInstance3D.new()
	var cap_mesh := SphereMesh.new()
	cap_mesh.radius = 0.20
	cap_mesh.height = 0.40
	cap_mesh.radial_segments = 10
	cap_mesh.rings = 6
	finial_cap.mesh = cap_mesh
	finial_cap.material_override = metal
	finial_cap.position = center + Vector3(0.0, 43.85, 0.0)
	landmark.add_child(finial_cap)

	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(8.4, height, 8.4)
	collision.shape = shape
	collision.position = center + Vector3(0.0, height * 0.5, 0.0) - body.position
	body.add_child(collision)


## Kilnworks' landmark: a tall brick stack with a glowing crown, two shorter
## flues, and a boiler house. The cluster reads as a works from the whole east
## belt without competing with the 150 m Lowline tower.
func _create_kiln_stack(spec: Dictionary, body: StaticBody3D) -> void:
	if spec.is_empty():
		return
	var center: Vector3 = spec["center"]
	var height := float(spec.get("height", 68.0))
	var landmark := Node3D.new()
	landmark.name = "KilnworksStack"
	add_child(landmark)

	var brick := _brick_batch_material()
	var stone := _building_material(Color("#5A5148"))
	var slate := _roof_material(Color("#2E3338"))
	var metal := _materials["metal"] as StandardMaterial3D
	var ember := _neon_material(Color("#FF7A3C"), 1.35)
	var window := _building_material(Color("#232A2E"))

	# Plinth and a battered shaft. The base is square so the stack reads as
	# masonry from the street; the shaft tapers like a real chimney.
	_batch_box(
		_brick_boxes, brick,
		center + Vector3(0.0, 1.1, 0.0), Vector3(10.0, 2.2, 10.0)
	)
	_batch_box(
		_building_boxes, stone,
		center + Vector3(0.0, 2.55, 0.0), Vector3(11.0, 0.7, 11.0)
	)
	var shaft := MeshInstance3D.new()
	var shaft_mesh := CylinderMesh.new()
	shaft_mesh.top_radius = 2.55
	shaft_mesh.bottom_radius = 3.65
	shaft_mesh.height = height - 4.0
	shaft_mesh.radial_segments = 18
	shaft.mesh = shaft_mesh
	shaft.material_override = brick
	shaft.position = center + Vector3(0.0, 2.2 + (height - 4.0) * 0.5, 0.0)
	landmark.add_child(shaft)

	for band_y in [18.0, 36.0, 52.0]:
		var band := MeshInstance3D.new()
		var band_mesh := CylinderMesh.new()
		band_mesh.top_radius = 3.25 - (band_y / height) * 0.75
		band_mesh.bottom_radius = band_mesh.top_radius
		band_mesh.height = 0.55
		band_mesh.radial_segments = 18
		band.mesh = band_mesh
		band.material_override = stone
		band.position = center + Vector3(0.0, band_y, 0.0)
		landmark.add_child(band)

	# A metal crown and an ember-lit throat: the stack is a night landmark
	# even when the works behind it are dark.
	var crown := MeshInstance3D.new()
	var crown_mesh := CylinderMesh.new()
	crown_mesh.top_radius = 2.75
	crown_mesh.bottom_radius = 2.55
	crown_mesh.height = 2.4
	crown_mesh.radial_segments = 18
	crown.mesh = crown_mesh
	crown.material_override = metal
	crown.position = center + Vector3(0.0, height - 1.2, 0.0)
	landmark.add_child(crown)
	var glow := MeshInstance3D.new()
	var glow_mesh := CylinderMesh.new()
	glow_mesh.top_radius = 2.35
	glow_mesh.bottom_radius = 2.35
	glow_mesh.height = 0.35
	glow_mesh.radial_segments = 18
	glow.mesh = glow_mesh
	glow.material_override = ember
	glow.position = center + Vector3(0.0, height - 0.25, 0.0)
	landmark.add_child(glow)

	# Two shorter flues and a boiler house give the landmark a works cluster
	# instead of a single lonely chimney.
	for raw_flue in [
		{"offset": Vector3(-7.2, 0.0, 3.8), "height": 31.0, "radius": 1.25},
		{"offset": Vector3(6.8, 0.0, -4.4), "height": 25.0, "radius": 1.05},
	]:
		var flue: Dictionary = raw_flue
		var flue_height := float(flue["height"])
		var flue_radius := float(flue["radius"])
		var flue_mesh_instance := MeshInstance3D.new()
		var flue_mesh := CylinderMesh.new()
		flue_mesh.top_radius = flue_radius * 0.78
		flue_mesh.bottom_radius = flue_radius
		flue_mesh.height = flue_height
		flue_mesh.radial_segments = 14
		flue_mesh_instance.mesh = flue_mesh
		flue_mesh_instance.material_override = brick
		flue_mesh_instance.position = (
			center + (flue["offset"] as Vector3)
			+ Vector3(0.0, flue_height * 0.5, 0.0)
		)
		landmark.add_child(flue_mesh_instance)
		var cap := MeshInstance3D.new()
		var cap_mesh := CylinderMesh.new()
		cap_mesh.top_radius = flue_radius * 0.95
		cap_mesh.bottom_radius = flue_radius * 0.95
		cap_mesh.height = 0.45
		cap_mesh.radial_segments = 14
		cap.mesh = cap_mesh
		cap.material_override = metal
		cap.position = (
			center + (flue["offset"] as Vector3)
			+ Vector3(0.0, flue_height, 0.0)
		)
		landmark.add_child(cap)

	_batch_box(
		_brick_boxes, brick,
		center + Vector3(8.4, 3.1, 0.6), Vector3(10.0, 6.2, 8.4)
	)
	_batch_box(
		_building_boxes, slate,
		center + Vector3(8.4, 6.45, 0.6), Vector3(10.8, 0.5, 9.2)
	)
	for window_x in [5.6, 8.4, 11.2]:
		_batch_box(
			_building_boxes, window,
			center + Vector3(window_x, 3.6, 4.83), Vector3(0.9, 1.2, 0.12)
		)

	var collision := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 3.9
	shape.height = height
	collision.shape = shape
	collision.position = center + Vector3(0.0, height * 0.5, 0.0) - body.position
	body.add_child(collision)
	var boiler_collision := CollisionShape3D.new()
	var boiler_shape := BoxShape3D.new()
	boiler_shape.size = Vector3(10.0, 6.2, 8.4)
	boiler_collision.shape = boiler_shape
	boiler_collision.position = (
		center + Vector3(8.4, 3.1, 0.6) - body.position
	)
	body.add_child(boiler_collision)


## Meridian's landmark: a 168 m glass-and-steel spire with a lit crown and a
## mast. Three setback tiers keep it reading as a designed tower rather than a
## single extruded prism, and the floor bands and fins give the curtain wall a
## real scale from the plaza.
func _create_meridian_spire(spec: Dictionary, body: StaticBody3D) -> void:
	if spec.is_empty():
		return
	var center: Vector3 = spec["center"]
	var height := float(spec.get("height", 168.0))
	var landmark := Node3D.new()
	landmark.name = "MeridianSpire"
	add_child(landmark)

	var glass := _building_material(Color("#3F6B7A"))
	var glass_deep := _building_material(Color("#2C4E5C"))
	var steel := _materials["metal"] as StandardMaterial3D
	var stone := _building_material(Color("#5A6670"))
	var crown_glow := _neon_material(Color("#8FD3FF"), 1.35)
	var beacon_glow := _neon_material(Color("#E8F4F8"), 1.6)

	# Podium, then three glass tiers with real setbacks. The 8.8 m plinth
	# leaves the plaza benches and the south capture anchor clear.
	_batch_box(
		_building_boxes, stone,
		center + Vector3(0.0, 2.25, 0.0), Vector3(8.8, 4.5, 8.8)
	)
	var tier_bottom := 4.5
	var tier_specs := [
		{"width": 9.6, "height": 64.0},
		{"width": 8.4, "height": 52.0},
		{"width": 7.2, "height": 47.5},
	]
	for index in tier_specs.size():
		var tier: Dictionary = tier_specs[index]
		var tier_width := float(tier["width"])
		var tier_height := float(tier["height"])
		var material := glass if index % 2 == 0 else glass_deep
		_batch_box(
			_building_boxes, material,
			center + Vector3(0.0, tier_bottom + tier_height * 0.5, 0.0),
			Vector3(tier_width, tier_height, tier_width)
		)
		# A steel floor band every six metres reads as the slab edge through
		# the curtain wall.
		var band := tier_bottom + 6.0
		while band < tier_bottom + tier_height - 1.0:
			_batch_box(
				_building_boxes, steel,
				center + Vector3(0.0, band, 0.0),
				Vector3(tier_width + 0.28, 0.16, tier_width + 0.28)
			)
			band += 6.0
		# Three vertical fins per face break up the glass and catch the light.
		for face in 4:
			var normal := [
				Vector3(1.0, 0.0, 0.0), Vector3(-1.0, 0.0, 0.0),
				Vector3(0.0, 0.0, 1.0), Vector3(0.0, 0.0, -1.0),
			][face] as Vector3
			var tangent := Vector3(normal.z, 0.0, -normal.x)
			for fin in [-1.0, 0.0, 1.0]:
				var fin_position: Vector3 = (
					center
					+ normal * (tier_width * 0.5 + 0.08)
					+ tangent * (tier_width * 0.30 * fin)
					+ Vector3.UP * (tier_bottom + tier_height * 0.5)
				)
				_batch_box(
					_building_boxes, steel,
					fin_position, Vector3(0.20, tier_height - 0.4, 0.20)
				)
		tier_bottom += tier_height

	# Lit crown at the top tier, then a mast and a white beacon.
	_batch_box(
		_building_boxes, crown_glow,
		center + Vector3(0.0, tier_bottom + 0.55, 0.0),
		Vector3(7.9, 1.1, 7.9)
	)
	_batch_box(
		_building_boxes, steel,
		center + Vector3(0.0, tier_bottom + 1.35, 0.0),
		Vector3(7.4, 0.5, 7.4)
	)
	var mast := MeshInstance3D.new()
	var mast_mesh := CylinderMesh.new()
	mast_mesh.top_radius = 0.22
	mast_mesh.bottom_radius = 0.42
	mast_mesh.height = 12.0
	mast_mesh.radial_segments = 12
	mast.mesh = mast_mesh
	mast.material_override = steel
	mast.position = center + Vector3(0.0, tier_bottom + 7.5, 0.0)
	landmark.add_child(mast)
	_batch_box(
		_building_boxes, beacon_glow,
		center + Vector3(0.0, tier_bottom + 13.6, 0.0),
		Vector3(0.9, 0.9, 0.9)
	)

	# A steel entrance canopy on the plaza-facing south side ties the tower
	# to the paving where missions stage.
	_batch_box(
		_building_boxes, steel,
		center + Vector3(0.0, 4.3, 4.9), Vector3(6.4, 0.24, 2.2)
	)
	_batch_box(
		_building_boxes, crown_glow,
		center + Vector3(0.0, 4.12, 5.9), Vector3(5.6, 0.10, 0.22)
	)

	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(9.0, height, 9.0)
	collision.shape = shape
	collision.position = (
		center + Vector3(0.0, height * 0.5, 0.0) - body.position
	)
	body.add_child(collision)


## Builds the three solid band masses that frame a recessed ground-floor room,
## then dresses the room. Carving a real void (rather than teleporting through
## a closed wall) means the player walks through the doorway under their own
## collision and sees the interior from the pavement.
func _create_enterable_ground_floor(
	body: StaticBody3D,
	spec: Dictionary,
	interior: Dictionary,
	storefront: Dictionary,
	building_material: Material
) -> void:
	var base: Vector3 = spec["center"]
	var size: Vector3 = spec["size"]
	var outward: Vector3 = interior["outward"]
	var tangent: Vector3 = interior["tangent"]
	var band_h: float = interior["band_height"]
	var room_w: float = interior["room_width"]
	var room_d: float = interior["room_depth"]
	var ceil_h: float = interior["interior_height"]
	var door_w: float = interior["door_width"]
	var door_h: float = interior["door_height"]
	var door_recess: float = float(interior.get("door_recess", 0.55))
	var archetype: String = interior["archetype"]
	var layout: String = interior.get("layout", "market")
	var accent: Color = interior["accent"]
	var rng := RandomNumberGenerator.new()
	rng.seed = int(interior["seed"])
	var along_x := absf(outward.x) > 0.5
	var half_span := (size.z if along_x else size.x) * 0.5
	var half_depth := (size.x if along_x else size.z) * 0.5
	var front_v := half_depth + 0.25
	var back_v := front_v - room_d
	var band_material := _building_material(storefront["color"])
	var basis := Basis(tangent, Vector3.UP, outward)

	# Left and right band masses run the full footprint; the rear mass closes
	# the room. A lintel closes the facade above the door, and two narrow
	# infills turn the wide carved room into a 1.8 m entrance flanked by
	# display windows.
	var strip_w := (half_span + 0.25) - room_w * 0.5
	var strip_u := ((half_span + 0.25) + room_w * 0.5) * 0.5
	var mass_d := (half_depth + 0.25) * 2.0
	for side: float in [-1.0, 1.0]:
		_add_ground_mass(
			body, base, basis, side * strip_u, 0.0,
			strip_w, mass_d, band_h, band_material, 0.0
		)
	var rear_start := -(half_depth + 0.25)
	_add_ground_mass(
		body, base, basis, 0.0, (rear_start + back_v) * 0.5,
		room_w, back_v - rear_start, band_h, band_material, 0.0
	)
	_add_ground_mass(
		body, base, basis, 0.0, front_v - 0.275,
		room_w, 0.55, band_h - door_h, band_material, door_h
	)
	var infill_w := room_w * 0.5 - door_w * 0.5
	if infill_w > 0.05:
		var infill_u := (room_w * 0.5 + door_w * 0.5) * 0.5
		for side: float in [-1.0, 1.0]:
			_add_ground_mass(
				body, base, basis, side * infill_u, front_v - 0.275,
				infill_w, 0.55, door_h, band_material, 0.0
			)

	# A real entry alcove: side returns run from the facade to a set-back door
	# plane, and a soffit closes the recess above head height. This gives every
	# shop a readable threshold instead of a door painted on a flat wall.
	if door_recess > 0.05:
		for side: float in [-1.0, 1.0]:
			_add_ground_mass(
				body, base, basis, side * (door_w * 0.5 + 0.11),
				front_v - door_recess * 0.5, 0.22, door_recess,
				door_h, band_material, 0.0
			)
		_add_ground_mass(
			body, base, basis, 0.0, front_v - door_recess * 0.5,
			door_w + 0.44, door_recess, band_h - door_h,
			band_material, door_h
		)

	# Plaster liners, a floor and a ceiling make the cut faces read as a room
	# instead of the inside of a box. Everything below is batched per cell.
	var floor_array := (
		_int_floor_wood if archetype == "lobby" else _int_floor_tile
	)
	floor_array.append(_interior_box(
		base, basis, 0.0, front_v - room_d * 0.5, 0.015,
		Vector3(room_w - 0.08, 0.03, room_d - 0.04)
	))
	if door_recess > 0.05:
		floor_array.append(_interior_box(
			base, basis, 0.0, front_v - door_recess * 0.5, 0.015,
			Vector3(door_w, 0.03, door_recess)
		))
	for side: float in [-1.0, 1.0]:
		_int_plaster.append(_interior_box(
			base, basis, side * (room_w * 0.5 - 0.03),
			front_v - room_d * 0.5, ceil_h * 0.5,
			Vector3(0.06, ceil_h, room_d)
		))
		_int_wood.append(_interior_box(
			base, basis, side * (room_w * 0.5 - 0.10),
			front_v - room_d * 0.5, 0.10,
			Vector3(0.08, 0.20, room_d)
		))
	_int_plaster.append(_interior_box(
		base, basis, 0.0, back_v + 0.03, ceil_h * 0.5,
		Vector3(room_w, ceil_h, 0.06)
	))
	_int_wood.append(_interior_box(
		base, basis, 0.0, back_v + 0.10, 0.10,
		Vector3(room_w, 0.20, 0.08)
	))
	var upper: Dictionary = interior.get("upper", {})
	if upper.is_empty():
		_int_plaster.append(_interior_box(
			base, basis, 0.0, front_v - room_d * 0.5, ceil_h - 0.03,
			Vector3(room_w, 0.06, room_d)
		))
	else:
		# The stair strip along the rear wall is open to the upper floor, so
		# the ground ceiling stops short and gets a finished header.
		var stair_depth := float(upper["stair_depth"])
		var cover_d := room_d - stair_depth
		_int_plaster.append(_interior_box(
			base, basis, 0.0, back_v + stair_depth + cover_d * 0.5,
			ceil_h - 0.03, Vector3(room_w, 0.06, cover_d)
		))
		_int_plaster.append(_interior_box(
			base, basis, 0.0, back_v + stair_depth - 0.02,
			ceil_h - 0.06, Vector3(room_w, 0.12, 0.10)
		))
		_int_wood.append(_interior_box(
			base, basis, 0.0, back_v + stair_depth - 0.07,
			ceil_h - 0.115, Vector3(room_w, 0.035, 0.05)
		))

	# Dark reveal, threshold and a leaf propped open into the room. The reveal
	# sits on the set-back door plane at the rear of the alcove.
	var door_v := front_v - door_recess
	for side: float in [-1.0, 1.0]:
		_int_metal.append(_interior_box(
			base, basis, side * (door_w * 0.5 + 0.05), door_v + 0.02,
			door_h * 0.5, Vector3(0.10, door_h, 0.14)
		))
	_int_metal.append(_interior_box(
		base, basis, 0.0, door_v + 0.02, door_h + 0.05,
		Vector3(door_w + 0.2, 0.10, 0.14)
	))
	_int_metal.append(_interior_box(
		base, basis, 0.0, door_v - 0.02, 0.025,
		Vector3(door_w, 0.05, 0.38)
	))
	var hinge_side := 1.0 if rng.randf() < 0.5 else -1.0
	var hinge_u := hinge_side * (door_w * 0.5 - 0.03)
	var hinge := base + basis * Vector3(hinge_u, door_h * 0.5, door_v + 0.02)
	var closed_dir := tangent * -hinge_side
	var leaf_basis := (
		Basis(Vector3.UP, -hinge_side * 1.72)
		* Basis(closed_dir, Vector3.UP, closed_dir.cross(Vector3.UP))
	)
	var leaf_size := Vector3(door_w * 0.90, door_h * 0.90, 0.045)
	_int_glass.append(Transform3D(
		_scaled_basis(leaf_basis, leaf_size),
		hinge + leaf_basis * Vector3(leaf_size.x * 0.5, 0.0, 0.0)
	))
	_int_metal.append(Transform3D(
		_scaled_basis(leaf_basis, Vector3(0.05, 0.16, 0.32)),
		hinge + leaf_basis * Vector3(leaf_size.x * 0.82, 0.02, 0.06)
	))
	_add_accent(
		base, basis, 0.0, door_v - 0.50, 0.035,
		Vector3(1.2, 0.02, 0.7), Color(0.12, 0.12, 0.13)
	)

	# One practical per room: warm for shops and homes, cool for offices.
	var light_v := front_v - room_d * 0.5
	var light_color := Color(1.0, 0.88, 0.72)
	var light_energy := 2.0
	if archetype == "office":
		light_color = Color(0.82, 0.90, 1.0)
	elif archetype == "industrial":
		light_color = Color(1.0, 0.93, 0.82)
		light_energy = 1.75
	elif layout == "club":
		light_color = Color(0.92, 0.42, 0.78)
		light_energy = 1.35
	_int_lights.append({
		"position": base + basis * Vector3(0.0, ceil_h - 0.22, light_v),
		"color": light_color,
		"energy": light_energy,
	})
	for offset_v in [-1.1, 1.1]:
		_int_emissive.append(_interior_box(
			base, basis, 0.0, light_v + offset_v, ceil_h - 0.035,
			Vector3(1.5, 0.05, 0.42)
		))

	var stair := not upper.is_empty()
	match archetype:
		"lobby":
			_dress_lobby(
				base, basis, room_w, room_d, front_v, back_v,
				accent, layout, rng, stair
			)
		"office":
			_dress_office(
				base, basis, room_w, room_d, front_v, back_v,
				accent, layout, rng, stair
			)
		"industrial":
			_dress_industrial(
				base, basis, room_w, room_d, front_v, back_v,
				accent, layout, rng
			)
		_:
			_dress_shop(
				base, basis, room_w, room_d, front_v, back_v,
				accent, layout, rng, stair
			)
	_add_interior_blockers(
		body, base, basis, room_w, room_d, front_v, archetype, layout, stair
	)
	if not upper.is_empty():
		_create_upper_floor(
			body, spec, interior, upper, basis, building_material, rng
		)


## Solid furniture is part of the room, not decoration: a counter you can walk
## through breaks the illusion faster than a flat texture. Each room gets two
## coarse box colliders on the building body, so physics still adds no extra
## StaticBody3D nodes.
func _add_interior_blockers(
	body: StaticBody3D,
	base: Vector3,
	basis: Basis,
	room_w: float,
	room_d: float,
	front_v: float,
	archetype: String,
	layout: String,
	stair := false
) -> void:
	var back_v := front_v - room_d
	match archetype:
		"office":
			if layout == "open":
				for row_v in [0.38, 0.64]:
					for side: float in [-1.0, 1.0]:
						_add_ground_blocker(
							body, base, basis, side * 1.15,
							front_v - room_d * row_v,
							Vector3(1.58, 1.03, 0.80)
						)
			else:
				_add_ground_blocker(
					body, base, basis, 0.0, front_v - room_d * 0.56,
					Vector3(3.25, 1.03, 0.95)
				)
		"lobby":
			if layout == "home":
				_add_ground_blocker(
					body, base, basis, -room_w * 0.5 + 0.40,
					front_v - room_d + 1.45, Vector3(0.30, 1.55, 2.5)
				)
				_add_ground_blocker(
					body, base, basis, room_w * 0.5 - 0.42,
					front_v - room_d * 0.52, Vector3(0.60, 0.92, 1.30)
				)
				_add_ground_blocker(
					body, base, basis, room_w * 0.5 - 0.55,
					front_v - room_d + 0.75, Vector3(0.55, 1.05, 1.70)
				)
			elif layout == "concourse":
				_add_ground_blocker(
					body, base, basis, -room_w * 0.5 + 0.18,
					front_v - room_d * 0.36, Vector3(0.30, 1.60, 2.55)
				)
				_add_ground_blocker(
					body, base, basis, 0.0,
					front_v - room_d * 0.56, Vector3(2.45, 1.03, 0.78)
				)
			else:
				_add_ground_blocker(
					body, base, basis, -room_w * 0.5 + 0.18,
					front_v - room_d * 0.36, Vector3(0.30, 1.60, 2.55)
				)
				_add_ground_blocker(
					body, base, basis, room_w * 0.5 - 0.33,
					front_v - room_d * 0.42, Vector3(0.62, 0.95, 2.20)
				)
		"industrial":
			if layout == "warehouse":
				for side: float in [-1.0, 1.0]:
					_add_ground_blocker(
						body, base, basis,
						side * (room_w * 0.5 - 0.40),
						front_v - room_d * 0.52,
						Vector3(0.80, 2.05, room_d * 0.56)
					)
				_add_ground_blocker(
					body, base, basis, 0.0, back_v + 0.60,
					Vector3(2.20, 1.00, 1.20)
				)
			else:
				_add_ground_blocker(
					body, base, basis, -room_w * 0.5 + 0.56,
					front_v - room_d * 0.45, Vector3(0.76, 0.96, 2.50)
				)
				_add_ground_blocker(
					body, base, basis, room_w * 0.5 - 0.80,
					back_v + 0.38, Vector3(1.30, 2.02, 0.66)
				)
				_add_ground_blocker(
					body, base, basis, room_w * 0.5 - 0.68,
					front_v - room_d * 0.34, Vector3(1.10, 0.98, 1.20)
				)
		_:
			match layout:
				"boutique":
					for side: float in [-1.0, 1.0]:
						_add_ground_blocker(
							body, base, basis,
							side * (room_w * 0.5 - 0.42),
							front_v - room_d * 0.55,
							Vector3(0.55, 1.80, room_d * 0.55)
						)
					_add_ground_blocker(
						body, base, basis, 0.0,
						front_v - room_d * 0.45,
						Vector3(1.9, 0.82, 1.05)
					)
				"cafe":
					_add_ground_blocker(
						body, base, basis, -room_w * 0.5 + 1.1,
						front_v - room_d * 0.48,
						Vector3(1.05, 1.08, 3.3)
					)
					for table_u in [0.9, 2.1]:
						_add_ground_blocker(
							body, base, basis, table_u,
							front_v - room_d * (0.42 if table_u < 1.5 else 0.66),
							Vector3(0.95, 0.78, 0.95)
						)
				"club":
					_add_ground_blocker(
						body, base, basis, -room_w * 0.5 + 1.05,
						front_v - room_d * 0.50,
						Vector3(1.00, 1.10, 2.86)
					)
					_add_ground_blocker(
						body, base, basis, room_w * 0.5 - 1.40,
						back_v + (2.05 if stair else 1.05),
						Vector3(1.90, 1.02, 0.92)
					)
					_add_ground_blocker(
						body, base, basis, room_w * 0.5 - 0.48,
						front_v - room_d * 0.30,
						Vector3(0.60, 0.95, 1.80)
					)
				"hotel":
					_add_ground_blocker(
						body, base, basis, 0.0,
						front_v - room_d * 0.50,
						Vector3(2.76, 1.06, 0.86)
					)
					_add_ground_blocker(
						body, base, basis, room_w * 0.5 - 0.72,
						front_v - room_d * 0.30,
						Vector3(0.66, 1.24, 1.12)
					)
					if not stair:
						_add_ground_blocker(
							body, base, basis, room_w * 0.5 - 0.55,
							back_v + 0.85,
							Vector3(0.60, 0.95, 1.90)
						)
				_:
					_add_ground_blocker(
						body, base, basis, -room_w * 0.5 + 1.35,
						front_v - room_d * 0.60, Vector3(0.90, 1.15, 2.45)
					)
					_add_ground_blocker(
						body, base, basis, room_w * 0.5 - 0.52,
						front_v - room_d * 0.55,
						Vector3(0.62, 2.10, room_d * 0.60)
					)


func _add_ground_blocker(
	body: StaticBody3D,
	base: Vector3,
	basis: Basis,
	u: float,
	v: float,
	size: Vector3
) -> void:
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	collision.transform = Transform3D(
		basis,
		base + basis * Vector3(u, size.y * 0.5, v) - body.position
	)
	body.add_child(collision)


## Builds the upper room inside the first tier and the stair that reaches it.
## _create_building skipped the first-tier box for these buildings; the solid
## masses below rebuild it around a real void, so the facade stays closed and
## the landing has collision without a second building body.
func _create_upper_floor(
	body: StaticBody3D,
	spec: Dictionary,
	interior: Dictionary,
	upper: Dictionary,
	basis: Basis,
	building_material: Material,
	rng: RandomNumberGenerator
) -> void:
	var base: Vector3 = spec["center"]
	var size: Vector3 = spec["size"]
	var outward: Vector3 = interior["outward"]
	var room_w: float = interior["room_width"]
	var room_d: float = interior["room_depth"]
	var band_h: float = interior["band_height"]
	var along_x := absf(outward.x) > 0.5
	var half_span := (size.z if along_x else size.x) * 0.5
	var half_depth := (size.x if along_x else size.z) * 0.5
	var front_v := half_depth + 0.25
	var back_v := front_v - room_d
	var outer_span := half_span + 0.25
	var outer_depth := half_depth + 0.25
	var upper_w: float = upper["width"]
	var upper_floor: float = upper["floor"]
	var upper_h: float = upper["height"]
	var tier_top: float = upper["tier_top"]
	var stair_depth: float = upper["stair_depth"]
	var upper_front := front_v - 0.2
	var upper_back := back_v
	var upper_d := upper_front - upper_back
	var stair_v := back_v + stair_depth * 0.5
	var run_start := -room_w * 0.5 + 0.35
	var run_end := room_w * 0.5 - 1.35
	var run_len := run_end - run_start
	var rise_total := upper_floor - 0.02
	var angle := atan2(rise_total, run_len)
	var ramp_len := sqrt(run_len * run_len + rise_total * rise_total)
	var tier_h := tier_top - band_h

	# Solid first-tier masses: full-height sides, front, and rear around the
	# room, plus a slab above its ceiling. The stair strip stays open.
	var left_w := outer_span - upper_w * 0.5
	for side: float in [-1.0, 1.0]:
		_add_ground_mass(
			body, base, basis, side * (upper_w * 0.5 + outer_span) * 0.5,
			0.0, left_w, outer_depth * 2.0, tier_h, building_material, band_h
		)
	var front_d := outer_depth - upper_front
	_add_ground_mass(
		body, base, basis, 0.0, (upper_front + outer_depth) * 0.5,
		upper_w, front_d, tier_h, building_material, band_h
	)
	var rear_d := upper_back + outer_depth
	_add_ground_mass(
		body, base, basis, 0.0, (upper_back - outer_depth) * 0.5,
		upper_w, rear_d, tier_h, building_material, band_h
	)
	var top_h := tier_top - (upper_floor + upper_h)
	if top_h > 0.05:
		_add_ground_mass(
			body, base, basis, 0.0, (upper_back + upper_front) * 0.5,
			upper_w, upper_d, top_h, building_material,
			upper_floor + upper_h
		)

	# Floor slab, with the stair strip left open except for a top landing.
	var floor_array := (
		_int_floor_wood if interior["archetype"] == "lobby" else _int_floor_tile
	)
	var slab_v := (back_v + stair_depth + upper_front) * 0.5
	var slab_d := upper_front - (back_v + stair_depth)
	floor_array.append(_interior_box(
		base, basis, 0.0, slab_v, upper_floor - 0.07,
		Vector3(upper_w, 0.14, slab_d)
	))
	_add_upper_blocker(
		body, base, basis, 0.0, slab_v, upper_floor - 0.14,
		Vector3(upper_w, 0.14, slab_d)
	)
	var landing_u := run_end + 0.6
	floor_array.append(_interior_box(
		base, basis, landing_u, stair_v, upper_floor - 0.07,
		Vector3(1.2, 0.14, stair_depth)
	))
	_add_upper_blocker(
		body, base, basis, landing_u, stair_v, upper_floor - 0.14,
		Vector3(1.2, 0.14, stair_depth)
	)

	# Treads are batched; one rotated box carries the walkable ramp collision.
	var step_count := 18
	var step_run := run_len / step_count
	var step_rise := rise_total / step_count
	for index in step_count:
		_int_wood.append(_interior_box(
			base, basis, run_start + (index + 0.5) * step_run, stair_v,
			0.02 + (index + 0.5) * step_rise,
			Vector3(step_run + 0.03, step_rise, stair_depth - 0.12)
		))
	var ramp_basis := Basis(basis.z, angle) * basis
	var ramp_start := base + basis * Vector3(run_start, 0.02, stair_v)
	var ramp_end := base + basis * Vector3(run_end, upper_floor, stair_v)
	var ramp_center := (ramp_start + ramp_end) * 0.5 - ramp_basis.y * 0.09
	var ramp_collision := CollisionShape3D.new()
	var ramp_shape := BoxShape3D.new()
	ramp_shape.size = Vector3(ramp_len, 0.18, stair_depth - 0.08)
	ramp_collision.shape = ramp_shape
	ramp_collision.transform = Transform3D(
		ramp_basis, ramp_center - body.position
	)
	body.add_child(ramp_collision)

	# Handrail and guard stop short of the landing so the player can step into
	# the room; the collision panel follows the same run.
	var rail_v := back_v + stair_depth - 0.04
	var rail_start := base + basis * Vector3(run_start, 0.02, rail_v)
	var rail_end := base + basis * Vector3(run_end, upper_floor, rail_v)
	var rail_len := ramp_len - 1.5
	if rail_len > 0.6:
		var rail_b := rail_start.lerp(rail_end, rail_len / ramp_len)
		var rail_center := (rail_start + rail_b) * 0.5 + ramp_basis.y * 0.95
		_int_metal.append(Transform3D(
			_scaled_basis(ramp_basis, Vector3(rail_len, 0.06, 0.06)),
			rail_center
		))
		for t in [0.08, 0.32, 0.56, 0.80]:
			var point := rail_start.lerp(rail_b, t)
			_int_metal.append(Transform3D(
				_scaled_basis(basis, Vector3(0.05, 0.95, 0.05)),
				point + Vector3.UP * 0.475
			))
		var rail_collision := CollisionShape3D.new()
		var rail_shape := BoxShape3D.new()
		rail_shape.size = Vector3(rail_len, 0.90, 0.06)
		rail_collision.shape = rail_shape
		rail_collision.transform = Transform3D(
			ramp_basis,
			rail_center - ramp_basis.y * 0.50 - body.position
		)
		body.add_child(rail_collision)

	var guard_end := run_end - 1.35
	var guard_start := -upper_w * 0.5
	var guard_len := guard_end - guard_start
	if guard_len > 0.4:
		var guard_v := back_v + stair_depth + 0.03
		var guard_mid := (guard_start + guard_end) * 0.5
		_int_metal.append(_interior_box(
			base, basis, guard_mid, guard_v, upper_floor + 0.95,
			Vector3(guard_len, 0.06, 0.06)
		))
		for t in [0.08, 0.30, 0.52, 0.74, 0.94]:
			_int_metal.append(_interior_box(
				base, basis, lerpf(guard_start, guard_end, t), guard_v,
				upper_floor + 0.475, Vector3(0.05, 0.95, 0.05)
			))
		var guard_collision := CollisionShape3D.new()
		var guard_shape := BoxShape3D.new()
		guard_shape.size = Vector3(guard_len, 0.95, 0.06)
		guard_collision.shape = guard_shape
		guard_collision.transform = Transform3D(
			basis,
			base + basis * Vector3(guard_mid, upper_floor + 0.475, guard_v)
			- body.position
		)
		body.add_child(guard_collision)

	# Plaster liners turn the carved tier into a room rather than a hole.
	var upper_mid_v := (upper_back + upper_front) * 0.5
	_int_plaster.append(_interior_box(
		base, basis, 0.0, upper_back + 0.03, upper_floor + upper_h * 0.5,
		Vector3(upper_w, upper_h, 0.06)
	))
	_int_plaster.append(_interior_box(
		base, basis, 0.0, upper_front - 0.03, upper_floor + upper_h * 0.5,
		Vector3(upper_w, upper_h, 0.06)
	))
	for side: float in [-1.0, 1.0]:
		_int_plaster.append(_interior_box(
			base, basis, side * (upper_w * 0.5 - 0.03), upper_mid_v,
			upper_floor + upper_h * 0.5, Vector3(0.06, upper_h, upper_d)
		))
		_int_wood.append(_interior_box(
			base, basis, side * (upper_w * 0.5 - 0.10), upper_mid_v,
			upper_floor + 0.10, Vector3(0.08, 0.20, upper_d)
		))
	_int_plaster.append(_interior_box(
		base, basis, 0.0, upper_mid_v, upper_floor + upper_h - 0.03,
		Vector3(upper_w, 0.06, upper_d)
	))
	for v in [upper_back + 0.10, upper_front - 0.10]:
		_int_wood.append(_interior_box(
			base, basis, 0.0, v, upper_floor + 0.10,
			Vector3(upper_w, 0.20, 0.08)
		))

	# Practical light plus a room dressed for its use. Shop and lobby
	# frontages get a dwelling above (mixed-use and residential); offices keep
	# a workroom. Everything solid gets a coarse collision box.
	var light_color := Color(1.0, 0.88, 0.72)
	if interior["archetype"] == "office":
		light_color = Color(0.82, 0.90, 1.0)
	_int_lights.append({
		"position": base + basis * Vector3(
			0.0, upper_floor + upper_h - 0.22, upper_mid_v
		),
		"color": light_color,
		"energy": 1.7,
	})
	_int_emissive.append(_interior_box(
		base, basis, 0.0, upper_mid_v, upper_floor + upper_h - 0.035,
		Vector3(1.4, 0.05, 0.40)
	))
	if String(upper.get("kind", "office")) == "apartment":
		_dress_upper_apartment(
			body, base, basis, upper_w, upper_front, upper_back, upper_floor
		)
	else:
		_dress_upper_office(
			body, base, basis, upper_w, upper_front, upper_back, upper_floor
		)


## A furnished studio above a shop or residential lobby: bed, nightstand,
## wardrobe, sofa, coffee table, sideboard, rug, and wall art. The layout keeps
## the rear stair strip and its guard clear.
func _dress_upper_apartment(
	body: StaticBody3D,
	base: Vector3,
	basis: Basis,
	upper_w: float,
	upper_front: float,
	upper_back: float,
	upper_floor: float
) -> void:
	var bed_u := -upper_w * 0.5 + 1.15
	var bed_v := upper_front - 1.55
	_int_wood.append(_interior_box(
		base, basis, bed_u, bed_v, upper_floor + 0.16,
		Vector3(2.10, 0.32, 1.55)
	))
	_add_accent(
		base, basis, bed_u, bed_v, upper_floor + 0.44,
		Vector3(1.95, 0.24, 1.40), Color(0.72, 0.67, 0.58)
	)
	_int_wood.append(_interior_box(
		base, basis, -upper_w * 0.5 + 0.10, bed_v, upper_floor + 0.475,
		Vector3(0.09, 0.95, 1.55)
	))
	for side: float in [-0.38, 0.38]:
		_add_accent(
			base, basis, -upper_w * 0.5 + 0.55, bed_v + side,
			upper_floor + 0.61, Vector3(0.55, 0.12, 0.42),
			Color(0.88, 0.86, 0.80)
		)
	_add_upper_blocker(
		body, base, basis, bed_u, bed_v, upper_floor,
		Vector3(2.10, 0.58, 1.55)
	)

	var stand_u := -upper_w * 0.5 + 2.55
	var stand_v := upper_front - 1.20
	_int_wood.append(_interior_box(
		base, basis, stand_u, stand_v, upper_floor + 0.275,
		Vector3(0.50, 0.55, 0.45)
	))
	_int_metal.append(_interior_box(
		base, basis, stand_u, stand_v, upper_floor + 0.69,
		Vector3(0.06, 0.28, 0.06)
	))
	_int_emissive.append(_interior_box(
		base, basis, stand_u, stand_v, upper_floor + 0.86,
		Vector3(0.22, 0.16, 0.22)
	))
	_add_upper_blocker(
		body, base, basis, stand_u, stand_v, upper_floor,
		Vector3(0.50, 0.55, 0.45)
	)

	var wardrobe_u := upper_w * 0.5 - 0.35
	var wardrobe_v := upper_front - 2.45
	_int_wood.append(_interior_box(
		base, basis, wardrobe_u, wardrobe_v, upper_floor + 1.0,
		Vector3(0.55, 2.00, 1.50)
	))
	_int_metal.append(_interior_box(
		base, basis, wardrobe_u - 0.29, wardrobe_v, upper_floor + 0.55,
		Vector3(0.03, 0.05, 0.05)
	))
	_add_upper_blocker(
		body, base, basis, wardrobe_u, wardrobe_v, upper_floor,
		Vector3(0.55, 2.00, 1.50)
	)

	var sofa_u := upper_w * 0.5 - 1.45
	var sofa_v := upper_front - 0.62
	_int_wood.append(_interior_box(
		base, basis, sofa_u, sofa_v, upper_floor + 0.21,
		Vector3(2.00, 0.42, 0.85)
	))
	_add_accent(
		base, basis, sofa_u, sofa_v + 0.02, upper_floor + 0.45,
		Vector3(1.80, 0.12, 0.65), Color(0.30, 0.36, 0.34)
	)
	_add_accent(
		base, basis, sofa_u, upper_front - 0.30, upper_floor + 0.72,
		Vector3(1.90, 0.55, 0.18), Color(0.30, 0.36, 0.34)
	)
	for side: float in [-1.0, 1.0]:
		_int_wood.append(_interior_box(
			base, basis, sofa_u + side * 0.93, sofa_v, upper_floor + 0.40,
			Vector3(0.14, 0.55, 0.80)
		))
	_add_upper_blocker(
		body, base, basis, sofa_u, sofa_v, upper_floor,
		Vector3(2.00, 0.85, 0.85)
	)

	var table_v := upper_front - 1.45
	_int_wood.append(_interior_box(
		base, basis, sofa_u, table_v, upper_floor + 0.40,
		Vector3(1.00, 0.06, 0.55)
	))
	for side: float in [-1.0, 1.0]:
		_int_metal.append(_interior_box(
			base, basis, sofa_u + side * 0.38, table_v, upper_floor + 0.19,
			Vector3(0.06, 0.38, 0.42)
		))
	_add_upper_blocker(
		body, base, basis, sofa_u, table_v, upper_floor,
		Vector3(1.00, 0.43, 0.55)
	)

	var board_u := upper_w * 0.5 - 0.30
	var board_v := upper_back + 1.75
	_int_wood.append(_interior_box(
		base, basis, board_u, board_v, upper_floor + 0.425,
		Vector3(0.52, 0.85, 1.30)
	))
	_add_upper_blocker(
		body, base, basis, board_u, board_v, upper_floor,
		Vector3(0.52, 0.85, 1.30)
	)
	_int_emissive.append(_interior_box(
		base, basis, board_u, board_v, upper_floor + 0.92,
		Vector3(0.16, 0.22, 0.16)
	))

	_add_accent(
		base, basis, 0.40, upper_front - 2.20, upper_floor + 0.02,
		Vector3(4.40, 0.02, 3.20), Color(0.30, 0.19, 0.16)
	)
	# Art above the bed and the sideboard.
	_add_accent(
		base, basis, -upper_w * 0.5 + 0.06, bed_v + 0.18,
		upper_floor + 1.78, Vector3(0.04, 0.70, 0.90),
		Color(0.56, 0.44, 0.30)
	)
	_add_accent(
		base, basis, upper_w * 0.5 - 0.06, board_v,
		upper_floor + 1.55, Vector3(0.04, 0.60, 0.80),
		Color(0.24, 0.34, 0.40)
	)


## The upper workroom: desk, chair, file crates, cabinet, shelves, and a task
## lamp. This is the original upper-floor dressing, kept for office frontages.
func _dress_upper_office(
	body: StaticBody3D,
	base: Vector3,
	basis: Basis,
	upper_w: float,
	upper_front: float,
	upper_back: float,
	upper_floor: float
) -> void:
	var upper_mid_v := (upper_back + upper_front) * 0.5
	var desk_v := upper_front - 1.7
	_int_wood.append(_interior_box(
		base, basis, 0.0, desk_v, upper_floor + 0.76,
		Vector3(1.9, 0.08, 0.8)
	))
	for side: float in [-1.0, 1.0]:
		_int_metal.append(_interior_box(
			base, basis, side * 0.82, desk_v, upper_floor + 0.38,
			Vector3(0.08, 0.76, 0.7)
		))
	_add_upper_blocker(
		body, base, basis, 0.0, desk_v, upper_floor, Vector3(1.9, 0.80, 0.8)
	)
	var chair_v := upper_front - 0.95
	_int_wood.append(_interior_box(
		base, basis, 0.0, chair_v, upper_floor + 0.46,
		Vector3(0.55, 0.08, 0.55)
	))
	_int_wood.append(_interior_box(
		base, basis, 0.0, chair_v + 0.28, upper_floor + 0.75,
		Vector3(0.55, 0.55, 0.08)
	))
	_add_upper_blocker(
		body, base, basis, 0.0, chair_v, upper_floor, Vector3(0.55, 0.95, 0.55)
	)
	for spot: Vector2 in [
		Vector2(-upper_w * 0.5 + 0.75, upper_back + 1.9),
		Vector2(-upper_w * 0.5 + 1.55, upper_back + 1.9),
		Vector2(-upper_w * 0.5 + 0.75, upper_back + 2.7),
	]:
		_int_wood.append(_interior_box(
			base, basis, spot.x, spot.y, upper_floor + 0.35,
			Vector3(0.68, 0.70, 0.68)
		))
		_add_upper_blocker(
			body, base, basis, spot.x, spot.y, upper_floor,
			Vector3(0.68, 0.70, 0.68)
		)
	var cabinet_u := upper_w * 0.5 - 0.45
	_int_metal.append(_interior_box(
		base, basis, cabinet_u, upper_back + 1.8, upper_floor + 0.90,
		Vector3(0.50, 1.80, 1.10)
	))
	_add_upper_blocker(
		body, base, basis, cabinet_u, upper_back + 1.8, upper_floor,
		Vector3(0.50, 1.80, 1.10)
	)
	_add_accent(
		base, basis, 0.0, upper_mid_v - 0.9, upper_floor + 0.02,
		Vector3(2.6, 0.02, 1.8), Color(0.20, 0.18, 0.16)
	)
	_add_accent(
		base, basis, upper_w * 0.5 - 0.10, upper_mid_v + 0.55,
		upper_floor + 1.48, Vector3(0.05, 0.85, 1.15),
		Color(0.12, 0.10, 0.08)
	)
	_add_accent(
		base, basis, upper_w * 0.5 - 0.13, upper_mid_v + 0.55,
		upper_floor + 1.48, Vector3(0.03, 0.65, 0.95),
		Color(0.64, 0.59, 0.49)
	)
	_int_metal.append(_interior_box(
		base, basis, -0.55, desk_v, upper_floor + 0.90,
		Vector3(0.16, 0.28, 0.16)
	))
	_int_emissive.append(_interior_box(
		base, basis, -0.55, desk_v, upper_floor + 1.03,
		Vector3(0.20, 0.10, 0.20)
	))
	# A couple of wall shelves read as storage from the stair.
	for shelf_y in [upper_floor + 1.35, upper_floor + 1.75]:
		_int_wood.append(_interior_box(
			base, basis, 0.0, upper_back + 0.12, shelf_y,
			Vector3(2.2, 0.06, 0.28)
		))


func _add_upper_blocker(
	body: StaticBody3D,
	base: Vector3,
	basis: Basis,
	u: float,
	v: float,
	y_base: float,
	size: Vector3
) -> void:
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	collision.transform = Transform3D(
		basis,
		base + basis * Vector3(u, y_base + size.y * 0.5, v) - body.position
	)
	body.add_child(collision)


## One solid ground-floor block. The body hosts both the visual box and its
## collision, so a whole shopfront adds nodes but no extra physics bodies.
func _add_ground_mass(
	body: StaticBody3D,
	base: Vector3,
	basis: Basis,
	u: float,
	v: float,
	u_size: float,
	v_size: float,
	height: float,
	material: Material,
	y_base: float
) -> void:
	var world_center := base + basis * Vector3(u, y_base + height * 0.5, v)
	_batch_box_transform(
		_building_boxes,
		material,
		Transform3D(
			basis * Basis.IDENTITY.scaled(Vector3(u_size, height, v_size)),
			world_center
		)
	)

	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(u_size, height, v_size)
	collision.shape = shape
	collision.transform = Transform3D(basis, world_center - body.position)
	body.add_child(collision)


func _dress_shop(
	base: Vector3,
	basis: Basis,
	room_w: float,
	room_d: float,
	front_v: float,
	back_v: float,
	accent: Color,
	layout: String,
	rng: RandomNumberGenerator,
	stair := false
) -> void:
	if layout == "boutique":
		_dress_boutique(
			base, basis, room_w, room_d, front_v, back_v, accent, stair
		)
		return
	if layout == "cafe":
		_dress_cafe(
			base, basis, room_w, room_d, front_v, back_v, accent, rng, stair
		)
		return
	if layout == "club":
		_dress_club(
			base, basis, room_w, room_d, front_v, back_v, accent, rng, stair
		)
		return
	if layout == "hotel":
		_dress_hotel(
			base, basis, room_w, room_d, front_v, back_v, accent, rng, stair
		)
		return
	var counter_u := -room_w * 0.5 + 1.35
	var counter_v := front_v - room_d * 0.60
	_int_wood.append(_interior_box(
		base, basis, counter_u, counter_v, 0.55,
		Vector3(0.85, 1.10, 2.4)
	))
	_int_metal.append(_interior_box(
		base, basis, counter_u, counter_v, 1.26,
		Vector3(0.40, 0.30, 0.50)
	))
	_add_interior_service(
		base, basis, counter_u + 0.95, counter_v, "snack", 4, "snack"
	)
	var shelf_u := room_w * 0.5 - 0.52
	_int_wood.append(_interior_box(
		base, basis, shelf_u + 0.20, front_v - room_d * 0.55, 1.0,
		Vector3(0.18, 2.0, room_d * 0.60)
	))
	for level in 3:
		_int_wood.append(_interior_box(
			base, basis, shelf_u, front_v - room_d * 0.55, 0.52 + level * 0.52,
			Vector3(0.50, 0.07, room_d * 0.60)
		))
	var palette := [
		accent,
		accent.lightened(0.34),
		Color(0.90, 0.84, 0.62),
	]
	for index in 6:
		var product_v := (
			front_v - room_d * 0.30 - float(index % 3) * room_d * 0.17
		)
		var product_y := 0.78 if index < 3 else 1.30
		_add_accent(
			base, basis, shelf_u - 0.10, product_v, product_y,
			Vector3(0.30, 0.28, 0.30), palette[index % palette.size()]
		)
	var rear_v := back_v + (1.55 if stair else 0.0)
	var cooler_v := rear_v + 1.10
	_int_metal.append(_interior_box(
		base, basis, -room_w * 0.5 + 0.95, cooler_v, 1.10,
		Vector3(0.90, 2.20, 1.50)
	))
	_int_glass.append(_interior_box(
		base, basis, -room_w * 0.5 + 1.42, cooler_v, 1.10,
		Vector3(0.04, 1.70, 1.25)
	))
	_dress_plant(
		base, basis, room_w * 0.5 - 0.55, back_v + (2.0 if stair else 0.65)
	)


## A clothing shop: parallel rails of hanging stock, a low shoe shelf, a
## central folded-stock table, and a full-height mirror at the back.
func _dress_boutique(
	base: Vector3,
	basis: Basis,
	room_w: float,
	room_d: float,
	front_v: float,
	back_v: float,
	accent: Color,
	stair := false
) -> void:
	var palette := [
		accent,
		accent.lightened(0.35),
		Color(0.86, 0.79, 0.66),
		Color(0.18, 0.24, 0.32),
		Color(0.34, 0.38, 0.26),
	]
	var rail_v := front_v - room_d * 0.55
	var rail_len := room_d * 0.55
	for side: float in [-1.0, 1.0]:
		var rail_u := side * (room_w * 0.5 - 0.48)
		for end: float in [-1.0, 1.0]:
			_int_metal.append(_interior_box(
				base, basis, rail_u, rail_v + end * rail_len * 0.5, 0.92,
				Vector3(0.06, 1.84, 0.06)
			))
		_int_metal.append(_interior_box(
			base, basis, rail_u, rail_v, 1.80,
			Vector3(0.06, 0.06, rail_len)
		))
		for index in 5:
			var garment_v := rail_v - rail_len * 0.38 + index * rail_len * 0.19
			_add_accent(
				base, basis, rail_u, garment_v, 1.22,
				Vector3(0.32, 0.86, 0.12),
				palette[(index + (0 if side > 0.0 else 2)) % palette.size()]
			)
		_int_wood.append(_interior_box(
			base, basis, rail_u, rail_v, 0.22,
			Vector3(0.38, 0.44, rail_len)
		))
	var table_v := front_v - room_d * 0.45
	_int_wood.append(_interior_box(
		base, basis, 0.0, table_v, 0.76, Vector3(1.80, 0.08, 0.95)
	))
	for side: float in [-1.0, 1.0]:
		_int_metal.append(_interior_box(
			base, basis, side * 0.72, table_v, 0.38,
			Vector3(0.08, 0.76, 0.75)
		))
	for index in 4:
		_add_accent(
			base, basis, -0.62 + index * 0.41, table_v, 0.86,
			Vector3(0.30, 0.12, 0.42),
			palette[(index + 1) % palette.size()]
		)
	if not stair:
		_int_metal.append(_interior_box(
			base, basis, room_w * 0.5 - 1.5, back_v + 0.08, 1.15,
			Vector3(1.20, 2.10, 0.07)
		))
		_int_glass.append(_interior_box(
			base, basis, room_w * 0.5 - 1.5, back_v + 0.12, 1.15,
			Vector3(1.04, 1.94, 0.02)
		))
	_dress_plant(
		base, basis, -room_w * 0.5 + 0.55, back_v + (2.0 if stair else 0.65)
	)


## A small café: service bar and pastry case on the left, two square tables
## with chairs, a menu board, and a plant by the rear wall.
func _dress_cafe(
	base: Vector3,
	basis: Basis,
	room_w: float,
	room_d: float,
	front_v: float,
	back_v: float,
	accent: Color,
	_rng: RandomNumberGenerator,
	stair := false
) -> void:
	var bar_u := -room_w * 0.5 + 1.10
	var bar_v := front_v - room_d * 0.48
	_int_wood.append(_interior_box(
		base, basis, bar_u, bar_v, 0.53,
		Vector3(1.00, 1.06, 3.20)
	))
	_int_metal.append(_interior_box(
		base, basis, bar_u, bar_v, 1.09,
		Vector3(1.16, 0.07, 3.30)
	))
	_add_interior_service(
		base, basis, bar_u + 1.05, bar_v, "coffee", 6, "coffee"
	)
	_int_metal.append(_interior_box(
		base, basis, bar_u + 0.08, bar_v - 0.95, 1.40,
		Vector3(0.48, 0.55, 0.68)
	))
	_int_glass.append(_interior_box(
		base, basis, bar_u + 0.02, bar_v + 0.62, 1.38,
		Vector3(0.58, 0.45, 1.05)
	))
	_int_metal.append(_interior_box(
		base, basis, bar_u + 0.02, bar_v + 0.62, 1.14,
		Vector3(0.64, 0.06, 1.12)
	))
	_add_accent(
		base, basis, -room_w * 0.5 + 0.12, bar_v, 1.85,
		Vector3(0.08, 0.90, 2.20), accent.darkened(0.42)
	)
	for index in 3:
		_int_emissive.append(_interior_box(
			base, basis, -room_w * 0.5 + 0.17, bar_v - 0.55 + index * 0.55,
			1.95, Vector3(0.02, 0.04, 0.34)
		))
	for index in 2:
		var table_u := 0.95 + float(index) * 1.25
		var table_v := front_v - room_d * (0.42 if index == 0 else 0.66)
		_dress_cafe_table(base, basis, table_u, table_v)
	if not stair:
		var menu_u := room_w * 0.5 - 1.35
		_add_accent(
			base, basis, menu_u, back_v + 0.08, 1.85,
			Vector3(1.75, 0.95, 0.07), Color(0.12, 0.10, 0.08)
		)
	_dress_plant(
		base, basis, room_w * 0.5 - 0.55, back_v + (2.0 if stair else 0.65)
	)


## Lowline's night spot: a lit bar along one wall, a DJ booth at the back, a
## dance floor, and a booth seat facing it. The room accent tints the bottles
## and back-bar panel so each club frontage still reads distinctly.
func _dress_club(
	base: Vector3,
	basis: Basis,
	room_w: float,
	room_d: float,
	front_v: float,
	back_v: float,
	accent: Color,
	_rng: RandomNumberGenerator,
	stair := false
) -> void:
	var bar_u := -room_w * 0.5 + 1.05
	var bar_v := front_v - room_d * 0.50
	_int_wood.append(_interior_box(
		base, basis, bar_u, bar_v, 0.54,
		Vector3(0.95, 1.08, 2.80)
	))
	_int_metal.append(_interior_box(
		base, basis, bar_u, bar_v, 1.11,
		Vector3(1.08, 0.07, 2.92)
	))
	_int_emissive.append(_interior_box(
		base, basis, bar_u + 0.49, bar_v, 1.02,
		Vector3(0.03, 0.06, 2.70)
	))
	# Back-bar panel and bottle row along the left wall.
	_add_accent(
		base, basis, -room_w * 0.5 + 0.06, bar_v, 1.72,
		Vector3(0.07, 1.45, 2.55), accent.darkened(0.58)
	)
	for index in 5:
		var bottle_v := bar_v - 0.92 + float(index) * 0.46
		var bottle_color := (
			accent.lightened(0.20) if index % 2 == 0 else Color(0.90, 0.80, 0.52)
		)
		_add_accent(
			base, basis, -room_w * 0.5 + 0.20, bottle_v, 1.46,
			Vector3(0.13, 0.34, 0.13), bottle_color
		)
	_add_interior_service(
		base, basis, bar_u + 1.02, bar_v, "coffee", 7, "house pour"
	)
	# Dance floor in front of the booth.
	_add_accent(
		base, basis, 0.85, front_v - room_d * 0.63, 0.032,
		Vector3(room_w * 0.44, 0.02, room_d * 0.34), accent.darkened(0.60)
	)
	for index in 2:
		_int_emissive.append(_interior_box(
			base, basis, 0.85,
			front_v - room_d * (0.55 + float(index) * 0.10),
			0.05, Vector3(room_w * 0.36, 0.02, 0.05)
		))
	# DJ booth and speaker towers at the back, clear of the stair strip.
	var dj_u := room_w * 0.5 - 1.40
	var dj_v := back_v + (2.05 if stair else 1.05)
	_int_wood.append(_interior_box(
		base, basis, dj_u, dj_v, 0.48,
		Vector3(1.80, 0.96, 0.78)
	))
	_int_metal.append(_interior_box(
		base, basis, dj_u, dj_v, 0.99,
		Vector3(1.92, 0.06, 0.90)
	))
	_int_emissive.append(_interior_box(
		base, basis, dj_u, dj_v + 0.41, 0.84,
		Vector3(1.50, 0.10, 0.03)
	))
	for side: float in [-1.0, 1.0]:
		_add_accent(
			base, basis, dj_u + side * 1.12, dj_v, 1.06,
			Vector3(0.40, 1.08, 0.40), Color(0.08, 0.08, 0.10)
		)
	# A booth along the right wall with a low table and two stools.
	var booth_u := room_w * 0.5 - 0.48
	var booth_v := front_v - room_d * 0.30
	_dress_bench(base, basis, booth_u, booth_v, 1.70)
	var table_u := booth_u - 1.02
	_int_wood.append(_interior_box(
		base, basis, table_u, booth_v, 0.72,
		Vector3(0.78, 0.06, 0.86)
	))
	_int_metal.append(_interior_box(
		base, basis, table_u, booth_v, 0.36,
		Vector3(0.09, 0.72, 0.09)
	))
	for side: float in [-1.0, 1.0]:
		_int_wood.append(_interior_box(
			base, basis, table_u, booth_v + side * 0.74, 0.46,
			Vector3(0.42, 0.06, 0.42)
		))
		_int_metal.append(_interior_box(
			base, basis, table_u, booth_v + side * 0.74, 0.22,
			Vector3(0.07, 0.44, 0.07)
		))
	# A wall wash behind the booths keeps the room readable at night.
	_int_emissive.append(_interior_box(
		base, basis, room_w * 0.5 - 0.05, front_v - room_d * 0.42,
		2.05, Vector3(0.03, 0.07, room_d * 0.44)
	))


## A Lowline hotel lobby: reception desk and key cubbies, a luggage cart, a
## waiting bench, and the elevator core at the back.
func _dress_hotel(
	base: Vector3,
	basis: Basis,
	room_w: float,
	room_d: float,
	front_v: float,
	back_v: float,
	accent: Color,
	_rng: RandomNumberGenerator,
	stair := false
) -> void:
	var desk_u := 0.0
	var desk_v := front_v - room_d * 0.50
	_int_wood.append(_interior_box(
		base, basis, desk_u, desk_v, 0.50,
		Vector3(2.60, 1.00, 0.72)
	))
	_int_metal.append(_interior_box(
		base, basis, desk_u, desk_v, 1.04,
		Vector3(2.76, 0.07, 0.84)
	))
	_add_accent(
		base, basis, desk_u, desk_v + 0.39, 0.56,
		Vector3(2.30, 0.48, 0.03), accent.darkened(0.24)
	)
	_add_accent(
		base, basis, 0.62, desk_v + 0.02, 1.12,
		Vector3(0.12, 0.10, 0.12), Color(0.92, 0.86, 0.66)
	)
	# Key cubbies: a dark board on the left wall with two rows of brass slots,
	# clear of the desk and, on stair frontages, the side elevator.
	var cubby_u := -room_w * 0.5 + 0.08
	var cubby_v := (
		(front_v - room_d * 0.30) if stair else (front_v - room_d * 0.50)
	)
	_add_accent(
		base, basis, cubby_u, cubby_v, 1.72,
		Vector3(0.07, 1.10, 1.55), Color(0.13, 0.10, 0.08)
	)
	for row in 2:
		for column in 4:
			_add_accent(
				base, basis, cubby_u + 0.065,
				cubby_v - 0.57 + float(column) * 0.38,
				1.32 + float(row) * 0.42,
				Vector3(0.05, 0.24, 0.20), accent.lightened(0.22)
			)
	# Luggage cart by the right wall.
	var cart_u := room_w * 0.5 - 0.72
	var cart_v := front_v - room_d * 0.30
	_int_metal.append(_interior_box(
		base, basis, cart_u, cart_v, 0.16,
		Vector3(0.62, 0.07, 1.05)
	))
	for side: float in [-1.0, 1.0]:
		_int_metal.append(_interior_box(
			base, basis, cart_u, cart_v + side * 0.48, 0.72,
			Vector3(0.05, 1.05, 0.05)
		))
	_int_metal.append(_interior_box(
		base, basis, cart_u, cart_v + 0.48, 1.20,
		Vector3(0.05, 0.05, 0.92)
	))
	_add_accent(
		base, basis, cart_u, cart_v, 0.44,
		Vector3(0.48, 0.42, 0.62), Color(0.24, 0.20, 0.16)
	)
	_add_accent(
		base, basis, cart_u, cart_v, 0.84,
		Vector3(0.42, 0.30, 0.54), accent.darkened(0.20)
	)
	if not stair:
		_dress_bench(base, basis, room_w * 0.5 - 0.55, back_v + 0.85, 1.80)
		_dress_elevator(base, basis, back_v, accent)
	else:
		_dress_elevator_side(base, basis, -room_w * 0.5 + 0.07, back_v + 2.2)
	_dress_plant(base, basis, -room_w * 0.5 + 0.52, front_v - 0.62)


func _dress_cafe_table(
	base: Vector3,
	basis: Basis,
	u: float,
	v: float
) -> void:
	_int_wood.append(_interior_box(
		base, basis, u, v, 0.74, Vector3(0.82, 0.06, 0.82)
	))
	_int_metal.append(_interior_box(
		base, basis, u, v, 0.37, Vector3(0.10, 0.74, 0.10)
	))
	_int_metal.append(_interior_box(
		base, basis, u, v, 0.025, Vector3(0.46, 0.05, 0.46)
	))
	_add_accent(
		base, basis, u + 0.22, v - 0.16, 0.82,
		Vector3(0.09, 0.10, 0.09), Color(0.92, 0.90, 0.85)
	)
	for side: float in [-1.0, 1.0]:
		_dress_chair(
			base, basis, u, v + side * 0.66, 0.0, side
		)


func _dress_chair(
	base: Vector3,
	basis: Basis,
	u: float,
	v: float,
	back_u: float,
	back_v: float
) -> void:
	_int_wood.append(_interior_box(
		base, basis, u, v, 0.45, Vector3(0.44, 0.06, 0.44)
	))
	for side_u: float in [-1.0, 1.0]:
		for side_v: float in [-1.0, 1.0]:
			_int_metal.append(_interior_box(
				base, basis, u + side_u * 0.18, v + side_v * 0.18, 0.22,
				Vector3(0.04, 0.44, 0.04)
			))
	_int_wood.append(_interior_box(
		base, basis, u + back_u * 0.21, v + back_v * 0.21, 0.72,
		Vector3(0.44, 0.52, 0.05)
	))


func _dress_lobby(
	base: Vector3,
	basis: Basis,
	room_w: float,
	room_d: float,
	front_v: float,
	back_v: float,
	accent: Color,
	layout: String,
	rng: RandomNumberGenerator,
	stair := false
) -> void:
	if layout == "home":
		_dress_home_lobby(
			base, basis, room_w, room_d, front_v, back_v, accent, rng
		)
		return
	var bank_u := -room_w * 0.5 + 0.18
	var bank_v := front_v - room_d * 0.36
	_int_metal.append(_interior_box(
		base, basis, bank_u, bank_v, 1.16,
		Vector3(0.26, 1.55, 2.5)
	))
	for row in 2:
		for column in 3:
			_add_accent(
				base, basis, bank_u + 0.15,
				bank_v - 0.78 + column * 0.78,
				0.82 + row * 0.42,
				Vector3(0.06, 0.30, 0.56), accent.lightened(0.10)
			)
	_dress_bench(base, basis, room_w * 0.5 - 0.55, front_v - room_d * 0.42)
	if stair:
		_dress_elevator_side(base, basis, -room_w * 0.5 + 0.07, back_v + 2.2)
	else:
		_dress_elevator(base, basis, back_v, accent)
	_dress_plant(
		base, basis, room_w * 0.5 - 0.55, back_v + (2.0 if stair else 0.65)
	)
	if layout == "concourse":
		# The transit-hall variant: the lobby bank stays, and a central
		# information desk gives the concourse a working concierge counter.
		var desk_u := 0.0
		var desk_v := front_v - room_d * 0.56
		_int_wood.append(_interior_box(
			base, basis, desk_u, desk_v, 0.48,
			Vector3(2.40, 0.96, 0.72)
		))
		_int_metal.append(_interior_box(
			base, basis, desk_u, desk_v, 0.99,
			Vector3(2.56, 0.07, 0.82)
		))
		_add_interior_service(
			base, basis, desk_u, desk_v + 0.88, "work", 0, "concierge"
		)


## A residential entry hall: brass mailboxes, a console with a lamp, a coat
## rack by the door, and the elevator at the back. Distinct from the office
## lobby at a glance.
func _dress_home_lobby(
	base: Vector3,
	basis: Basis,
	room_w: float,
	room_d: float,
	front_v: float,
	back_v: float,
	accent: Color,
	_rng: RandomNumberGenerator
) -> void:
	var bank_u := -room_w * 0.5 + 0.40
	var bank_v := back_v + 1.45
	_int_wood.append(_interior_box(
		base, basis, bank_u, bank_v, 0.78,
		Vector3(0.30, 1.55, 2.50)
	))
	for row in 3:
		for column in 3:
			_add_accent(
				base, basis, bank_u + 0.16,
				bank_v - 0.78 + column * 0.78,
				0.52 + row * 0.36,
				Vector3(0.05, 0.26, 0.58), accent.lightened(0.18)
			)
	_add_interior_service(
		base, basis, bank_u + 0.85, bank_v, "mail", 0, "mail"
	)
	_add_accent(
		base, basis, 0.0, front_v - room_d * 0.50, 0.035,
		Vector3(3.20, 0.02, 2.20), accent.darkened(0.28)
	)
	_int_wood.append(_interior_box(
		base, basis, -room_w * 0.5 + 0.07, back_v + 3.10, 1.55,
		Vector3(0.06, 0.85, 1.35)
	))
	_add_accent(
		base, basis, -room_w * 0.5 + 0.11, back_v + 3.10, 1.55,
		Vector3(0.02, 0.70, 1.18), accent.lightened(0.42)
	)
	_dress_bench(base, basis, room_w * 0.5 - 0.55, back_v + 0.75, 1.6)
	var console_u := room_w * 0.5 - 0.42
	var console_v := front_v - room_d * 0.52
	_int_wood.append(_interior_box(
		base, basis, console_u, console_v, 0.43,
		Vector3(0.42, 0.86, 1.25)
	))
	_int_metal.append(_interior_box(
		base, basis, console_u, console_v, 0.88,
		Vector3(0.10, 0.12, 0.10)
	))
	_add_accent(
		base, basis, console_u, console_v, 1.03,
		Vector3(0.34, 0.26, 0.34), Color(0.92, 0.86, 0.70)
	)
	_int_emissive.append(_interior_box(
		base, basis, console_u, console_v, 1.02,
		Vector3(0.26, 0.18, 0.26)
	))
	var rack_u := room_w * 0.5 - 0.55
	var rack_v := front_v - 1.05
	_int_metal.append(_interior_box(
		base, basis, rack_u, rack_v, 0.95,
		Vector3(0.05, 1.90, 0.05)
	))
	_int_metal.append(_interior_box(
		base, basis, rack_u, rack_v, 1.78,
		Vector3(0.05, 0.05, 0.52)
	))
	_add_accent(
		base, basis, rack_u, rack_v - 0.12, 1.35,
		Vector3(0.20, 0.72, 0.16), accent.darkened(0.18)
	)
	_add_accent(
		base, basis, rack_u, rack_v + 0.12, 1.48,
		Vector3(0.18, 0.54, 0.14), Color(0.20, 0.24, 0.28)
	)
	_dress_elevator(base, basis, back_v, accent)
	_dress_plant(base, basis, -room_w * 0.5 + 0.55, back_v + 0.65)


## A side-wall elevator for stair frontages, where the rear wall is the stair.
func _dress_elevator_side(
	base: Vector3,
	basis: Basis,
	u: float,
	v: float
) -> void:
	for side: float in [-1.0, 1.0]:
		_int_metal.append(_interior_box(
			base, basis, u, v + side * 0.58, 1.18,
			Vector3(0.10, 2.30, 1.10)
		))
	_int_metal.append(_interior_box(
		base, basis, u, v, 2.42, Vector3(0.14, 0.12, 2.5)
	))
	_int_metal.append(_interior_box(
		base, basis, u + 0.07, v + 1.45, 1.22,
		Vector3(0.08, 0.28, 0.16)
	))


func _dress_office(
	base: Vector3,
	basis: Basis,
	room_w: float,
	room_d: float,
	front_v: float,
	back_v: float,
	accent: Color,
	layout: String,
	rng: RandomNumberGenerator,
	stair := false
) -> void:
	if layout == "open":
		_dress_open_office(
			base, basis, room_w, room_d, front_v, back_v, accent, rng, stair
		)
		return
	var counter_v := front_v - room_d * 0.56
	var counter_u := -room_w * 0.22 if stair else 0.0
	_int_wood.append(_interior_box(
		base, basis, counter_u, counter_v, 0.48,
		Vector3(3.0, 0.96, 0.80)
	))
	_int_metal.append(_interior_box(
		base, basis, counter_u, counter_v, 0.99,
		Vector3(3.2, 0.07, 0.92)
	))
	_add_interior_service(
		base, basis, counter_u, counter_v + 0.95, "work", 0, "front desk"
	)
	if not stair:
		_add_accent(
			base, basis, 0.0, back_v + 0.10, 1.25,
			Vector3(2.2, 2.2, 0.10), accent.darkened(0.35)
		)
	_add_accent(
		base, basis, -room_w * 0.5 + 0.10,
		front_v - room_d * 0.58, 1.55,
		Vector3(0.08, 0.90, 1.40), Color(0.16, 0.18, 0.20)
	)
	_dress_bench(base, basis, room_w * 0.5 - 0.55, front_v - room_d * 0.48)
	_add_accent(
		base, basis, room_w * 0.5 - 0.04, front_v - room_d * 0.48, 2.18,
		Vector3(0.04, 0.42, 0.42), Color(0.10, 0.11, 0.13)
	)
	if stair:
		_dress_elevator_side(base, basis, -room_w * 0.5 + 0.07, back_v + 2.2)
	else:
		_dress_elevator(base, basis, back_v, accent)
	_dress_plant(
		base, basis, room_w * 0.5 - 0.55, back_v + (2.0 if stair else 0.65)
	)


## Kilnworks' front rooms: a warehouse with steel racking and a roller door,
## or a workshop with a bench, lockers, and parts shelves. Both keep the centre
## clear so the player can walk in and turn around.
func _dress_industrial(
	base: Vector3,
	basis: Basis,
	room_w: float,
	room_d: float,
	front_v: float,
	back_v: float,
	accent: Color,
	layout: String,
	rng: RandomNumberGenerator
) -> void:
	if layout == "workshop":
		_dress_workshop(
			base, basis, room_w, room_d, front_v, back_v, accent, rng
		)
		return
	_dress_warehouse(
		base, basis, room_w, room_d, front_v, back_v, accent, rng
	)


func _dress_warehouse(
	base: Vector3,
	basis: Basis,
	room_w: float,
	room_d: float,
	front_v: float,
	back_v: float,
	accent: Color,
	rng: RandomNumberGenerator
) -> void:
	var rack_u := room_w * 0.5 - 0.40
	var rack_v := front_v - room_d * 0.52
	for side: float in [-1.0, 1.0]:
		var u := side * rack_u
		for post_v in [-0.24, 0.24]:
			_int_metal.append(_interior_box(
				base, basis, u, rack_v + room_d * post_v, 1.04,
				Vector3(0.08, 2.08, 0.08)
			))
		for level in 3:
			var shelf_y := 0.55 + level * 0.60
			_int_wood.append(_interior_box(
				base, basis, u, rack_v, shelf_y,
				Vector3(0.74, 0.07, room_d * 0.52)
			))
			for item in 3:
				var item_v := rack_v + (float(item) - 1.0) * room_d * 0.14
				var tint: Color = [
					accent, Color("#B08A3E"), Color("#6B5238"),
				][(item + level) % 3]
				_add_accent(
					base, basis, u, item_v, shelf_y + 0.22,
					Vector3(0.44, 0.36, 0.42), tint
				)

	# A pallet stack and a crate in the middle of the back bay.
	for layer in 3:
		_int_wood.append(_interior_box(
			base, basis, 0.0, back_v + 0.82, 0.10 + layer * 0.15,
			Vector3(1.55, 0.09, 1.10)
		))
	_add_accent(
		base, basis, 0.0, back_v + 0.82, 0.78,
		Vector3(0.82, 0.70, 0.72), Color("#7C6040")
	)
	_add_accent(
		base, basis, 0.42, back_v + 0.72, 1.22,
		Vector3(0.46, 0.38, 0.46), accent.darkened(0.12)
	)

	# Roller door on the rear wall and a painted walk line on the floor.
	_int_metal.append(_interior_box(
		base, basis, 0.0, back_v + 0.04, 1.34,
		Vector3(3.40, 2.62, 0.08)
	))
	for slat in 5:
		_int_accent.append(_interior_box(
			base, basis, 0.0, back_v + 0.09, 0.45 + slat * 0.46,
			Vector3(3.05, 0.05, 0.03)
		))
		_int_accent_colors.append(Color(0.12, 0.14, 0.15))
	_int_accent.append(_interior_box(
		base, basis, 0.0, front_v - room_d * 0.32, 0.025,
		Vector3(room_w * 0.78, 0.02, 0.13)
	))
	_int_accent_colors.append(Color("#C79A32"))
	_int_emissive.append(_interior_box(
		base, basis, 0.0, back_v + 0.28, 2.55,
		Vector3(1.10, 0.05, 0.28)
	))


func _dress_workshop(
	base: Vector3,
	basis: Basis,
	room_w: float,
	room_d: float,
	front_v: float,
	back_v: float,
	accent: Color,
	rng: RandomNumberGenerator
) -> void:
	var bench_u := -room_w * 0.5 + 0.58
	var bench_v := front_v - room_d * 0.45
	_int_wood.append(_interior_box(
		base, basis, bench_u, bench_v, 0.92,
		Vector3(0.72, 0.09, 2.45)
	))
	for leg_v in [-1.0, 1.0]:
		_int_metal.append(_interior_box(
			base, basis, bench_u, bench_v + leg_v, 0.44,
			Vector3(0.10, 0.88, 0.10)
		))
	_int_metal.append(_interior_box(
		base, basis, bench_u - 0.30, bench_v, 0.58,
		Vector3(0.08, 0.06, 2.45)
	))
	# Pegboard and hand tools above the bench.
	_int_accent.append(_interior_box(
		base, basis, -room_w * 0.5 + 0.12, bench_v, 1.48,
		Vector3(0.07, 0.86, 2.35)
	))
	_int_accent_colors.append(Color("#4E5A58"))
	for tool in 4:
		var tool_v := bench_v - 0.78 + tool * 0.52
		_int_metal.append(_interior_box(
			base, basis, -room_w * 0.5 + 0.19, tool_v, 1.45,
			Vector3(0.06, 0.36, 0.10)
		))
	_add_accent(
		base, basis, bench_u + 0.08, bench_v - 0.72, 1.02,
		Vector3(0.30, 0.20, 0.22), Color(0.16, 0.18, 0.20)
	)

	# Lockers on the rear wall, with a parts shelf and two drums by the side.
	var locker_u := room_w * 0.5 - 0.82
	var locker_v := back_v + 0.40
	_int_metal.append(_interior_box(
		base, basis, locker_u, locker_v, 1.02,
		Vector3(1.34, 2.04, 0.62)
	))
	for door in 2:
		_int_accent.append(_interior_box(
			base, basis, locker_u - 0.34 + door * 0.68, locker_v + 0.33, 1.08,
			Vector3(0.56, 1.70, 0.03)
		))
		_int_accent_colors.append(accent.darkened(0.22))
	for level in 2:
		_int_wood.append(_interior_box(
			base, basis, room_w * 0.5 - 0.68,
			front_v - room_d * 0.34, 0.52 + level * 0.58,
			Vector3(0.92, 0.07, 1.18)
		))
		for part in 3:
			_add_accent(
				base, basis, room_w * 0.5 - 0.68,
				front_v - room_d * 0.34 - 0.36 + part * 0.36,
				0.78 + level * 0.58,
				Vector3(0.34, 0.28, 0.30),
				[accent, Color("#3E4A44"), Color("#6B5238")][part]
			)
	for drum in 2:
		_add_accent(
			base, basis, room_w * 0.5 - 1.42,
			front_v - room_d * 0.24 + drum * 0.64, 0.46,
			Vector3(0.58, 0.90, 0.58),
			[Color("#3E5A4A"), Color("#7A3A32")][drum]
		)
	_int_accent.append(_interior_box(
		base, basis, 0.0, front_v - room_d * 0.28, 0.025,
		Vector3(room_w * 0.72, 0.02, 0.12)
	))
	_int_accent_colors.append(Color("#C79A32"))


## An open-plan office: two rows of desks with monitors, low partitions, a
## whiteboard, and the same rear elevator core.
func _dress_open_office(
	base: Vector3,
	basis: Basis,
	room_w: float,
	room_d: float,
	front_v: float,
	back_v: float,
	accent: Color,
	_rng: RandomNumberGenerator,
	stair := false
) -> void:
	var desk_u := 1.15
	for row in 2:
		var desk_v := front_v - room_d * (0.38 if row == 0 else 0.64)
		for side: float in [-1.0, 1.0]:
			var u := side * desk_u
			_int_wood.append(_interior_box(
				base, basis, u, desk_v, 0.74,
				Vector3(1.50, 0.07, 0.74)
			))
			for leg_side: float in [-1.0, 1.0]:
				_int_metal.append(_interior_box(
					base, basis, u + leg_side * 0.66, desk_v, 0.37,
					Vector3(0.07, 0.74, 0.62)
				))
			_add_accent(
				base, basis, u, desk_v + 0.12, 1.02,
				Vector3(0.54, 0.36, 0.05), Color(0.10, 0.12, 0.14)
			)
			_add_accent(
				base, basis, u, desk_v - 0.24, 0.79,
				Vector3(0.46, 0.03, 0.16), Color(0.16, 0.17, 0.18)
			)
		_add_accent(
			base, basis, 0.0, desk_v + 0.42, 1.14,
			Vector3(3.60, 0.55, 0.06), accent.darkened(0.30)
		)
	if not stair:
		_add_accent(
			base, basis, 0.0, back_v + 0.10, 1.55,
			Vector3(2.60, 1.35, 0.08), Color(0.88, 0.89, 0.87)
		)
		_int_metal.append(_interior_box(
			base, basis, 0.0, back_v + 0.07, 2.30,
			Vector3(2.80, 0.08, 0.12)
		))
	_dress_plant(
		base, basis, -room_w * 0.5 + 0.55, back_v + (2.0 if stair else 0.65)
	)


func _dress_bench(
	base: Vector3,
	basis: Basis,
	u: float,
	v: float,
	length := 2.2
) -> void:
	_int_wood.append(_interior_box(
		base, basis, u, v, 0.50, Vector3(0.55, 0.12, length)
	))
	_int_wood.append(_interior_box(
		base, basis, u + 0.24, v, 0.88, Vector3(0.10, 0.65, length)
	))
	for side: float in [-1.0, 1.0]:
		_int_metal.append(_interior_box(
			base, basis, u, v + side * (length * 0.5 - 0.25), 0.24,
			Vector3(0.46, 0.48, 0.10)
		))


func _dress_elevator(
	base: Vector3,
	basis: Basis,
	back_v: float,
	_accent: Color
) -> void:
	for side: float in [-1.0, 1.0]:
		_int_metal.append(_interior_box(
			base, basis, side * 0.58, back_v + 0.07, 1.18,
			Vector3(1.10, 2.30, 0.10)
		))
	_int_metal.append(_interior_box(
		base, basis, 0.0, back_v + 0.07, 2.42,
		Vector3(2.5, 0.12, 0.14)
	))
	_int_metal.append(_interior_box(
		base, basis, 1.45, back_v + 0.14, 1.22,
		Vector3(0.16, 0.28, 0.08)
	))
	_int_emissive.append(_interior_box(
		base, basis, 1.45, back_v + 0.20, 1.36,
		Vector3(0.07, 0.07, 0.03)
	))


func _dress_plant(base: Vector3, basis: Basis, u: float, v: float) -> void:
	_int_wood.append(_interior_box(
		base, basis, u, v, 0.24, Vector3(0.44, 0.48, 0.44)
	))
	_add_accent(
		base, basis, u, v, 0.95, Vector3(0.80, 0.90, 0.80),
		Color(0.20, 0.38, 0.20)
	)


func _add_accent(
	base: Vector3,
	basis: Basis,
	u: float,
	v: float,
	y: float,
	size: Vector3,
	color: Color
) -> void:
	_int_accent.append(_interior_box(base, basis, u, v, y, size))
	_int_accent_colors.append(color)


## Records a walk-up counter in world space. The global interactor owns the
## prompt and the transaction; the cell only says where the counter is.
func _add_interior_service(
	base: Vector3,
	basis: Basis,
	u: float,
	v: float,
	kind: String,
	price: int,
	label: String
) -> void:
	# The counter sits behind the customer position: -u for side counters,
	# -v for the reception desk. Screenshots and future facing checks can use
	# the stored direction without re-deriving the room layout.
	var facing := -basis.x if kind != "work" else -basis.z
	interactable_services.append({
		"position": base + basis * Vector3(u, 0.2, v),
		"facing": facing,
		"kind": kind,
		"price": price,
		"label": label,
	})


## Scales each local axis independently. [method Basis.scaled] scales in world
## axes, which swaps width and depth on a rotated facade basis.
func _scaled_basis(basis: Basis, size: Vector3) -> Basis:
	return Basis(
		basis.x * size.x,
		basis.y * size.y,
		basis.z * size.z
	)


func _interior_box(
	base: Vector3,
	basis: Basis,
	u: float,
	v: float,
	y: float,
	size: Vector3
) -> Transform3D:
	return Transform3D(
		_scaled_basis(basis, size),
		base + basis * Vector3(u, y, v)
	)


## Emits every interior batch and practical once the cell's buildings exist.
## Wood and practical fixtures keep named MultiMeshes because tests and
## screenshots read them directly; the rest of the room dressing joins the
## cell's welded furniture batch to save a handful of draws per enterable shop.
func _create_interiors() -> void:
	_batch_prop(_int_plaster, BoxMesh.new(), _interior_material("plaster"))
	_add_multimesh(
		_int_wood, BoxMesh.new(), _interior_material("wood"),
		"InteriorWood", false
	)
	_batch_prop(_int_metal, BoxMesh.new(), _interior_material("metal"))
	_batch_prop(_int_glass, BoxMesh.new(), _interior_material("glass"))
	_batch_prop(_int_floor_wood, BoxMesh.new(), _interior_material("floor_wood"))
	_batch_prop(_int_floor_tile, BoxMesh.new(), _interior_material("floor_tile"))
	_add_multimesh(
		_int_emissive, BoxMesh.new(), _interior_material("fixture"),
		"InteriorFixtures", false
	)
	if not _int_accent.is_empty():
		_batch_prop(
			_int_accent, BoxMesh.new(), _interior_material("accent"),
			_int_accent_colors
		)
	for light in _int_lights:
		var lamp := OmniLight3D.new()
		lamp.position = light["position"]
		lamp.light_color = light["color"]
		lamp.omni_range = 8.0
		lamp.light_energy = float(light["energy"])
		lamp.shadow_enabled = false
		add_child(lamp)


func _interior_material(key: String) -> StandardMaterial3D:
	if _interior_materials.has(key):
		return _interior_materials[key]
	var material := StandardMaterial3D.new()
	match key:
		"plaster":
			material.albedo_color = Color(0.84, 0.81, 0.75)
			material.roughness = 0.92
		"wood":
			material.albedo_color = Color(0.31, 0.20, 0.13)
			material.roughness = 0.68
		"metal":
			material.albedo_color = Color(0.55, 0.58, 0.61)
			material.metallic = 0.72
			material.roughness = 0.32
		"glass":
			material.albedo_color = Color(0.07, 0.11, 0.13, 0.74)
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.metallic = 0.45
			material.roughness = 0.16
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
		"floor_wood":
			material.albedo_color = Color(0.36, 0.25, 0.16)
			material.roughness = 0.72
		"floor_tile":
			material.albedo_color = Color(0.28, 0.30, 0.31)
			material.metallic = 0.12
			material.roughness = 0.34
		"fixture":
			material.albedo_color = Color(1.0, 0.96, 0.88)
			material.emission_enabled = true
			material.emission = Color(1.0, 0.88, 0.70)
			material.emission_energy_multiplier = 1.5
			material.roughness = 0.5
		_:
			material.vertex_color_use_as_albedo = true
			material.albedo_color = Color.WHITE
			material.roughness = 0.82
	_interior_materials[key] = material
	return material


## Adds plinths, corner quoins, and belt courses as batched stone trim. Real
## relief gives the towers a readable floor rhythm and catches street lighting
## without adding a draw call per ledge.
func _append_facade_relief(
	base_center: Vector3,
	size: Vector3,
	tiers: Array,
	spec: Dictionary
) -> void:
	var window_spec: Dictionary = spec.get("windows", {})
	var floor_height: float = float(window_spec.get("floor_height", 3.2))
	var balcony_chance: float = float(window_spec.get("balcony_chance", 0.0))
	var detail_rng := RandomNumberGenerator.new()
	detail_rng.seed = (
		int(window_spec.get("seed", 0))
		^ int(absf(base_center.x) * 17.0)
		^ int(absf(base_center.z) * 31.0)
	)
	var half_w := size.x * 0.5
	var half_d := size.z * 0.5
	var interior: Dictionary = spec.get("enterable", {})
	var door_outward := Vector3.ZERO
	var door_span := 0.0
	if not interior.is_empty():
		door_outward = interior["outward"]
		door_span = float(interior["door_width"]) * 0.5 + 0.55

	# Ground plinth: a solid stone base under the storefront band. The door
	# face skips it so the threshold is not buried behind a stone bar.
	var plinth_y := base_center.y + 0.36
	if door_outward.z < 0.5:
		_push_facade_trim(
			Vector3(base_center.x, plinth_y, base_center.z + half_d + 0.13),
			Vector3(size.x + 0.6, 0.72, 0.26)
		)
	if door_outward.z > -0.5:
		_push_facade_trim(
			Vector3(base_center.x, plinth_y, base_center.z - half_d - 0.13),
			Vector3(size.x + 0.6, 0.72, 0.26)
		)
	if door_outward.x < 0.5:
		_push_facade_trim(
			Vector3(base_center.x + half_w + 0.13, plinth_y, base_center.z),
			Vector3(0.26, 0.72, size.z + 0.6)
		)
	if door_outward.x > -0.5:
		_push_facade_trim(
			Vector3(base_center.x - half_w - 0.13, plinth_y, base_center.z),
			Vector3(0.26, 0.72, size.z + 0.6)
		)

	# Storefront pilasters sit in the gaps between shop bays. They give the
	# dark ground-floor band a masonry rhythm and frame each glazed opening.
	var storefront_spec: Dictionary = spec.get("storefront", {})
	if not storefront_spec.is_empty():
		var band_height: float = float(storefront_spec["height"])
		var band_y := base_center.y + band_height * 0.5
		var band_pilaster_h := maxf(1.6, band_height - 0.35)
		var bays_x := maxi(2, int(size.x / 4.2))
		var step_x := (size.x - 3.2) / float(bays_x)
		for index in range(bays_x + 1):
			var x := base_center.x - half_w + 1.6 + index * step_x
			for side: float in [-1.0, 1.0]:
				if (
					absf(door_outward.z) > 0.5
					and side == signf(door_outward.z)
					and absf(x - base_center.x) < door_span
				):
					continue
				_push_facade_trim(
					Vector3(x, band_y, base_center.z + side * (half_d + 0.30)),
					Vector3(0.38, band_pilaster_h, 0.16)
				)
		var bays_z := maxi(2, int(size.z / 4.2))
		var step_z := (size.z - 3.2) / float(bays_z)
		for index in range(bays_z + 1):
			var z := base_center.z - half_d + 1.6 + index * step_z
			for side: float in [-1.0, 1.0]:
				if (
					absf(door_outward.x) > 0.5
					and side == signf(door_outward.x)
					and absf(z - base_center.z) < door_span
				):
					continue
				_push_facade_trim(
					Vector3(base_center.x + side * (half_w + 0.30), band_y, z),
					Vector3(0.16, band_pilaster_h, 0.38)
				)
		# A fascia just under the cornice ties the bays together.
		var fascia_y := base_center.y + band_height - 0.30
		_push_facade_belt(
			Vector3(base_center.x, 0.0, base_center.z),
			Vector3(size.x + 0.35, 0.0, size.z + 0.35),
			fascia_y,
			0.18,
			0.14
		)

	for tier in tiers:
		var center: Vector3 = tier["center"]
		var tier_size: Vector3 = tier["size"]
		var half_tw := tier_size.x * 0.5
		var half_td := tier_size.z * 0.5
		var bottom := center.y - tier_size.y * 0.5
		var top := center.y + tier_size.y * 0.5

		# Corner quoins make the tier silhouettes read as masonry masses.
		for x_side: float in [-1.0, 1.0]:
			for z_side: float in [-1.0, 1.0]:
				_push_facade_trim(
					Vector3(
						center.x + x_side * (half_tw + 0.02),
						center.y,
						center.z + z_side * (half_td + 0.02)
					),
					Vector3(0.27, tier_size.y - 0.08, 0.27)
				)

		var belt_step := floor_height * 4.0
		var belt_y := bottom + belt_step
		while belt_y < top - 1.0:
			_push_facade_belt(center, tier_size, belt_y)
			belt_y += belt_step
		# A stronger cornice caps each setback.
		_push_facade_belt(center, tier_size, top - 0.22, 0.26, 0.24)

		# Vertical pilasters give long faces a bay rhythm and catch raking
		# light. They are the cheapest way to make a box read as masonry.
		if tier_size.y > 7.0:
			var pilaster_step := 4.8 if tier_size.x > 18.0 else 3.9
			var columns := maxi(2, int(tier_size.x / pilaster_step))
			for index in range(1, columns):
				var x := center.x - half_tw + tier_size.x * float(index) / float(columns)
				for side in [-1.0, 1.0]:
					_push_facade_trim(
						Vector3(x, center.y, center.z + side * (half_td + 0.09)),
						Vector3(0.18, tier_size.y - 0.5, 0.20)
					)
			var rows := maxi(2, int(tier_size.z / pilaster_step))
			for index in range(1, rows):
				var z := center.z - half_td + tier_size.z * float(index) / float(rows)
				for side in [-1.0, 1.0]:
					_push_facade_trim(
						Vector3(center.x + side * (half_tw + 0.09), center.y, z),
						Vector3(0.20, tier_size.y - 0.5, 0.18)
					)

		# Balconies are deliberately sparse and only on the lower floors,
		# where they read from the sidewalk instead of becoming noise.
		if (
			balcony_chance > 0.0
			and tier_size.y > 7.0
			and not bool(tier.get("podium", false))
		):
			var floors := maxi(1, int((tier_size.y - 2.0) / floor_height))
			var balcony_count := clampi(int(floors * balcony_chance), 0, 4)
			for _balcony in balcony_count:
				var face := detail_rng.randi_range(0, 3)
				var floor_index := detail_rng.randi_range(0, mini(floors - 1, 8))
				var y := bottom + floor_height * 0.75 + floor_index * floor_height
				if y > top - 2.0:
					continue
				var along := detail_rng.randf_range(0.22, 0.78)
				if face < 2:
					var side := -1.0 if face == 0 else 1.0
					var x := lerpf(center.x - half_tw + 1.4, center.x + half_tw - 1.4, along)
					_push_balcony(
						Vector3(x, y, center.z + side * (half_td + 0.55)),
						Vector3(2.2, 0.14, 1.1),
						Vector3(0.0, 0.0, side)
					)
				else:
					var side := -1.0 if face == 2 else 1.0
					var z := lerpf(center.z - half_td + 1.4, center.z + half_td - 1.4, along)
					_push_balcony(
						Vector3(center.x + side * (half_tw + 0.55), y, z),
						Vector3(1.1, 0.14, 2.2),
						Vector3(side, 0.0, 0.0)
					)


func _push_balcony(center: Vector3, slab_size: Vector3, outward: Vector3) -> void:
	_push_facade_trim(center, slab_size)
	var rail_y := center.y + 0.52
	var rail_height := 0.86
	if absf(outward.z) > 0.5:
		_push_facade_trim(
			Vector3(center.x, rail_y, center.z + outward.z * slab_size.z * 0.5),
			Vector3(slab_size.x, rail_height, 0.06)
		)
		for side in [-1.0, 1.0]:
			_push_facade_trim(
				Vector3(
					center.x + side * slab_size.x * 0.5,
					rail_y,
					center.z + outward.z * slab_size.z * 0.25
				),
				Vector3(0.06, rail_height, slab_size.z * 0.5)
			)
	else:
		_push_facade_trim(
			Vector3(center.x + outward.x * slab_size.x * 0.5, rail_y, center.z),
			Vector3(0.06, rail_height, slab_size.z)
		)
		for side in [-1.0, 1.0]:
			_push_facade_trim(
				Vector3(
					center.x + outward.x * slab_size.x * 0.25,
					rail_y,
					center.z + side * slab_size.z * 0.5
				),
				Vector3(slab_size.x * 0.5, rail_height, 0.06)
			)


func _push_facade_belt(
	center: Vector3,
	size: Vector3,
	y: float,
	height := 0.14,
	depth := 0.18
) -> void:
	var half_w := size.x * 0.5
	var half_d := size.z * 0.5
	_push_facade_trim(
		Vector3(center.x, y, center.z + half_d + depth * 0.5),
		Vector3(size.x + depth * 2.0, height, depth)
	)
	_push_facade_trim(
		Vector3(center.x, y, center.z - half_d - depth * 0.5),
		Vector3(size.x + depth * 2.0, height, depth)
	)
	_push_facade_trim(
		Vector3(center.x + half_w + depth * 0.5, y, center.z),
		Vector3(depth, height, size.z + depth * 2.0)
	)
	_push_facade_trim(
		Vector3(center.x - half_w - depth * 0.5, y, center.z),
		Vector3(depth, height, size.z + depth * 2.0)
	)


func _push_facade_trim(world_position: Vector3, trim_size: Vector3) -> void:
	_facade_trims.append(Transform3D(
		Basis.IDENTITY.scaled(trim_size),
		world_position
	))


func _create_facade_trims() -> void:
	_queue_concrete("trim", _facade_trims)


## Window sills are only laid on the lower storeys where the player can read
## them at street level. Upper floors keep the shader frame and skip the extra
## triangles.
func _create_window_sills(plan: CityCellPlan) -> void:
	_queue_concrete("sills", plan.window_sills)


## Sills are flat shelves now, so the same unit quad the windows use is the
## cheapest mesh. The buffer scales its local X to the pane width and its local
## Y to the 0.34 m ledge depth; the transform already lays it horizontal.
func _window_sill_mesh() -> ArrayMesh:
	return _window_quad_mesh()


func _create_shop_signs(specs: Array[Dictionary]) -> void:
	if specs.is_empty():
		return
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	for spec in specs:
		transforms.append(spec["transform"] as Transform3D)
		colors.append(spec["color"] as Color)
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = BoxMesh.new()
	multimesh.instance_count = transforms.size()
	for index in transforms.size():
		multimesh.set_instance_transform(index, transforms[index])
		# Custom data is consumed as linear light, matching source_color.
		multimesh.set_instance_custom_data(
			index, colors[index].srgb_to_linear()
		)
	var instance := MultiMeshInstance3D.new()
	instance.name = "ShopSigns"
	instance.multimesh = multimesh
	instance.material_override = _sign_batch_material()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


func _create_awnings(specs: Array[Dictionary]) -> void:
	if specs.is_empty():
		return
	for spec in specs:
		var transform: Transform3D = spec["transform"]
		var color: Color = spec["color"]
		_awning_transforms.append(transform)
		_awning_colors.append(color)
		# A hanging valance turns the flat canvas slab into a shop awning.
		# It shares this batch and material, so the extra fabric is free.
		var width := transform.basis.x.length()
		var x_axis := transform.basis.x.normalized()
		var z_axis := x_axis.cross(Vector3.UP).normalized()
		var valance_basis := Basis(
			x_axis * width,
			Vector3.UP * 0.26,
			z_axis * 0.05
		)
		var valance_center := (
			transform.origin
			+ transform.basis.z * 0.50
			+ Vector3.DOWN * 0.16
		)
		_awning_transforms.append(Transform3D(valance_basis, valance_center))
		_awning_colors.append(color.darkened(0.10))
	# Awnings join the cell's welded roof/awning batch at the end of build.
	# They were already a per-cell MultiMesh; folding them into the roof weld
	# saves a draw without changing their colours or shadows.


func _create_facade_service(specs: Array[Dictionary]) -> void:
	# Low-rise masonry buildings carry external downpipes and meter boxes.
	# Two batching draws per cell pay for the whole block's service detail.
	var pipes: Array[Transform3D] = []
	var boxes: Array[Transform3D] = []
	for spec in specs:
		if not bool(spec.get("brick", false)) or bool(spec.get("landmark", false)):
			continue
		var base: Vector3 = spec["center"]
		var size: Vector3 = spec["size"]
		var seed := absi(hash(Vector3i(
			roundi(base.x * 10.0), roundi(base.z * 10.0), 911
		)))
		var corner := seed % 4
		var signs := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
		var picks: Array[int] = [corner, (corner + 2) % 4]
		for pick in picks:
			var sign: Vector2 = signs[pick]
			var pipe_height := maxf(size.y - 0.8, 4.0)
			pipes.append(Transform3D(
				Basis.IDENTITY.scaled(Vector3(1.0, pipe_height, 1.0)),
				Vector3(
					base.x + sign.x * (size.x * 0.5 + 0.07),
					base.y + pipe_height * 0.5,
					base.z + sign.y * (size.z * 0.5 + 0.07)
				)
			))
		if seed % 3 == 0:
			continue
		var face := (seed >> 2) & 3
		var along := lerpf(-size.x * 0.36, size.x * 0.36, float((seed >> 4) % 100) / 99.0)
		var depth := size.z * 0.5 + 0.12
		var center := Vector3(base.x + along, base.y + 1.05, base.z + depth)
		var basis := Basis.IDENTITY
		if face == 1:
			center = Vector3(base.x - depth, base.y + 0.95, base.z + lerpf(
				-size.z * 0.36, size.z * 0.36, float((seed >> 4) % 100) / 99.0
			))
			basis = Basis(Vector3.UP, PI * 0.5)
		elif face == 2:
			center = Vector3(base.x + along, base.y + 1.15, base.z - depth)
			basis = Basis(Vector3.UP, PI)
		elif face == 3:
			center = Vector3(base.x + depth, base.y + 0.90, base.z + lerpf(
				-size.z * 0.36, size.z * 0.36, float((seed >> 4) % 100) / 99.0
			))
			basis = Basis(Vector3.UP, -PI * 0.5)
		boxes.append(Transform3D(
			basis * Basis.IDENTITY.scaled(Vector3(0.62, 0.78, 0.24)),
			center
		))
	if not pipes.is_empty():
		var pipe_mesh := CylinderMesh.new()
		pipe_mesh.height = 1.0
		pipe_mesh.top_radius = 0.055
		pipe_mesh.bottom_radius = 0.055
		pipe_mesh.radial_segments = 6
		pipe_mesh.rings = 1
		_add_multimesh(
			pipes, pipe_mesh, _materials["grate"], "FacadePipes", false
		)
	if not boxes.is_empty():
		_add_multimesh(
			boxes, BoxMesh.new(), _materials["grate"], "FacadeService", false
		)


func _add_building_trim(
	material: Material,
	world_position: Vector3,
	size: Vector3
) -> void:
	_batch_box(_building_boxes, material, world_position, size)


## Queues one unit-cube instance for a batch. The instance colour carries the
## material tint, so every wall/trim colour shares one draw call.
func _batch_box(
	batch: Dictionary,
	material: Material,
	world_position: Vector3,
	size: Vector3
) -> void:
	_batch_box_transform(
		batch,
		material,
		Transform3D(Basis.IDENTITY.scaled(size), world_position)
	)


func _batch_box_transform(
	batch: Dictionary,
	material: Material,
	transform: Transform3D
) -> void:
	if not batch.has("transforms"):
		batch["transforms"] = []
		batch["colors"] = []
	var color := Color.WHITE
	if material is StandardMaterial3D:
		color = (material as StandardMaterial3D).albedo_color
	(batch["transforms"] as Array).append(transform)
	(batch["colors"] as Array).append(color)


func _flush_building_boxes(
	batch: Dictionary,
	node_name: String,
	material: Material
) -> void:
	if batch.is_empty():
		return
	var transforms: Array = batch["transforms"]
	var colors: Array = batch["colors"]
	var group_mesh := MultiMesh.new()
	group_mesh.transform_format = MultiMesh.TRANSFORM_3D
	group_mesh.use_colors = true
	group_mesh.mesh = BoxMesh.new()
	group_mesh.instance_count = transforms.size()
	for index in transforms.size():
		group_mesh.set_instance_transform(index, transforms[index] as Transform3D)
		group_mesh.set_instance_color(index, colors[index] as Color)
	var group_instance := MultiMeshInstance3D.new()
	group_instance.name = node_name
	group_instance.multimesh = group_mesh
	group_instance.material_override = material
	add_child(group_instance)


func _batch_material() -> StandardMaterial3D:
	# One shared concrete surface for every building mass. Instance colours still
	# carry the district palette, but the scan gives walls real relief, grime,
	# and a consistent texel density instead of flat painted boxes.
	var material := StandardMaterial3D.new()
	material.albedo_texture = WorldMaterialsScript.CONCRETE_COLOR
	material.albedo_color = Color.WHITE
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.90
	material.metallic = 0.0
	material.normal_enabled = true
	material.normal_texture = WorldMaterialsScript.CONCRETE_NORMAL
	material.normal_scale = 0.30
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE * 0.34
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return material


func _brick_batch_material() -> StandardMaterial3D:
	# A second cell batch only for low-rise masonry. The scan carries the brick
	# colour and mortar relief; instance colours stay white, so every brick
	# building on the block collapses into one MultiMesh.
	var material := StandardMaterial3D.new()
	material.albedo_texture = WorldMaterialsScript.BRICK_COLOR
	material.albedo_color = Color(0.86, 0.82, 0.78)
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.94
	material.metallic = 0.0
	material.normal_enabled = true
	material.normal_texture = WorldMaterialsScript.BRICK_NORMAL
	material.normal_scale = 0.45
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE * WorldMaterialsScript.BRICK_TILE
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return material


func _roof_batch_material() -> StandardMaterial3D:
	if _building_materials.has("roof_batch"):
		return _building_materials["roof_batch"] as StandardMaterial3D
	var material := WorldMaterialsScript.roof(Color.WHITE)
	material.vertex_color_use_as_albedo = true
	_building_materials["roof_batch"] = material
	return material


## Industrial lots carry their own kit: sawtooth roof teeth, silos, and truck
## doors. They arrive as pure data on the building spec and weld into one
## shadowed mesh, so a working yard costs one draw on top of the shell.
func _create_industrial(buildings: Array, body: StaticBody3D) -> void:
	for raw_building in buildings:
		var spec := raw_building as Dictionary
		var kit: Array = spec.get("industrial", [])
		for raw_prop in kit:
			var prop := raw_prop as Dictionary
			var position: Vector3 = prop["position"]
			var size: Vector3 = prop.get("size", Vector3.ONE)
			var color: Color = prop.get("color", Color(0.5, 0.5, 0.5))
			# The shared vertex-colour shader treats alpha as emissive strength.
			color.a = 0.0
			var yaw := float(prop.get("yaw", 0.0))
			var basis := Basis(Vector3.UP, yaw) * Basis.IDENTITY.scaled(size)
			var transform := Transform3D(
				basis, position + Vector3.UP * size.y * 0.5
			)
			var kind := String(prop.get("kind", "box"))
			_industrial_entries.append({
				"mesh": _industrial_mesh(kind),
				"transform": transform,
				"color": color,
			})
			if kind == "silo":
				var collision := CollisionShape3D.new()
				collision.name = "SiloCollision"
				var shape := CylinderShape3D.new()
				shape.radius = size.x * 0.5
				shape.height = size.y + 0.1
				collision.shape = shape
				collision.position = position + Vector3.UP * size.y * 0.5
				body.add_child(collision)


func _industrial_mesh(kind: String) -> Mesh:
	if _industrial_meshes.has(kind):
		return _industrial_meshes[kind] as Mesh
	var mesh: Mesh
	match kind:
		"sawtooth":
			var prism := PrismMesh.new()
			prism.size = Vector3.ONE
			prism.left_to_right = 1.0
			mesh = prism
		"silo":
			var silo := CylinderMesh.new()
			silo.top_radius = 0.5
			silo.bottom_radius = 0.5
			silo.height = 1.0
			silo.radial_segments = 12
			silo.rings = 1
			mesh = silo
		"silo_band":
			var band := CylinderMesh.new()
			band.top_radius = 0.5
			band.bottom_radius = 0.5
			band.height = 1.0
			band.radial_segments = 12
			band.rings = 1
			mesh = band
		"silo_cap":
			var cap := CylinderMesh.new()
			cap.top_radius = 0.08
			cap.bottom_radius = 0.5
			cap.height = 1.0
			cap.radial_segments = 12
			cap.rings = 1
			mesh = cap
		_:
			var box := BoxMesh.new()
			box.size = Vector3.ONE
			mesh = box
	_industrial_meshes[kind] = mesh
	return mesh


func _flush_industrial_kit() -> void:
	if _industrial_entries.is_empty():
		return
	var mesh := MeshBatchScript.build(_industrial_entries, true)
	_industrial_entries.clear()
	if mesh.get_surface_count() == 0:
		return
	var instance := MeshInstance3D.new()
	instance.name = "IndustrialKit"
	instance.mesh = mesh
	instance.material_override = MeshBatchScript.vertex_color_material()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(instance)


func _create_roof(spec: Dictionary) -> void:
	# Roof plant queues by shape for the whole cell, carrying colour per
	# instance. Every tower on the block then shares one draw per roof kind
	# instead of each building emitting its own batch.
	for prop in spec.get("roof", []):
		var kind: String = prop.get("kind", "box")
		var position: Vector3 = prop["position"]
		var color: Color = prop.get("color", Color(0.42, 0.44, 0.47))
		if not _roof_batches.has(kind):
			_roof_batches[kind] = {"kind": kind, "transforms": [], "colors": []}
		var transform := Transform3D()
		match kind:
			"antenna":
				var height := float(prop.get("height", 8.0))
				transform = Transform3D(
					Basis.IDENTITY.scaled(Vector3(1.0, height, 1.0)),
					position + Vector3(0, height * 0.5, 0)
				)
			"tank":
				var tank_size: Vector3 = prop.get("size", Vector3(2.2, 2.6, 2.2))
				transform = Transform3D(
					Basis.IDENTITY.scaled(tank_size),
					position + Vector3(0, tank_size.y * 0.5, 0)
				)
			"vent":
				transform = Transform3D(
					Basis.IDENTITY.scaled(Vector3(1.0, 1.25, 1.0)),
					position + Vector3(0, 0.625, 0)
				)
			"spire":
				var spire_height := float(prop.get("height", 22.0))
				transform = Transform3D(
					Basis.IDENTITY.scaled(Vector3(1.0, spire_height, 1.0)),
					position + Vector3(0, spire_height * 0.5, 0)
				)
				_roof_spire_tips.append(Transform3D(
					Basis.IDENTITY,
					position + Vector3(0, spire_height + 0.15, 0)
				))
			_:
				var box_size: Vector3 = prop.get("size", Vector3(2.4, 1.2, 2.4))
				transform = Transform3D(
					Basis.IDENTITY.scaled(box_size),
					position + Vector3(0, box_size.y * 0.5, 0)
				)
		(_roof_batches[kind]["transforms"] as Array).append(transform)
		(_roof_batches[kind]["colors"] as Array).append(color)


## Emits roof caps, rooftop plant, and shop awnings as one welded mesh.
##
## All three used plain vertex-coloured geometry, but each shape and each
## building's roof cap paid its own draw. Welding every static top-of-building
## piece into one mesh turns five to seven draws per cell into one lit plus one
## shadow draw. Spire tips stay separate because they use an emissive material.
func _flush_roof_batches() -> void:
	if (
		_roof_batches.is_empty()
		and _roof_spire_tips.is_empty()
		and _building_roofs.is_empty()
		and _awning_transforms.is_empty()
	):
		return
	var box := BoxMesh.new()
	var entries: Array = []
	for raw_key in _roof_batches:
		var group: Dictionary = _roof_batches[raw_key]
		var mesh := _roof_mesh(group["kind"])
		var transforms: Array = group["transforms"]
		var colors: Array = group["colors"]
		for index in transforms.size():
			entries.append({
				"mesh": mesh,
				"transform": transforms[index] as Transform3D,
				"color": colors[index] as Color,
			})
	if _building_roofs.has("transforms"):
		var roof_transforms: Array = _building_roofs["transforms"]
		var roof_colors: Array = _building_roofs["colors"]
		for index in roof_transforms.size():
			entries.append({
				"mesh": box,
				"transform": roof_transforms[index] as Transform3D,
				"color": roof_colors[index] as Color,
			})
	for index in _awning_transforms.size():
		entries.append({
			"mesh": box,
			"transform": _awning_transforms[index],
			"color": _awning_colors[index],
		})
	if not entries.is_empty():
		var instance := MeshInstance3D.new()
		instance.name = "RoofPlant"
		instance.mesh = MeshBatch.build(entries, true)
		instance.material_override = _roof_batch_material()
		add_child(instance)
	if not _roof_spire_tips.is_empty():
		_add_multimesh(
			_roof_spire_tips,
			_roof_mesh("spire_tip"),
			_neon_material(Color("#FF7048"), 1.6),
			"RoofSpireTips",
			false
		)
	_roof_batches.clear()
	_building_roofs.clear()
	_awning_transforms.clear()
	_awning_colors.clear()
	_roof_spire_tips.clear()


func _roof_mesh(kind: String) -> Mesh:
	match kind:
		"antenna":
			var antenna := CylinderMesh.new()
			antenna.top_radius = 0.12
			antenna.bottom_radius = 0.2
			antenna.height = 1.0
			antenna.radial_segments = 6
			return antenna
		"tank":
			var tank := CylinderMesh.new()
			tank.top_radius = 0.5
			tank.bottom_radius = 0.5
			tank.height = 1.0
			tank.radial_segments = 10
			return tank
		"vent":
			var vent := CylinderMesh.new()
			vent.top_radius = 0.42
			vent.bottom_radius = 0.54
			vent.height = 1.0
			vent.radial_segments = 8
			return vent
		"spire":
			var spire := CylinderMesh.new()
			spire.top_radius = 0.08
			spire.bottom_radius = 1.5
			spire.height = 1.0
			spire.radial_segments = 8
			return spire
		"spire_tip":
			var tip := SphereMesh.new()
			tip.radius = 0.34
			tip.height = 0.68
			return tip
		_:
			var box := BoxMesh.new()
			box.size = Vector3.ONE
			return box


## One MultiMesh for all four facade presets: custom data selects
## warm/cool/dark/shopfront in the shader, so a cell spends one window draw.
## Each window is two crossed quads rather than a six-face box, matching both
## facade orientations with the existing box transforms and cutting window
## triangles by roughly two thirds. The procedural frame still supplies the
## recessed pane detail.
func _create_windows_merged(plan: CityCellPlan) -> void:
	var groups := [
		plan.windows_warm_buffer,
		plan.windows_cool_buffer,
		plan.windows_dark_buffer,
		plan.windows_shop_buffer,
	]
	var buffer := PackedFloat32Array()
	for raw in groups:
		buffer.append_array(raw as PackedFloat32Array)
	if buffer.is_empty():
		return
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = _window_quad_mesh()
	multimesh.instance_count = buffer.size() / 16
	multimesh.buffer = buffer

	var instance := MultiMeshInstance3D.new()
	instance.name = "Windows"
	instance.multimesh = multimesh
	instance.material_override = _materials["window_merged"]
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


## One unit quad in local XY with its normal on +Z. Window transforms carry a
## facade yaw and sit a few millimetres proud of the wall, so a single pane
## needs two triangles instead of a box's twelve. The procedural frame still
## supplies the recessed pane detail.
func _window_quad_mesh() -> ArrayMesh:
	var vertices := PackedVector3Array([
		Vector3(-0.5, -0.5, 0.0), Vector3(0.5, -0.5, 0.0),
		Vector3(0.5, 0.5, 0.0), Vector3(-0.5, 0.5, 0.0),
	])
	var normals := PackedVector3Array([
		Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK,
	])
	var uvs := PackedVector2Array([
		Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1),
	])
	var indices := PackedInt32Array([0, 1, 2, 0, 2, 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _create_paint(transforms: Array[Transform3D], _node_name: String, material_key: String) -> void:
	if transforms.is_empty():
		return
	var material := _materials[material_key] as StandardMaterial3D
	var color := material.albedo_color
	for transform in transforms:
		_paint_transforms.append(transform)
		_paint_colors.append(color)


## Emits the cell's road markings as one vertex-coloured batch. Centreline,
## lane paint, and crosswalks use different materials but no texture, so their
## albedo becomes a per-instance colour and the cell spends one paint draw.
func _flush_paint() -> void:
	if _paint_transforms.is_empty():
		return
	_add_colored_multimesh(
		_paint_transforms, _paint_colors, BoxMesh.new(), "Paint"
	)


## One flattened cylinder MultiMesh per wet cell. Clear weather keeps the node
## hidden; the per-frame check only compares a boolean.
func _create_puddles(transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
	var mesh := CylinderMesh.new()
	mesh.top_radius = 1.0
	mesh.bottom_radius = 1.0
	mesh.height = 0.012
	mesh.radial_segments = 16
	mesh.rings = 1
	_puddles = _add_multimesh(
		transforms,
		mesh,
		_materials["puddle"],
		"Puddles",
		false
	)
	if _puddles != null:
		_puddles.add_to_group("city_puddles")
		_puddle_visible = WorldMaterialsScript.current_wetness > PUDDLE_WETNESS
		_puddles.visible = _puddle_visible


func _process(_delta: float) -> void:
	if _puddles == null:
		return
	var wet := WorldMaterialsScript.current_wetness > PUDDLE_WETNESS
	if wet == _puddle_visible:
		return
	_puddle_visible = wet
	_puddles.visible = wet


func _create_curbs(transforms: Array[Transform3D]) -> void:
	_queue_concrete("curb", transforms)


## Poles and arms are identical, so each cell draws them as two MultiMeshes.
## Only the two practical corners per block keep a per-fixture head material and
## an OmniLight; the other two fixtures batch into one coloured MultiMesh and
## glow without adding a light.
func _create_streetlights(specs: Array[Dictionary]) -> void:
	if specs.is_empty():
		return
	var poles: Array[Transform3D] = []
	var arms: Array[Transform3D] = []
	for spec in specs:
		var position: Vector3 = spec["position"]
		poles.append(Transform3D(Basis.IDENTITY, position + Vector3(0, 2.75, 0)))
		arms.append(Transform3D(Basis.IDENTITY, position + Vector3(0.62, 5.38, 0)))
		_add_prop_cylinder(
			Transform3D(Basis.IDENTITY, position + Vector3(0, 2.75, 0)),
			0.13,
			5.5
		)
		if bool(spec.get("practical", true)):
			_create_streetlight_fixture(spec)
			continue
		# Non-practical heads join the same custom-data batch as the practicals;
		# their glow is driven at dusk by the decorative index list on the batch.
		var fixture_position := position + Vector3(1.25, 5.3, 0)
		var broken := String(spec.get("condition", "working")) == "broken"
		var lit := bool(spec.get("lit", false)) and not broken
		_lamp_fixtures.append({
			"position": fixture_position,
			"broken": broken,
			"glow": 0.0,
			"color": (
				Color(0.20, 0.18, 0.15) if broken else Color("#FFB25E")
			),
			"entry": {},
			"decorative": true,
		})

	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.07
	pole_mesh.bottom_radius = 0.11
	pole_mesh.height = 5.5
	pole_mesh.radial_segments = 8
	_batch_prop(poles, pole_mesh, _materials["metal"])
	var arm_mesh := BoxMesh.new()
	arm_mesh.size = Vector3(1.35, 0.09, 0.09)
	_batch_prop(arms, arm_mesh, _materials["metal"])



func _create_streetlight_fixture(spec: Dictionary) -> void:
	var position: Vector3 = spec["position"]
	var condition := String(spec.get("condition", "working"))
	var broken := condition == "broken"
	var flicker := condition == "flicker"
	var base_emission := 1.35
	# Each practical gets its own proxy material so a player-toggled lamp does
	# not switch every practical through the shared emissive cache. The visible
	# head belongs to the cell's emissive batch, so the proxy is only the
	# interaction/test surface.
	var lamp_material := _neon_material(
		Color("#FFB25E"), 0.0 if broken else base_emission
	).duplicate() as StandardMaterial3D
	if broken:
		# A dead sodium head is a dull, slightly sagging box rather than a
		# glowing lamp. The pole and arm stay intact for the maintenance story.
		lamp_material.albedo_color = Color(0.20, 0.18, 0.15)
		lamp_material.emission_energy_multiplier = 0.0

	var lit := bool(spec.get("lit", false)) and not broken
	var light := OmniLight3D.new()
	light.position = position + Vector3(1.25, 5.15, 0)
	light.light_color = Color("#FFB25E")
	light.light_energy = 4.8 if lit else 0.0
	light.omni_range = 29.0
	light.omni_attenuation = 1.15
	light.shadow_enabled = false
	# Trees live on visual layer 2. Keeping streetlights off that layer stops
	# a pole inside a park canopy from turning the whole crown into a glowing
	# green blob; the moon, sky, and fill still model the silhouette.
	light.light_cull_mask = 0xFFFFFFFF & ~(1 << 1)
	light.add_to_group("city_lights")
	light.set_meta("base_energy", 4.8)
	light.set_meta("broken", broken)
	light.set_meta("flicker", flicker)
	light.set_meta("flicker_seed", float(spec.get("flicker_seed", 0.0)))
	light.set_meta("fixture_material", lamp_material)
	light.set_meta("fixture_emission", base_emission)
	# A dark fixture stays dark until the player switches it on. The world
	# clock respects this flag instead of relighting every lamp at dusk.
	light.set_meta("user_disabled", not lit)
	light.visible = lit
	add_child(light)

	var entry := {
		"position": light.global_position if is_inside_tree() else light.position,
		"base": position,
		"lamp": null,
		"material": lamp_material,
		"light": light,
		"base_emission": base_emission,
		"base_energy": 3.8,
		"naturally_lit": lit,
		"broken": broken,
		"flicker": flicker,
	}
	interactable_lamps.append(entry)
	_lamp_fixtures.append({
		"position": position + Vector3(1.25, 5.3, 0),
		"broken": broken,
		"glow": 0.0 if broken or not lit else base_emission,
		"color": (
			Color(0.20, 0.18, 0.15) if broken else Color("#FFB25E")
		),
		"entry": entry,
	})


## One MultiMesh for every practical head in the cell. Per-instance custom
## data carries the current glow so a switch or a flicker dropout touches one
## instance instead of a whole material.
func _flush_lamp_fixtures() -> void:
	if _lamp_fixtures.is_empty():
		return
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.46, 0.14, 0.3)
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = mesh
	multimesh.instance_count = _lamp_fixtures.size()
	var decorative_indices: Array[int] = []
	for index in _lamp_fixtures.size():
		var fixture: Dictionary = _lamp_fixtures[index]
		var broken := bool(fixture["broken"])
		multimesh.set_instance_transform(index, Transform3D(
			Basis(Vector3.BACK, 0.16 if broken else 0.0),
			fixture["position"] as Vector3
		))
		multimesh.set_instance_color(index, fixture["color"] as Color)
		multimesh.set_instance_custom_data(
			index, Color(float(fixture["glow"]), 0.0, 0.0, 0.0)
		)
		if bool(fixture.get("decorative", false)):
			decorative_indices.append(index)
			continue
		var entry: Dictionary = fixture["entry"]
		entry["fixture_batch"] = multimesh
		entry["fixture_index"] = index
		var light := entry["light"] as OmniLight3D
		light.set_meta("fixture_batch", multimesh)
		light.set_meta("fixture_instance", index)
	var instance := MultiMeshInstance3D.new()
	instance.name = "PracticalFixtures"
	instance.multimesh = multimesh
	instance.material_override = _lamp_batch_material()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not decorative_indices.is_empty():
		instance.add_to_group("city_fixture_batches")
		instance.set_meta("decorative_indices", decorative_indices)
		instance.set_meta("decorative_emission", 1.35)
	add_child(instance)
	for fixture in _lamp_fixtures:
		var entry := fixture["entry"] as Dictionary
		if not entry.is_empty():
			entry["lamp"] = instance
	_lamp_fixtures.clear()


func _lamp_batch_material() -> ShaderMaterial:
	if _lamp_batch_shader_material != null:
		return _lamp_batch_shader_material
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
varying vec4 fixture_state;
void vertex() {
	fixture_state = INSTANCE_CUSTOM;
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.42;
	EMISSION = COLOR.rgb * fixture_state.x;
}
"""
	_lamp_batch_shader_material = ShaderMaterial.new()
	_lamp_batch_shader_material.shader = shader
	return _lamp_batch_shader_material


func _create_neon(band: Dictionary) -> void:
	var size: Vector3 = band["size"]
	var center: Vector3 = band["center"]
	var color: Color = band["color"]
	# Signs and light bands are static emissive boxes. They join the cell's
	# welded batch with emissive alpha, so seven bands cost no extra draws.
	_batch_prop(
		[Transform3D(Basis.IDENTITY.scaled(size), center)],
		BoxMesh.new(),
		_neon_material(color, 1.0),
		[],
		3.5
	)


func _create_trees(transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
	var trunks: Array[Transform3D] = []
	var canopies: Array[Transform3D] = []
	var shrubs: Array[Transform3D] = []
	for transform in transforms:
		var scale := transform.basis.get_scale().x
		var origin := transform.origin
		trunks.append(Transform3D(
			Basis.IDENTITY.scaled(Vector3(scale, scale, scale)),
			origin + Vector3(0, 1.2 * scale, 0)
		))
		canopies.append(Transform3D(
			Basis.IDENTITY.scaled(Vector3(scale, scale * 0.9, scale)),
			origin + Vector3(0, 3.5 * scale, 0)
		))
		for shrub_index in 3:
			var angle := TAU * (float(shrub_index) / 3.0) + scale
			shrubs.append(Transform3D(
				Basis.IDENTITY.scaled(Vector3(
					0.48 * scale, 0.36 * scale, 0.48 * scale
				)),
				origin + Vector3(
					cos(angle) * 1.15 * scale,
					0.36 * scale,
					sin(angle) * 1.15 * scale
				)
			))

	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.18
	trunk_mesh.bottom_radius = 0.28
	trunk_mesh.height = 2.6
	trunk_mesh.radial_segments = 6
	_batch_prop(trunks, trunk_mesh, _materials["trunk"])
	for transform in transforms:
		var scale := transform.basis.get_scale().x
		_add_prop_cylinder(
			Transform3D(Basis.IDENTITY, transform.origin + Vector3(0, 1.3 * scale, 0)),
			0.34 * scale,
			2.6 * scale
		)

	# Broadleaf canopies are a cluster of overlapping lobes rather than one
	# perfect sphere. Nine uneven clumps keep the silhouette from reading as a
	# mushroom while the whole cluster still batches into a single multimesh.
	var canopy_lobes: Array[Transform3D] = []
	var lobe_offsets := [
		[Vector3(0.0, 0.0, 0.0), 1.0],
		[Vector3(0.78, -0.16, 0.30), 0.80],
		[Vector3(-0.70, 0.04, -0.38), 0.78],
		[Vector3(0.16, 0.48, -0.32), 0.70],
		[Vector3(-0.26, 0.34, 0.55), 0.72],
		[Vector3(0.56, 0.54, 0.38), 0.56],
		[Vector3(-0.55, 0.50, 0.12), 0.58],
		[Vector3(0.02, 0.70, 0.04), 0.62],
		[Vector3(0.96, 0.02, -0.54), 0.52],
	]
	for transform in transforms:
		var scale := transform.basis.get_scale().x
		var origin := transform.origin
		for lobe in lobe_offsets:
			var offset: Vector3 = lobe[0]
			var lobe_scale: float = float(lobe[1]) * scale
			canopy_lobes.append(Transform3D(
				Basis.IDENTITY.scaled(Vector3(
					lobe_scale * 1.08,
					lobe_scale * 0.78,
					lobe_scale
				)),
				origin + Vector3(0, 3.55 * scale, 0) + offset * scale
			))

	var canopy_mesh := SphereMesh.new()
	canopy_mesh.radius = 1.0
	canopy_mesh.height = 2.0
	canopy_mesh.radial_segments = 8
	canopy_mesh.rings = 5
	# Crown and understory share the canopy mesh and one vertex-coloured
	# MultiMesh. The understory colour rides per instance instead of costing a
	# second draw; its old sphere was the same shape at 40% height.
	var canopy_material := (
		(_materials["canopy"] as StandardMaterial3D).duplicate()
		as StandardMaterial3D
	)
	canopy_material.vertex_color_use_as_albedo = true
	var canopy_color: Color = canopy_material.albedo_color
	var understory_color: Color = (
		_materials["foliage"] as StandardMaterial3D
	).albedo_color
	var foliage: Array[Transform3D] = []
	var foliage_colors: Array[Color] = []
	for transform in canopy_lobes:
		foliage.append(transform)
		foliage_colors.append(canopy_color)
	for shrub in shrubs:
		var scaled := shrub
		var basis := shrub.basis
		basis.y = basis.y * 0.4
		scaled.basis = basis
		foliage.append(scaled)
		foliage_colors.append(understory_color)
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = canopy_mesh
	multimesh.instance_count = foliage.size()
	for index in foliage.size():
		multimesh.set_instance_transform(index, foliage[index])
		multimesh.set_instance_color(index, foliage_colors[index])
	var canopy := MultiMeshInstance3D.new()
	canopy.name = "TreeCanopies"
	canopy.multimesh = multimesh
	canopy.material_override = canopy_material
	canopy.layers = 1 << 1
	add_child(canopy)


func _create_benches(transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
	interactable_benches.append_array(transforms)
	var seats: Array[Transform3D] = []
	var backs: Array[Transform3D] = []
	var legs: Array[Transform3D] = []
	for transform in transforms:
		# 0.48 m seat height and 0.45 m depth match a real street bench; the
		# earlier 0.65 m seat read as bar-stool height at third-person scale.
		seats.append(transform * _scaled_offset(Vector3(1.8, 0.12, 0.5), Vector3(0, 0.28, 0)))
		backs.append(transform * _scaled_offset(Vector3(1.8, 0.5, 0.1), Vector3(0, 0.58, -0.2)))
		legs.append(transform * _scaled_offset(Vector3(0.1, 0.28, 0.45), Vector3(-0.7, 0.14, 0)))
		legs.append(transform * _scaled_offset(Vector3(0.1, 0.28, 0.45), Vector3(0.7, 0.14, 0)))
		_add_prop_box(
			transform * Transform3D(Basis.IDENTITY, Vector3(0, 0.36, -0.06)),
			Vector3(1.9, 0.72, 0.66)
		)
	_batch_prop(seats, BoxMesh.new(), _materials["bench_wood"])
	_batch_prop(backs, BoxMesh.new(), _materials["bench_wood"])
	_batch_prop(legs, BoxMesh.new(), _materials["metal"])


## Slim park lamps beside every other bench. They give the park and plaza a
## lived-in path rhythm and light the tree crowns softly, while the bright
## streetlight layer deliberately skips foliage so crowns stay dark masses.
func _create_path_lights(benches: Array[Transform3D]) -> void:
	# One lamp serves two benches; placing one at every bench doubled the
	# light and node cost for no visible gain in the park ring. The poles batch
	# into one MultiMesh; only the head, its toggleable material, and the
	# OmniLight stay per lamp.
	var poles: Array[Transform3D] = []
	for index in range(0, benches.size(), 2):
		var bench := benches[index]
		var position := bench.origin + bench.basis.z * 1.35 + Vector3(0, 0.14, 0)
		poles.append(Transform3D(Basis.IDENTITY, position + Vector3(0, 1.5, 0)))
		_add_prop_cylinder(
			Transform3D(Basis.IDENTITY, position + Vector3(0, 1.5, 0)),
			0.09,
			3.0
		)

		var head := MeshInstance3D.new()
		var head_mesh := SphereMesh.new()
		head_mesh.radius = 0.16
		head_mesh.height = 0.28
		head_mesh.radial_segments = 10
		head_mesh.rings = 5
		head.mesh = head_mesh
		var head_material := _neon_material(Color("#FFD2A0"), 1.1).duplicate() as StandardMaterial3D
		head.material_override = head_material
		head.position = position + Vector3(0, 3.05, 0)
		head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(head)

		var light := OmniLight3D.new()
		light.position = position + Vector3(0, 3.0, 0)
		light.light_color = Color("#FFC58C")
		light.light_energy = 1.8
		light.omni_range = 10.0
		light.omni_attenuation = 1.1
		light.shadow_enabled = false
		# Foliage is on visual layer 2. Excluding it keeps a park lamp under a
		# canopy from turning the whole crown into a neon-green bulb.
		light.light_cull_mask = 0xFFFFFFFF & ~(1 << 1)
		light.add_to_group("city_lights")
		light.set_meta("base_energy", light.light_energy)
		light.set_meta("user_disabled", false)
		light.set_meta("broken", false)
		light.set_meta("flicker", false)
		light.set_meta("fixture_material", head_material)
		light.set_meta("fixture_emission", 1.1)
		add_child(light)
		interactable_lamps.append({
			"position": light.position,
			"base": position,
			"lamp": head,
			"material": head_material,
			"light": light,
			"base_emission": 1.1,
			"base_energy": 1.8,
			"naturally_lit": true,
			"broken": false,
			"flicker": false,
		})
	if not poles.is_empty():
		var pole_mesh := CylinderMesh.new()
		pole_mesh.top_radius = 0.045
		pole_mesh.bottom_radius = 0.075
		pole_mesh.height = 3.0
		pole_mesh.radial_segments = 8
		_batch_prop(poles, pole_mesh, _materials["metal"])


## Street hardware is batched per part so each 128 m cell pays a handful of
## draw calls instead of one node per hydrant, bin, or drain.
func _create_street_furniture(plan: CityCellPlan) -> void:
	_create_hydrants(plan.hydrants)
	_create_bins(plan.bins)
	_create_bollards(plan.bollards)
	_create_manholes(plan.manholes)
	_create_drains(plan.drains)
	_create_street_props(plan.street_props)


## District street prop kit. Poster columns and bike hoops need non-box
## primitives, so their bodies weld into the shared street-furniture batch;
## coloured boxes (news boxes, cabinets, boards, bins, frame posts) ride the
## existing per-instance colour MultiMesh. Every family contributes one coarse
## collision box to the cell's shared prop body.
func _create_street_props(props: Array[Dictionary]) -> void:
	if props.is_empty():
		return
	var metal: Array[Transform3D] = []
	var dark: Array[Transform3D] = []
	var concrete: Array[Transform3D] = []
	var kiosk_bases: Array[Transform3D] = []
	var kiosk_bodies: Array[Transform3D] = []
	var kiosk_bands: Array[Transform3D] = []
	var kiosk_band_colors: Array[Color] = []
	var box_props: Array[Transform3D] = []
	var box_colors: Array[Color] = []
	var wheels: Array[Transform3D] = []
	var bin_bodies: Array[Transform3D] = []
	var bin_colors: Array[Color] = []
	var bin_lids: Array[Transform3D] = []
	var bin_lid_colors: Array[Color] = []
	var bin_wheels: Array[Transform3D] = []
	var notice_posts: Array[Transform3D] = []
	var notice_boards: Array[Transform3D] = []
	var notice_board_colors: Array[Color] = []
	var notice_papers: Array[Transform3D] = []
	var notice_paper_colors: Array[Color] = []
	var post_bodies: Array[Transform3D] = []
	var post_body_colors: Array[Color] = []
	var post_legs: Array[Transform3D] = []
	var post_slots: Array[Transform3D] = []
	var drum_bodies: Array[Transform3D] = []
	var drum_body_colors: Array[Color] = []
	var drum_bands: Array[Transform3D] = []
	var pallet_boards: Array[Transform3D] = []
	var pallet_board_colors: Array[Color] = []
	var tyre_stacks: Array[Transform3D] = []
	var planter_boxes: Array[Transform3D] = []
	var planter_box_colors: Array[Color] = []
	var planter_hedges: Array[Transform3D] = []
	var totem_bases: Array[Transform3D] = []
	var totem_bodies: Array[Transform3D] = []
	var totem_body_colors: Array[Color] = []
	var totem_screens: Array[Transform3D] = []
	var bollard_posts: Array[Transform3D] = []
	var bollard_post_colors: Array[Color] = []
	var bollard_caps: Array[Transform3D] = []

	for raw in props:
		var prop := raw as Dictionary
		var transform := prop["transform"] as Transform3D
		var kind := String(prop.get("kind", ""))
		var color: Color = prop.get("color", Color("#586863"))
		var accent: Color = prop.get("accent", color)
		match kind:
			"poster_kiosk":
				kiosk_bases.append(transform * Transform3D(
					Basis.IDENTITY, Vector3(0, 0.09, 0)
				))
				kiosk_bodies.append(transform * Transform3D(
					Basis.IDENTITY, Vector3(0, 1.23, 0)
				))
				kiosk_bands.append(transform * Transform3D(
					Basis.IDENTITY, Vector3(0, 1.45, 0)
				))
				kiosk_band_colors.append(color)
				metal.append(transform * _scaled_offset(
					Vector3(0.98, 0.12, 0.98), Vector3(0, 2.34, 0)
				))
				_add_prop_cylinder(
					Transform3D(
						Basis.IDENTITY,
						transform.origin + Vector3(0, 1.23, 0)
					),
					0.48,
					2.30
				)
			"news_box":
				metal.append(transform * _scaled_offset(
					Vector3(0.30, 0.28, 0.30), Vector3(0, 0.14, 0)
				))
				box_props.append(transform * _scaled_offset(
					Vector3(0.44, 0.86, 0.40), Vector3(0, 0.71, 0)
				))
				box_colors.append(color)
				metal.append(transform * _scaled_offset(
					Vector3(0.48, 0.06, 0.44), Vector3(0, 1.17, 0)
				))
				dark.append(transform * _scaled_offset(
					Vector3(0.33, 0.42, 0.02), Vector3(0, 0.82, 0.21)
				))
				box_props.append(transform * _scaled_offset(
					Vector3(0.12, 0.045, 0.02), Vector3(0.10, 0.47, 0.21)
				))
				box_colors.append(accent)
				_add_prop_box(
					transform * Transform3D(
						Basis.IDENTITY, Vector3(0, 0.61, 0)
					),
					Vector3(0.46, 1.22, 0.42)
				)
			"bike_rack":
				for hoop_x in [-0.6, 0.0, 0.6]:
					for hoop_z in [-0.32, 0.32]:
						metal.append(transform * _scaled_offset(
							Vector3(0.055, 0.86, 0.055),
							Vector3(hoop_x, 0.43, hoop_z)
						))
					metal.append(transform * _scaled_offset(
						Vector3(0.055, 0.055, 0.70),
						Vector3(hoop_x, 0.86, 0)
					))
				var bikes := [
					{"x": -0.30, "tint": color},
					{"x": 0.30, "tint": accent},
				]
				for bike in bikes:
					var bx: float = bike["x"]
					var tint: Color = bike["tint"]
					for wheel_z in [-0.35, 0.35]:
						wheels.append(transform * Transform3D(
							Basis(Vector3.BACK, PI * 0.5),
							Vector3(bx, 0.29, wheel_z)
						))
					# Top tube, down tube, seat post, saddle, head post, bars.
					box_props.append(transform * _scaled_offset(
						Vector3(0.045, 0.045, 0.58),
						Vector3(bx, 0.60, 0.02)
					))
					box_colors.append(tint)
					box_props.append(transform * Transform3D(
						Basis(Vector3.RIGHT, -0.48).scaled(
							Vector3(0.045, 0.045, 0.68)
						),
						Vector3(bx, 0.445, -0.05)
					))
					box_colors.append(tint)
					box_props.append(transform * _scaled_offset(
						Vector3(0.045, 0.28, 0.045),
						Vector3(bx, 0.74, -0.20)
					))
					box_colors.append(tint)
					box_props.append(transform * _scaled_offset(
						Vector3(0.12, 0.05, 0.22),
						Vector3(bx, 0.88, -0.22)
					))
					box_colors.append(tint)
					box_props.append(transform * _scaled_offset(
						Vector3(0.045, 0.34, 0.045),
						Vector3(bx, 0.79, 0.32)
					))
					box_colors.append(tint)
					box_props.append(transform * _scaled_offset(
						Vector3(0.40, 0.045, 0.045),
						Vector3(bx, 0.96, 0.32)
					))
					box_colors.append(tint)
				_add_prop_box(
					transform * Transform3D(
						Basis.IDENTITY, Vector3(0, 0.55, 0)
					),
					Vector3(1.55, 1.05, 1.30)
				)
			"utility_cabinet":
				concrete.append(transform * _scaled_offset(
					Vector3(1.06, 0.10, 0.68), Vector3(0, 0.05, 0)
				))
				box_props.append(transform * _scaled_offset(
					Vector3(0.92, 1.15, 0.52), Vector3(0, 0.68, 0)
				))
				box_colors.append(color)
				metal.append(transform * _scaled_offset(
					Vector3(0.98, 0.05, 0.58), Vector3(0, 1.28, 0)
				))
				for vent in 3:
					dark.append(transform * _scaled_offset(
						Vector3(0.52, 0.035, 0.02),
						Vector3(0, 1.08 - vent * 0.08, 0.265)
					))
				dark.append(transform * _scaled_offset(
					Vector3(0.02, 0.46, 0.02),
					Vector3(0.22, 0.68, 0.265)
				))
				_add_prop_box(
					transform * Transform3D(
						Basis.IDENTITY, Vector3(0, 0.66, 0)
					),
					Vector3(0.96, 1.32, 0.58)
				)
			"sandwich_board":
				var tilt := 0.30
				var front := Basis(Vector3.RIGHT, -tilt)
				var back := Basis(Vector3.RIGHT, tilt)
				box_props.append(transform * Transform3D(
					front.scaled(Vector3(0.64, 0.84, 0.035)),
					Vector3(0, 0.42, 0.115)
				))
				box_colors.append(color)
				box_props.append(transform * Transform3D(
					back.scaled(Vector3(0.64, 0.84, 0.035)),
					Vector3(0, 0.42, -0.115)
				))
				box_colors.append(color.darkened(0.12))
				var panel_up := front * Vector3.UP
				var panel_out := front * Vector3.BACK
				for line_index in 3:
					var line_y := -0.20 + line_index * 0.20
					var line_width: float = [0.42, 0.32, 0.38][line_index]
					box_props.append(transform * Transform3D(
						front.scaled(Vector3(line_width, 0.045, 0.012)),
						Vector3(0, 0.42, 0.115)
						+ panel_up * line_y
						+ panel_out * 0.024
					))
					box_colors.append(accent)
				metal.append(transform * _scaled_offset(
					Vector3(0.68, 0.045, 0.045), Vector3(0, 0.85, 0)
				))
				_add_prop_box(
					transform * Transform3D(
						Basis.IDENTITY, Vector3(0, 0.42, 0)
					),
					Vector3(0.68, 0.88, 0.44)
				)
			"wheelie_bin":
				bin_bodies.append(transform * _scaled_offset(
					Vector3(0.58, 0.92, 0.62), Vector3(0, 0.50, 0)
				))
				bin_colors.append(color)
				bin_lids.append(transform * _scaled_offset(
					Vector3(0.65, 0.08, 0.69), Vector3(0, 0.99, 0)
				))
				bin_lid_colors.append(color.darkened(0.18))
				metal.append(transform * _scaled_offset(
					Vector3(0.50, 0.05, 0.05), Vector3(0, 0.91, -0.35)
				))
				for wheel_x in [-0.29, 0.29]:
					bin_wheels.append(transform * Transform3D(
						Basis(Vector3.BACK, PI * 0.5),
						Vector3(wheel_x, 0.16, -0.22)
					))
				_add_prop_box(
					transform * Transform3D(
						Basis.IDENTITY, Vector3(0, 0.52, 0)
					),
					Vector3(0.64, 1.04, 0.68)
				)
			"notice_board":
				for post_x in [-0.58, 0.58]:
					notice_posts.append(transform * _scaled_offset(
						Vector3(0.09, 1.76, 0.09), Vector3(post_x, 0.88, 0)
					))
				notice_boards.append(transform * _scaled_offset(
					Vector3(1.38, 0.98, 0.08), Vector3(0, 1.38, 0)
				))
				notice_board_colors.append(color)
				box_props.append(transform * _scaled_offset(
					Vector3(1.64, 0.08, 0.48), Vector3(0, 1.94, 0)
				))
				box_colors.append(color.darkened(0.28))
				var papers := [
					Vector3(-0.42, 1.46, 0.055),
					Vector3(0.02, 1.34, 0.055),
					Vector3(0.43, 1.47, 0.055),
				]
				for paper_index in papers.size():
					notice_papers.append(transform * _scaled_offset(
						Vector3(0.30, 0.36, 0.02), papers[paper_index]
					))
					notice_paper_colors.append(
						accent.lightened(0.22 * float(paper_index))
					)
				_add_prop_box(
					transform * Transform3D(
						Basis.IDENTITY, Vector3(0, 0.97, 0)
					),
					Vector3(1.50, 1.95, 0.38)
				)
			"post_box":
				post_bodies.append(transform * _scaled_offset(
					Vector3(0.55, 1.05, 0.48), Vector3(0, 0.82, 0)
				))
				post_body_colors.append(color)
				box_props.append(transform * _scaled_offset(
					Vector3(0.60, 0.08, 0.54), Vector3(0, 1.39, 0)
				))
				box_colors.append(color.darkened(0.14))
				for leg_x in [-0.20, 0.20]:
					for leg_z in [-0.16, 0.16]:
						post_legs.append(transform * _scaled_offset(
							Vector3(0.06, 0.30, 0.06),
							Vector3(leg_x, 0.15, leg_z)
						))
				post_slots.append(transform * _scaled_offset(
					Vector3(0.36, 0.045, 0.02), Vector3(0, 1.22, 0.25)
				))
				box_props.append(transform * _scaled_offset(
					Vector3(0.28, 0.16, 0.02), Vector3(0, 1.04, 0.25)
				))
				box_colors.append(accent)
				_add_prop_box(
					transform * Transform3D(
						Basis.IDENTITY, Vector3(0, 0.71, 0)
					),
					Vector3(0.60, 1.42, 0.54)
				)
			"oil_drum":
				drum_bodies.append(transform * Transform3D(
					Basis.IDENTITY, Vector3(0, 0.44, 0)
				))
				drum_body_colors.append(color)
				for band_y in [0.20, 0.66]:
					drum_bands.append(transform * Transform3D(
						Basis.IDENTITY, Vector3(0, band_y, 0)
					))
				drum_bands.append(transform * Transform3D(
					Basis.IDENTITY, Vector3(0, 0.90, 0)
				))
				_add_prop_cylinder(
					transform * Transform3D(
						Basis.IDENTITY, Vector3(0, 0.44, 0)
					),
					0.30,
					0.90
				)
			"pallet_stack":
				for layer in 3:
					var layer_y := 0.09 + layer * 0.16
					pallet_boards.append(transform * Transform3D(
						Basis(Vector3.UP, 0.04 * layer).scaled(
							Vector3(1.0, 0.07, 0.80)
						),
						Vector3(0, layer_y, 0)
					))
					pallet_board_colors.append(
						color.lightened(0.05 * layer)
					)
					for slat_x in [-0.34, 0.0, 0.34]:
						pallet_boards.append(transform * _scaled_offset(
							Vector3(0.12, 0.05, 0.80),
							Vector3(slat_x, layer_y - 0.06, 0)
						))
						pallet_board_colors.append(color.darkened(0.18))
				pallet_boards.append(transform * _scaled_offset(
					Vector3(0.62, 0.46, 0.52), Vector3(0.02, 0.78, 0.0)
				))
				pallet_board_colors.append(accent)
				_add_prop_box(
					transform * Transform3D(
						Basis.IDENTITY, Vector3(0, 0.40, 0)
					),
					Vector3(1.04, 0.80, 0.84)
				)
			"tyre_stack":
				for tyre in 4:
					tyre_stacks.append(transform * Transform3D(
						Basis(Vector3.UP, 0.18 * tyre),
						Vector3(0.0, 0.09 + tyre * 0.17, 0.0)
					))
				_add_prop_cylinder(
					transform * Transform3D(
						Basis.IDENTITY, Vector3(0, 0.35, 0)
					),
					0.46,
					0.70
				)
			"planter_box":
				planter_boxes.append(transform * _scaled_offset(
					Vector3(1.30, 0.52, 0.72), Vector3(0, 0.26, 0)
				))
				planter_box_colors.append(color)
				# A clipped hedge rather than a tree: Meridian's planters sit
				# under the tower line and should not read as park planting.
				planter_hedges.append(transform * _scaled_offset(
					Vector3(1.14, 0.46, 0.58), Vector3(0, 0.75, 0)
				))
				planter_hedges.append(transform * _scaled_offset(
					Vector3(0.86, 0.24, 0.44), Vector3(0.10, 1.10, 0)
				))
				_add_prop_box(
					transform * Transform3D(
						Basis.IDENTITY, Vector3(0, 0.52, 0)
					),
					Vector3(1.34, 1.04, 0.76)
				)
			"directory_totem":
				totem_bases.append(transform * _scaled_offset(
					Vector3(0.88, 0.12, 0.54), Vector3(0, 0.06, 0)
				))
				totem_bodies.append(transform * _scaled_offset(
					Vector3(0.62, 2.18, 0.34), Vector3(0, 1.21, 0)
				))
				totem_body_colors.append(color)
				metal.append(transform * _scaled_offset(
					Vector3(0.70, 0.10, 0.42), Vector3(0, 2.35, 0)
				))
				totem_screens.append(transform * _scaled_offset(
					Vector3(0.48, 1.46, 0.035), Vector3(0, 1.44, 0.18)
				))
				_add_prop_box(
					transform * Transform3D(
						Basis.IDENTITY, Vector3(0, 1.20, 0)
					),
					Vector3(0.72, 2.40, 0.44)
				)
			"bollard_cluster":
				bollard_posts.append(transform * _scaled_offset(
					Vector3(0.16, 0.90, 0.16), Vector3(0, 0.45, 0)
				))
				bollard_post_colors.append(color)
				bollard_caps.append(transform * _scaled_offset(
					Vector3(0.20, 0.06, 0.20), Vector3(0, 0.92, 0)
				))
				_add_prop_cylinder(
					transform * Transform3D(
						Basis.IDENTITY, Vector3(0, 0.47, 0)
					),
					0.11,
					0.94
				)

	if not drum_bodies.is_empty():
		var drum_mesh := CylinderMesh.new()
		drum_mesh.top_radius = 0.29
		drum_mesh.bottom_radius = 0.29
		drum_mesh.height = 0.88
		drum_mesh.radial_segments = 12
		_batch_prop(
			drum_bodies, drum_mesh, _materials["metal"], drum_body_colors
		)
	if not drum_bands.is_empty():
		var drum_band_mesh := CylinderMesh.new()
		drum_band_mesh.top_radius = 0.305
		drum_band_mesh.bottom_radius = 0.305
		drum_band_mesh.height = 0.06
		drum_band_mesh.radial_segments = 12
		_batch_prop(drum_bands, drum_band_mesh, _materials["grate"])
	if not pallet_boards.is_empty():
		_batch_prop(
			pallet_boards, BoxMesh.new(), _materials["metal"], pallet_board_colors
		)
	if not tyre_stacks.is_empty():
		var tyre_mesh := CylinderMesh.new()
		tyre_mesh.top_radius = 0.45
		tyre_mesh.bottom_radius = 0.45
		tyre_mesh.height = 0.17
		tyre_mesh.radial_segments = 14
		_batch_prop(tyre_stacks, tyre_mesh, _materials["grate"])
	if not planter_boxes.is_empty():
		_batch_prop(
			planter_boxes, BoxMesh.new(), _materials["planter"],
			planter_box_colors
		)
	if not planter_hedges.is_empty():
		_batch_prop(planter_hedges, BoxMesh.new(), _materials["foliage"])
	if not totem_bases.is_empty():
		_batch_prop(totem_bases, BoxMesh.new(), _materials["metal"])
	if not totem_bodies.is_empty():
		_batch_prop(
			totem_bodies, BoxMesh.new(), _materials["metal"], totem_body_colors
		)
	if not totem_screens.is_empty():
		_batch_prop(
			totem_screens, BoxMesh.new(),
			_neon_material(Color("#8FD3FF"), 0.85)
		)
	if not bollard_posts.is_empty():
		_batch_prop(
			bollard_posts, BoxMesh.new(), _materials["metal"],
			bollard_post_colors
		)
	if not bollard_caps.is_empty():
		_batch_prop(
			bollard_caps, BoxMesh.new(),
			_neon_material(Color("#8FD3FF"), 0.55)
		)

	if not kiosk_bases.is_empty():
		var base_mesh := CylinderMesh.new()
		base_mesh.top_radius = 0.50
		base_mesh.bottom_radius = 0.50
		base_mesh.height = 0.18
		base_mesh.radial_segments = 12
		_batch_prop(kiosk_bases, base_mesh, _materials["metal"])

		var body_mesh := CylinderMesh.new()
		body_mesh.top_radius = 0.42
		body_mesh.bottom_radius = 0.42
		body_mesh.height = 2.10
		body_mesh.radial_segments = 12
		_batch_prop(kiosk_bodies, body_mesh, _materials["bin"])

		var band_mesh := CylinderMesh.new()
		band_mesh.top_radius = 0.435
		band_mesh.bottom_radius = 0.435
		band_mesh.height = 1.15
		band_mesh.radial_segments = 12
		_batch_prop(
			kiosk_bands, band_mesh, _materials["metal"], kiosk_band_colors, 0.28
		)

	_batch_prop(metal, BoxMesh.new(), _materials["metal"])
	_batch_prop(dark, BoxMesh.new(), _materials["grate"])
	_batch_prop(concrete, BoxMesh.new(), _materials["planter"])
	_batch_prop(notice_posts, BoxMesh.new(), _materials["metal"])
	_batch_prop(post_legs, BoxMesh.new(), _materials["metal"])
	_batch_prop(post_slots, BoxMesh.new(), _materials["grate"])
	if not bin_bodies.is_empty():
		_batch_prop(bin_bodies, BoxMesh.new(), _materials["metal"], bin_colors)
	if not bin_lids.is_empty():
		_batch_prop(bin_lids, BoxMesh.new(), _materials["metal"], bin_lid_colors)
	if not bin_wheels.is_empty():
		var bin_wheel_mesh := CylinderMesh.new()
		bin_wheel_mesh.height = 0.06
		bin_wheel_mesh.top_radius = 0.15
		bin_wheel_mesh.bottom_radius = 0.15
		bin_wheel_mesh.radial_segments = 10
		_batch_prop(bin_wheels, bin_wheel_mesh, _materials["grate"])
	if not notice_boards.is_empty():
		_batch_prop(
			notice_boards, BoxMesh.new(), _materials["metal"], notice_board_colors
		)
	if not notice_papers.is_empty():
		_batch_prop(
			notice_papers, BoxMesh.new(), _materials["metal"], notice_paper_colors
		)
	if not post_bodies.is_empty():
		_batch_prop(
			post_bodies, BoxMesh.new(), _materials["metal"], post_body_colors
		)
	if not box_props.is_empty():
		_batch_prop(box_props, BoxMesh.new(), _materials["metal"], box_colors)
	if not wheels.is_empty():
		var wheel_mesh := CylinderMesh.new()
		wheel_mesh.height = 0.05
		wheel_mesh.top_radius = 0.28
		wheel_mesh.bottom_radius = 0.28
		wheel_mesh.radial_segments = 10
		_batch_prop(wheels, wheel_mesh, _materials["grate"])


## Sidewalk commerce is batched into a handful of meshes per cell. Café
## furniture shares the interior wood/metal palette, while awnings, umbrellas,
## and produce use one vertex-coloured batch so their tints cost no extra draw.
func _create_street_commerce(plan: CityCellPlan) -> void:
	if (
		plan.cafe_tables.is_empty()
		and plan.cafe_chairs.is_empty()
		and plan.vendor_carts.is_empty()
	):
		return
	for service in plan.vendor_services:
		interactable_services.append(service)

	var wood: Array[Transform3D] = []
	var metal: Array[Transform3D] = []
	var wheels: Array[Transform3D] = []
	for table in plan.cafe_tables:
		wood.append(table * _scaled_offset(
			Vector3(0.74, 0.06, 0.74), Vector3(0.0, 0.74, 0.0)
		))
		metal.append(table * _scaled_offset(
			Vector3(0.07, 0.70, 0.07), Vector3(0.0, 0.35, 0.0)
		))
		metal.append(table * _scaled_offset(
			Vector3(0.42, 0.04, 0.42), Vector3(0.0, 0.03, 0.0)
		))
		_add_prop_box(
			Transform3D(Basis.IDENTITY, table.origin + Vector3(0, 0.39, 0)),
			Vector3(0.76, 0.78, 0.76)
		)
	for chair in plan.cafe_chairs:
		wood.append(chair * _scaled_offset(
			Vector3(0.42, 0.055, 0.42), Vector3(0.0, 0.46, 0.0)
		))
		wood.append(chair * _scaled_offset(
			Vector3(0.42, 0.46, 0.05), Vector3(0.0, 0.70, -0.185)
		))
		for leg_x in [-0.17, 0.17]:
			for leg_z in [-0.17, 0.17]:
				metal.append(chair * _scaled_offset(
					Vector3(0.035, 0.44, 0.035),
					Vector3(leg_x, 0.22, leg_z)
				))
		_add_prop_box(
			chair * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.47, 0.0)),
			Vector3(0.46, 0.94, 0.46)
		)

	var umbrellas: Array[Transform3D] = []
	var umbrella_colors: Array[Color] = []
	for index in plan.cafe_umbrellas.size():
		var umbrella := plan.cafe_umbrellas[index]
		metal.append(Transform3D(
			Basis.IDENTITY.scaled(Vector3(0.05, 2.18, 0.05)),
			umbrella.origin + Vector3(0.0, 1.09, 0.0)
		))
		_add_prop_cylinder(
			Transform3D(Basis.IDENTITY, umbrella.origin + Vector3(0, 1.1, 0)),
			0.08,
			2.2
		)
		umbrellas.append(Transform3D(
			umbrella.basis, umbrella.origin + Vector3(0.0, 2.02, 0.0)
		))
		umbrella_colors.append(plan.cafe_umbrella_colors[index])

	var canopies: Array[Transform3D] = []
	var canopy_colors: Array[Color] = []
	var produce: Array[Transform3D] = []
	var produce_colors: Array[Color] = []
	for cart in plan.vendor_carts:
		var cart_seed := absi(hash(Vector3i(
			roundi(cart.origin.x * 10.0), roundi(cart.origin.z * 10.0), 311
		)))
		wood.append(cart * _scaled_offset(
			Vector3(1.72, 0.78, 0.84), Vector3(0.0, 0.63, 0.0)
		))
		_add_prop_box(
			cart * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.72, 0.0)),
			Vector3(1.9, 1.44, 1.0)
		)
		wood.append(cart * _scaled_offset(
			Vector3(1.88, 0.08, 0.98), Vector3(0.0, 1.06, 0.0)
		))
		for wheel_side in [-0.62, 0.62]:
			wheels.append(cart * Transform3D(
				Basis(Vector3.BACK, PI * 0.5),
				Vector3(wheel_side, 0.34, 0.0)
			))
		for pole_x in [-0.84, 0.84]:
			for pole_z in [-0.42, 0.42]:
				metal.append(cart * _scaled_offset(
					Vector3(0.035, 1.24, 0.035),
					Vector3(pole_x, 1.68, pole_z)
				))
		var crate_side := -0.34 if (cart_seed & 1) == 0 else 0.34
		var crate_one_center := Vector3(crate_side, 1.23, 0.10)
		var crate_two_center := Vector3(-crate_side, 1.21, -0.22)
		var crate_one := cart * _scaled_offset(
			Vector3(0.46, 0.26, 0.36), crate_one_center
		)
		var crate_two := cart * _scaled_offset(
			Vector3(0.40, 0.22, 0.34), crate_two_center
		)
		wood.append(crate_one)
		wood.append(crate_two)
		var fruit_palette := [
			Color("#D9772E"), Color("#A63D2A"),
			Color("#7E9A3B"), Color("#E0B23E"),
		]
		for row in 2:
			for column in 3:
				var local := crate_one_center + Vector3(
					-0.13 + column * 0.13, 0.17, -0.08 + row * 0.14
				)
				produce.append(cart * Transform3D(Basis.IDENTITY, local))
				produce_colors.append(
					fruit_palette[(cart_seed + row * 3 + column) % fruit_palette.size()]
				)

	for index in plan.vendor_canopies.size():
		canopies.append(
			plan.vendor_canopies[index] * _scaled_offset(
				Vector3(1.98, 0.10, 1.12), Vector3.ZERO
			)
		)
		canopy_colors.append(plan.vendor_canopy_colors[index])

	_add_multimesh(
		wood, BoxMesh.new(), _materials["bench_wood"], "CommerceWood", false
	)
	_batch_prop(metal, BoxMesh.new(), _materials["metal"])
	if not wheels.is_empty():
		var wheel_mesh := CylinderMesh.new()
		wheel_mesh.height = 0.12
		wheel_mesh.top_radius = 0.34
		wheel_mesh.bottom_radius = 0.34
		wheel_mesh.radial_segments = 10
		_batch_prop(wheels, wheel_mesh, _materials["metal"])
	_add_colored_multimesh(
		canopies, canopy_colors, BoxMesh.new(), "CommerceCanopies"
	)
	if not umbrellas.is_empty():
		var umbrella_mesh := CylinderMesh.new()
		umbrella_mesh.height = 0.38
		umbrella_mesh.top_radius = 0.04
		umbrella_mesh.bottom_radius = 1.08
		umbrella_mesh.radial_segments = 12
		umbrella_mesh.rings = 1
		_add_colored_multimesh(
			umbrellas, umbrella_colors, umbrella_mesh, "CommerceUmbrellas"
		)
	if not produce.is_empty():
		var fruit_mesh := SphereMesh.new()
		fruit_mesh.radius = 0.065
		fruit_mesh.height = 0.13
		fruit_mesh.radial_segments = 8
		fruit_mesh.rings = 4
		_add_colored_multimesh(
			produce, produce_colors, fruit_mesh, "CommerceProduce"
		)


## Vertex-coloured batch for commerce fabric and produce. The shared accent
## material reads instance colours, so umbrellas, cart awnings, and fruit keep
## their own palettes without one material or draw call per tint.
func _add_colored_multimesh(
	transforms: Array[Transform3D],
	colors: Array[Color],
	mesh: Mesh,
	node_name: String
) -> void:
	if transforms.is_empty():
		return
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for index in transforms.size():
		multimesh.set_instance_transform(index, transforms[index])
		multimesh.set_instance_color(index, colors[index])
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multimesh
	instance.material_override = _interior_material("accent")
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


func _create_hydrants(transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
	interactable_hydrants.append_array(transforms)
	var bases: Array[Transform3D] = []
	var barrels: Array[Transform3D] = []
	var domes: Array[Transform3D] = []
	var bonnets: Array[Transform3D] = []
	var nozzles: Array[Transform3D] = []
	for transform in transforms:
		bases.append(transform * Transform3D(Basis.IDENTITY, Vector3(0, 0.06, 0)))
		barrels.append(transform * Transform3D(Basis.IDENTITY, Vector3(0, 0.38, 0)))
		domes.append(transform * Transform3D(Basis.IDENTITY, Vector3(0, 0.67, 0)))
		bonnets.append(transform * Transform3D(Basis.IDENTITY, Vector3(0, 0.74, 0)))
		_add_prop_cylinder(
			Transform3D(Basis.IDENTITY, transform.origin + Vector3(0, 0.41, 0)),
			0.22,
			0.82
		)
		for side in [-1.0, 1.0]:
			nozzles.append(transform * Transform3D(
				Basis(Vector3.BACK, PI * 0.5),
				Vector3(side * 0.13, 0.45, 0)
			))
		nozzles.append(transform * Transform3D(
			Basis(Vector3.RIGHT, PI * 0.5),
			Vector3(0, 0.4, 0.13)
		))

	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = 0.17
	base_mesh.bottom_radius = 0.21
	base_mesh.height = 0.12
	base_mesh.radial_segments = 10
	_batch_prop(bases, base_mesh, _materials["hydrant"])

	var barrel_mesh := CylinderMesh.new()
	barrel_mesh.top_radius = 0.105
	barrel_mesh.bottom_radius = 0.135
	barrel_mesh.height = 0.52
	barrel_mesh.radial_segments = 10
	_batch_prop(barrels, barrel_mesh, _materials["hydrant"])

	var dome_mesh := SphereMesh.new()
	dome_mesh.radius = 0.12
	dome_mesh.height = 0.2
	dome_mesh.radial_segments = 10
	dome_mesh.rings = 5
	_batch_prop(domes, dome_mesh, _materials["hydrant"])

	var bonnet_mesh := CylinderMesh.new()
	bonnet_mesh.top_radius = 0.045
	bonnet_mesh.bottom_radius = 0.07
	bonnet_mesh.height = 0.08
	bonnet_mesh.radial_segments = 6
	_batch_prop(bonnets, bonnet_mesh, _materials["metal"])

	var nozzle_mesh := CylinderMesh.new()
	nozzle_mesh.top_radius = 0.05
	nozzle_mesh.bottom_radius = 0.06
	nozzle_mesh.height = 0.14
	nozzle_mesh.radial_segments = 8
	_batch_prop(nozzles, nozzle_mesh, _materials["metal"])


func _create_bins(transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
	interactable_bins.append_array(transforms)
	var bodies: Array[Transform3D] = []
	var lids: Array[Transform3D] = []
	var bands: Array[Transform3D] = []
	for transform in transforms:
		bodies.append(transform * _scaled_offset(Vector3(0.56, 0.92, 0.52), Vector3(0, 0.5, 0)))
		lids.append(transform * _scaled_offset(Vector3(0.6, 0.07, 0.56), Vector3(0, 0.99, 0)))
		bands.append(transform * _scaled_offset(Vector3(0.58, 0.07, 0.54), Vector3(0, 0.26, 0)))
		_add_prop_box(
			Transform3D(Basis.IDENTITY, transform.origin + Vector3(0, 0.51, 0)),
			Vector3(0.62, 1.03, 0.58)
		)
	_batch_prop(bodies, BoxMesh.new(), _materials["bin"])
	_batch_prop(lids, BoxMesh.new(), _materials["metal"])
	_batch_prop(bands, BoxMesh.new(), _materials["metal"])


func _create_bollards(transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
	var posts: Array[Transform3D] = []
	var caps: Array[Transform3D] = []
	var rings: Array[Transform3D] = []
	for transform in transforms:
		posts.append(transform * Transform3D(Basis.IDENTITY, Vector3(0, 0.43, 0)))
		caps.append(transform * Transform3D(Basis.IDENTITY, Vector3(0, 0.86, 0)))
		rings.append(transform * Transform3D(Basis.IDENTITY, Vector3(0, 0.66, 0)))
		_add_prop_cylinder(
			Transform3D(Basis.IDENTITY, transform.origin + Vector3(0, 0.475, 0)),
			0.12,
			0.95
		)

	var post_mesh := CylinderMesh.new()
	post_mesh.top_radius = 0.08
	post_mesh.bottom_radius = 0.1
	post_mesh.height = 0.82
	post_mesh.radial_segments = 8
	_batch_prop(posts, post_mesh, _materials["metal"])

	var cap_mesh := SphereMesh.new()
	cap_mesh.radius = 0.09
	cap_mesh.height = 0.12
	cap_mesh.radial_segments = 8
	cap_mesh.rings = 4
	_batch_prop(caps, cap_mesh, _materials["metal"])

	var ring_mesh := CylinderMesh.new()
	ring_mesh.top_radius = 0.087
	ring_mesh.bottom_radius = 0.087
	ring_mesh.height = 0.07
	ring_mesh.radial_segments = 8
	_batch_prop(rings, ring_mesh, _materials["lane"])


func _create_manholes(transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
	var rings: Array[Transform3D] = []
	var discs: Array[Transform3D] = []
	for transform in transforms:
		rings.append(transform * Transform3D(Basis.IDENTITY, Vector3(0, 0.016, 0)))
		discs.append(transform * Transform3D(Basis.IDENTITY, Vector3(0, 0.036, 0)))

	var ring_mesh := CylinderMesh.new()
	ring_mesh.top_radius = 0.42
	ring_mesh.bottom_radius = 0.42
	ring_mesh.height = 0.03
	ring_mesh.radial_segments = 16
	_batch_prop(rings, ring_mesh, _materials["metal"])

	var disc_mesh := CylinderMesh.new()
	disc_mesh.top_radius = 0.34
	disc_mesh.bottom_radius = 0.34
	disc_mesh.height = 0.014
	disc_mesh.radial_segments = 16
	_batch_prop(discs, disc_mesh, _materials["grate"])


func _create_drains(transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
	var frames: Array[Transform3D] = []
	var slats: Array[Transform3D] = []
	for transform in transforms:
		frames.append(transform * _scaled_offset(Vector3(1.04, 0.035, 0.46), Vector3(0, 0.018, 0)))
		for index in 6:
			var offset_x := (float(index) - 2.5) * 0.145
			slats.append(transform * _scaled_offset(
				Vector3(0.08, 0.02, 0.34),
				Vector3(offset_x, 0.045, 0)
			))
	_batch_prop(frames, BoxMesh.new(), _materials["metal"])
	_batch_prop(slats, BoxMesh.new(), _materials["grate"])


func _create_planters(transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
	var boxes: Array[Transform3D] = []
	var foliage: Array[Transform3D] = []
	for transform in transforms:
		boxes.append(transform * _scaled_offset(Vector3(1.4, 0.5, 1.4), Vector3(0, 0.25, 0)))
		foliage.append(transform * _scaled_offset(Vector3(1.1, 0.5, 1.1), Vector3(0, 0.75, 0)))
		_add_prop_box(
			Transform3D(Basis.IDENTITY, transform.origin + Vector3(0, 0.5, 0)),
			Vector3(1.4, 1.0, 1.4)
		)
	_batch_prop(boxes, BoxMesh.new(), _materials["planter"])
	_batch_prop(foliage, BoxMesh.new(), _materials["foliage"])


func _create_fountain(fountain: Dictionary) -> void:
	var center: Vector3 = fountain["center"]
	var radius: float = fountain["radius"]

	var basin_mesh := CylinderMesh.new()
	basin_mesh.top_radius = radius
	basin_mesh.bottom_radius = radius
	basin_mesh.height = 0.6
	basin_mesh.radial_segments = 20
	_batch_prop(
		[Transform3D(Basis.IDENTITY, center + Vector3(0, 0.3, 0))],
		basin_mesh,
		_materials["plaza"]
	)

	var water_mesh := CylinderMesh.new()
	water_mesh.top_radius = maxf(0.4, radius - 0.25)
	water_mesh.bottom_radius = maxf(0.4, radius - 0.25)
	water_mesh.height = 0.08
	water_mesh.radial_segments = 20
	_fountain_water_entries.append({
		"mesh": water_mesh,
		"transform": Transform3D(Basis.IDENTITY, center + Vector3(0, 0.58, 0)),
	})

	var column_mesh := CylinderMesh.new()
	column_mesh.top_radius = 0.24
	column_mesh.bottom_radius = 0.36
	column_mesh.height = 1.8
	column_mesh.radial_segments = 10
	_batch_prop(
		[Transform3D(Basis.IDENTITY, center + Vector3(0, 1.5, 0))],
		column_mesh,
		_materials["metal"]
	)

	var crown_mesh := SphereMesh.new()
	crown_mesh.radius = 0.55
	crown_mesh.height = 1.1
	crown_mesh.radial_segments = 10
	crown_mesh.rings = 6
	_fountain_water_entries.append({
		"mesh": crown_mesh,
		"transform": Transform3D(Basis.IDENTITY, center + Vector3(0, 2.55, 0)),
	})


## Basin and column joined the cell's welded prop batch above; water and crown
## share the transparent water material, so one merged mesh per cell covers
## every fountain jet without losing the material.
func _flush_fountain_water() -> void:
	if _fountain_water_entries.is_empty():
		return
	var mesh := MeshBatch.build(_fountain_water_entries, false)
	_fountain_water_entries.clear()
	if mesh.get_surface_count() == 0:
		return
	var instance := MeshInstance3D.new()
	instance.name = "FountainWater"
	instance.mesh = mesh
	instance.material_override = _materials["water"]
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


## Shared static body for street-prop collision. Keeping one body per cell means
## the physics server registers a single object and the draw batches stay
## untouched.
func _prop_body_node() -> StaticBody3D:
	if _prop_body == null:
		_prop_body = StaticBody3D.new()
		_prop_body.name = "PropColliders"
		_prop_body.collision_layer = 1
		_prop_body.collision_mask = 0
		add_child(_prop_body)
	return _prop_body


func _add_prop_box(transform: Transform3D, size: Vector3) -> void:
	var shape := _prop_box_shapes.get(size) as BoxShape3D
	if shape == null:
		shape = BoxShape3D.new()
		shape.size = size
		_prop_box_shapes[size] = shape
	_add_prop_shape(transform, shape)


func _add_prop_cylinder(
	transform: Transform3D,
	radius: float,
	height: float
) -> void:
	var key := Vector2(radius, height)
	var shape := _prop_cylinder_shapes.get(key) as CylinderShape3D
	if shape == null:
		shape = CylinderShape3D.new()
		shape.radius = radius
		shape.height = height
		_prop_cylinder_shapes[key] = shape
	_add_prop_shape(transform, shape)


func _add_prop_shape(transform: Transform3D, shape: Shape3D) -> void:
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.transform = transform
	_prop_body_node().add_child(collider)


## Adds plain props to the cell's shared welded mesh. The material's albedo
## becomes a vertex colour with zero alpha, because the shared merge shader
## treats alpha as emissive strength. Interactive props keep their transforms
## in the interactable arrays, so merging the visual costs no interaction.
func _batch_prop(
	transforms: Array[Transform3D],
	mesh: Mesh,
	material: Material,
	colors: Array[Color] = [],
	glow := 0.0
) -> void:
	if transforms.is_empty():
		return
	var base := Color.WHITE
	if material is StandardMaterial3D:
		base = (material as StandardMaterial3D).albedo_color
	base.a = glow
	var unit_box := (
		mesh is BoxMesh
		and (mesh as BoxMesh).size.is_equal_approx(Vector3.ONE)
		and glow <= 0.0
	)
	for index in transforms.size():
		var color := base
		if index < colors.size():
			color = colors[index]
			color.a = glow
		if unit_box:
			_box_prop_transforms.append(transforms[index])
			_box_prop_colors.append(color)
			continue
		_prop_entries.append({
			"mesh": mesh,
			"transform": transforms[index],
			"color": color,
		})


## Most street furniture is a unit box scaled by its transform, so it needs
## no welding: per-instance colour on a single MultiMesh keeps that group to
## one draw while skipping hundreds of SurfaceTool appends per streamed cell.
func _flush_box_props() -> void:
	if _box_prop_transforms.is_empty():
		return
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = BoxMesh.new()
	multimesh.instance_count = _box_prop_transforms.size()
	for index in _box_prop_transforms.size():
		multimesh.set_instance_transform(index, _box_prop_transforms[index])
		multimesh.set_instance_color(index, _box_prop_colors[index])
	_box_prop_transforms.clear()
	_box_prop_colors.clear()
	var instance := MultiMeshInstance3D.new()
	instance.name = "StreetFurnitureBoxes"
	instance.multimesh = multimesh
	instance.material_override = _box_prop_material()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


func _box_prop_material() -> StandardMaterial3D:
	if _materials.has("box_prop_weld"):
		return _materials["box_prop_weld"] as StandardMaterial3D
	var material := StandardMaterial3D.new()
	material.albedo_color = Color.WHITE
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.62
	material.metallic = 0.18
	_materials["box_prop_weld"] = material
	return material


func _flush_prop_batch() -> void:
	_flush_box_props()
	if _prop_entries.is_empty():
		return
	var mesh := MeshBatchScript.build(_prop_entries, true)
	_prop_entries = []
	if mesh.get_surface_count() == 0:
		return
	var instance := MeshInstance3D.new()
	instance.name = "StreetFurniture"
	instance.mesh = mesh
	instance.material_override = MeshBatchScript.vertex_color_material()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


func _add_multimesh(
	transforms: Array[Transform3D],
	mesh: Mesh,
	material: Material,
	node_name: String,
	cast_shadow := true,
	buffer := PackedFloat32Array()
) -> MultiMeshInstance3D:
	if transforms.is_empty():
		return null
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	if buffer.size() == transforms.size() * 12:
		multimesh.buffer = buffer
	else:
		for index in transforms.size():
			multimesh.set_instance_transform(index, transforms[index])

	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multimesh
	instance.material_override = material
	instance.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if cast_shadow
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	add_child(instance)
	return instance


func _scaled_offset(size: Vector3, offset: Vector3) -> Transform3D:
	return Transform3D(Basis.IDENTITY.scaled(size), offset)


func _building_material(color: Color) -> StandardMaterial3D:
	var key := color.to_html()
	if _building_materials.has(key):
		return _building_materials[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.85
	_building_materials[key] = material
	return material


func _roof_material(color: Color) -> StandardMaterial3D:
	var key := "roof_%s" % color.to_html()
	if _building_materials.has(key):
		return _building_materials[key]
	var material := WorldMaterialsScript.roof(color)
	_building_materials[key] = material
	return material


## A sign board: painted metal in daylight, lit lettering at night. The
## shader draws the frame and letter rhythm so the batch stays one draw call.
func _sign_material(color: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SHOP_SIGN_SHADER
	material.set_shader_parameter("sign_color", color)
	return material


## One shared sign material for the cell. Board colours arrive as per-instance
## custom data instead of one material per colour.
func _sign_batch_material() -> ShaderMaterial:
	if _materials.has("sign_batch"):
		return _materials["sign_batch"] as ShaderMaterial
	var material := ShaderMaterial.new()
	material.shader = SHOP_SIGN_SHADER
	material.set_shader_parameter("use_instance_color", 1.0)
	_materials["sign_batch"] = material
	return material


## Streetlight lamps and neon bands are small, unshaded emissive meshes. They
## are shared by colour so a cell does not multiply materials.
func _neon_material(color: Color, energy: float) -> StandardMaterial3D:
	var key := "%s_%.2f" % [color.to_html(), energy]
	if _emissive_materials.has(key):
		return _emissive_materials[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	_emissive_materials[key] = material
	return material
