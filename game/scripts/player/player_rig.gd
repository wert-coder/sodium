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
## Foot planting. The IK moves the animated toe onto the sampled ground while
## preserving the clip's heel-off, so a walk keeps its authored roll instead of
## being flattened to the pavement.
const GROUND_MASK := 1
const FOOT_RAY_UP := 0.50
const FOOT_RAY_DOWN := 0.72
const FOOT_SOLE_DROP := 0.021
const SLOPE_TILT_RATE := 6.0
const SLOPE_TILT_MAX := 0.42
## Whole-body lean away from an impact, on top of the spine flinch.
const HIT_TILT := 0.18

@onready var player: PlayerController = get_parent() as PlayerController
@onready var punch: PunchAnimator = get_node_or_null("../PunchAnimator") as PunchAnimator
@onready var melee: MeleeController = get_node_or_null("../Melee") as MeleeController

var _visual: Node3D = null
var _tilt: Node3D = null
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
var _legs := {}
var _walk_length := 0.0
var _foot_ik_active := false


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
	# The tilt pivot lets the body lean with a slope without fighting the
	# visual's yaw. The source model faces +Z while the controller faces -Z.
	_tilt = Node3D.new()
	_tilt.name = "GroundTilt"
	_visual.add_child(_tilt)
	_model.rotation.y = PI
	_tilt.add_child(_model)
	_tint_body()
	_skeleton = _model.find_child("Skeleton3D", true, false) as Skeleton3D
	_anim = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _skeleton != null:
		_cache_arm_bones()
		_cache_leg_bones()
	if _anim != null:
		_anim.play(IDLE_CLIP, 0.0)
		_anim.seek(_walk_offset * 5.03, true)
		var walk := _anim.get_animation(WALK_CLIP)
		if walk != null:
			_walk_length = walk.length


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


func _cache_leg_bones() -> void:
	for side in ["L", "R"]:
		var foot_name: String = "foot_" + str(side)
		var thigh := _skeleton.find_bone("thigh_" + str(side))
		var calf := _skeleton.find_bone("calf_" + str(side))
		var foot := _skeleton.find_bone(foot_name)
		var toe := _skeleton.find_bone("toe_" + str(side))
		if thigh < 0 or calf < 0 or foot < 0 or toe < 0:
			continue
		var hip := _skeleton.get_bone_global_rest(thigh).origin
		var knee := _skeleton.get_bone_global_rest(calf).origin
		var ankle := _skeleton.get_bone_global_rest(foot).origin
		_legs[foot_name] = {
			"thigh": thigh,
			"calf": calf,
			"foot": foot,
			"toe": toe,
			"thigh_length": hip.distance_to(knee),
			"calf_length": knee.distance_to(ankle),
		}


func _process(delta: float) -> void:
	if player == null or _anim == null or _skeleton == null:
		return
	if player.in_vehicle:
		_foot_ik_active = false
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
	_update_ground_tilt(delta)
	_update_foot_ik(delta)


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


## Leans the whole body into the ground normal on a ramp. The feet get the
## precise contact afterwards; this node only supplies the weight shift that
## keeps the hips, spine, and head off the slope's vertical.
func _update_ground_tilt(delta: float) -> void:
	if _tilt == null:
		return
	var slope := Quaternion.IDENTITY
	if (
		player.is_on_floor()
		and not player.dead
		and _seat_blend < 0.25
		and Vector2(player.velocity.x, player.velocity.z).length() < 14.0
	):
		var normal := player.get_floor_normal()
		if normal.y >= FootGrounding.MIN_NORMAL_Y:
			var local_normal := (_visual.global_basis.inverse() * normal).normalized()
			slope = FootGrounding.slope_quaternion(local_normal, SLOPE_TILT_MAX)
	var target := slope
	if _state.hit_blend > 0.001 and not player.dead:
		var world_hit := player.hit_direction()
		if world_hit.length_squared() > 0.000001:
			var local_hit := _visual.global_basis.inverse() * world_hit
			target = (
				FallReaction.tilt_quaternion(
					local_hit, HIT_TILT * _state.hit_blend
				)
				* slope
			)
	_tilt.quaternion = _tilt.quaternion.slerp(
		target, clampf(delta * SLOPE_TILT_RATE, 0.0, 1.0)
	)


## Two-bone foot planting for the imported walker. Only the stance foot is
## pinned; the swing foot is left to the clip. The toe is moved onto the
## sampled surface while the animated ankle-to-toe offset is preserved, so
## heel-off and toe roll survive.
func _update_foot_ik(delta: float) -> void:
	_foot_ik_active = false
	if (
		_skeleton == null
		or _legs.is_empty()
		or player.in_vehicle
		or player.dead
		or _seat_blend > 0.25
		or not player.is_on_floor()
	):
		return
	_foot_ik_active = true
	var moving := _state.is_moving() and _clip == WALK_CLIP
	var phase := 0.0
	if moving and _anim != null and _walk_length > 0.0:
		phase = fposmod(_anim.current_animation_position, _walk_length) / _walk_length
	for foot_name in _legs:
		var weight := 1.0
		if moving:
			weight = FootGrounding.stance_weight(phase, foot_name == "foot_L")
		if weight <= 0.001:
			continue
		_plant_foot(foot_name, weight)
	_skeleton.force_update_all_bone_transforms()


