class_name CoverDrill
extends Node3D
## A small safehouse-side training bay for cover queries and cover AI (E3-4).
##
## It builds two concrete barriers and a trainee that takes cover whenever the
## player fires. The drill is deliberately separate from missions: it makes the
## new AI visible in the slice without adding hostile gunfire yet.

const CoverBarrierScript := preload("res://scripts/combat/cover_barrier.gd")
const CoverAgentScript := preload("res://scripts/combat/cover_agent.gd")

const LOW_SIZE := Vector3(4.2, 1.05, 0.55)
const HIGH_SIZE := Vector3(2.6, 2.2, 0.6)
const TRIGGER_SECONDS := 6.0

var trainee: CoverAgent = null
var barriers: Array[CoverBarrier] = []
var player: PlayerController = null


func _ready() -> void:
	_build_barriers()
	_build_trainee()
	_build_sign()


## Connects the drill to the player's pistol. Firing anywhere near the bay
## refreshes the trainee's alert; the trainee relaxes after the timeout.
func setup(player_ref: PlayerController) -> void:
	player = player_ref
	if player == null or player.firearm == null:
		return
	if not player.firearm.shot_fired.is_connected(_on_shot_fired):
		player.firearm.shot_fired.connect(_on_shot_fired)


func alert() -> void:
	if trainee != null and player != null:
		trainee.alert(player, TRIGGER_SECONDS)


func _on_shot_fired(_hit: bool, _headshot: bool) -> void:
	alert()


func _build_barriers() -> void:
	var low: CoverBarrier = CoverBarrierScript.new()
	low.name = "LowBarrier"
	low.size = LOW_SIZE
	low.position = Vector3(-1.4, 0.0, 0.0)
	add_child(low)
	# Body and warning stripe weld into one vertex-coloured mesh. The barrier
	# keeps its collision child, so cover queries are unaffected.
	MeshBatch.merge_vertex_colored(low, "BarrierBatch")
	barriers.append(low)

	var high: CoverBarrier = CoverBarrierScript.new()
	high.name = "HighBarrier"
	high.size = HIGH_SIZE
	high.position = Vector3(3.6, 0.0, 1.2)
	add_child(high)
	MeshBatch.merge_vertex_colored(high, "BarrierBatch")
	barriers.append(high)


func _build_trainee() -> void:
	trainee = CoverAgentScript.new()
	trainee.name = "Trainee"
	trainee.position = Vector3(1.0, 0.05, 3.8)
	trainee.rotation.y = PI
	add_child(trainee)
	# The visible body, head, and vest weld inside the Visual node so the
	# crouch animation still scales the whole silhouette.
	var visual := trainee.get_node_or_null("Visual") as Node3D
	if visual != null:
		MeshBatch.merge_vertex_colored(visual, "TraineeBatch")


func _build_sign() -> void:
	var label := Label3D.new()
	label.name = "Sign"
	label.text = "COVER DRILL\nfire to make the trainee take cover"
	label.font_size = 30
	label.pixel_size = 0.005
	label.outline_size = 7
	label.modulate = Color("#45E0D0")
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(1.0, 2.9, 3.8)
	add_child(label)
