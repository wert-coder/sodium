class_name CityTerrain
extends Node3D
## Natural ground outside the flat city slab.
##
## The playable city stays perfectly flat so roads, physics, and missions keep
## their authored heights. This node builds a heightfield ring around it: a
## short grass verge, a perimeter boulevard, rolling hills, and a western bay
## with a sand shoreline. The slab overlaps the inner rim so there is no seam,
## and a coarser trimesh is used for collision while the visual mesh keeps the
## finer silhouette.

const SIZE := 3000.0
## The hills are silhouette work beyond a 90 m flat coastal plain, so a 12 m
## grid reads smoothly under fog and saves a third of the ground triangles.
const VISUAL_STEP := 12.0
const COLLISION_STEP := 20.0
const WATER_LEVEL := -2.6
const SHORE_X := -980.0
const SEED := 20261114
const TREE_COUNT := 3000
const TREE_MIN_RING := 46.0
const TREE_MAX_RING := 1250.0
const TREE_CHUNK := 500.0

var _noise: FastNoiseLite = null
var _edge := 0.0
var _visual: MeshInstance3D = null
var _water: MeshInstance3D = null
var _trees: Node3D = null


func build(materials: Dictionary, city_extent: float) -> void:
	_edge = city_extent + 2.0
	_noise = FastNoiseLite.new()
	_noise.seed = SEED
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.0016
	_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_noise.fractal_octaves = 5
	_noise.fractal_gain = 0.5
	_noise.fractal_lacunarity = 2.1

	_build_visual(materials)
	_build_collision()
	_build_water()
	_scatter_trees(materials)


## Terrain height in world space. The city square is held below the asphalt
## slab so the two never z-fight; the flat verge meets the slab at a 5 cm joint.
func height_at(x: float, z: float) -> float:
	var s := maxf(absf(x) - _edge, absf(z) - _edge)
	if s < 0.0:
		return -0.8
	if s < 2.0:
		return -0.05
	if s < 6.0:
		return lerpf(-0.05, 0.0, (s - 2.0) / 4.0)

	var distance := s
	# Keep a broad flat coastal plain before the hills. Apart from looking like
	# a real river basin, this preserves the flat test apron used by traffic
	# probes just outside the grid.
	var t := smoothstep(90.0, 380.0, distance)
	var rolling := _noise.get_noise_2d(x, z) * 0.5 + 0.5
	var detail := _noise.get_noise_2d(x * 4.3 + 110.0, z * 4.3 - 70.0) * 0.5 + 0.5
	var micro := _noise.get_noise_2d(x * 12.0 - 40.0, z * 12.0 + 60.0) * 0.5 + 0.5
	var height := (rolling * 58.0 + detail * 11.0 + micro * 2.6) * t
	# A broad ridge beyond the eastern and northern verge gives the skyline a
	# readable horizon instead of a uniform noise field.
	height += smoothstep(220.0, 780.0, distance) * (
		7.0 + 8.0 * sin(x * 0.0017 + z * 0.0011)
	)
	# Distant mountain wall. It is mostly silhouette work for the fog, but it
	# stops the horizon from ending in a perfectly flat line.
	height += smoothstep(650.0, 1350.0, distance) * (
		46.0 + 24.0 * sin(x * 0.0009 - z * 0.0013)
	)

	# Western bay: a curved shoreline, a beach shelf, and a deep centre. The
	# hills flatten into the inlet so the water is visible from the city edge
	# rather than hidden behind a bluff.
	var west_fade := (
		(1.0 - smoothstep(-1030.0, -860.0, x))
		* (1.0 - smoothstep(620.0, 940.0, absf(z)))
	)
	height *= 1.0 - west_fade
	var shore := SHORE_X + sin(z * 0.0014) * 150.0 + sin(z * 0.00043) * 80.0
	# A wide sand shelf sits just above the waterline, then the seabed drops.
	# The shelf is what makes the shore readable from the city instead of a
	# green slope vanishing straight into grey water.
	var shelf := (
		(1.0 - smoothstep(shore - 30.0, shore + 80.0, x))
		* (1.0 - smoothstep(520.0, 900.0, absf(z)))
	)
	height = lerpf(height, -1.55, shelf * 0.92)
	var water := 1.0 - smoothstep(shore - 120.0, shore + 30.0, x)
	if water > 0.0:
		height = height * (1.0 - water) - (13.0 + rolling * 7.0) * water
	return height