func _plant_foot(foot_name: String, weight: float) -> void:
	var data: Dictionary = _legs[foot_name]
	var thigh_index: int = data["thigh"]
	var calf_index: int = data["calf"]
	var foot_index: int = data["foot"]
	var toe_index: int = data["toe"]
	var hip := _skeleton.get_bone_global_pose(thigh_index).origin
	var knee := _skeleton.get_bone_global_pose(calf_index).origin
	var ankle := _skeleton.get_bone_global_pose(foot_index).origin
	var toe := _skeleton.get_bone_global_pose(toe_index).origin
	var hit := _sample_ground(toe)
	if hit.is_empty():
		return
	var inverse := _skeleton.global_transform.affine_inverse()
	var ground: Vector3 = inverse * (hit["position"] as Vector3)
	var normal: Vector3 = (
		_skeleton.global_basis.inverse() * (hit["normal"] as Vector3)
	).normalized()
	if normal.y < FootGrounding.MIN_NORMAL_Y:
		return
	# Preserve the clip's ankle-to-toe offset and place that whole foot shape
	# on the surface. A toe-off pose keeps its raised heel instead of being
	# flattened into a hover.
	var foot_offset := toe - ankle
	var desired_toe := Vector3(
		toe.x,
		ground.y + FootGrounding.TOE_HEIGHT,
		toe.z
	)
	var target := FootGrounding.clamp_reach(
		hip,
		desired_toe - foot_offset,
		data["thigh_length"],
		data["calf_length"]
	)
	var span := ankle - hip
	var pole := knee - hip
	if span.length_squared() > 0.000001:
		pole -= span * (pole.dot(span) / span.length_squared())
	var knee_target := FootGrounding.solve_knee(
		hip,
		target,
		pole,
		data["thigh_length"],
		data["calf_length"]
	)
	# Propagate the applied rotations by hand instead of forcing a skeleton
	# update between each bone. One update at the end of the frame is enough
	# for skinning, and the solver still knows where the knee and ankle went.
	var thigh_basis := _skeleton.get_bone_global_pose(thigh_index).basis
	var thigh_delta := FootGrounding.aim_quaternion(knee - hip, knee_target - hip)
	var thigh_applied := _apply_global_delta(
		thigh_index, thigh_basis, thigh_delta, weight
	)
	var knee_solved := hip + thigh_applied * (knee - hip)
	var calf_basis := _skeleton.get_bone_global_pose(calf_index).basis
	var calf_current: Basis = Basis(thigh_applied) * calf_basis
	var calf_direction := thigh_applied * (ankle - knee)
	var calf_delta := FootGrounding.aim_quaternion(
		calf_direction, target - knee_solved
	)
	var calf_applied := _apply_global_delta(
		calf_index, calf_current, calf_delta, weight
	)
	var cascade := calf_applied * thigh_applied
	var forward := cascade * (toe - ankle)
	var flat := FootGrounding.project_on_plane(forward, normal)
	var slope := clampf(
		acos(clampf(normal.y, -1.0, 1.0)) / 0.30, 0.0, 1.0
	)
	if slope > 0.01:
		var foot_basis: Basis = Basis(cascade) * _skeleton.get_bone_global_pose(
			foot_index
		).basis
		var foot_delta := FootGrounding.aim_quaternion(forward, flat)
		_apply_global_delta(foot_index, foot_basis, foot_delta, weight * slope)


## Rotates a bone by `delta` around `global_basis`'s frame, easing the local
## rotation by `weight`. Returns the global rotation actually applied so the
## caller can propagate it to the child bones without a skeleton refresh.
func _apply_global_delta(
	index: int,
	global_basis: Basis,
	delta: Quaternion,
	weight: float
) -> Quaternion:
	if weight <= 0.0 or delta.is_equal_approx(Quaternion.IDENTITY):
		return Quaternion.IDENTITY
	var global_quat := global_basis.get_rotation_quaternion()
	var local_delta := global_quat.inverse() * delta * global_quat
	var local_weighted := Quaternion.IDENTITY.slerp(local_delta, weight)
	var pose := _skeleton.get_bone_pose_rotation(index)
	_skeleton.set_bone_pose_rotation(index, pose * local_weighted)
	return global_quat * local_weighted * global_quat.inverse()


func _sample_ground(skeleton_point: Vector3) -> Dictionary:
	var world := _skeleton.global_transform * skeleton_point
	var query := PhysicsRayQueryParameters3D.create(
		world + Vector3.UP * FOOT_RAY_UP,
		world - Vector3.UP * FOOT_RAY_DOWN,
		GROUND_MASK
	)
	query.exclude = [player.get_rid()]
	query.collide_with_areas = false
	return player.get_world_3d().direct_space_state.intersect_ray(query)


## Sole clearance for the acceptance suite. Zero is a perfectly planted foot;
## positive values hover and negative values sink.
func foot_ground_clearance(foot_name: String) -> float:
	if _skeleton == null or not _legs.has(foot_name):
		return INF
	var data: Dictionary = _legs[foot_name]
	var toe := _skeleton.get_bone_global_pose(data["toe"]).origin
	var hit := _sample_ground(toe)
	if hit.is_empty():
		return INF
	var inverse := _skeleton.global_transform.affine_inverse()
	var ground: Vector3 = inverse * (hit["position"] as Vector3)
	return toe.y - ground.y - FOOT_SOLE_DROP


func foot_ik_active() -> bool:
	return _foot_ik_active


func slope_tilt_angle() -> float:
	if _tilt == null:
		return 0.0
	return (_tilt.quaternion * Vector3.UP).angle_to(Vector3.UP)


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
