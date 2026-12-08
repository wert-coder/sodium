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
## chunk of condition, but the car still drives until E4-8 adds breakdowns.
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
