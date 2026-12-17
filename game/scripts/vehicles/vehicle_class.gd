class_name VehicleClass
extends RefCounted
## Data table for the drivable vehicle classes.
##
## The base [Vehicle] owns one shared driving model; a class only scales the
## numbers the model already understands, so a coupe, a van, and a motorbike
## all brake, slide, and crash through the same code path. Body dimensions and
## wheel placement live in [VehicleBody] because they describe geometry rather
## than handling, and the garage owns the purchase prices so the car lot, the
## save file, and the phone all read one source of truth.

const DEFAULT_ID := "sedan"
## Display order for the car lot, docs, and tests.
const ORDER := ["sedan", "coupe", "muscle", "van", "bike"]

const CLASSES := {
	"sedan": {
		"vehicle_id": "marrow_4door",
		"name": "Marrow 4-door",
		"category": "Sedan",
		"style": "sedan",
		"summary": "Cheap, stable, four doors",
		"top_speed": 28.0,
		"power": 1.0,
		"brakes": 1.0,
		"grip": 1.0,
		"steer": 1.0,
		"damage_taken": 1.0,
		"price": 600,
		"theft_bonus": 0,
	},
	"coupe": {
		"vehicle_id": "vesper_gt",
		"name": "Vesper GT",
		"category": "Coupe",
		"style": "coupe",
		"summary": "Fast, fragile, two doors",
		"top_speed": 35.0,
		"power": 1.20,
		"brakes": 1.14,
		"grip": 1.06,
		"steer": 1.06,
		"damage_taken": 1.22,
		"price": 3200,
		"theft_bonus": 140,
	},
	"muscle": {
		"vehicle_id": "rook_v8",
		"name": "Rook V8",
		"category": "Muscle",
		"style": "muscle",
		"summary": "Loud, loose, quick off the line",
		"top_speed": 32.0,
		"power": 1.32,
		"brakes": 0.94,
		"grip": 0.90,
		"steer": 0.94,
		"damage_taken": 0.92,
		"price": 4500,
		"theft_bonus": 180,
	},
	"van": {
		"vehicle_id": "hauler",
		"name": "Hauler",
		"category": "Van",
		"style": "van",
		"summary": "Heavy, slow, hard to break",
		"top_speed": 22.0,
		"power": 1.06,
		"brakes": 0.86,
		"grip": 0.94,
		"steer": 0.78,
		"damage_taken": 0.68,
		"price": 2400,
		"theft_bonus": 90,
	},
	"bike": {
		"vehicle_id": "wasp",
		"name": "Wasp",
		"category": "Motorbike",
		"style": "bike",
		"summary": "Nimble, exposed, no reverse gear worth using",
		"top_speed": 34.0,
		"power": 1.38,
		"brakes": 1.08,
		"grip": 1.02,
		"steer": 1.32,
		"damage_taken": 1.65,
		"price": 900,
		"theft_bonus": 60,
	},
}


static func resolve(id: String) -> String:
	return id if CLASSES.has(id) else DEFAULT_ID


static func spec(id: String) -> Dictionary:
	return CLASSES.get(resolve(id), CLASSES[DEFAULT_ID]) as Dictionary


static func name_for(id: String) -> String:
	return String(spec(id).get("name", "Marrow 4-door"))


static func category_for(id: String) -> String:
	return String(spec(id).get("category", "Sedan"))


static func style_for(id: String) -> String:
	return String(spec(id).get("style", "sedan"))


static func price_for(id: String) -> int:
	return int(spec(id).get("price", 600))


static func top_speed_for(id: String) -> float:
	return float(spec(id).get("top_speed", 28.0))


static func power_for(id: String) -> float:
	return float(spec(id).get("power", 1.0))


static func brakes_for(id: String) -> float:
	return float(spec(id).get("brakes", 1.0))


static func grip_for(id: String) -> float:
	return float(spec(id).get("grip", 1.0))


static func steer_for(id: String) -> float:
	return float(spec(id).get("steer", 1.0))


static func damage_taken_for(id: String) -> float:
	return float(spec(id).get("damage_taken", 1.0))


static func vehicle_id_for(id: String) -> String:
	return String(spec(id).get("vehicle_id", "marrow_4door"))


static func class_for_vehicle_id(vehicle_id: String) -> String:
	for id in ORDER:
		if vehicle_id_for(id) == vehicle_id:
			return id
	return DEFAULT_ID


## Extra cash a chop-shop hand-over pays for a rarer class. The default job
## target is still the sedan, so `payout_for("sedan")` stays the published $350.
static func theft_bonus_for(id: String) -> int:
	return int(spec(id).get("theft_bonus", 0))


static func payout_for(id: String, base_payout: int) -> int:
	return base_payout + theft_bonus_for(id)


static func is_two_wheeler(id: String) -> bool:
	return resolve(id) == "bike"


## True when the class can be sold from the safehouse car lot. Every class is
## currently street legal enough for the lot; kept as a method so a future
## locked class can be filtered without touching the menu.
static func purchasable(id: String) -> bool:
	return CLASSES.has(id)
