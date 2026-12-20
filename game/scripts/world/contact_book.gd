class_name ContactBook
extends Node
## Named contacts and the relationship state that remembers them.
##
## Contact definitions live here rather than in JSON because their trust rules
## are tied to the mission and side-job signals. The book never pays money or
## starts work; it only records a saved trust score, completed/failed counts,
## and the last reason it changed, so the phone and contract desk can read one
## source of truth.

signal relationship_changed(
	contact_id: String,
	trust: int,
	delta: int,
	tier_changed: bool
)

const MAX_TRUST := 100
const CONTACTS := [
	{
		"id": "rosa",
		"name": "Rosa",
		"role": "Fixer",
		"start_trust": 12,
		"summary": "First Job and the courier board.",
		"detail": (
			"Rosa texts short and pays on time. Story work and courier runs build "
			+ "her trust; a parcel left to expire does not."
		),
	},
	{
		"id": "kade",
		"name": "Kade",
		"role": "Fence",
		"start_trust": 8,
		"summary": "Chop shop and shakedown work.",
		"detail": (
			"Kade buys what the chop shop brings in and pays for pressure work. "
			+ "Delivered cars and collected debts build trust; lost cars and "
			+ "blown shakedowns do not."
		),
	},
	{
		"id": "mara",
		"name": "Mara",
		"role": "Landlady",
		"start_trust": 10,
		"summary": "Ash Row contracts and the boarding-house board.",
		"detail": (
			"Mara runs the boarding house on Ash Row and hears every rent-day "
			+ "excuse. Keeping her terraces quiet and her tenants paying builds "
			+ "her trust; blown deadlines do not."
		),
	},
	{
		"id": "nell",
		"name": "Nell",
		"role": "Bookkeeper",
		"start_trust": 6,
		"summary": "Ash Row ledgers and quiet collections.",
		"detail": (
			"Nell keeps the terrace rent book from her front room. Returned "
			+ "ledgers and delivered books build her trust; missed hand-offs "
			+ "and blown timers do not."
		),
	},
	{
		"id": "hollis",
		"name": "Hollis",
		"role": "Foreman",
		"start_trust": 9,
		"summary": "Kilnworks yard work and night haulage.",
		"detail": (
			"Hollis runs the Kilnworks yards and pays for loads that leave "
			+ "clean. Delivered crates and quiet docks build his trust; blown "
			+ "timers and police attention do not."
		),
	},
	{
		"id": "wren",
		"name": "Wren",
		"role": "Rail Clerk",
		"start_trust": 7,
		"summary": "Kilnworks manifests and freight ledgers.",
		"detail": (
			"Wren keeps the freight manifests in a gatehouse full of paper. "
			+ "Recovered waybills and delivered ledgers build her trust; "
			+ "missed hand-offs and lost paperwork do not."
		),
	},
	{
		"id": "sable",
		"name": "Sable",
		"role": "Broker",
		"start_trust": 6,
		"summary": "Meridian trades and the exchange floor.",
		"detail": (
			"Sable works the Meridian exchange and pays for positions closed "
			+ "quietly. Delivered ledgers and clean floor hand-offs build trust; "
			+ "missed windows and blown timers do not."
		),
	},
	{
		"id": "ivo",
		"name": "Ivo",
		"role": "Concierge",
		"start_trust": 8,
		"summary": "Meridian concourse keys and tower errands.",
		"detail": (
			"Ivo keeps the Meridian concourse running and knows every service "
			+ "door in the Spire. Returned keys and quiet errands build trust; "
			+ "blown hand-offs and lost parcels do not."
		),
	},
]

const TIERS := [
	{"min": 80, "name": "INNER CIRCLE"},
	{"min": 50, "name": "TRUSTED"},
	{"min": 20, "name": "KNOWN"},
	{"min": 0, "name": "STRANGER"},
]

var _state: Dictionary = {}


func _ready() -> void:
	add_to_group("contact_book")
	_ensure_defaults()


## Wires the live mission and side-job signals. Kept untyped so this node does
## not grow a compile-time dependency on every job script.
func setup(mission_ref = null, delivery_ref = null, theft_ref = null, intimidation_ref = null) -> void:
	_ensure_defaults()
	_connect(mission_ref, "mission_completed", _on_mission_completed)
	_connect(delivery_ref, "delivered", _on_delivery_delivered)
	_connect(delivery_ref, "run_expired", _on_delivery_expired)
	_connect(theft_ref, "delivered", _on_theft_delivered)
	_connect(theft_ref, "run_expired", _on_theft_expired)
	_connect(intimidation_ref, "collected", _on_intimidation_collected)
	_connect(intimidation_ref, "run_expired", _on_intimidation_expired)
	_connect(intimidation_ref, "run_failed", _on_intimidation_failed)


func contact_ids() -> Array[String]:
	var ids: Array[String] = []
	for definition in CONTACTS:
		ids.append(String(definition["id"]))
	return ids


func contacts() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for definition in CONTACTS:
		result.append(contact(String(definition["id"])))
	return result


## Snapshot for the contract desk, a future phone, and tests.
func contact(id: String) -> Dictionary:
	var definition := _definition(id)
	if definition.is_empty() or not _state.has(id):
		return {}
	var state: Dictionary = _state[id]
	var trust := int(state.get("trust", 0))
	var entry := {
		"id": id,
		"name": String(definition["name"]),
		"role": String(definition["role"]),
		"trust": trust,
		"tier": tier_for(trust),
		"next_tier_at": next_tier_at(trust),
		"completed": int(state.get("completed", 0)),
		"failed": int(state.get("failed", 0)),
		"last": String(state.get("last", "")),
		"summary": String(definition["summary"]),
		"detail": String(definition["detail"]),
	}
	return entry


