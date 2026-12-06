class_name PlayerRig
extends Node
## Realistic body layer for the player.
##
## The original articulated greybox stays in the scene as a hidden animation
## proxy: the smoke suite asserts its named pivots, and [CharacterMotion] plus
## [PunchAnimator] keep posing it. This node renders the shared CC0 walker on
## top, plays speed-matched locomotion, and maps the punch/guard/hold targets
## onto the walker's upper-arm bones so combat still reads on the real body.

const BODY_LOD1 := preload(
	"res://assets/third_party/tevy/casual_walker/lod1.glb"
)
const WALK_CLIP := "walk"
const IDLE_CLIP := "idle"
const WALK_CYCLE_SPEED := 3.3
const ARM_BLEND_RATE := 12.0
const REST_ARM_X := 0.08
## Forward spine lean at a full sprint, and the backward flinch when hit.
const RUN_LEAN := 0.13
const HIT_LEAN := -0.16
## The body pitches most of the way to horizontal during the death hold.
const DEATH_FALL_ANGLE := 1.32

@onready var player: PlayerController = get_parent() as PlayerController
@onready var punch: PunchAnimator = get_node_or_null("../PunchAnimator") as PunchAnimator
@onready var melee: MeleeController = get_node_or_null("../Melee") as MeleeController

var _visual: Node3D = null
var _model: Node3D = null
var _skeleton: Skeleton3D = null
var _anim: AnimationPlayer = null
var _state := CharacterAnimState.new()
var _clip := ""
var _arm_blend := 0.0
var _bone_indices := {}
var _bone_x_axes := {}
var _bone_up_axes := {}
var _walk_offset := 0.37
var _seated := false
var _seat_blend := 0.0


func _ready() -> void:
	process_priority = 100
	if player == null:
		return
	_visual = player.get_node_or_null("Visual") as Node3D
	if _visual == null:
		return
	for proxy_mesh in _visual.find_children("*", "MeshInstance3D", true, false):
		# Weapon props attach under the same hand as the proxy rig, after this
		# node's children are ready. Marked props belong to the rendered view,
		# not the greybox, so they must survive the proxy hide.
		if _under_visible_prop(proxy_mesh):
			continue
		(proxy_mesh as MeshInstance3D).visible = false
	_build_body()


func _under_visible_prop(node: Node) -> bool:
	var current := node.get_parent()
	while current != null and current != _visual:
		if current.is_in_group("player_visible_props"):
			return true
		current = current.get_parent()
	return false


func _build_body() -> void:
	_model = BODY_LOD1.instantiate() as Node3D
	if _model == null:
		return
	_model.name = "PlayerBody"
	# Source faces +Z; the controller's visual faces -Z.
	_model.rotation.y = PI
	_visual.add_child(_model)
	_tint_body()
	_skeleton = _model.find_child("Skeleton3D", true, false) as Skeleton3D
	_anim = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _skeleton != null:
		_cache_arm_bones()
	if _anim != null:
		_anim.play(IDLE_CLIP, 0.0)
		_anim.seek(_walk_offset * 5.03, true)


func _tint_body() -> void:
	var tint := Color(0.88, 0.98, 1.0)
	for node in _model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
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


func set_seated(value: bool) -> void:
	_seated = value


func _cache_arm_bones() -> void:
	for bone_name in [
		"upperarm_L", "upperarm_R", "forearm_L", "forearm_R",
		"thigh_L", "thigh_R", "calf_L", "calf_R", "spine", "foot_L", "foot_R",
	]:
		var index := _skeleton.find_bone(bone_name)
		if index < 0:
			continue
		_bone_indices[bone_name] = index
		var rest := _skeleton.get_bone_global_rest(index).basis
		_bone_x_axes[bone_name] = (rest.inverse() * Vector3.RIGHT).normalized()
		_bone_up_axes[bone_name] = (rest.inverse() * Vector3.UP).normalized()


func _process(delta: float) -> void:
	if player == null or _anim == null or _skeleton == null:
		return
	if player.in_vehicle:
		return

	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	var grounded := player.is_on_floor()
	_state.update(delta, speed, _is_aiming(), _is_hit(), player.dead)

	var moving := grounded and _state.is_moving() and not player.dead
	var clip := WALK_CLIP if moving else IDLE_CLIP
	if player.dead:
		# Freeze the body in the last locomotion pose; the death blend pitches
		# it onto the ground while the timer runs.
		if _clip != IDLE_CLIP:
			_clip = IDLE_CLIP
			_anim.play(IDLE_CLIP, 0.12)
		_anim.speed_scale = 0.0
	elif clip != _clip:
		_clip = clip
		_anim.play(clip, 0.20)
		_anim.seek(
			_walk_offset * (1.03 if clip == WALK_CLIP else 5.03),
			true
		)
	if not player.dead:
		_anim.speed_scale = (
			CharacterAnimState.speed_scale(
				speed, WALK_CYCLE_SPEED, 0.72, 2.2
			)
			if moving
			else 1.0
		)

	_apply_locomotion_pose()
	_apply_combat_arms(delta)
	_apply_seated_pose(delta)
	_apply_death_pose()


