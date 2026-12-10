class_name WorldMaterials
extends RefCounted
## Shared PBR surface library for the city.
##
## Materials are created once and reused across every streamed cell. World-space
## triplanar mapping keeps texel density consistent on boxes of any size, so a
## 3000 m ground plane and a 0.3 m curb share the same asphalt and concrete
## textures without per-mesh UV work.

const ASPHALT_COLOR := preload(
	"res://assets/third_party/ambientcg/asphalt031_1k/Asphalt031_1K-JPG_Color.jpg"
)
const ASPHALT_NORMAL := preload(
	"res://assets/third_party/ambientcg/asphalt031_1k/Asphalt031_1K-JPG_NormalGL.jpg"
)
const ASPHALT_ROUGHNESS := preload(
	"res://assets/third_party/ambientcg/asphalt031_1k/Asphalt031_1K-JPG_Roughness.jpg"
)
const CONCRETE_COLOR := preload(
	"res://assets/third_party/ambientcg/concrete042a_1k/Concrete042A_1K-JPG_Color.jpg"
)
const CONCRETE_NORMAL := preload(
	"res://assets/third_party/ambientcg/concrete042a_1k/Concrete042A_1K-JPG_NormalGL.jpg"
)
const CONCRETE_ROUGHNESS := preload(
	"res://assets/third_party/ambientcg/concrete042a_1k/Concrete042A_1K-JPG_Roughness.jpg"
)
## Weathered red brick for low-rise commercial and residential frontages. The
## 1K scan carries its own colour variation, so the batch only needs a neutral
## tint and world-space triplanar mapping.
const BRICK_COLOR := preload(
	"res://assets/third_party/ambientcg/bricks097_1k/Bricks097_1K-JPG_Color.jpg"
)
const BRICK_NORMAL := preload(
	"res://assets/third_party/ambientcg/bricks097_1k/Bricks097_1K-JPG_NormalGL.jpg"
)
const BRICK_ROUGHNESS := preload(
	"res://assets/third_party/ambientcg/bricks097_1k/Bricks097_1K-JPG_Roughness.jpg"
)
const GRASS_COLOR := preload(
	"res://assets/third_party/ambientcg/grass004_1k/Grass004_1K-JPG_Color.jpg"
)
const GRASS_NORMAL := preload(
	"res://assets/third_party/ambientcg/grass004_1k/Grass004_1K-JPG_NormalGL.jpg"
)
const GRASS_ROUGHNESS := preload(
	"res://assets/third_party/ambientcg/grass004_1k/Grass004_1K-JPG_Roughness.jpg"
)
const SAND_COLOR := preload(
	"res://assets/third_party/ambientcg/ground054_1k/Ground054_1K-JPG_Color.jpg"
)
const SAND_NORMAL := preload(
	"res://assets/third_party/ambientcg/ground054_1k/Ground054_1K-JPG_NormalGL.jpg"
)
const SAND_ROUGHNESS := preload(
	"res://assets/third_party/ambientcg/ground054_1k/Ground054_1K-JPG_Roughness.jpg"
)

const ASPHALT_TILE := 0.34
const CONCRETE_TILE := 0.22
const FACADE_TILE := 0.22
## One brick tile spans about 2.8 m, putting the scan's courses near real
## 0.20 m brick height at gameplay distance.
const BRICK_TILE := 0.36

## Street surfaces register here so the weather director can darken and slick
## them without rebuilding shared materials or per-cell overrides. WeakRefs keep
## a test process that instantiates several cities from leaking old materials.
static var _wet_refs: Array[WeakRef] = []
## Last value handed to apply_wetness. Streamed cells read it when deciding
## whether a puddle MultiMesh should be drawn.
static var current_wetness := 0.0


