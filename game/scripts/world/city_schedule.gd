class_name CitySchedule
extends RefCounted
## Time-and-weather rules shared by the crowd, traffic, and streamed city.
##
## The clock and weather director own the actual values; this file turns them
## into small multipliers so a pedestrian, a car, and the crowd streamer all
## agree on what rush hour, nightlife, and rain mean. Everything is a pure
## function of the hour and road wetness, which keeps the rules testable and
## deterministic across a reload.

## Morning and evening commute windows. The evening window runs longer because
## the city's nightlife starts while people are still heading home.
const MORNING_START := 7.0
const MORNING_END := 9.5
const EVENING_START := 16.0
const EVENING_END := 19.5
const NIGHT_START := 22.0
const NIGHT_END := 5.5


static func is_rush_hour(hour: float) -> bool:
	var wrapped := fposmod(hour, 24.0)
	return (
		(wrapped >= MORNING_START and wrapped < MORNING_END)
		or (wrapped >= EVENING_START and wrapped < EVENING_END)
	)


static func is_night(hour: float) -> bool:
	var wrapped := fposmod(hour, 24.0)
	return wrapped >= NIGHT_START or wrapped < NIGHT_END


## Walkers move briskly during the commute, linger after dark, and hurry when
## the pavement is wet.
static func pedestrian_speed_multiplier(hour: float, wetness: float) -> float:
	var value := 1.0
	if is_rush_hour(hour):
		value += 0.12
	elif is_night(hour):
		value -= 0.08
	value += 0.18 * clampf(wetness, 0.0, 1.0)
	return clampf(value, 0.78, 1.42)


## Chance of pausing at a corner. Rain strips most of the loitering out of the
## street; nightlife keeps a few more people standing around.
static func pedestrian_idle_multiplier(hour: float, wetness: float) -> float:
	var value := 1.0
	if is_rush_hour(hour):
		value *= 0.68
	elif is_night(hour):
		value *= 1.5
	value *= lerpf(1.0, 0.18, clampf(wetness, 0.0, 1.0))
	return clampf(value, 0.12, 1.8)


## Traffic flows a little faster at rush hour, thins out after dark, and slows
## on a wet carriageway.
static func traffic_speed_multiplier(hour: float, wetness: float) -> float:
	var value := 1.0
	if is_rush_hour(hour):
		value += 0.10
	elif is_night(hour):
		value -= 0.12
	value *= lerpf(1.0, 0.82, clampf(wetness, 0.0, 1.0))
	return clampf(value, 0.72, 1.15)


## The crowd streamer keeps the foreground working set visible, then shrinks
## the visual ring after dark and in heavy rain. The floor preserves the
## relocate ring so a hidden walker is never recycled into a spot that is still
## inside the visible band.
static func crowd_visible_radius(base_radius: float, hour: float, wetness: float) -> float:
	var value := base_radius
	if is_night(hour):
		value *= 0.90
	value *= lerpf(1.0, 0.70, clampf(wetness, 0.0, 1.0))
	return maxf(value, base_radius * 0.68)


## Short label for debug overlays and the weather-aware HUD.
static func phase_label(hour: float, wetness: float) -> String:
	if wetness > 0.55:
		return "SHELTER"
	if is_rush_hour(hour):
		return "RUSH"
	if is_night(hour):
		return "NIGHT"
	return "DAY"
