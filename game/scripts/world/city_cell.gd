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
const SHOP_SIGN_SHADER := preload(
	"res://assets/materials/world/shop_sign.gdshader"
)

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

	for slab in plan.slabs:
		_create_slab(slab)
	for grass in plan.grass_rects:
		_create_surface(grass, "grass", 0.125, 0.02)
	for plaza in plan.plaza_rects:
		_create_surface(plaza, "plaza", 0.125, 0.02)
	for path in plan.path_rects:
		_create_surface(path, "path", 0.14, 0.02)

	for building in plan.buildings:
		_create_building(building)
	_create_facade_trims()
	_create_window_sills(plan)
	_create_awnings(plan.awnings)
	_create_shop_signs(plan.shop_signs)
	_create_windows(plan.windows_warm, "WindowsWarm", "window_warm")
	_create_windows(plan.windows_cool, "WindowsCool", "window_cool")
	_create_windows(plan.windows_dark, "WindowsDark", "window_dark")
	_create_windows(plan.windows_shop, "WindowsShop", "window_shop")

	if not plan.curbs.is_empty():
		_create_curbs(plan.curbs)
	_create_street_furniture(plan)
	_create_streetlights(plan.streetlights)
	for band in plan.neon:
		_create_neon(band)
	_create_trees(plan.trees)
	_create_benches(plan.benches)
	_create_path_lights(plan.benches)
	_create_planters(plan.planters)
	for fountain in plan.fountains:
		_create_fountain(fountain)


func _create_slab(slab: Rect2) -> void:
	var body := StaticBody3D.new()
	body.name = "Sidewalk"
	body.position = Vector3(slab.get_center().x, 0.06, slab.get_center().y)
	body.collision_layer = 1
	body.collision_mask = 0

	var size := Vector3(slab.size.x, 0.12, slab.size.y)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = _materials["sidewalk"]
	body.add_child(mesh)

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
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(surface.size.x, height, surface.size.y)
	mesh.mesh = box
	mesh.material_override = _materials[material_key]
	mesh.position = Vector3(surface.get_center().x, y, surface.get_center().y)
	add_child(mesh)