func _is_aiming() -> bool:
	if player.firearm != null and player.firearm.is_armed():
		return true
	return melee != null and (melee.is_blocking() or melee.is_holding())


func _is_hit() -> bool:
	if melee != null and melee.is_staggered():
		return true
	return float(player.get("_knockback_time")) > 0.0


## Run and impact weight are added to the spine after the clip has posed the
## skeleton, so they survive locomotion changes without fighting the clip.
func _apply_locomotion_pose() -> void:
	var lean := RUN_LEAN * _state.run_blend + HIT_LEAN * _state.hit_blend
	if absf(lean) <= 0.0005:
		return
	_pose_bone("spine", lean)


func _apply_death_pose() -> void:
	if _model == null:
		return
	_model.rotation.x = DEATH_FALL_ANGLE * _state.death_blend


## Read helpers for the acceptance suite and the debug overlay.
func animation_state_name() -> String:
	return _state.state_name()


func animation_locomotion_name() -> String:
	return _state.locomotion_name()


func animation_speed_scale() -> float:
	return _anim.speed_scale if _anim != null else 1.0


## Bench rest bends the hips and knees and leans the spine slightly forward.
## Applied after the locomotion clip each frame so the animation cannot pull the
## legs back out from under the seated pose.
func _apply_seated_pose(delta: float) -> void:
	_seat_blend = move_toward(_seat_blend, 1.0 if _seated else 0.0, delta * 6.0)
	if _seat_blend <= 0.001:
		return
	_pose_bone("thigh_L", -1.42 * _seat_blend)
	_pose_bone("thigh_R", -1.42 * _seat_blend)
	_pose_bone("calf_L", 1.50 * _seat_blend)
	_pose_bone("calf_R", 1.50 * _seat_blend)
	_pose_bone("foot_L", -0.16 * _seat_blend)
	_pose_bone("foot_R", -0.16 * _seat_blend)
	_pose_bone("spine", 0.10 * _seat_blend)


func _pose_bone(bone_name: String, angle: float) -> void:
	if _skeleton == null or not _bone_indices.has(bone_name):
		return
	var index: int = _bone_indices[bone_name]
	var axis: Vector3 = _bone_x_axes.get(bone_name, Vector3.RIGHT)
	var current := _skeleton.get_bone_pose_rotation(index)
	_skeleton.set_bone_pose_rotation(index, current * Quaternion(axis, angle))


## The punch animator owns the authoritative combat pose. Its X angle is the
## shoulder pitch and its Y angle is the hook/cross sweep; both are added to the
## walker's animated upper-arm pose, then blended out when combat ends.
func _apply_combat_arms(delta: float) -> void:
	var combat := false
	if melee != null:
		combat = (
			melee.is_attacking()
			or melee.is_blocking()
			or melee.is_holding()
			or melee.is_staggered()
		)
	if player.firearm != null and player.firearm.is_armed():
		combat = true
	_arm_blend = move_toward(
		_arm_blend,
		1.0 if combat else 0.0,
		ARM_BLEND_RATE * delta
	)
	if _arm_blend <= 0.001 or punch == null:
		return
	var left := punch.left_rotation()
	var right := punch.right_rotation()
	_apply_arm_offset("upperarm_L", left, 1.0)
	_apply_arm_offset("upperarm_R", right, 1.0)


func _apply_arm_offset(bone_name: String, pose: Vector3, side: float) -> void:
	if not _bone_indices.has(bone_name):
		return
	var index: int = _bone_indices[bone_name]
	var pitch := maxf(0.0, pose.x - REST_ARM_X) * _arm_blend
	var sweep := pose.y * 0.65 * _arm_blend * side
	var x_axis: Vector3 = _bone_x_axes[bone_name]
	var up_axis: Vector3 = _bone_up_axes[bone_name]
	var current := _skeleton.get_bone_pose_rotation(index)
	var offset := (
		Quaternion(x_axis, pitch)
		* Quaternion(up_axis, sweep)
	)
	_skeleton.set_bone_pose_rotation(index, current * offset)