## True where the terrain mesh is below the bay surface. Used by tests and
## future shoreline dressing.
func is_underwater(x: float, z: float) -> bool:
	return height_at(x, z) < WATER_LEVEL


func visual_mesh() -> MeshInstance3D:
	return _visual


func tree_instances() -> int:
	if _trees == null:
		return 0
	var total := 0
	for child in _trees.get_children():
		var multimesh := child as MultiMeshInstance3D
		if multimesh != null and multimesh.multimesh != null:
			total += multimesh.multimesh.instance_count
	return total


func _build_visual(materials: Dictionary) -> void:
	var count := int(SIZE / VISUAL_STEP) + 1
	var half := SIZE * 0.5
	var heights := PackedFloat32Array()
	heights.resize(count * count)
	var vertices := PackedVector3Array()
	vertices.resize(count * count)
	for iz in count:
		var z := -half + float(iz) * VISUAL_STEP
		for ix in count:
			var x := -half + float(ix) * VISUAL_STEP
			var index := iz * count + ix
			var height := height_at(x, z)
			heights[index] = height
			vertices[index] = Vector3(x, height, z)

	var colors := PackedColorArray()
	colors.resize(count * count)
	for iz in count:
		var z := -half + float(iz) * VISUAL_STEP
		for ix in count:
			var x := -half + float(ix) * VISUAL_STEP
			var index := iz * count + ix
			var height := heights[index]
			var shade := 0.86 + _noise.get_noise_2d(x * 3.1 + 8.0, z * 3.1 - 5.0) * 0.14
			if height < WATER_LEVEL + 1.4:
				shade = 0.94 + _noise.get_noise_2d(x * 2.0, z * 2.0) * 0.08
			elif height > 12.0:
				shade = minf(1.14, shade + 0.08)
			colors[index] = Color(shade * 0.97, shade, shade * 0.88)

	var normals := PackedVector3Array()
	normals.resize(count * count)
	for iz in count:
		var z0 := maxi(iz - 1, 0)
		var z1 := mini(iz + 1, count - 1)
		for ix in count:
			var x0 := maxi(ix - 1, 0)
			var x1 := mini(ix + 1, count - 1)
			var left := heights[iz * count + x0]
			var right := heights[iz * count + x1]
			var back := heights[z0 * count + ix]
			var front := heights[z1 * count + ix]
			var dx := (right - left) / (float(x1 - x0) * VISUAL_STEP)
			var dz := (front - back) / (float(z1 - z0) * VISUAL_STEP)
			normals[iz * count + ix] = Vector3(-dx, 1.0, -dz).normalized()

	var grass_indices := PackedInt32Array()
	var sand_indices := PackedInt32Array()
	for iz in count - 1:
		var z := -half + (float(iz) + 0.5) * VISUAL_STEP
		for ix in count - 1:
			var x := -half + (float(ix) + 0.5) * VISUAL_STEP
			# The city slab covers this square; skipping it keeps a quarter of
			# the triangles off the GPU without opening a visible hole.
			if maxf(absf(x), absf(z)) < _edge:
				continue
			var a := iz * count + ix
			var b := a + 1
			var c := a + count
			var d := c + 1
			var average := (heights[a] + heights[b] + heights[c] + heights[d]) * 0.25
			var target := sand_indices if average < WATER_LEVEL + 1.4 else grass_indices
			target.append(a)
			target.append(b)
			target.append(c)
			target.append(b)
			target.append(d)
			target.append(c)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var grass_material := materials.get("grass") as StandardMaterial3D
	if grass_material != null:
		grass_material = grass_material.duplicate() as StandardMaterial3D
		grass_material.vertex_color_use_as_albedo = true
	var sand_material := materials.get("sand") as StandardMaterial3D
	if sand_material != null:
		sand_material = sand_material.duplicate() as StandardMaterial3D
		sand_material.vertex_color_use_as_albedo = true
	var mesh := ArrayMesh.new()
	arrays[Mesh.ARRAY_INDEX] = grass_indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, grass_material)
	if not sand_indices.is_empty():
		arrays[Mesh.ARRAY_INDEX] = sand_indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(1, sand_material)

	_visual = MeshInstance3D.new()
	_visual.name = "TerrainMesh"
	_visual.mesh = mesh
	_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(_visual)