func _create_building(spec: Dictionary) -> void:
	var base_center: Vector3 = spec["center"]
	var size: Vector3 = spec["size"]
	var color: Color = spec["color"]

	var body := StaticBody3D.new()
	body.name = "Building"
	body.position = base_center + Vector3(0, size.y * 0.5, 0)
	# Bit 1 keeps existing actors solid against buildings; bit 64 is the
	# pedestrian-only building mask so walkers do not catch on curb lips.
	body.collision_layer = 1 | 64
	body.collision_mask = 0

	var material := _building_material(color)
	var tiers: Array = spec.get("tiers", [])
	if tiers.is_empty():
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = size
		mesh.mesh = box
		mesh.material_override = material
		body.add_child(mesh)
	else:
		for tier in tiers:
			var tier_center: Vector3 = tier["center"]
			var tier_size: Vector3 = tier["size"]
			var mesh := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = tier_size
			mesh.mesh = box
			mesh.material_override = material
			mesh.position = tier_center - body.position
			body.add_child(mesh)

	# A thin roof parapet gives the skyline a hard, believable edge instead of
	# letting every tower end on a perfectly flat box.
	var top_tier: Dictionary = tiers[tiers.size() - 1] if not tiers.is_empty() else {}
	if not top_tier.is_empty():
		var top_size: Vector3 = top_tier["size"]
		var top_center: Vector3 = top_tier["center"]
		var parapet_y := top_center.y + top_size.y * 0.5 + 0.36
		_add_trim_box(
			body,
			Vector3(top_center.x, parapet_y, top_center.z + top_size.z * 0.5),
			Vector3(top_size.x + 0.4, 0.72, 0.32),
			material
		)
		_add_trim_box(
			body,
			Vector3(top_center.x, parapet_y, top_center.z - top_size.z * 0.5),
			Vector3(top_size.x + 0.4, 0.72, 0.32),
			material
		)
		_add_trim_box(
			body,
			Vector3(top_center.x + top_size.x * 0.5, parapet_y, top_center.z),
			Vector3(0.32, 0.72, top_size.z + 0.4),
			material
		)
		_add_trim_box(
			body,
			Vector3(top_center.x - top_size.x * 0.5, parapet_y, top_center.z),
			Vector3(0.32, 0.72, top_size.z + 0.4),
			material
		)
		# A dark roof cap separates the top of the wall from the sky and gives
		# rooftop plant something to sit on.
		var roof_cap := MeshInstance3D.new()
		var cap_box := BoxMesh.new()
		cap_box.size = Vector3(top_size.x + 0.16, 0.16, top_size.z + 0.16)
		roof_cap.mesh = cap_box
		roof_cap.material_override = _roof_material(color.darkened(0.42))
		roof_cap.position = Vector3(
			top_center.x,
			top_center.y + top_size.y * 0.5 + 0.08,
			top_center.z
		) - body.position
		body.add_child(roof_cap)

	var storefront: Dictionary = spec.get("storefront", {})
	if not storefront.is_empty():
		var band_height: float = storefront["height"]
		var band := MeshInstance3D.new()
		var band_box := BoxMesh.new()
		band_box.size = Vector3(size.x + 0.5, band_height, size.z + 0.5)
		band.mesh = band_box
		band.material_override = _building_material(storefront["color"])
		band.position = Vector3(0.0, -size.y * 0.5 + band_height * 0.5, 0.0)
		body.add_child(band)
		# Projecting cornice over the shopfront glazing.
		_add_trim_box(
			body,
			Vector3(0.0, -size.y * 0.5 + band_height + 0.18, 0.0),
			Vector3(size.x + 0.9, 0.34, size.z + 0.9),
			_building_material(color.darkened(0.22))
		)

	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)

	_append_facade_relief(base_center, size, tiers, spec)
	add_child(body)
	_create_roof(spec)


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

	# Ground plinth: a solid stone base under the storefront band.
	var plinth_y := base_center.y + 0.36
	_push_facade_trim(
		Vector3(base_center.x, plinth_y, base_center.z + half_d + 0.13),
		Vector3(size.x + 0.6, 0.72, 0.26)
	)
	_push_facade_trim(
		Vector3(base_center.x, plinth_y, base_center.z - half_d - 0.13),
		Vector3(size.x + 0.6, 0.72, 0.26)
	)
	_push_facade_trim(
		Vector3(base_center.x + half_w + 0.13, plinth_y, base_center.z),
		Vector3(0.26, 0.72, size.z + 0.6)
	)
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
				_push_facade_trim(
					Vector3(x, band_y, base_center.z + side * (half_d + 0.30)),
					Vector3(0.38, band_pilaster_h, 0.16)
				)
		var bays_z := maxi(2, int(size.z / 4.2))
		var step_z := (size.z - 3.2) / float(bays_z)
		for index in range(bays_z + 1):
			var z := base_center.z - half_d + 1.6 + index * step_z
			for side: float in [-1.0, 1.0]:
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
	_add_multimesh(
		_facade_trims,
		BoxMesh.new(),
		_materials["trim"],
		"FacadeTrim"
	)


