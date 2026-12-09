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
## The imported walk covers 1.50 m of ground in a 1.033 s cycle, so it reads
## planted at 1.46 m/s. Playing the clip from its real stride instead of an
## arbitrary cadence is what stops the feet skating at jog speed.
const WALK_CYCLE_SPEED := 1.46
const WALK_CYCLE_MAX := 2.95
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
## Fists-up guard for the walker. Local +X is each arm's forward hinge, local
## +Z swings the arm out; both arms use the same inward sign.
const GUARD_UPPER_X := 0.95
const GUARD_UPPER_Z := -0.16
const GUARD_FORE_X := 2.25
const RUN_ARM_UPPER_X := 0.58
const RUN_ARM_FORE_X := 1.25

@onready var player: PlayerController = get_parent() as PlayerController
@onready var punch: PunchAnimator = get_node_or_null("../PunchAnimator") as PunchAnimator
@onready var melee: MeleeController = get_node_or_null("../Melee") as MeleeController
@onready var motion: CharacterMotion = get_node_or_null("../CharacterMotion") as CharacterMotion

var _visual: Node3D = null
var _tilt: Node3D = null
var _model: Node3D = null
var _skeleton: Skeleton3D = null
var _anim: AnimationPlayer = null
var _state := CharacterAnimState.new()
var _clip := ""
var _arm_blend := 0.0
var _run_arm_blend := 0.0
var _bone_indices := {}
var _bone_x_axes := {}
var _bone_up_axes := {}
var _finger_bones: Dictionary = {}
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
	WalkerClips.configure(_anim)
	if _skeleton != null:
		_cache_arm_bones()
		_cache_leg_bones()
		_cache_fingers()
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
		"hand_L", "hand_R", "thigh_L", "thigh_R", "calf_L", "calf_R",
		"spine", "spine1", "chest", "neck", "head", "hips",
		"foot_L", "foot_R",
	]:
		var index := _skeleton.find_bone(bone_name)
		if index < 0:
			continue
		_bone_indices[bone_name] = index
		var rest := _skeleton.get_bone_global_rest(index).basis
		_bone_x_axes[bone_name] = (rest.inverse() * Vector3.RIGHT).normalized()
		_bone_up_axes[bone_name] = (rest.inverse() * Vector3.UP).normalized()


func _cache_fingers() -> void:
	for side in ["L", "R"]:
		var chain: Array[Dictionary] = []
		for finger in ["index", "middle", "pinky", "ring"]:
			for segment in [1, 2, 3]:
				var bone_name := "%s_%02d_%s" % [finger, segment, side]
				var index := _skeleton.find_bone(bone_name)
				if index >= 0:
					chain.append({"index": index, "bend": 1.15 + 0.22 * segment})
		for segment in [1, 2, 3]:
			var thumb_name := "thumb_%02d_%s" % [segment, side]
			var thumb_index := _skeleton.find_bone(thumb_name)
			if thumb_index >= 0:
				chain.append({"index": thumb_index, "bend": 0.48 + 0.18 * segment})
		_finger_bones[side] = chain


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
				speed, WALK_CYCLE_SPEED, 0.72, WALK_CYCLE_MAX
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


## Normalised position through the walk clip for gait captures and foot IK.
func walk_phase() -> float:
	if _anim == null or _walk_length <= 0.0:
		return 0.0
	return fposmod(_anim.current_animation_position, _walk_length) / _walk_length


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


## The punch animator owns the hidden proxy rig and the melee reach envelope.
## This layer poses the visible walker from the same phase data: the shoulder
## drives forward on local X, the elbow extends, the chest counter-rotates,
## and the free hand stays in guard. The result is a whole-body punch instead
## of two arms swinging beside the torso.
func _apply_combat_arms(delta: float) -> void:
	var attacking := melee != null and melee.is_attacking()
	var blocking := melee != null and melee.is_blocking()
	var holding := melee != null and melee.is_holding()
	var staggered := melee != null and melee.is_staggered()
	var armed := player.firearm != null and player.firearm.is_armed()
	var combat := attacking or blocking or holding or staggered or armed
	_arm_blend = move_toward(
		_arm_blend,
		1.0 if combat else 0.0,
		ARM_BLEND_RATE * delta
	)
	var running := (
		not combat
		and _state.is_running()
		and _state.move_blend > 0.01
	)
	_run_arm_blend = move_toward(
		_run_arm_blend,
		1.0 if running else 0.0,
		delta * 8.0
	)
	if _arm_blend > 0.001:
		_pose_combat(attacking, blocking, holding, staggered, armed, delta)
	elif _tilt != null and absf(_tilt.position.y) > 0.0005:
		_tilt.position.y = move_toward(_tilt.position.y, 0.0, delta * 1.4)


