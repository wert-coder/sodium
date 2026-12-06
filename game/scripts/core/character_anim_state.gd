class_name CharacterAnimState
extends RefCounted
## Shared locomotion and action state for every humanoid in the game.
##
## Owners feed one sample per frame: planar speed, whether the upper body is
## aiming, whether the body was just hit, and whether it is down. The machine
## applies speed hysteresis, action priority, and eased blend weights. The
## player, the crowd, and the police therefore agree on what "walking",
## "running", "aiming", "hit", and "down" mean even though each body uses a
## different animation source (imported clips, procedural pivots, or both).
##
## Locomotion and pose are deliberately separate. A sprinting officer who is
## aiming still runs his legs; [member state] only names the highest-priority
## pose so HUD and tests have one readable answer.

enum State { IDLE, WALK, RUN, AIM, HIT, DEATH }

## A walker must clear the enter speed to start walking, then only drops below
## the exit speed to stop. The gap stops a crowd from flickering between idle
## and walk at the edge of the navmesh.
const WALK_ENTER_SPEED := 0.18
const WALK_EXIT_SPEED := 0.10
## Running uses the same hysteresis so a walker who slows for a corner drops
## to a walk before stopping.
const RUN_ENTER_SPEED := 3.40
const RUN_EXIT_SPEED := 2.90
const BLEND_RATE := 9.0
const ACTION_BLEND_RATE := 11.0
const DEATH_BLEND_RATE := 3.6

var state := State.IDLE
var previous_state := State.IDLE
var locomotion := State.IDLE
var state_time := 0.0
var transition_count := 0
## 0 = idle, 1 = full locomotion. Owners use this to keep a walk cycle running
## while the upper body aims or flinches.
var move_blend := 0.0
## 0 = walk cadence, 1 = run cadence.
var run_blend := 0.0
## 0 = hands down, 1 = weapon/guard pose.
var aim_blend := 0.0
## 0 = neutral, 1 = impact flinch.
var hit_blend := 0.0
## 0 = standing, 1 = collapsed. Drives the death fall and survives respawn in
## reverse so the body stands back up instead of snapping upright.
var death_blend := 0.0


## Samples one frame. Action states win over locomotion in this order:
## death, hit, aim, run, walk, idle. Aiming while running keeps the run legs
## and reports AIM as the pose, which is what the upper-body rig needs.
func update(
	delta: float,
	speed: float,
	aiming: bool,
	hit: bool,
	dead: bool
) -> State:
	speed = maxf(0.0, speed)
	var next_locomotion := _next_locomotion(speed)
	if next_locomotion != locomotion:
		locomotion = next_locomotion

	var next_state := locomotion
	if dead:
		next_state = State.DEATH
	elif hit:
		next_state = State.HIT
	elif aiming:
		next_state = State.AIM

	if next_state != state:
		previous_state = state
		state = next_state
		state_time = 0.0
		transition_count += 1
	else:
		state_time += delta

	var blend := 1.0 - exp(-BLEND_RATE * delta)
	move_blend = lerpf(move_blend, 1.0 if locomotion != State.IDLE else 0.0, blend)
	run_blend = lerpf(run_blend, 1.0 if locomotion == State.RUN else 0.0, blend)
	var action_blend := 1.0 - exp(-ACTION_BLEND_RATE * delta)
	aim_blend = lerpf(aim_blend, 1.0 if state == State.AIM else 0.0, action_blend)
	hit_blend = lerpf(hit_blend, 1.0 if state == State.HIT else 0.0, action_blend)
	death_blend = move_toward(
		death_blend,
		1.0 if dead else 0.0,
		DEATH_BLEND_RATE * delta
	)
	return state


func _next_locomotion(speed: float) -> State:
	if locomotion == State.RUN:
		if speed <= WALK_EXIT_SPEED:
			return State.IDLE
		if speed < RUN_EXIT_SPEED:
			return State.WALK
		return State.RUN
	if speed >= RUN_ENTER_SPEED:
		return State.RUN
	if speed >= WALK_ENTER_SPEED:
		return State.WALK
	if locomotion == State.WALK and speed > WALK_EXIT_SPEED:
		return State.WALK
	return State.IDLE


func is_moving() -> bool:
	return locomotion != State.IDLE


func is_running() -> bool:
	return locomotion == State.RUN


func state_name() -> String:
	return name_of(state)


func locomotion_name() -> String:
	return name_of(locomotion)


static func name_of(value: State) -> String:
	return String(State.keys()[value])


## Speed-matched cycle rate shared by imported clips and procedural rigs.
## `reference_speed` is the metre-per-second speed at which the cycle plays at
## 1.0; the clamps keep a stopped or sprinting body from looking mechanical.
static func speed_scale(
	speed: float,
	reference_speed: float,
	minimum := 0.62,
	maximum := 2.2
) -> float:
	if reference_speed <= 0.0:
		return 1.0
	return clampf(speed / reference_speed, minimum, maximum)