## Window sills are only laid on the lower storeys where the player can read
## them at street level. Upper floors keep the shader frame and skip the extra
## triangles.
func _create_window_sills(plan: CityCellPlan) -> void:
	var sills: Array[Transform3D] = []
	var lintels: Array[Transform3D] = []
	for source in [
		plan.windows_warm,
		plan.windows_cool,
		plan.windows_dark,
		plan.windows_shop,
	]:
		for raw_transform in source:
			var window_transform: Transform3D = raw_transform
			if window_transform.origin.y > 26.0:
				continue
			var scale_x := window_transform.basis.x.length()
			var scale_y := window_transform.basis.y.length()
			var scale_z := window_transform.basis.z.length()
			if scale_x <= 0.001 or scale_y <= 0.001 or scale_z <= 0.001:
				continue
			var sill_size := (
				Vector3(scale_x * 1.16, 0.09, 0.34)
				if scale_z < scale_x
				else Vector3(0.34, 0.09, scale_z * 1.16)
			)
			var position := (
				window_transform.origin
				+ Vector3(0.0, -scale_y * 0.5 - 0.035, 0.0)
			)
			sills.append(Transform3D(Basis.IDENTITY.scaled(sill_size), position))
			var lintel_size := sill_size
			lintel_size.y = 0.08
			if lintel_size.x < 0.5:
				lintel_size.x = 0.24
			else:
				lintel_size.z = 0.24
			lintels.append(Transform3D(
				Basis.IDENTITY.scaled(lintel_size),
				window_transform.origin + Vector3(0.0, scale_y * 0.5 + 0.035, 0.0)
			))
	var instance := _add_multimesh(
		sills,
		BoxMesh.new(),
		_materials["curb"],
		"WindowSills",
		false
	)
	if instance != null:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lintel_instance := _add_multimesh(
		lintels,
		BoxMesh.new(),
		_materials["trim"],
		"WindowLintels",
		false
	)
	if lintel_instance != null:
		lintel_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _create_shop_signs(specs: Array[Dictionary]) -> void:
	if specs.is_empty():
		return
	var groups := {}
	for spec in specs:
		var color: Color = spec["color"]
		var key := color.to_html()
		if not groups.has(key):
			groups[key] = {"color": color, "transforms": []}
		(groups[key]["transforms"] as Array).append(spec["transform"])
	for key in groups:
		var group: Dictionary = groups[key]
		var transforms: Array[Transform3D] = []
		for raw in group["transforms"]:
			transforms.append(raw as Transform3D)
		_add_multimesh(
			transforms,
			BoxMesh.new(),
			_sign_material(group["color"]),
			"ShopSigns_%s" % key,
			false
		)


func _create_awnings(specs: Array[Dictionary]) -> void:
	if specs.is_empty():
		return
	for spec in specs:
		_awning_transforms.append(spec["transform"])
		_awning_colors.append(spec["color"])
	var material := StandardMaterial3D.new()
	material.albedo_color = Color.WHITE
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.9
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = BoxMesh.new()
	multimesh.instance_count = _awning_transforms.size()
	for index in _awning_transforms.size():
		multimesh.set_instance_transform(index, _awning_transforms[index])
		multimesh.set_instance_color(index, _awning_colors[index])
	var instance := MultiMeshInstance3D.new()
	instance.name = "Awnings"
	instance.multimesh = multimesh
	instance.material_override = material
	add_child(instance)


func _add_trim_box(
	body: StaticBody3D,
	world_position: Vector3,
	size: Vector3,
	material: Material
) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = material
	mesh.position = world_position - body.position
	body.add_child(mesh)


func _create_roof(spec: Dictionary) -> void:
	# Roof plant is batched by kind and colour. A tower can carry six props,
	# and one node per vent was the single largest node-count regression in
	# the building-detail pass.
	var groups := {}
	var tips: Array[Transform3D] = []
	for prop in spec.get("roof", []):
		var kind: String = prop.get("kind", "box")
		var position: Vector3 = prop["position"]
		var color: Color = prop.get("color", Color(0.42, 0.44, 0.47))
		var key := "%s_%s" % [kind, color.to_html()]
		if not groups.has(key):
			groups[key] = {"kind": kind, "color": color, "transforms": []}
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
				tips.append(Transform3D(
					Basis.IDENTITY,
					position + Vector3(0, spire_height + 0.15, 0)
				))
			_:
				var box_size: Vector3 = prop.get("size", Vector3(2.4, 1.2, 2.4))
				transform = Transform3D(
					Basis.IDENTITY.scaled(box_size),
					position + Vector3(0, box_size.y * 0.5, 0)
				)
		(groups[key]["transforms"] as Array).append(transform)

	for key in groups:
		var group: Dictionary = groups[key]
		var transforms: Array[Transform3D] = []
		for raw in group["transforms"]:
			transforms.append(raw as Transform3D)
		_add_multimesh(
			transforms,
			_roof_mesh(group["kind"]),
			_roof_material(group["color"]),
			"Roof_%s" % key,
			true
		)
	if not tips.is_empty():
		_add_multimesh(
			tips,
			_roof_mesh("spire_tip"),
			_neon_material(Color("#FF7048"), 1.6),
			"RoofSpireTips",
			false
		)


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


