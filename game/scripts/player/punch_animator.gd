class_name PunchAnimator
extends Node
## Procedural hand animation for the greybox player.
##
## The character has no skeleton, so the arm pivots are posed directly from the
## melee state machine. Wind-up, active, and recovery use the controller's real
## phase progress: the fist extends during the active window that can land a
## hit, then returns to guard. Blocking, holding, stagger, and driving have
## distinct poses.

const REST_L := Vector3(0.08, 0.10, -0.09)
const REST_R := Vector3(0.08, -0.10, 0.09)
const GUARD_L := Vector3(1.05, 0.28, -0.34)
const GUARD_R := Vector3(1.05, -0.28, 0.34)
const BLOCK_L := Vector3(1.34, 0.42, -0.46)
const BLOCK_R := Vector3(1.34, -0.42, 0.46)
const HOLD_L := Vector3(1.28, 0.18, -0.22)
const HOLD_R := Vector3(1.28, -0.18, 0.22)
const STAGGER_L := Vector3(-0.22, 0.0, -0.52)
const STAGGER_R := Vector3(-0.22, 0.0, 0.52)
const PUNCH_DRAW := Vector3(-0.48, -0.10, 0.08)
const PUNCH_HEAVY_DRAW := Vector3(-0.72, -0.12, 0.12)
const PUNCH_ACTIVE := Vector3(1.62, -0.04, 0.06)
const PUNCH_HEAVY_ACTIVE := Vector3(1.78, 0.02, 0.10)
const HOOK_ACTIVE := Vector3(1.40, 0.92, -0.24)
const GUN_LOW_L := Vector3(0.72, 0.28, -0.18)
const GUN_LOW_R := Vector3(0.72, -0.20, 0.14)
const GUN_AIM_L := Vector3(1.47, 0.22, -0.16)
const GUN_AIM_R := Vector3(1.56, -0.10, 0.08)
const GUN_RELOAD_L := Vector3(0.42, 0.34, -0.24)
const GUN_RELOAD_R := Vector3(0.30, -0.30, 0.22)
const ARM_LENGTH := 0.58
const ARM_CENTER := 0.29
const EXTENDED_SCALE := 1.85

@onready var player: PlayerController = get_parent() as PlayerController
@onready var melee: MeleeController = player.get_node_or_null("Melee") as MeleeController
@onready var firearm: Node = player.get_node_or_null("Firearm")
@onready var left_pivot: Node3D = player.get_node_or_null("Visual/ArmPivotL") as Node3D
@onready var right_pivot: Node3D = player.get_node_or_null("Visual/ArmPivotR") as Node3D
@onready var left_arm: MeshInstance3D = player.get_node_or_null("Visual/ArmPivotL/ArmL") as MeshInstance3D
@onready var right_arm: MeshInstance3D = player.get_node_or_null("Visual/ArmPivotR/ArmR") as MeshInstance3D
@onready var left_fist: Node3D = player.get_node_or_null("Visual/ArmPivotL/FistL") as Node3D
@onready var right_fist: Node3D = player.get_node_or_null("Visual/ArmPivotR/FistR") as Node3D
@onready var motion: CharacterMotion = player.get_node_or_null("CharacterMotion") as CharacterMotion

var _left_scale := 1.0
var _right_scale := 1.0
var _idle_clock := 0.0


func _ready() -> void:
	if left_pivot != null and right_pivot != null:
		left_pivot.rotation = REST_L
		right_pivot.rotation = REST_R
	_apply_arm(left_arm, left_fist, 1.0)
	_apply_arm(right_arm, right_fist, 1.0)


