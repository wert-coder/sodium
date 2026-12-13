class_name PedestrianActivity
extends RefCounted
## Pure idle-activity rules shared by the pedestrian controller, the pose
## modifier, and the acceptance suite.
##
## Activity is chosen from the walker's stable seed plus the current weather,
## so the same street corner produces the same kind of pause on a reload. Rain
## takes priority: a walker with a nearby doorway heads for shelter instead of
## lingering in the open.

enum Kind {
	NONE, LOOK, TALK, PHONE, SMOKE, LEAN, SIT, SHELTER, VENDOR, BROWSE, CORNERED
}

## Above this wetness the street is treated as properly raining, matching the
## crowd streamer's shelter band.
const RAIN_WETNESS := 0.55
const BENCH_REACH := 2.4
const SHELTER_REACH := 24.0
## Seated walkers fold the imported hips down to the bench slats; the rest
## pose puts the hip joint just under a metre above the feet.
const HIP_HEIGHT := 0.94
## Idle stops shorter than this stay a plain look-around rather than starting
## a prop or a seated pose.
const MIN_ACTIVITY_SECONDS := 1.2


## Deterministic 0–99 roll. Seeds are stable integers assigned by the city, so
## no random state is consumed and a reload reproduces the same activities.
static func roll(seed_value: int) -> int:
	var mixed := seed_value * 1103515245 + 12345
	mixed = (mixed ^ (mixed / 65536)) * 2654435761
	return posmod(mixed / 65536, 100)


static func choose(
	seed_value: int,
	wetness: float,
	is_night: bool,
	has_bench: bool,
	has_shelter: bool
) -> int:
	var pick := roll(seed_value)
	if wetness >= RAIN_WETNESS and has_shelter:
		return Kind.SHELTER
	if has_bench and pick < 16:
		return Kind.SIT
	if is_night:
		if pick < 44:
			return Kind.TALK
		if pick < 62:
			return Kind.SMOKE
		if pick < 80:
			return Kind.PHONE
		if pick < 90:
			return Kind.LOOK
		return Kind.LEAN
	if pick < 46:
		return Kind.TALK
	if pick < 68:
		return Kind.PHONE
	if pick < 84:
		return Kind.LOOK
	if pick < 92:
		return Kind.LEAN
	return Kind.SMOKE


static func label(kind: int) -> String:
	match kind:
		Kind.LOOK:
			return "look"
		Kind.TALK:
			return "talk"
		Kind.PHONE:
			return "phone"
		Kind.SMOKE:
			return "smoke"
		Kind.LEAN:
			return "lean"
		Kind.SIT:
			return "sit"
		Kind.SHELTER:
			return "shelter"
		Kind.VENDOR:
			return "vendor"
		Kind.BROWSE:
			return "browse"
		Kind.CORNERED:
			return "cornered"
		_:
			return "none"


static func is_seated(kind: int) -> bool:
	return kind == Kind.SIT


static func is_shelter(kind: int) -> bool:
	return kind == Kind.SHELTER


## Activities that need a hand prop attached to the imported hand bone.
static func prop_kind(kind: int) -> String:
	match kind:
		Kind.PHONE:
			return "phone"
		Kind.SMOKE:
			return "cigarette"
		_:
			return ""


## Whether the activity needs the walker stopped and posed rather than simply
## replaying the idle clip.
static func needs_pose(kind: int) -> bool:
	return kind in [
		Kind.TALK,
		Kind.PHONE,
		Kind.SMOKE,
		Kind.LEAN,
		Kind.SIT,
		Kind.SHELTER,
		Kind.VENDOR,
		Kind.BROWSE,
		Kind.CORNERED,
	]