func _pose_combat(
	attacking: bool,
	blocking: bool,
	holding: bool,
	staggered: bool,
	armed: bool,
	delta: float
) -> void:
	var left_upper := Vector3(GUARD_UPPER_X, 0.0, GUARD_UPPER_Z)
	var right_upper := Vector3(GUARD_UPPER_X, 0.0, GUARD_UPPER_Z)
	var left_fore := GUARD_FORE_X
	var right_fore := GUARD_FORE_X
	var chest_y := 0.0
	var spine_y := 0.0
	var lean := 0.0
	var strike_now := 0.0
	var extend_now := 0.0

	if armed:
		# Isosceles pistol stance: gun arm straight down the sight line, support
		# arm drawn across the chest, shoulders squared to the target.
		right_upper = Vector3(1.46, 0.0, -0.08)
		right_fore = 0.10
		left_upper = Vector3(1.28, 0.0, -0.50)
		left_fore = 0.62
		chest_y = 0.06
		var recoil := float(player.firearm.call("recoil_amount"))
		right_upper.x += recoil * 0.26
	elif staggered:
		left_upper = Vector3(-0.22, 0.0, 0.46)
		left_fore = 0.28
		right_upper = Vector3(0.06, 0.0, 0.54)
		right_fore = 0.32
		chest_y = 0.10
		lean = -0.08
	elif holding:
		left_upper = Vector3(1.02, 0.0, -0.44)
		right_upper = Vector3(1.02, 0.0, -0.44)
		left_fore = 1.68
		right_fore = 1.68
		chest_y = 0.0
	elif blocking:
		left_upper = Vector3(1.26, 0.0, -0.56)
		right_upper = Vector3(1.26, 0.0, -0.56)
		left_fore = 2.05
		right_fore = 2.05
		lean = 0.06
	elif attacking:
		var strike := _strike_amount()
		var draw := maxf(-strike, 0.0)
		var extend := clampf(strike, 0.0, 1.0)
		strike_now = strike
		extend_now = extend
		var index := melee.combo_index
		if index == 1:
			# Left hook: elbow stays bent and sweeps across the centre line.
			left_upper = _blend_pose(
				Vector3(GUARD_UPPER_X, 0.0, GUARD_UPPER_Z),
				Vector3(0.62, 0.0, 0.25),
				Vector3(1.34, 0.0, -0.66),
				draw,
				extend
			)
			left_fore = _blend_value(GUARD_FORE_X, 2.30, 1.30, draw, extend)
			right_upper = _blend_pose(
				Vector3(GUARD_UPPER_X, 0.0, GUARD_UPPER_Z),
				Vector3(0.84, 0.0, -0.22),
				Vector3(0.90, 0.0, -0.30),
				draw,
				extend
			)
			right_fore = _blend_value(GUARD_FORE_X, 2.32, 2.22, draw, extend)
			chest_y = _blend_value(0.0, 0.22, -0.36, draw, extend)
			spine_y = _blend_value(0.0, 0.08, -0.13, draw, extend)
			lean = 0.05 * extend
		elif index == 2:
			# Heavy right: bigger draw, deeper shoulder turn, full extension.
			right_upper = _blend_pose(
				Vector3(GUARD_UPPER_X, 0.0, GUARD_UPPER_Z),
				Vector3(0.20, 0.0, 0.18),
				Vector3(1.62, 0.0, -0.12),
				draw,
				extend
			)
			right_fore = _blend_value(GUARD_FORE_X, 2.40, 0.06, draw, extend)
			left_upper = _blend_pose(
				Vector3(GUARD_UPPER_X, 0.0, GUARD_UPPER_Z),
				Vector3(0.86, 0.0, -0.22),
				Vector3(0.92, 0.0, -0.34),
				draw,
				extend
			)
			left_fore = _blend_value(GUARD_FORE_X, 2.32, 2.20, draw, extend)
			chest_y = _blend_value(0.0, -0.22, 0.42, draw, extend)
			spine_y = _blend_value(0.0, -0.08, 0.18, draw, extend)
			lean = 0.10 * extend
		else:
			# Straight right cross has the clearest silhouette: fist punched
			# down the shoulder line while the left hand covers the jaw.
			right_upper = _blend_pose(
				Vector3(GUARD_UPPER_X, 0.0, GUARD_UPPER_Z),
				Vector3(0.40, 0.0, 0.08),
				Vector3(1.50, 0.0, -0.28),
				draw,
				extend
			)
			right_fore = _blend_value(GUARD_FORE_X, 2.36, 0.12, draw, extend)
			left_upper = _blend_pose(
				Vector3(GUARD_UPPER_X, 0.0, GUARD_UPPER_Z),
				Vector3(0.86, 0.0, -0.22),
				Vector3(0.90, 0.0, -0.32),
				draw,
				extend
			)
			left_fore = _blend_value(GUARD_FORE_X, 2.32, 2.22, draw, extend)
			chest_y = _blend_value(0.0, -0.16, 0.30, draw, extend)
			spine_y = _blend_value(0.0, -0.06, 0.12, draw, extend)
			lean = 0.05 * extend

	var weight := _arm_blend
	# Hips lead the shoulder turn, and the legs take a short braced step so a
	# punch reads as weight moving through the floor instead of arms alone.
	if attacking and extend_now > 0.001:
		_rotate_bone_local("hips", Basis(Vector3.UP, chest_y * 0.45), weight)
		_rotate_bone_local("thigh_L", Basis(Vector3.RIGHT, 0.10 * extend_now), weight)
		_rotate_bone_local("thigh_R", Basis(Vector3.RIGHT, -0.07 * extend_now), weight)
		_rotate_bone_local("calf_L", Basis(Vector3.RIGHT, -0.16 * extend_now), weight)
		_rotate_bone_local("calf_R", Basis(Vector3.RIGHT, -0.12 * extend_now), weight)
	if _tilt != null:
		var crouch := -0.045 * extend_now if attacking else 0.0
		_tilt.position.y = lerpf(
			_tilt.position.y, crouch, 1.0 - exp(-18.0 * delta)
		)
	_rotate_bone_local("spine1", Basis(Vector3.UP, spine_y), weight)
	_rotate_bone_local("chest", Basis(Vector3.UP, chest_y), weight)
	_rotate_bone_local("head", Basis(Vector3.UP, -chest_y * 0.42), weight)
	_rotate_bone_local("spine", Basis(Vector3.RIGHT, lean), weight)
	_pose_walker_arm("L", left_upper, left_fore, weight)
	_pose_walker_arm("R", right_upper, right_fore, weight)
	_curl_fist("L", weight)
	_curl_fist("R", weight)