func trust(id: String) -> int:
	if not _state.has(id):
		return 0
	return int((_state[id] as Dictionary).get("trust", 0))


func tier(id: String) -> String:
	return tier_for(trust(id))


func completed(id: String) -> int:
	if not _state.has(id):
		return 0
	return int((_state[id] as Dictionary).get("completed", 0))


func failed(id: String) -> int:
	if not _state.has(id):
		return 0
	return int((_state[id] as Dictionary).get("failed", 0))


static func tier_for(value: int) -> String:
	var clamped := clampi(value, 0, MAX_TRUST)
	for tier in TIERS:
		if clamped >= int(tier["min"]):
			return String(tier["name"])
	return "STRANGER"


## Next threshold above the current score, or -1 at the top tier.
static func next_tier_at(value: int) -> int:
	var clamped := clampi(value, 0, MAX_TRUST)
	for index in range(TIERS.size() - 1, -1, -1):
		var minimum := int(TIERS[index]["min"])
		if clamped < minimum:
			return minimum
	return -1


## Applies a relationship change. `outcome` is "", "completed", or "failed";
## every counted outcome also records a short reason for the detail card.
## `announce` flashes a toast on a tier change; job handlers pass false so the
## tier note cannot replace the job's own payout or failure message. Returns
## the clamped trust after the change.
func adjust(
	id: String,
	delta: int,
	reason := "",
	outcome := "",
	announce := true
) -> int:
	if not _state.has(id):
		return 0
	var state: Dictionary = _state[id]
	var before := int(state.get("trust", 0))
	var after := clampi(before + delta, 0, MAX_TRUST)
	state["trust"] = after
	if outcome == "completed":
		state["completed"] = int(state.get("completed", 0)) + 1
	elif outcome == "failed":
		state["failed"] = int(state.get("failed", 0)) + 1
	if not reason.is_empty():
		state["last"] = reason
	var changed := after != before
	var tier_changed := tier_for(before) != tier_for(after)
	if changed or not outcome.is_empty():
		relationship_changed.emit(id, after, after - before, tier_changed)
	if tier_changed:
		var message := "%s is now %s" % [
			String(_definition(id)["name"]), tier_for(after)
		]
		if announce:
			GameState.show_toast(message)
		else:
			GameState.record(GameState.CATEGORY_CONTACT, message)
	return after


func get_save_data() -> Dictionary:
	var data := {}
	for definition in CONTACTS:
		var id := String(definition["id"])
		var state: Dictionary = _state.get(id, {})
		data[id] = {
			"trust": int(state.get("trust", int(definition["start_trust"]))),
			"completed": int(state.get("completed", 0)),
			"failed": int(state.get("failed", 0)),
			"last": String(state.get("last", "")),
		}
	return data


## Older save files have no contacts block; they restore every contact at
## its authored starting trust instead of carrying live-session changes.
func load_save_data(data: Dictionary) -> void:
	_state.clear()
	_ensure_defaults()
	for definition in CONTACTS:
		var id := String(definition["id"])
		var raw: Variant = data.get(id, {})
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var source := raw as Dictionary
		var state: Dictionary = _state[id]
		state["trust"] = clampi(
			int(source.get("trust", int(definition["start_trust"]))),
			0,
			MAX_TRUST
		)
		state["completed"] = maxi(0, int(source.get("completed", 0)))
		state["failed"] = maxi(0, int(source.get("failed", 0)))
		state["last"] = String(source.get("last", ""))


func _ensure_defaults() -> void:
	for definition in CONTACTS:
		var id := String(definition["id"])
		if _state.has(id):
			continue
		_state[id] = {
			"trust": clampi(int(definition["start_trust"]), 0, MAX_TRUST),
			"completed": 0,
			"failed": 0,
			"last": "",
		}


func _definition(id: String) -> Dictionary:
	for definition in CONTACTS:
		if String(definition["id"]) == id:
			return definition
	return {}


func _connect(node: Node, signal_name: String, handler: Callable) -> void:
	if node == null or not is_instance_valid(node) or not node.has_signal(signal_name):
		return
	if node.is_connected(signal_name, handler):
		return
	node.connect(signal_name, handler)


## Maps a contract's authored giver name to a relationship id. Unknown givers
## fall back to Rosa, who hands out the first contract.
static func contact_id_for_giver(giver: String) -> String:
	var wanted := giver.strip_edges().to_lower()
	for definition in CONTACTS:
		if (
			String(definition["id"]) == wanted
			or String(definition["name"]).to_lower() == wanted
		):
			return String(definition["id"])
	return "rosa"


func _on_mission_completed(definition: MissionDefinition) -> void:
	var title := "Mission"
	var giver := "Rosa"
	if definition != null:
		title = definition.title
		giver = definition.giver
	adjust(
		contact_id_for_giver(giver),
		10,
		"%s complete" % title,
		"completed",
		false
	)


func _on_delivery_delivered(_payout: int) -> void:
	adjust("rosa", 4, "Courier run delivered", "completed", false)


func _on_delivery_expired() -> void:
	adjust("rosa", -2, "Courier run expired", "failed", false)


func _on_theft_delivered(_payout: int) -> void:
	adjust("kade", 6, "Car delivered to the chop shop", "completed", false)


func _on_theft_expired() -> void:
	adjust("kade", -2, "Theft run expired", "failed", false)


func _on_intimidation_collected(_payout: int) -> void:
	adjust("kade", 5, "Debt collected", "completed", false)


func _on_intimidation_expired() -> void:
	adjust("kade", -2, "Shakedown expired", "failed", false)


func _on_intimidation_failed(_reason: String) -> void:
	adjust("kade", -2, "Shakedown failed", "failed", false)
