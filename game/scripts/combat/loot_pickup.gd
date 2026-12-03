class_name LootPickup
extends Node3D
## A dropped police sidearm or box of rounds that the player can walk over.
##
## The pickup is deliberately physics-free: one proximity check per frame
## against the player is cheaper and more reliable than an Area3D on every
## downed officer. It emits no signals of its own; the firearm controller owns
## ammo state, and the toast belongs to the shared game state.

enum Kind { AMMO, PISTOL }

const AMMO_AMOUNT := 12
const PISTOL_AMOUNT := 24
const PICKUP_RADIUS := 1.8
const LIFETIME := 45.0
const BOB_HEIGHT := 0.055
const BOB_SPEED := 2.6

var kind := Kind.AMMO
var amount := AMMO_AMOUNT
var collected := false

var _age := 0.0
var _bob_phase := 0.0
var _spin := 1.8
var _visual: Node3D = null
var _label: Label3D = null


func setup(new_kind: int, seed_value := 0) -> void:
	kind = new_kind
	amount = PISTOL_AMOUNT if kind == Kind.PISTOL else AMMO_AMOUNT
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	_bob_phase = rng.randf_range(0.0, TAU)
	_spin = rng.randf_range(1.2, 2.4)


func _ready() -> void:
	add_to_group("loot")
	_build_visual()


func _process(delta: float) -> void:
	if collected:
		return
	_age += delta
	if _age >= LIFETIME:
		queue_free()
		return
	if _visual != null:
		_visual.rotation.y += _spin * delta
		_visual.position.y = 0.06 + sin(_age * BOB_SPEED + _bob_phase) * BOB_HEIGHT
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player != null and global_position.distance_to(player.global_position) <= PICKUP_RADIUS:
		collect(player)


## Applies the loot to a player and removes the pickup. Returns true when the
## player had a firearm and the ammo was actually transferred.
func collect(player: Node3D) -> bool:
	if collected or player == null:
		return false
	var firearm := player.get_node_or_null("Firearm") as FirearmController
	if firearm == null:
		return false
	var added := firearm.add_reserve(amount)
	if added <= 0:
		return false

	collected = true
	if kind == Kind.PISTOL:
		firearm.set_armed(true)
		GameState.show_toast("Police pistol — %d rounds" % added)
	else:
		GameState.show_toast("Pistol ammo +%d" % added)
	Sfx.play("ui_confirm", -6.0, 1.05)
	queue_free()
	return true


func _build_visual() -> void:
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)

	var accent := Color("#F5C451") if kind == Kind.AMMO else Color("#6FE3C1")
	var beam_material := StandardMaterial3D.new()
	beam_material.albedo_color = Color(accent.r, accent.g, accent.b, 0.16)
	beam_material.emission_enabled = true
	beam_material.emission = accent
	beam_material.emission_energy_multiplier = 1.6
	beam_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var beam := MeshInstance3D.new()
	var beam_mesh := CylinderMesh.new()
	beam_mesh.top_radius = 0.20
	beam_mesh.bottom_radius = 0.30
	beam_mesh.height = 1.05
	beam.mesh = beam_mesh
	beam.material_override = beam_material
	beam.position.y = 0.55
	_visual.add_child(beam)

	var ring_material := StandardMaterial3D.new()
	ring_material.albedo_color = accent
	ring_material.emission_enabled = true
	ring_material.emission = accent
	ring_material.emission_energy_multiplier = 2.4
	ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var ring := MeshInstance3D.new()
	var ring_mesh := CylinderMesh.new()
	ring_mesh.top_radius = 0.34
	ring_mesh.bottom_radius = 0.34
	ring_mesh.height = 0.025
	ring.mesh = ring_mesh
	ring.material_override = ring_material
	ring.position.y = 0.015
	_visual.add_child(ring)

	var light := OmniLight3D.new()
	light.light_color = accent
	light.light_energy = 0.9
	light.omni_range = 2.6
	light.shadow_enabled = false
	light.position.y = 0.45
	_visual.add_child(light)

	if kind == Kind.PISTOL:
		_build_pistol_model()
	else:
		_build_ammo_model()

	_label = Label3D.new()
	_label.text = "POLICE PISTOL" if kind == Kind.PISTOL else "PISTOL AMMO"
	_label.font_size = 26
	_label.pixel_size = 0.0035
	_label.outline_size = 7
	_label.modulate = accent
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.position.y = 0.78
	_visual.add_child(_label)


func _build_pistol_model() -> void:
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.22, 0.24, 0.28)
	metal.metallic = 0.7
	metal.roughness = 0.3

	var slide := MeshInstance3D.new()
	var slide_mesh := BoxMesh.new()
	slide_mesh.size = Vector3(0.09, 0.09, 0.30)
	slide.mesh = slide_mesh
	slide.material_override = metal
	slide.position = Vector3(0.0, 0.20, -0.03)
	_visual.add_child(slide)

	var grip_material := StandardMaterial3D.new()
	grip_material.albedo_color = Color(0.08, 0.07, 0.07)
	grip_material.roughness = 0.9
	var grip := MeshInstance3D.new()
	var grip_mesh := BoxMesh.new()
	grip_mesh.size = Vector3(0.07, 0.17, 0.10)
	grip.mesh = grip_mesh
	grip.material_override = grip_material
	grip.position = Vector3(0.0, 0.08, 0.10)
	grip.rotation.x = -0.24
	_visual.add_child(grip)

	var sight := MeshInstance3D.new()
	var sight_mesh := BoxMesh.new()
	sight_mesh.size = Vector3(0.018, 0.02, 0.03)
	sight.mesh = sight_mesh
	var sight_material := StandardMaterial3D.new()
	sight_material.albedo_color = Color("#6FE3C1")
	sight_material.emission_enabled = true
	sight_material.emission = Color("#6FE3C1")
	sight_material.emission_energy_multiplier = 2.0
	sight.material_override = sight_material
	sight.position = Vector3(0.0, 0.258, -0.16)
	_visual.add_child(sight)


func _build_ammo_model() -> void:
	var crate_material := StandardMaterial3D.new()
	crate_material.albedo_color = Color(0.17, 0.23, 0.18)
	crate_material.roughness = 0.8

	var crate := MeshInstance3D.new()
	var crate_mesh := BoxMesh.new()
	crate_mesh.size = Vector3(0.28, 0.16, 0.20)
	crate.mesh = crate_mesh
	crate.material_override = crate_material
	crate.position.y = 0.17
	_visual.add_child(crate)

	var band_material := StandardMaterial3D.new()
	band_material.albedo_color = Color("#C9A24A")
	band_material.metallic = 0.5
	band_material.roughness = 0.4
	var band := MeshInstance3D.new()
	var band_mesh := BoxMesh.new()
	band_mesh.size = Vector3(0.29, 0.035, 0.21)
	band.mesh = band_mesh
	band.material_override = band_material
	band.position.y = 0.20
	_visual.add_child(band)

	for index in 3:
		var round_material := StandardMaterial3D.new()
		round_material.albedo_color = Color("#D8B45C")
		round_material.metallic = 0.75
		round_material.roughness = 0.25
		var round := MeshInstance3D.new()
		var round_mesh := CylinderMesh.new()
		round_mesh.top_radius = 0.018
		round_mesh.bottom_radius = 0.018
		round_mesh.height = 0.12
		round.mesh = round_mesh
		round.material_override = round_material
		round.position = Vector3(-0.07 + index * 0.07, 0.32, 0.0)
		_visual.add_child(round)
