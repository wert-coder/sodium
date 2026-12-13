class_name PedestrianPoseModifier
extends SkeletonModifier3D
## Additive idle poses for the shared tevy walker skeleton.
##
## The imported crowd only ships idle/look/walk/wave clips. This modifier runs
## after the AnimationPlayer and layers small local bone rotations for phone,
## smoking, talking, leaning, sitting, and sheltering, blended by `weight` so a
## walker never pops into a pose when an idle begins or ends.

var activity := PedestrianActivity.Kind.NONE
var phase := 0.0
var weight := 0.0

var _bone: Dictionary = {}
var _ready := false


func _process_modification_with_delta(_delta: float) -> void:
	if weight <= 0.001 or activity == PedestrianActivity.Kind.NONE:
		return
	if not _ready:
		_ready = true
		var skeleton := get_skeleton()
		if skeleton == null:
			return
		for bone_name in [
			"spine", "chest", "head", "upperarm_L", "forearm_L",
			"upperarm_R", "forearm_R", "thigh_L", "calf_L", "thigh_R", "calf_R",
		]:
			_bone[bone_name] = skeleton.find_bone(bone_name)
	match activity:
		PedestrianActivity.Kind.PHONE:
			_phone()
		PedestrianActivity.Kind.SMOKE:
			_smoke()
		PedestrianActivity.Kind.TALK:
			_talk()
		PedestrianActivity.Kind.LEAN:
			_lean()
		PedestrianActivity.Kind.SIT:
			_sit()
		PedestrianActivity.Kind.SHELTER:
			_shelter()
		PedestrianActivity.Kind.VENDOR:
			_vendor()
		PedestrianActivity.Kind.BROWSE:
			_browse()
		PedestrianActivity.Kind.CORNERED:
			_cornered()
		_:
			pass

## Rotate a bone around one of its own local axes. Bone axes differ per joint,
## but local +X is consistently the hinge for elbows, knees, and the neck.
func _rotate(bone_name: String, axis: Vector3, angle: float) -> void:
	var index: int = int(_bone.get(bone_name, -1))
	if index < 0:
		return
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	var pose := skeleton.get_bone_pose(index)
	pose.basis = pose.basis * Basis(axis.normalized(), angle * weight)
	skeleton.set_bone_pose(index, pose)


func _phone() -> void:
	# Right hand raised to the ear, elbow out, head tipped toward the screen.
	_rotate("upperarm_R", Vector3.BACK, -2.90)
	_rotate("upperarm_R", Vector3.RIGHT, -1.10)
	_rotate("forearm_R", Vector3.RIGHT, 2.50)
	_rotate("head", Vector3.RIGHT, 0.12 + sin(phase * 1.7) * 0.012)
	_rotate("spine", Vector3.RIGHT, -0.035)


func _smoke() -> void:
	# A shorter drag: hand in front of the mouth, elbow down, slow exhale beat.
	_rotate("upperarm_R", Vector3.BACK, -0.20)
	_rotate("upperarm_R", Vector3.RIGHT, 1.30)
	_rotate("forearm_R", Vector3.RIGHT, 2.50)
	_rotate("head", Vector3.UP, 0.16)
	_rotate("head", Vector3.RIGHT, 0.06 + sin(phase * 1.2) * 0.018)
	_rotate("chest", Vector3.RIGHT, 0.02)


func _talk() -> void:
	# Open hand out at chest height on the left, small counter-beat on the
	# right, with the head turning toward the person being addressed.
	var gesture := sin(phase * 2.1) * 0.12
	_rotate("upperarm_L", Vector3.BACK, 2.40 + gesture)
	_rotate("upperarm_L", Vector3.RIGHT, 1.60)
	_rotate("forearm_L", Vector3.RIGHT, 1.30 + gesture * 0.7)
	_rotate("upperarm_R", Vector3.BACK, -0.25)
	_rotate("upperarm_R", Vector3.RIGHT, 0.30)
	_rotate("forearm_R", Vector3.RIGHT, 0.45)
	_rotate("head", Vector3.UP, sin(phase * 1.3) * 0.16)
	_rotate("chest", Vector3.UP, sin(phase * 0.8) * 0.035)


func _lean() -> void:
	# Weight on one hip, one knee relaxed, shoulders counter-tilted.
	_rotate("spine", Vector3.BACK, 0.10)
	_rotate("chest", Vector3.BACK, 0.04)
	_rotate("head", Vector3.BACK, -0.05)
	_rotate("thigh_L", Vector3.RIGHT, -0.10)
	_rotate("calf_L", Vector3.RIGHT, 0.18)
	_rotate("thigh_R", Vector3.RIGHT, 0.04)


