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
	"res://assets/third_party/ambientcg/concrete049_1k/Concrete049_1K-JPG_Color.jpg"
)
const CONCRETE_NORMAL := preload(
	"res://assets/third_party/ambientcg/concrete049_1k/Concrete049_1K-JPG_NormalGL.jpg"
)
const CONCRETE_ROUGHNESS := preload(
	"res://assets/third_party/ambientcg/concrete049_1k/Concrete049_1K-JPG_Roughness.jpg"
)

const ASPHALT_TILE := 0.34
const CONCRETE_TILE := 0.42
const FACADE_TILE := 0.22

## Street surfaces register here so the weather director can darken and slick
## them without rebuilding shared materials or per-cell overrides. WeakRefs keep
## a test process that instantiates several cities from leaking old materials.
static var _wet_refs: Array[WeakRef] = []


## PBR floor/wall materials keyed exactly like the old flat-colour library.
static func build() -> Dictionary:
	var materials := {}
	materials["asphalt"] = _surfaced(
		ASPHALT_COLOR,
		ASPHALT_NORMAL,
		ASPHALT_ROUGHNESS,
		Color(0.46, 0.48, 0.52),
		0.82,
		0.0,
		ASPHALT_TILE
	)
	materials["sidewalk"] = _surfaced(
		CONCRETE_COLOR,
		CONCRETE_NORMAL,
		CONCRETE_ROUGHNESS,
		Color(0.58, 0.59, 0.58),
		0.88,
		0.0,
		CONCRETE_TILE
	)
	materials["curb"] = _surfaced(
		CONCRETE_COLOR,
		CONCRETE_NORMAL,
		CONCRETE_ROUGHNESS,
		Color(0.66, 0.66, 0.62),
		0.82,
		0.0,
		CONCRETE_TILE * 1.6
	)
	materials["plaza"] = _surfaced(
		CONCRETE_COLOR,
		CONCRETE_NORMAL,
		CONCRETE_ROUGHNESS,
		Color(0.52, 0.50, 0.46),
		0.84,
		0.0,
		CONCRETE_TILE * 0.72
	)
	materials["path"] = _surfaced(
		CONCRETE_COLOR,
		CONCRETE_NORMAL,
		CONCRETE_ROUGHNESS,
		Color(0.62, 0.59, 0.52),
		0.86,
		0.0,
		CONCRETE_TILE * 0.9
	)
	# Belt courses, corner quoins, and sills. A darker stone than the curb so
	# the facade relief reads without turning the tower into a white stripe.
	materials["trim"] = _surfaced(
		CONCRETE_COLOR,
		CONCRETE_NORMAL,
		CONCRETE_ROUGHNESS,
		Color(0.54, 0.53, 0.49),
		0.82,
		0.0,
		CONCRETE_TILE * 1.4
	)
	return materials


## Building cladding: keeps the district tint but adds concrete relief and a
## non-uniform roughness break-up so towers no longer read as flat boxes.
static func facade(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.82
	material.metallic = 0.02
	material.normal_enabled = true
	material.normal_texture = CONCRETE_NORMAL
	material.normal_scale = 0.45
	material.roughness_texture = CONCRETE_ROUGHNESS
	material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	_configure_triplanar(material, FACADE_TILE)
	return material


static func roof(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.74
	material.metallic = 0.18
	material.normal_enabled = true
	material.normal_texture = CONCRETE_NORMAL
	material.normal_scale = 0.3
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
	material.normal_scale = 0.65
	material.roughness_texture = roughness_texture
	material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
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
