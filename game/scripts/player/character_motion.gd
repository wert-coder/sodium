class_name CharacterMotion
extends Node
## Procedural locomotion for the player's greybox body.
##
## The controller owns velocity and facing; this node turns that state into a
## readable walk cycle. Hips and knees swing from distance travelled, the torso
## leans into acceleration, and a short landing dip sells the weight of a jump.
## Arms stay with [PunchAnimator] so a punch, block, or pistol aim always wins
## over the ambient walk swing.

@onready var player: PlayerController = get_parent() as PlayerController
@onready var visual: Node3D = player.get_node_or_null("Visual") as Node3D
@onready var torso: Node3D = player.get_node_or_null("Visual/Torso") as Node3D
@onready var chest: Node3D = player.get_node_or_null("Visual/Chest") as Node3D
@onready var head: Node3D = player.get_node_or_null("Visual/Head") as Node3D
@onready var hair: Node3D = player.get_node_or_null("Visual/Hair") as Node3D
@onready var leg_l: Node3D = player.get_node_or_null("Visual/LegPivotL") as Node3D
@onready var leg_r: Node3D = player.get_node_or_null("Visual/LegPivotR") as Node3D
@onready var knee_l: Node3D = player.get_node_or_null("Visual/LegPivotL/KneeL") as Node3D
@onready var knee_r: Node3D = player.get_node_or_null("Visual/LegPivotR/KneeR") as Node3D

const WALK_CYCLE_RATE := 1.85
const SWING_ANGLE := 0.58
const KNEE_BEND := 0.82
const BOB_HEIGHT := 0.035
const LANDING_DIP := 0.10
const LANDING_TIME := 0.16

## Read by [PunchAnimator] so arm swing matches the leg phase exactly.
var walk_phase := 0.0
var walk_amount := 0.0

var _idle_clock := 0.0
var _landing := 0.0
var _fall_speed := 0.0
var _was_on_floor := true


func _process(delta: float) -> void:
	if player == null or visual == null:
		return
	_idle_clock += delta

	var horizontal_speed := Vector2(player.velocity.x, player.velocity.z).length()
	var grounded := player.is_on_floor()
	var active := not player.dead and not player.in_vehicle and not player.seated

	# Seated rest lowers the whole visual onto the bench seat. The controller
	# keeps the root on the walkable surface, so standing up cannot clip.
	if player.seated:
		_reset_pose(delta)
		visual.position.y = lerpf(
			visual.position.y,
			-0.50,
			1.0 - exp(-8.0 * delta)
		)
		return

	if active and grounded and horizontal_speed > 0.15:
		walk_phase += horizontal_speed * delta * WALK_CYCLE_RATE
		walk_amount = move_toward(
			walk_amount,
			clampf(horizontal_speed / PlayerController.WALK_SPEED, 0.0, 1.2),
			delta * 7.0
		)
	else:
		walk_amount = move_toward(walk_amount, 0.0, delta * 8.0)

	if active and not grounded:
		_fall_speed = minf(_fall_speed, player.velocity.y)
	elif grounded and not _was_on_floor and _fall_speed < -4.0:
		_landing = LANDING_TIME
	_was_on_floor = grounded
	if grounded:
		_fall_speed = 0.0
	_landing = maxf(0.0, _landing - delta)

	if not active:
		_reset_pose(delta)
		return

	var swing := sin(walk_phase) * SWING_ANGLE * walk_amount
	var airborne := not grounded
	var jump_tuck := 0.0
	if airborne:
		jump_tuck = 0.32 if player.velocity.y > 0.0 else 0.16
	var left_leg := swing + jump_tuck
	var right_leg := -swing + jump_tuck
	var left_knee := maxf(0.0, -sin(walk_phase)) * KNEE_BEND * walk_amount
	var right_knee := maxf(0.0, sin(walk_phase)) * KNEE_BEND * walk_amount
	if airborne:
		left_knee = maxf(left_knee, 0.55)
		right_knee = maxf(right_knee, 0.55)
	if _landing > 0.0:
		var squash := _landing / LANDING_TIME
		left_knee += 0.28 * squash
		right_knee += 0.28 * squash

	var blend := 1.0 - exp(-18.0 * delta)
	leg_l.rotation.x = lerpf(leg_l.rotation.x, left_leg, blend)
	leg_r.rotation.x = lerpf(leg_r.rotation.x, right_leg, blend)
	knee_l.rotation.x = lerpf(knee_l.rotation.x, left_knee, blend)
	knee_r.rotation.x = lerpf(knee_r.rotation.x, right_knee, blend)

	var bob := absf(sin(walk_phase * 2.0)) * BOB_HEIGHT * walk_amount
	bob += sin(_idle_clock * 1.8) * 0.006 * (1.0 - walk_amount)
	var dip := _landing / LANDING_TIME
	visual.position.y = lerpf(visual.position.y, bob - dip * LANDING_DIP, blend)

	if torso != null:
		var lean := 0.075 * walk_amount
		if _landing > 0.0:
			lean += 0.16 * dip
		if airborne:
			lean += 0.06
		torso.rotation.x = lerpf(torso.rotation.x, lean, blend)
	if chest != null:
		chest.rotation.x = torso.rotation.x if torso != null else 0.0
		chest.rotation.z = sin(walk_phase) * 0.035 * walk_amount
	if head != null:
		var look := sin(_idle_clock * 0.65) * 0.22 * (1.0 - walk_amount)
		head.rotation.y = lerpf(head.rotation.y, look, blend)
		head.rotation.x = lerpf(head.rotation.x, -0.04 * walk_amount, blend)
	if hair != null and head != null:
		hair.rotation = head.rotation


func _reset_pose(delta: float) -> void:
	walk_amount = move_toward(walk_amount, 0.0, delta * 8.0)
	var blend := 1.0 - exp(-14.0 * delta)
	if leg_l != null:
		leg_l.rotation.x = lerpf(leg_l.rotation.x, 0.0, blend)
	if leg_r != null:
		leg_r.rotation.x = lerpf(leg_r.rotation.x, 0.0, blend)
	if knee_l != null:
		knee_l.rotation.x = lerpf(knee_l.rotation.x, 0.0, blend)
	if knee_r != null:
		knee_r.rotation.x = lerpf(knee_r.rotation.x, 0.0, blend)
	if visual != null:
		visual.position.y = lerpf(visual.position.y, 0.0, blend)
	if torso != null:
		torso.rotation.x = lerpf(torso.rotation.x, 0.0, blend)
	if chest != null:
		chest.rotation.x = torso.rotation.x if torso != null else 0.0
		chest.rotation.z = lerpf(chest.rotation.z, 0.0, blend)
	if head != null:
		head.rotation = Vector3.ZERO
	if hair != null:
		hair.rotation = Vector3.ZERO