func _build_collision() -> void:
	var count := int(SIZE / COLLISION_STEP) + 1
	var half := SIZE * 0.5
	var vertices := PackedVector3Array()
	vertices.resize(count * count)
	for iz in count:
		var z := -half + float(iz) * COLLISION_STEP
		for ix in count:
			var x := -half + float(ix) * COLLISION_STEP
			vertices[iz * count + ix] = Vector3(x, height_at(x, z), z)
	var indices := PackedInt32Array()
	for iz in count - 1:
		for ix in count - 1:
			var a := iz * count + ix
			var b := a + 1
			var c := a + count
			var d := c + 1
			indices.append(a)
			indices.append(b)
			indices.append(c)
			indices.append(b)
			indices.append(d)
			indices.append(c)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var body := StaticBody3D.new()
	body.name = "TerrainBody"
	body.collision_layer = 1
	body.collision_mask = 0
	var collision := CollisionShape3D.new()
	collision.shape = mesh.create_trimesh_shape()
	body.add_child(collision)
	add_child(body)
	body.add_to_group("world")


func _build_water() -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.055, 0.145, 0.175, 0.82)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 0.08
	material.metallic = 0.22
	material.specular = 0.75
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var plane := PlaneMesh.new()
	plane.size = Vector2(5200.0, 5200.0)
	plane.subdivide_width = 2
	plane.subdivide_depth = 2
	_water = MeshInstance3D.new()
	_water.name = "BayWater"
	_water.mesh = plane
	_water.material_override = material
	_water.position = Vector3(-260.0, WATER_LEVEL, 0.0)
	_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_water)