## Curls the imported open hand into a fist for combat. Segment 1 folds across
## the palm, segments 2 and 3 close progressively, and the thumb wraps over.
func _curl_fist(side: String, weight: float) -> void:
	for entry in _finger_bones.get(side, []):
		var index: int = entry["index"]
		var bend := float(entry["bend"])
		var rest := _skeleton.get_bone_rest(index).basis.get_rotation_quaternion()
		var target := rest * Quaternion(Vector3.RIGHT, -bend)
		var current := _skeleton.get_bone_pose_rotation(index)
		_skeleton.set_bone_pose_rotation(
			index, current.slerp(target, clampf(weight, 0.0, 1.0))
		)


## A short, readable punch: draw during wind-up, snap out as the active window
## opens, hold the extension briefly into recovery, then return to guard.
func _strike_amount() -> float:
	if melee == null:
		return 0.0
	var progress := melee.phase_progress()
	match melee.phase:
		MeleeController.Phase.WINDUP:
			return -0.24 * _ease(progress)
		MeleeController.Phase.ACTIVE:
			return 0.84 + 0.16 * _ease(progress)
		MeleeController.Phase.RECOVERY:
			if progress < 0.36:
				return 1.0
			return 1.0 - _ease((progress - 0.36) / 0.64)
	return 0.0


func _ease(value: float) -> float:
	return ease(clampf(value, 0.0, 1.0), 0.35)