func _process(delta: float) -> void:
	if player == null or melee == null or left_pivot == null or right_pivot == null:
		return
	_idle_clock += delta

	var left_target := REST_L
	var right_target := REST_R
	var left_scale_target := 1.0
	var right_scale_target := 1.0

	if player.in_vehicle:
		pass
	elif firearm != null and bool(firearm.call("is_armed")):
		var gun_aiming := bool(firearm.call("is_aiming"))
		var gun_reloading := bool(firearm.call("is_reloading"))
		if gun_reloading:
			left_target = GUN_RELOAD_L
			right_target = GUN_RELOAD_R
		elif gun_aiming:
			left_target = GUN_AIM_L
			right_target = GUN_AIM_R
		else:
			var gun_bob := sin(_idle_clock * 2.0) * 0.012
			left_target = GUN_LOW_L + Vector3(gun_bob, 0, 0)
			right_target = GUN_LOW_R + Vector3(gun_bob, 0, 0)
		left_scale_target = 0.94
		right_scale_target = 0.94
		var kick := float(firearm.call("recoil_amount"))
		if kick > 0.0:
			# Muzzle climb: the shoulder tilts the arm past horizontal for a
			# few frames, then the pose settles back onto the sight line.
			left_target.x += kick * 0.12
			right_target.x += kick * 0.30
			right_target.z += kick * 0.10
	elif melee.is_staggered():
		left_target = STAGGER_L
		right_target = STAGGER_R
	elif melee.is_holding():
		left_target = HOLD_L
		right_target = HOLD_R
		left_scale_target = 1.15
		right_scale_target = 1.15
	elif melee.is_blocking():
		left_target = BLOCK_L
		right_target = BLOCK_R
		left_scale_target = 0.92
		right_scale_target = 0.92
	elif melee.is_attacking():
		var index := melee.combo_index
		var progress := melee.phase_progress()
		match melee.phase:
			MeleeController.Phase.WINDUP:
				if index == 1:
					left_target = PUNCH_DRAW.lerp(PUNCH_ACTIVE, 0.18)
					right_target = GUARD_R
				else:
					right_target = PUNCH_HEAVY_DRAW if index == 2 else PUNCH_DRAW
					left_target = GUARD_L
			MeleeController.Phase.ACTIVE:
				if index == 1:
					left_target = HOOK_ACTIVE
					right_target = GUARD_R
					left_scale_target = lerpf(1.0, EXTENDED_SCALE, _ease(progress))
				else:
					right_target = PUNCH_HEAVY_ACTIVE if index == 2 else PUNCH_ACTIVE
					left_target = GUARD_L
					right_scale_target = lerpf(1.0, EXTENDED_SCALE, _ease(progress))
			MeleeController.Phase.RECOVERY:
				if index == 1:
					left_target = GUARD_L
					right_target = GUARD_R
					left_scale_target = lerpf(1.25, 0.92, progress)
				else:
					right_target = GUARD_R
					left_target = GUARD_L
					right_scale_target = lerpf(EXTENDED_SCALE, 0.92, progress)
	else:
		var bob := sin(_idle_clock * 2.0) * 0.015
		var swing := 0.0
		if motion != null:
			swing = sin(motion.walk_phase) * 0.42 * motion.walk_amount
		# The left leg leads with sin(); the left arm swings back to balance it.
		left_target = REST_L + Vector3(-swing + bob, 0, 0)
		right_target = REST_R + Vector3(swing + bob, 0, 0)

	var blend := 1.0 - exp(-26.0 * delta)
	left_pivot.rotation = left_pivot.rotation.lerp(left_target, blend)
	right_pivot.rotation = right_pivot.rotation.lerp(right_target, blend)
	_left_scale = move_toward(_left_scale, left_scale_target, 30.0 * delta)
	_right_scale = move_toward(_right_scale, right_scale_target, 30.0 * delta)
	_apply_arm(left_arm, left_fist, _left_scale)
	_apply_arm(right_arm, right_fist, _right_scale)


func _ease(value: float) -> float:
	return ease(clampf(value, 0.0, 1.0), 0.35)


## Keeps the shoulder end fixed while the capsule stretches toward the target.
func _apply_arm(arm: MeshInstance3D, fist: Node3D, scale_factor: float) -> void:
	if arm == null:
		return
	arm.scale.y = scale_factor
	arm.position.y = -ARM_CENTER * scale_factor
	if fist != null:
		fist.position.y = -ARM_LENGTH * scale_factor


## Test helpers: expose the current pose without reaching into scene paths.
func left_rotation() -> Vector3:
	return left_pivot.rotation if left_pivot != null else Vector3.ZERO


func right_rotation() -> Vector3:
	return right_pivot.rotation if right_pivot != null else Vector3.ZERO


func left_extension() -> float:
	return _left_scale


func right_extension() -> float:
	return _right_scale