## PBR floor/wall materials keyed exactly like the old flat-colour library.
static func build() -> Dictionary:
	var materials := {}
	materials["asphalt"] = _surfaced(
		ASPHALT_COLOR,
		ASPHALT_NORMAL,
		ASPHALT_ROUGHNESS,
		Color(0.46, 0.48, 0.52),
		0.94,
		0.0,
		ASPHALT_TILE
	)
	materials["sidewalk"] = _surfaced(
		CONCRETE_COLOR,
		CONCRETE_NORMAL,
		CONCRETE_ROUGHNESS,
		Color(0.82, 0.82, 0.80),
		0.92,
		0.0,
		CONCRETE_TILE
	)
	materials["curb"] = _surfaced(
		CONCRETE_COLOR,
		CONCRETE_NORMAL,
		CONCRETE_ROUGHNESS,
		Color(0.92, 0.92, 0.88),
		0.90,
		0.0,
		CONCRETE_TILE * 1.6
	)
	materials["plaza"] = _surfaced(
		CONCRETE_COLOR,
		CONCRETE_NORMAL,
		CONCRETE_ROUGHNESS,
		Color(0.74, 0.71, 0.66),
		0.92,
		0.0,
		CONCRETE_TILE * 0.72
	)
	materials["path"] = _surfaced(
		CONCRETE_COLOR,
		CONCRETE_NORMAL,
		CONCRETE_ROUGHNESS,
		Color(0.86, 0.82, 0.74),
		0.93,
		0.0,
		CONCRETE_TILE * 0.9
	)
	# Terrain outside the city footprint. The grass is a 1K lawn scan; the
	# shoreline uses a separate beach scan so the waterline does not look like
	# painted asphalt. Both are triplanar so the heightfield needs no UVs.
	materials["grass"] = _surfaced(
		GRASS_COLOR,
		GRASS_NORMAL,
		GRASS_ROUGHNESS,
		Color(0.80, 0.86, 0.66),
		1.0,
		0.0,
		0.15
	)
	materials["grass"].normal_scale = 0.20
	materials["sand"] = _surfaced(
		SAND_COLOR,
		SAND_NORMAL,
		SAND_ROUGHNESS,
		Color(0.86, 0.80, 0.66),
		0.98,
		0.0,
		0.16
	)
	# Belt courses, corner quoins, and sills. A darker stone than the curb so
	# the facade relief reads without turning the tower into a white stripe.
	materials["trim"] = _surfaced(
		CONCRETE_COLOR,
		CONCRETE_NORMAL,
		CONCRETE_ROUGHNESS,
		Color(0.80, 0.79, 0.74),
		0.90,
		0.0,
		CONCRETE_TILE * 1.4
	)
	# Rain puddles. A dark, almost mirror-flat water surface with just enough
	# asphalt normal detail to break the reflection. Water is dielectric, so the
	# specular reflection stays bright even when the albedo is nearly black.
	# Clearcoat is deliberately omitted: at street scale it doubled the shading
	# cost of every wet cell for a highlight the metallic response already sells.
	var puddle := StandardMaterial3D.new()
	puddle.albedo_color = Color(0.025, 0.035, 0.045)
	puddle.roughness = 0.045
	puddle.metallic = 0.28
	puddle.metallic_specular = 1.0
	puddle.normal_enabled = true
	puddle.normal_texture = ASPHALT_NORMAL
	puddle.normal_scale = 0.035
	_configure_triplanar(puddle, 0.8)
	materials["puddle"] = puddle
	return materials


## Building cladding: keeps the district tint but adds concrete relief and a
## non-uniform roughness break-up so towers no longer read as flat boxes.
static func facade(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.90
	material.metallic = 0.0
	material.normal_enabled = true
	material.normal_texture = CONCRETE_NORMAL
	material.normal_scale = 0.28
	_configure_triplanar(material, FACADE_TILE)
	return material


static func roof(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.86
	material.metallic = 0.04
	material.normal_enabled = true
	material.normal_texture = CONCRETE_NORMAL
	material.normal_scale = 0.24
	_configure_triplanar(material, FACADE_TILE * 1.4)
	return material


static func _surfaced(
	color_texture: Texture2D,
	normal_texture: Texture2D,
	roughness_texture: Texture2D,
	tint: Color,
	roughness: float,
	metallic: float,
	tile_scale: float
) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = color_texture
	material.albedo_color = tint
	material.roughness = roughness
	material.metallic = metallic
	material.normal_enabled = true
	material.normal_texture = normal_texture
	# A 1K scan multiplied by a low roughness value was producing bright
	# sub-pixel glints on every paving stone. Keep the albedo and normal detail,
	# but author a matte roughness so dry streets read as stone, not chrome.
	material.normal_scale = 0.18
	_configure_triplanar(material, tile_scale)
	material.set_meta("base_roughness", material.roughness)
	material.set_meta("base_metallic", material.metallic)
	material.set_meta("base_albedo", material.albedo_color)
	_wet_refs.append(weakref(material))
	return material


## Applies accumulated rain to every registered street surface. Values are
## absolute, so repeated calls are idempotent and dry weather restores the
## authored look exactly.
static func apply_wetness(amount: float) -> void:
	var wet := clampf(amount, 0.0, 1.0)
	current_wetness = wet
	var live: Array[WeakRef] = []
	for ref in _wet_refs:
		var material := ref.get_ref() as StandardMaterial3D
		if material == null:
			continue
		live.append(ref)
		var base_roughness := float(material.get_meta("base_roughness", material.roughness))
		var base_metallic := float(material.get_meta("base_metallic", material.metallic))
		var base_color: Color = material.get_meta("base_albedo", material.albedo_color)
		material.roughness = lerpf(base_roughness, base_roughness * 0.32, wet)
		material.metallic = lerpf(base_metallic, minf(0.55, base_metallic + 0.22), wet)
		material.albedo_color = base_color * lerpf(1.0, 0.82, wet)
	_wet_refs = live


static func _configure_triplanar(material: StandardMaterial3D, tile_scale: float) -> void:
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE * tile_scale
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