func _blend_value(guard: float, draw: float, extend: float, draw_w: float, extend_w: float) -> float:
	return guard + (draw - guard) * draw_w + (extend - guard) * extend_w


func _blend_pose(
	guard: Vector3,
	draw: Vector3,
	extend: Vector3,
	draw_w: float,
	extend_w: float
) -> Vector3:
	return guard.lerp(draw, clampf(draw_w, 0.0, 1.0)).lerp(
		extend, clampf(extend_w, 0.0, 1.0)
	)


func _pose_walker_arm(
	side: String,
	upper: Vector3,
	fore_x: float,
	weight: float
) -> void:
	# Combat replaces the clip's arm swing rather than stacking on top of it.
	# Adding to the animated pose made the same punch reach differently
	# depending on where the walk cycle happened to be.
	_override_bone_rotation(
		"upperarm_" + side,
		Basis(Vector3.RIGHT, upper.x)
		* Basis(Vector3.BACK, upper.z)
		* Basis(Vector3.UP, upper.y),
		weight
	)
	_override_bone_rotation(
		"forearm_" + side,
		Basis(Vector3.RIGHT, fore_x),
		weight
	)
	# Roll the palm inward and set the wrist so the knuckles face the target.
	var roll := 1.15 if side == "R" else -1.15
	_override_bone_rotation(
		"hand_" + side,
		Basis(Vector3.UP, roll) * Basis(Vector3.RIGHT, -0.28),
		weight
	)


## Jogging arms layer: the imported clip only has a stroll, so a bent-elbow
## swing carries the higher running cadence without adding a second asset.
func _pose_run_arms() -> void:
	var swing := 0.52
	if motion != null:
		swing *= sin(motion.walk_phase)
	var weight := _run_arm_blend
	# Override the stroll's straight-arm swing with a compact jog: both elbows
	# stay bent while the shoulders trade a much smaller forward/back beat.
	_override_bone_rotation(
		"upperarm_L",
		Basis(Vector3.RIGHT, RUN_ARM_UPPER_X - swing)
		* Basis(Vector3.BACK, -0.16),
		weight
	)
	_override_bone_rotation(
		"upperarm_R",
		Basis(Vector3.RIGHT, RUN_ARM_UPPER_X + swing)
		* Basis(Vector3.BACK, -0.16),
		weight
	)
	_override_bone_rotation("forearm_L", Basis(Vector3.RIGHT, RUN_ARM_FORE_X), weight)
	_override_bone_rotation("forearm_R", Basis(Vector3.RIGHT, RUN_ARM_FORE_X), weight)
	_override_bone_rotation("hand_L", Basis(Vector3.UP, -0.9), weight)
	_override_bone_rotation("hand_R", Basis(Vector3.UP, 0.9), weight)


func _rotate_bone_local(bone_name: String, rotation: Basis, weight: float) -> void:
	if weight <= 0.001 or not _bone_indices.has(bone_name):
		return
	var index: int = _bone_indices[bone_name]
	var q := rotation.get_rotation_quaternion()
	var weighted := Quaternion.IDENTITY.slerp(q, clampf(weight, 0.0, 1.0))
	var current := _skeleton.get_bone_pose(index)
	current.basis = current.basis * Basis(weighted)
	_skeleton.set_bone_pose(index, current)


## Replaces a bone's animated local rotation with rest pose plus `rotation`.
## Used for the arms so a punch or jog pose is identical at every point in the
## walk cycle instead of inheriting the clip's swing.
func _override_bone_rotation(bone_name: String, rotation: Basis, weight: float) -> void:
	if weight <= 0.001 or not _bone_indices.has(bone_name):
		return
	var index: int = _bone_indices[bone_name]
	var rest := _skeleton.get_bone_rest(index).basis.get_rotation_quaternion()
	var target := rest * rotation.get_rotation_quaternion()
	var current := _skeleton.get_bone_pose_rotation(index)
	_skeleton.set_bone_pose_rotation(
		index, current.slerp(target, clampf(weight, 0.0, 1.0))
	)


## Skeleton-space forward reach of a hand. The walker faces local +Z, so a
## value above the chest depth means the fist is genuinely out in front.


func run_arm_amount() -> float:
	return _run_arm_blend


func combat_arm_amount() -> float:
	return _arm_blend
