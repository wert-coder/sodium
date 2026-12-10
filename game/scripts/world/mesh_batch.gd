class_name MeshBatch
extends RefCounted
## Builds one ArrayMesh from many small mesh instances so a group of props
## costs one draw call instead of one per primitive.
##
## Entries are dictionaries with `mesh`, `transform`, and optional `color`.
## When `vertex_color` is true the material colour of every entry is baked into
## a vertex-colour array, which lets unrelated props share one material. When it
## is false, UVs and the original material are kept for textured batches.
##
## [method build] keeps the transform and copy work in C++, but each entry still
## costs one append call. Keep batch entry counts modest: several hundred props
## fit comfortably inside a streamed cell's attach budget; thousands do not.

static func build(entries: Array, vertex_color: bool) -> ArrayMesh:
	# Welding is transform-heavy, and doing it vertex by vertex in GDScript
	# cost close to 10 ms per streamed cell. SurfaceTool.append_from runs that
	# copy and transform in C++; only the per-entry colour runs are recorded
	# here. Each source surface contributes exactly its own vertex count, so
	# the run lengths come from a small per-mesh cache.
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var vertex_counts := {}
	var color_runs: Array = []
	for raw in entries:
		var entry: Dictionary = raw
		var mesh: Mesh = entry.get("mesh")
		if mesh == null:
			continue
		var transform: Transform3D = entry.get("transform", Transform3D.IDENTITY)
		var color: Color = entry.get("color", Color.WHITE)
		for surface in mesh.get_surface_count():
			var key := Vector2i(mesh.get_instance_id() & 0x7FFFFFFF, surface)
			var count := int(vertex_counts.get(key, -1))
			if count < 0:
				var source := mesh.surface_get_arrays(surface)
				count = (source[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
				vertex_counts[key] = count
			if count == 0:
				continue
			tool.append_from(mesh, surface, transform)
			color_runs.append([color, count])

	var arrays := tool.commit_to_arrays()
	if vertex_color:
		var colors := PackedColorArray()
		for run in color_runs:
			var chunk := PackedColorArray()
			chunk.resize(int(run[1]))
			chunk.fill(run[0] as Color)
			colors.append_array(chunk)
		arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Like [method build], but each entry names one surface of its mesh. This lets
## a multi-material model be split into material groups and welded back into a
## few meshes without losing per-surface transforms or colours.
static func build_surfaces(entries: Array, vertex_color: bool) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for raw in entries:
		var entry: Dictionary = raw
		var mesh: Mesh = entry.get("mesh")
		if mesh == null:
			continue
		var surface := int(entry.get("surface", 0))
		if surface < 0 or surface >= mesh.get_surface_count():
			continue
		var transform: Transform3D = entry.get("transform", Transform3D.IDENTITY)
		var color: Color = entry.get("color", Color.WHITE)
		var normal_basis := transform.basis.inverse().transposed()
		var arrays := mesh.surface_get_arrays(surface)
		var source_vertices = arrays[Mesh.ARRAY_VERTEX]
		if source_vertices == null or source_vertices.is_empty():
			continue
		var base_index := vertices.size()
		var source_normals = arrays[Mesh.ARRAY_NORMAL]
		var source_uvs = arrays[Mesh.ARRAY_TEX_UV]
		var source_colors = arrays[Mesh.ARRAY_COLOR]
		for index in source_vertices.size():
			vertices.append(transform * source_vertices[index])
			if source_normals != null and not source_normals.is_empty():
				normals.append(
					(normal_basis * source_normals[index]).normalized()
				)
			else:
				normals.append(Vector3.UP)
			uvs.append(
				source_uvs[index]
				if source_uvs != null and index < source_uvs.size()
				else Vector2.ZERO
			)
			var baked_color := color
			if source_colors != null and index < source_colors.size():
				baked_color *= source_colors[index]
			colors.append(baked_color)
		var source_indices = arrays[Mesh.ARRAY_INDEX]
		if source_indices == null or source_indices.is_empty():
			for index in source_vertices.size():
				indices.append(base_index + index)
		else:
			for index in source_indices:
				indices.append(base_index + index)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	if vertex_color:
		arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Collects direct MeshInstance3D descendants of `root`, applying each node's
## transform relative to the root. Returns entries ready for [method build].
static func entries_from(root: Node3D, color_override: Color = Color.WHITE) -> Array:
	var entries: Array = []
	for raw in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := raw as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		if not mesh_instance.is_visible_in_tree():
			continue
		var transform := _relative_transform(mesh_instance, root)
		var color := color_override
		if color == Color.WHITE:
			var material := mesh_instance.material_override
			if material is BaseMaterial3D:
				var base := material as BaseMaterial3D
				# Alpha carries emissive strength for the shared kit shader.
				# Opaque props leave it at zero so they never glow.
				var glow := 0.0
				if base.emission_enabled:
					glow = clampf(base.emission_energy_multiplier * 0.55, 0.0, 1.0)
				color = Color(
					base.albedo_color.r, base.albedo_color.g,
					base.albedo_color.b, glow
				)
		entries.append({
			"mesh": mesh_instance.mesh,
			"transform": transform,
			"color": color,
			"material": _active_material(mesh_instance),
			"shadow": mesh_instance.cast_shadow,
			"node": mesh_instance,
		})
	return entries


## Merges a static prop's one-surface meshes by material and shadow setting.
## Materials, emission, and texture UVs are preserved exactly, so this is safe
## for small hand-authored set dressing such as a safehouse frontage.
static func batch_by_material(root: Node3D, batch_prefix := "Batch") -> int:
	var groups := {}
	for raw in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := raw as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		if not mesh_instance.is_visible_in_tree():
			continue
		if mesh_instance.mesh.get_surface_count() != 1:
			continue
		var material := _active_material(mesh_instance)
		if material == null:
			continue
		var key := "%s|%d" % [str(material.get_instance_id()), mesh_instance.cast_shadow]
		if not groups.has(key):
			groups[key] = {
				"material": material,
				"shadow": mesh_instance.cast_shadow,
				"entries": [],
			}
		var group: Dictionary = groups[key]
		(group["entries"] as Array).append({
			"mesh": mesh_instance.mesh,
			"transform": _relative_transform(mesh_instance, root),
			"color": Color.WHITE,
			"node": mesh_instance,
		})
	var merged := 0
	for key in groups:
		var group: Dictionary = groups[key]
		var entries: Array = group["entries"]
		if entries.size() < 2:
			continue
		var mesh := build(entries, false)
		if mesh.get_surface_count() == 0:
			continue
		var batch := MeshInstance3D.new()
		batch.name = "%s%d" % [batch_prefix, merged]
		batch.mesh = mesh
		batch.material_override = group["material"]
		batch.cast_shadow = group["shadow"]
		root.add_child(batch)
		for entry in entries:
			var node: Node = entry["node"]
			if node.get_parent() != null:
				node.get_parent().remove_child(node)
			node.queue_free()
		merged += 1
	return merged


static func _relative_transform(node: Node3D, root: Node) -> Transform3D:
	var transform := Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != root:
		if current is Node3D:
			transform = (current as Node3D).transform * transform
		current = current.get_parent()
	return transform


static func _active_material(mesh_instance: MeshInstance3D) -> Material:
	var material := mesh_instance.material_override
	if material == null and mesh_instance.mesh.get_surface_count() > 0:
		material = mesh_instance.get_active_material(0)
	return material


## Shared opaque/emissive material for vertex-coloured merges. Alpha in the
## baked colour array carries emissive strength, so lamps and reflective kit
## still glow while matte props stay dark.
static var _vertex_color_material: ShaderMaterial = null
const VERTEX_COLOR_SHADER := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.62;
	METALLIC = 0.18;
	EMISSION = COLOR.rgb * COLOR.a;
}
"""


static func vertex_color_material() -> ShaderMaterial:
	if _vertex_color_material == null:
		var shader := Shader.new()
		shader.code = VERTEX_COLOR_SHADER
		_vertex_color_material = ShaderMaterial.new()
		_vertex_color_material.shader = shader
	return _vertex_color_material


## Merges every visible MeshInstance3D below `root` into one textured surface
## and removes the originals. Use when the source meshes carry identical
## imported materials but the importer duplicated them per node, so
## [method batch_by_material] cannot group them. UVs and the first mesh's
## material are preserved.
static func merge_textured(
	root: Node3D,
	batch_name := "MergedTextured",
	material_override: Material = null
) -> MeshInstance3D:
	var entries := entries_from(root)
	if entries.is_empty():
		return null
	var material := material_override
	if material == null:
		material = entries[0].get("material") as Material
	if material == null:
		return null
	var mesh := build(entries, false)
	if mesh.get_surface_count() == 0:
		return null
	for raw in root.find_children("*", "MeshInstance3D", true, false):
		var node := raw as MeshInstance3D
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		node.queue_free()
	var batch := MeshInstance3D.new()
	batch.name = batch_name
	batch.mesh = mesh
	batch.material_override = material
	root.add_child(batch)
	return batch


## Merges every visible MeshInstance3D below `root` into one vertex-coloured
## surface and removes the originals. Intended for small static clusters such
## as a car's lamps and driver bust; animated parts must be merged separately.
static func merge_vertex_colored(
	root: Node3D,
	batch_name := "MergedBatch"
) -> MeshInstance3D:
	var entries := entries_from(root)
	if entries.is_empty():
		return null
	var mesh := build(entries, true)
	if mesh.get_surface_count() == 0:
		return null
	for raw in root.find_children("*", "MeshInstance3D", true, false):
		var node := raw as MeshInstance3D
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		node.queue_free()
	var batch := MeshInstance3D.new()
	batch.name = batch_name
	batch.mesh = mesh
	batch.material_override = vertex_color_material()
	root.add_child(batch)
	return batch