func _create_windows(
	transforms: Array[Transform3D],
	node_name: String,
	material_key: String
) -> void:
	if transforms.is_empty():
		return
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = BoxMesh.new()
	multimesh.instance_count = transforms.size()
	for index in transforms.size():
		multimesh.set_instance_transform(index, transforms[index])

	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multimesh
	instance.material_override = _materials[material_key]
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


func _create_paint(transforms: Array[Transform3D], node_name: String, material_key: String) -> void:
	if transforms.is_empty():
		return
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = BoxMesh.new()
	multimesh.instance_count = transforms.size()
	for index in transforms.size():
		multimesh.set_instance_transform(index, transforms[index])

	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multimesh
	instance.material_override = _materials[material_key]
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


func _create_curbs(transforms: Array[Transform3D]) -> void:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = BoxMesh.new()
	multimesh.instance_count = transforms.size()
	for index in transforms.size():
		multimesh.set_instance_transform(index, transforms[index])

	var instance := MultiMeshInstance3D.new()
	instance.name = "Curbs"
	instance.multimesh = multimesh
	instance.material_override = _materials["curb"]
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


## Poles and arms are identical, so each cell draws them as two MultiMeshes.
## Only the head, its toggleable material, and the OmniLight stay per fixture.
func _create_streetlights(specs: Array[Dictionary]) -> void:
	if specs.is_empty():
		return
	var poles: Array[Transform3D] = []
	var arms: Array[Transform3D] = []
	for spec in specs:
		var position: Vector3 = spec["position"]
		poles.append(Transform3D(Basis.IDENTITY, position + Vector3(0, 2.75, 0)))
		arms.append(Transform3D(Basis.IDENTITY, position + Vector3(0.62, 5.38, 0)))
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.07
	pole_mesh.bottom_radius = 0.11
	pole_mesh.height = 5.5
	pole_mesh.radial_segments = 8
	_add_multimesh(poles, pole_mesh, _materials["metal"], "StreetlightPoles")
	var arm_mesh := BoxMesh.new()
	arm_mesh.size = Vector3(1.35, 0.09, 0.09)
	_add_multimesh(arms, arm_mesh, _materials["metal"], "StreetlightArms")
	for spec in specs:
		_create_streetlight_fixture(spec)


func _create_streetlight_fixture(spec: Dictionary) -> void:
	var position: Vector3 = spec["position"]
	var lamp := MeshInstance3D.new()
	var lamp_box := BoxMesh.new()
	lamp_box.size = Vector3(0.46, 0.14, 0.3)
	lamp.mesh = lamp_box
	# Each fixture gets its own material so a player-toggled lamp does not
	# switch every practical in the cell through the shared emissive cache.
	var lamp_material := _neon_material(Color("#FFB25E"), 1.35).duplicate() as StandardMaterial3D
	lamp.material_override = lamp_material
	lamp.position = position + Vector3(1.25, 5.3, 0)
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lamp)

	var lit := bool(spec.get("lit", false))
	var light := OmniLight3D.new()
	light.position = position + Vector3(1.25, 5.15, 0)
	light.light_color = Color("#FFB25E")
	light.light_energy = 3.3 if lit else 0.0
	light.omni_range = 22.0
	light.omni_attenuation = 1.25
	light.shadow_enabled = false
	# Trees live on visual layer 2. Keeping streetlights off that layer stops
	# a pole inside a park canopy from turning the whole crown into a glowing
	# green blob; the moon, sky, and fill still model the silhouette.
	light.light_cull_mask = 0xFFFFFFFF & ~(1 << 1)
	light.add_to_group("city_lights")
	light.set_meta("base_energy", 3.3)
	# A dark fixture stays dark until the player switches it on. The world
	# clock respects this flag instead of relighting every lamp at dusk.
	light.set_meta("user_disabled", not lit)
	light.visible = lit
	add_child(light)

	interactable_lamps.append({
		"position": light.global_position if is_inside_tree() else light.position,
		"base": position,
		"lamp": lamp,
		"material": lamp_material,
		"light": light,
		"base_emission": 1.35,
		"base_energy": 3.3,
		"naturally_lit": lit,
	})