func _sit() -> void:
	# Thighs forward, knees down, torso slightly forward, hands on the thighs.
	_rotate("thigh_L", Vector3.RIGHT, -1.30)
	_rotate("thigh_R", Vector3.RIGHT, -1.30)
	_rotate("calf_L", Vector3.RIGHT, 1.18)
	_rotate("calf_R", Vector3.RIGHT, 1.18)
	_rotate("spine", Vector3.RIGHT, 0.10)
	_rotate("head", Vector3.RIGHT, -0.04)
	_rotate("upperarm_L", Vector3.BACK, 0.05)
	_rotate("upperarm_R", Vector3.BACK, -0.05)
	_rotate("upperarm_L", Vector3.RIGHT, 0.20)
	_rotate("upperarm_R", Vector3.RIGHT, 0.20)
	_rotate("forearm_L", Vector3.RIGHT, 0.25)
	_rotate("forearm_R", Vector3.RIGHT, 0.25)


func _shelter() -> void:
	# Hunched shoulders, arms folded across the chest, a small shiver.
	var shiver := sin(phase * 2.6) * 0.012
	_rotate("spine", Vector3.RIGHT, 0.09 + shiver)
	_rotate("chest", Vector3.RIGHT, 0.06)
	_rotate("head", Vector3.RIGHT, 0.12)
	_rotate("upperarm_L", Vector3.BACK, 0.90)
	_rotate("upperarm_R", Vector3.BACK, -0.90)
	_rotate("upperarm_L", Vector3.RIGHT, 1.20)
	_rotate("upperarm_R", Vector3.RIGHT, 1.20)
	_rotate("forearm_L", Vector3.RIGHT, 2.00)
	_rotate("forearm_R", Vector3.RIGHT, 2.00)


func _vendor() -> void:
	# Behind the cart: torso over the counter, both hands working, head down
	# on the produce with a slow alternating reach between the crates.
	var reach := sin(phase * 1.8) * 0.10
	_rotate("spine", Vector3.RIGHT, 0.12)
	_rotate("chest", Vector3.RIGHT, 0.05)
	_rotate("head", Vector3.RIGHT, 0.20)
	_rotate("head", Vector3.UP, sin(phase * 0.7) * 0.14)
	_rotate("upperarm_L", Vector3.BACK, 1.15 + reach)
	_rotate("upperarm_R", Vector3.BACK, -1.15 + reach)
	_rotate("upperarm_L", Vector3.RIGHT, 0.25)
	_rotate("upperarm_R", Vector3.RIGHT, 0.25)
	_rotate("forearm_L", Vector3.RIGHT, 1.30 - reach)
	_rotate("forearm_R", Vector3.RIGHT, 1.30 + reach)
	_rotate("chest", Vector3.UP, sin(phase * 0.9) * 0.03)


func _browse() -> void:
	# Window shopper: weight forward, left hand tucked behind the back, head
	# scanning the display. The right hand keeps the shopping bag it carries.
	var scan := sin(phase * 0.55) * 0.18
	_rotate("spine", Vector3.RIGHT, 0.05)
	_rotate("head", Vector3.RIGHT, 0.06 + sin(phase * 0.9) * 0.03)
	_rotate("head", Vector3.UP, scan)
	_rotate("upperarm_L", Vector3.BACK, -0.55)
	_rotate("upperarm_L", Vector3.RIGHT, -0.10)
	_rotate("forearm_L", Vector3.RIGHT, 0.85)
	_rotate("upperarm_R", Vector3.BACK, -0.10)
	_rotate("forearm_R", Vector3.RIGHT, 0.18)
	_rotate("thigh_L", Vector3.RIGHT, -0.05)


func _cornered() -> void:
	# Holdup victim: weight rocked back, both hands up at head height with the
	# palms out, and a small flinch so the pose reads as fear rather than a
	# stretch. The left elbow folds the near hand up to the face; the mirrored
	# right upper arm needs the opposite RIGHT sign to lift clear of the chest
	# instead of reaching across it.
	var flinch := sin(phase * 3.1) * 0.025
	_rotate("spine", Vector3.BACK, 0.06 + flinch)
	_rotate("chest", Vector3.BACK, 0.035)
	_rotate("head", Vector3.BACK, 0.10 + flinch)
	_rotate("upperarm_L", Vector3.BACK, 2.30)
	_rotate("upperarm_L", Vector3.RIGHT, 1.05)
	_rotate("forearm_L", Vector3.RIGHT, 2.30)
	_rotate("upperarm_R", Vector3.BACK, -2.30)
	_rotate("upperarm_R", Vector3.RIGHT, -1.05)
	_rotate("forearm_R", Vector3.RIGHT, 1.00)
	_rotate("thigh_L", Vector3.RIGHT, -0.06)
	_rotate("calf_L", Vector3.RIGHT, 0.10)
