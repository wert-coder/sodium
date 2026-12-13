class_name VehicleDamage
extends RefCounted
## Pure directional damage model for the driven sedan.
##
## A crash point is classified into one of four body zones by comparing the
## impact's local coordinates against the body's half length and half width.
## Each zone keeps its own accumulated damage so the garage, the panel visuals,
## and the lights can all tell which corner took the hit. The model is
## node-free so zone mapping, damage totals, and repair can be asserted without
## a scene.

const ZONES := ["front", "rear", "left", "right"]
const HALF_LENGTH := 2.35
const HALF_WIDTH := 0.98
const MAX_ZONE_DAMAGE := 100.0
const DAMAGE_PER_SPEED := 1.2
const MIN_DAMAGE := 4.0
const MAX_DAMAGE := 28.0
## A zone at or above this fraction is visibly caved in and its lamp dims.
const VISIBLE_DAMAGE := 0.28
const LIGHT_DAMAGE := 0.35


## E4-8 engine wear. A car keeps driving below 62 condition but loses power,
## top speed, and braking; smoke starts at 46 and a low-condition hit can stall
## the engine. The floors are deliberately high enough to limp back to the
## garage instead of stranding the player.
const FULL_POWER_CONDITION := 62.0
const POWER_FLOOR := 0.55
const FULL_TOP_SPEED_CONDITION := 70.0
const TOP_SPEED_FLOOR := 0.70
const FULL_BRAKE_CONDITION := 55.0
const BRAKE_FLOOR := 0.70
const STEER_PULL_LIMIT := 0.16
const SMOKE_CONDITION := 46.0
const HEAVY_SMOKE_CONDITION := 22.0
const STALL_CONDITION := 26.0
const STALL_MIN_DAMAGE := 8.0
const STALL_COOLDOWN := 7.0
const STALL_RESTART_SECONDS := 2.4
## A hard hit puffs the bonnet even before continuous smoke starts.
const SMOKE_BURST_DAMAGE := 10.0


## Classifies a point in the car's local space. Forward is -Z, right is +X.
## The point is normalised by the body half extents first, so a corner hit is
## assigned to the panel it actually struck rather than simply the longer axis.
static func zone_for(local_point: Vector3) -> String:
	var longitudinal := absf(local_point.z) / HALF_LENGTH
	var lateral := absf(local_point.x) / HALF_WIDTH
	if longitudinal >= lateral:
		return "front" if local_point.z < 0.0 else "rear"
	return "left" if local_point.x < 0.0 else "right"


## Same forgiving curve the garage already used: a hard hit costs a visible
## chunk of condition, and [Vehicle] turns that condition into progressive
## engine wear, smoke, and a possible stall.
static func damage_for(impact_speed: float) -> float:
	return clampf(impact_speed * DAMAGE_PER_SPEED, MIN_DAMAGE, MAX_DAMAGE)


static func accumulate(current: float, damage: float) -> float:
	return clampf(current + damage, 0.0, MAX_ZONE_DAMAGE)


static func severity(zone_damage: float) -> float:
	return clampf(zone_damage / MAX_ZONE_DAMAGE, 0.0, 1.0)


## Cosmetic patch scale. Even a light hit leaves a readable crumple, while a
## wrecked panel spreads across most of its body side.
static func patch_scale(zone_damage: float) -> float:
	return lerpf(0.62, 1.34, severity(zone_damage))


static func zone_label(zone: String) -> String:
	return zone.capitalize()


## Engine drive available at this condition. A healthy car makes full power;
## a 25% car still pushes about 73%, which is enough to reach a garage.
static func engine_power(condition: float) -> float:
	var health := clampf(condition, 0.0, MAX_ZONE_DAMAGE)
	if health >= FULL_POWER_CONDITION:
		return 1.0
	return lerpf(POWER_FLOOR, 1.0, health / FULL_POWER_CONDITION)


## Top-speed share. It fades later than power so a badly damaged car can still
## hold traffic speed and is not forced onto the pavement.
static func top_speed_scale(condition: float) -> float:
	var health := clampf(condition, 0.0, MAX_ZONE_DAMAGE)
	if health >= FULL_TOP_SPEED_CONDITION:
		return 1.0
	return lerpf(TOP_SPEED_FLOOR, 1.0, health / FULL_TOP_SPEED_CONDITION)


## Brake share. Service brakes resist damage better than the engine, so a
## limping car still stops predictably.
static func brake_scale(condition: float) -> float:
	var health := clampf(condition, 0.0, MAX_ZONE_DAMAGE)
	if health >= FULL_BRAKE_CONDITION:
		return 1.0
	return lerpf(BRAKE_FLOOR, 1.0, health / FULL_BRAKE_CONDITION)


## A bent front corner drags the steering toward the damaged panel. The sign
## matches the drive input: a positive value pulls left.
static func steer_pull(zones: Dictionary) -> float:
	var left := float(zones.get("left", 0.0))
	var right := float(zones.get("right", 0.0))
	return clampf((left - right) / MAX_ZONE_DAMAGE, -1.0, 1.0) * STEER_PULL_LIMIT


## 0–1 bonnet smoke. Light steam starts at 46 and the plume thickens toward the
## heavy smoke band at 22 before a wreck.
static func smoke_level(condition: float) -> float:
	var health := clampf(condition, 0.0, MAX_ZONE_DAMAGE)
	if health >= SMOKE_CONDITION:
		return 0.0
	if health >= HEAVY_SMOKE_CONDITION:
		return lerpf(
			0.30,
			0.62,
			inverse_lerp(SMOKE_CONDITION, HEAVY_SMOKE_CONDITION, health)
		)
	return lerpf(0.62, 1.0, clampf(1.0 - health / HEAVY_SMOKE_CONDITION, 0.0, 1.0))


static func is_heavy_smoke(condition: float) -> bool:
	return condition < SMOKE_CONDITION and condition <= HEAVY_SMOKE_CONDITION


## Whether a fresh hit should cut the engine. Cooldown is owned by the vehicle
## so two sides of a crash cannot stall on the same frame.
static func should_stall(
	condition: float,
	damage: float,
	cooldown: float
) -> bool:
	return (
		condition > 0.0
		and condition <= STALL_CONDITION
		and damage >= STALL_MIN_DAMAGE
		and cooldown <= 0.0
	)


## Everything the driving loop and HUD need from the current condition and
## panel damage. Keeping it in one dictionary makes the contract testable
## without a scene.
static func performance_for(
	condition: float,
	zones: Dictionary
) -> Dictionary:
	var health := clampf(condition, 0.0, MAX_ZONE_DAMAGE)
	var smoke := smoke_level(health)
	return {
		"power": engine_power(health),
		"top_speed": top_speed_scale(health),
		"brakes": brake_scale(health),
		"steer_pull": steer_pull(zones),
		"smoke": smoke,
		"heavy_smoke": smoke >= 0.62,
		"stall_risk": health <= STALL_CONDITION,
	}
