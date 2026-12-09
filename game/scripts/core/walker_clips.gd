class_name WalkerClips
extends RefCounted
## Shared animation setup for the CC0 Tevy walker.
##
## The shipped GLB marks every clip LOOP_NONE, so an AnimationPlayer stops on
## the final key after one pass. That froze every walker in a mid-stride pose
## and let later pose code accumulate on bones the mixer had stopped writing.
## Locomotion clips must loop; the one-shot clips stay untouched.

const LOOPING := ["idle", "walk"]


static func configure(anim: AnimationPlayer) -> void:
	if anim == null:
		return
	for clip_name in LOOPING:
		if not anim.has_animation(clip_name):
			continue
		var clip := anim.get_animation(clip_name)
		if clip != null and clip.loop_mode == Animation.LOOP_NONE:
			clip.loop_mode = Animation.LOOP_LINEAR