func _create_neon(band: Dictionary) -> void:
	var size: Vector3 = band["size"]
	var center: Vector3 = band["center"]
	var color: Color = band["color"]

	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = _neon_material(color, 3.5)
	mesh.position = center
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)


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
	_add_multimesh(trunks, trunk_mesh, _materials["trunk"], "TreeTrunks")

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
	var canopy := _add_multimesh(
		canopy_lobes,
		canopy_mesh,
		_materials["canopy"],
		"TreeCanopies"
	)
	if canopy != null:
		canopy.layers = 1 << 1
	var shrub_mesh := SphereMesh.new()
	shrub_mesh.radius = 1.0
	shrub_mesh.height = 0.8
	shrub_mesh.radial_segments = 7
	shrub_mesh.rings = 4
	var shrub_instance := _add_multimesh(
		shrubs,
		shrub_mesh,
		_materials["foliage"],
		"TreeUnderstory"
	)
	if shrub_instance != null:
		shrub_instance.layers = 1 << 1
		shrub_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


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
	_add_multimesh(seats, BoxMesh.new(), _materials["bench_wood"], "BenchSeats")
	_add_multimesh(backs, BoxMesh.new(), _materials["bench_wood"], "BenchBacks")
	_add_multimesh(legs, BoxMesh.new(), _materials["metal"], "BenchLegs")


## Slim park lamps beside every other bench. They give the park and plaza a
## lived-in path rhythm and light the tree crowns softly, while the bright
## streetlight layer deliberately skips foliage so crowns stay dark masses.
func _create_path_lights(benches: Array[Transform3D]) -> void:
	# One lamp serves two benches; placing one at every bench doubled the
	# light and node cost for no visible gain in the park ring.
	for index in range(0, benches.size(), 2):
		var bench := benches[index]
		var position := bench.origin + bench.basis.z * 1.35 + Vector3(0, 0.14, 0)

		var pole := MeshInstance3D.new()
		var pole_mesh := CylinderMesh.new()
		pole_mesh.top_radius = 0.045
		pole_mesh.bottom_radius = 0.075
		pole_mesh.height = 3.0
		pole_mesh.radial_segments = 8
		pole.mesh = pole_mesh
		pole.material_override = _materials["metal"]
		pole.position = position + Vector3(0, 1.5, 0)
		add_child(pole)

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
		})


## Street hardware is batched per part so each 128 m cell pays a handful of
## draw calls instead of one node per hydrant, bin, or drain.
func _create_street_furniture(plan: CityCellPlan) -> void:
	_create_hydrants(plan.hydrants)
	_create_bins(plan.bins)
	_create_bollards(plan.bollards)
	_create_manholes(plan.manholes)
	_create_drains(plan.drains)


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
	_add_multimesh(bases, base_mesh, _materials["hydrant"], "HydrantBases")

	var barrel_mesh := CylinderMesh.new()
	barrel_mesh.top_radius = 0.105
	barrel_mesh.bottom_radius = 0.135
	barrel_mesh.height = 0.52
	barrel_mesh.radial_segments = 10
	_add_multimesh(barrels, barrel_mesh, _materials["hydrant"], "HydrantBarrels")

	var dome_mesh := SphereMesh.new()
	dome_mesh.radius = 0.12
	dome_mesh.height = 0.2
	dome_mesh.radial_segments = 10
	dome_mesh.rings = 5
	_add_multimesh(domes, dome_mesh, _materials["hydrant"], "HydrantDomes")

	var bonnet_mesh := CylinderMesh.new()
	bonnet_mesh.top_radius = 0.045
	bonnet_mesh.bottom_radius = 0.07
	bonnet_mesh.height = 0.08
	bonnet_mesh.radial_segments = 6
	_add_multimesh(bonnets, bonnet_mesh, _materials["metal"], "HydrantBonnets")

	var nozzle_mesh := CylinderMesh.new()
	nozzle_mesh.top_radius = 0.05
	nozzle_mesh.bottom_radius = 0.06
	nozzle_mesh.height = 0.14
	nozzle_mesh.radial_segments = 8
	_add_multimesh(nozzles, nozzle_mesh, _materials["metal"], "HydrantNozzles")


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
	_add_multimesh(bodies, BoxMesh.new(), _materials["bin"], "BinBodies")
	_add_multimesh(lids, BoxMesh.new(), _materials["metal"], "BinLids")
	_add_multimesh(bands, BoxMesh.new(), _materials["metal"], "BinBands")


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

	var post_mesh := CylinderMesh.new()
	post_mesh.top_radius = 0.08
	post_mesh.bottom_radius = 0.1
	post_mesh.height = 0.82
	post_mesh.radial_segments = 8
	_add_multimesh(posts, post_mesh, _materials["metal"], "BollardPosts")

	var cap_mesh := SphereMesh.new()
	cap_mesh.radius = 0.09
	cap_mesh.height = 0.12
	cap_mesh.radial_segments = 8
	cap_mesh.rings = 4
	_add_multimesh(caps, cap_mesh, _materials["metal"], "BollardCaps")

	var ring_mesh := CylinderMesh.new()
	ring_mesh.top_radius = 0.087
	ring_mesh.bottom_radius = 0.087
	ring_mesh.height = 0.07
	ring_mesh.radial_segments = 8
	_add_multimesh(rings, ring_mesh, _materials["lane"], "BollardRings")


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
	_add_multimesh(rings, ring_mesh, _materials["metal"], "ManholeRings")

	var disc_mesh := CylinderMesh.new()
	disc_mesh.top_radius = 0.34
	disc_mesh.bottom_radius = 0.34
	disc_mesh.height = 0.014
	disc_mesh.radial_segments = 16
	_add_multimesh(discs, disc_mesh, _materials["grate"], "ManholeCovers")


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
	_add_multimesh(frames, BoxMesh.new(), _materials["metal"], "DrainFrames")
	_add_multimesh(slats, BoxMesh.new(), _materials["grate"], "DrainSlats")