func _scatter_trees(materials: Dictionary) -> void:
	# Trees are bucketed into 500 m tiles so the camera frustum can reject the
	# forest behind it. One MultiMesh for the whole 3 km ring forced the GPU to
	# submit every crown on every frame, and the tree line alone was over a
	# third of the visible triangles at street level.
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 911
	var chunks := {}
	var tree_count := 0
	var attempts := 0
	while tree_count < TREE_COUNT and attempts < TREE_COUNT * 8:
		attempts += 1
		var x := rng.randf_range(-1450.0, 1450.0)
		var z := rng.randf_range(-1450.0, 1450.0)
		var ring := maxf(absf(x) - _edge, absf(z) - _edge)
		if ring < TREE_MIN_RING or ring > TREE_MAX_RING:
			continue
		# Groves rather than an even sprinkle: the low-frequency mask leaves
		# open meadows and clusters the tree line where the hills rise.
		var grove := _noise.get_noise_2d(x * 1.7 + 420.0, z * 1.7 - 260.0)
		if grove < -0.28:
			continue
		var height := height_at(x, z)
		if height < WATER_LEVEL + 1.0:
			continue
		var scale := rng.randf_range(1.15, 2.1)
		var origin := Vector3(x, height, z)
		var key := Vector2i(
			int(floor((x + 1500.0) / TREE_CHUNK)),
			int(floor((z + 1500.0) / TREE_CHUNK))
		)
		if not chunks.has(key):
			chunks[key] = {"trunks": [], "lobes": [], "colors": []}
		var chunk: Dictionary = chunks[key]
		var trunks: Array = chunk["trunks"]
		var lobes: Array = chunk["lobes"]
		var colors: Array = chunk["colors"]
		trunks.append(Transform3D(
			Basis.IDENTITY.scaled(Vector3(scale, scale, scale)),
			origin + Vector3(0.0, 1.0 * scale, 0.0)
		))
		# Three overlapping crowns read as a broadleaf at distance without the
		# nine-lobe hero tree used inside the city parks. Terrain crowns are
		# fogged hillside silhouettes, so two side lobes and a taller centre
		# keep the outline while dropping two fifths of the crown triangles.
		for lobe in [
			[Vector3(0.0, 3.15, 0.0), 1.0],
			[Vector3(0.62, 2.95, 0.24), 0.76],
			[Vector3(-0.46, 3.28, -0.28), 0.72],
		]:
			var offset: Vector3 = lobe[0]
			var lobe_scale: float = float(lobe[1]) * scale
			lobes.append(Transform3D(
				Basis.IDENTITY.scaled(Vector3(
					lobe_scale * 1.15, lobe_scale * 0.82, lobe_scale
				)),
				origin + offset * scale
			))
		var tint := rng.randf_range(0.86, 1.22)
		var color := Color(0.27, 0.38, 0.21) * tint
		for lobe in 3:
			colors.append(color)
		tree_count += 1

	_trees = Node3D.new()
	_trees.name = "TerrainTrees"
	add_child(_trees)

	# Hillside trunks are a few pixels wide at the nearest verge, so a box
	# reads the same as a cylinder from the street and costs twelve triangles
	# instead of sixty. At 3,000 trees that saves roughly 144k triangles from
	# the terrain ring without touching the hero trees in the city.
	var trunk_mesh := BoxMesh.new()
	trunk_mesh.size = Vector3(0.42, 2.2, 0.42)
	var trunk_material := materials.get("trunk") as StandardMaterial3D
	if trunk_material != null:
		trunk_material = trunk_material.duplicate() as StandardMaterial3D
		trunk_material.vertex_color_use_as_albedo = true

	var canopy_mesh := SphereMesh.new()
	canopy_mesh.radius = 1.0
	canopy_mesh.height = 2.0
	# Terrain trees start outside the city verge and read as fogged hillside
	# silhouettes, so a five-sided, two-ring crown is enough; the hero park and
	# sidewalk trees keep their denser meshes. The old 6x3 crown spent roughly
	# a third of the street-level triangle budget on crowns that are never
	# closer than the city edge.
	canopy_mesh.radial_segments = 5
	canopy_mesh.rings = 2
	var canopy_material := materials.get("canopy") as StandardMaterial3D
	if canopy_material != null:
		canopy_material = canopy_material.duplicate() as StandardMaterial3D
		canopy_material.vertex_color_use_as_albedo = true

	for raw_key in chunks:
		var key: Vector2i = raw_key
		var chunk: Dictionary = chunks[key]
		var suffix := "%d_%d" % [key.x, key.y]
		var trunk_transforms: Array[Transform3D] = []
		for raw in chunk["trunks"]:
			trunk_transforms.append(raw as Transform3D)
		_trees.add_child(_make_multimesh(
			trunk_transforms, trunk_mesh, trunk_material,
			"TerrainTrunks_" + suffix, false
		))
		var lobe_transforms: Array[Transform3D] = []
		var lobe_colors: Array[Color] = []
		for raw in chunk["lobes"]:
			lobe_transforms.append(raw as Transform3D)
		for raw in chunk["colors"]:
			lobe_colors.append(raw as Color)
		_trees.add_child(_make_multimesh(
			lobe_transforms, canopy_mesh, canopy_material,
			"TerrainCanopies_" + suffix, false, lobe_colors
		))


func _make_multimesh(
	transforms: Array[Transform3D],
	mesh: Mesh,
	material: Material,
	node_name: String,
	cast_shadow := true,
	colors: Array[Color] = []
) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for index in transforms.size():
		multimesh.set_instance_transform(index, transforms[index])
		multimesh.set_instance_color(
			index, colors[index] if index < colors.size() else Color.WHITE
		)
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multimesh
	instance.material_override = material
	instance.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if cast_shadow
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	return instance