func _create_planters(transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
	var boxes: Array[Transform3D] = []
	var foliage: Array[Transform3D] = []
	for transform in transforms:
		boxes.append(transform * _scaled_offset(Vector3(1.4, 0.5, 1.4), Vector3(0, 0.25, 0)))
		foliage.append(transform * _scaled_offset(Vector3(1.1, 0.5, 1.1), Vector3(0, 0.75, 0)))
	_add_multimesh(boxes, BoxMesh.new(), _materials["planter"], "Planters")
	_add_multimesh(foliage, BoxMesh.new(), _materials["foliage"], "PlanterFoliage")


func _create_fountain(fountain: Dictionary) -> void:
	var center: Vector3 = fountain["center"]
	var radius: float = fountain["radius"]

	var basin := MeshInstance3D.new()
	var basin_mesh := CylinderMesh.new()
	basin_mesh.top_radius = radius
	basin_mesh.bottom_radius = radius
	basin_mesh.height = 0.6
	basin_mesh.radial_segments = 20
	basin.mesh = basin_mesh
	basin.material_override = _materials["plaza"]
	basin.position = center + Vector3(0, 0.3, 0)
	add_child(basin)

	var water := MeshInstance3D.new()
	var water_mesh := CylinderMesh.new()
	water_mesh.top_radius = maxf(0.4, radius - 0.25)
	water_mesh.bottom_radius = maxf(0.4, radius - 0.25)
	water_mesh.height = 0.08
	water_mesh.radial_segments = 20
	water.mesh = water_mesh
	water.material_override = _materials["water"]
	water.position = center + Vector3(0, 0.58, 0)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)

	var column := MeshInstance3D.new()
	var column_mesh := CylinderMesh.new()
	column_mesh.top_radius = 0.24
	column_mesh.bottom_radius = 0.36
	column_mesh.height = 1.8
	column_mesh.radial_segments = 10
	column.mesh = column_mesh
	column.material_override = _materials["metal"]
	column.position = center + Vector3(0, 1.5, 0)
	add_child(column)

	var crown := MeshInstance3D.new()
	var crown_mesh := SphereMesh.new()
	crown_mesh.radius = 0.55
	crown_mesh.height = 1.1
	crown_mesh.radial_segments = 10
	crown_mesh.rings = 6
	crown.mesh = crown_mesh
	crown.material_override = _materials["water"]
	crown.position = center + Vector3(0, 2.55, 0)
	crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(crown)


func _add_multimesh(
	transforms: Array[Transform3D],
	mesh: Mesh,
	material: Material,
	node_name: String,
	cast_shadow := true
) -> MultiMeshInstance3D:
	if transforms.is_empty():
		return null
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
