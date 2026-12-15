class_name MissionCatalog
extends Node
## Ordered authored contracts and their progression.
##
## The catalog owns unlock order and per-mission completion, not run state:
## `MissionManager` still runs one definition at a time and owns checkpoints,
## timers, markers, failure, and payout. Completing a contract unlocks the next
## one; the phone's CONTRACTS tab reads this list and may start an available
## contract. The catalog never pays money or starts a side job.

signal contracts_changed

const CATALOG_PATH := "res://data/missions/catalog.json"

var mission: MissionManager = null

var completed: Dictionary = {}
var active_id := ""

var _catalog: Array[Dictionary] = []
var _paths: Dictionary = {}


func _ready() -> void:
	add_to_group("mission_catalog")


func setup(mission_ref: MissionManager) -> bool:
	mission = mission_ref
	if not _load_catalog():
		return false
	if mission != null:
		if not mission.mission_started.is_connected(_on_mission_started):
			mission.mission_started.connect(_on_mission_started)
		if not mission.mission_completed.is_connected(_on_mission_completed):
			mission.mission_completed.connect(_on_mission_completed)
		if mission.definition != null:
			_on_mission_started(mission.definition)
	contracts_changed.emit()
	return true


func _load_catalog() -> bool:
	_catalog.clear()
	_paths.clear()
	var file := FileAccess.open(CATALOG_PATH, FileAccess.READ)
	if file == null:
		push_error("[MissionCatalog] Could not open %s" % CATALOG_PATH)
		return false
	var text := file.get_as_text()
	file.close()

	var json := JSON.new()
	if json.parse(text) != OK:
		push_error(
			"[MissionCatalog] %s:%d — %s"
			% [CATALOG_PATH, json.get_error_line(), json.get_error_message()]
		)
		return false
	if typeof(json.data) != TYPE_DICTIONARY:
		push_error("[MissionCatalog] %s must contain a JSON object" % CATALOG_PATH)
		return false

	var missions_value: Variant = (json.data as Dictionary).get("missions")
	if typeof(missions_value) != TYPE_ARRAY:
		push_error("[MissionCatalog] missions must be an array")
		return false
	for raw in missions_value as Array:
		if typeof(raw) != TYPE_DICTIONARY:
			push_error("[MissionCatalog] every mission entry must be an object")
			continue
		var entry := raw as Dictionary
		var mission_id := str(entry.get("id", "")).strip_edges()
		var path := str(entry.get("path", "")).strip_edges()
		if mission_id.is_empty() or path.is_empty():
			push_error("[MissionCatalog] every entry needs id and path")
			continue
		if _paths.has(mission_id):
			push_error("[MissionCatalog] duplicate mission id '%s'" % mission_id)
			continue
		var definition := MissionDefinition.load_file(path)
		if definition == null:
			push_error("[MissionCatalog] could not load '%s' from %s" % [mission_id, path])
			continue
		if definition.id != mission_id:
			push_error(
				"[MissionCatalog] entry '%s' points at mission '%s'"
				% [mission_id, definition.id]
			)
			continue
		_paths[mission_id] = path
		_catalog.append({
			"id": mission_id,
			"path": path,
			"title": definition.title,
			"reward": definition.reward,
			"steps": definition.step_count(),
			"giver": str(entry.get("giver", "Rosa")),
			"brief": str(entry.get("brief", "")),
		})
	return not _catalog.is_empty()


## Live view for the phone and tests. Status is derived from the runner, so a
## failed run, a completed run, and an untouched contract never disagree with
## the active marker.
func entries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for index in _catalog.size():
		var entry: Dictionary = _catalog[index].duplicate()
		entry["status"] = _status_for(index)
		entry["unlocked"] = _unlocked(index)
		entry["completed"] = completed.has(entry["id"])
		entry["active"] = _is_active(entry["id"])
		result.append(entry)
	return result


func count() -> int:
	return _catalog.size()


func completed_count() -> int:
	return completed.size()


func path_for(mission_id: String) -> String:
	return str(_paths.get(mission_id, ""))


func title_for(mission_id: String) -> String:
	var entry := entry_for(mission_id)
	return str(entry.get("title", ""))


func entry_for(mission_id: String) -> Dictionary:
	for entry in entries():
		if str(entry.get("id", "")) == mission_id:
			return entry
	return {}


func can_start(mission_id: String) -> bool:
	var index := _index_of(mission_id)
	if index < 0 or mission == null:
		return false
	return _status_for(index) == "AVAILABLE"


## Starts an available authored contract. The runner owns the actual load, so
## a malformed definition still fails safely without marking anything unlocked.
func start(mission_id: String) -> bool:
	if not can_start(mission_id):
		return false
	var path := path_for(mission_id)
	if path.is_empty():
		return false
	if not mission.start_mission(path):
		return false
	active_id = mission_id
	contracts_changed.emit()
	return true


## Save restore: switch the runner to the saved mission before the manager
## applies its step and checkpoint data. A non-catalog test mission simply
## clears the active contract.
func prepare_load(saved_id: String) -> void:
	if mission == null:
		return
	if saved_id.is_empty():
		active_id = ""
		return
	if mission.definition != null and mission.definition.id == saved_id:
		active_id = _active_id_for(saved_id)
		return
	if _can_load(saved_id) and mission.start_mission(path_for(saved_id), true):
		active_id = _active_id_for(saved_id)
	else:
		active_id = ""


## Older saves have no catalog block. After the runner applies its state, mark
## a finished authored mission complete and keep the catalog's active pointer in
## sync with the live definition.
func reconcile() -> void:
	if mission == null or mission.definition == null:
		return
	var mission_id := mission.definition.id
	if not _paths.has(mission_id):
		return
	if mission.state == "done":
		completed[mission_id] = true
		active_id = ""
	elif not completed.has(mission_id):
		active_id = mission_id
	contracts_changed.emit()


func _active_id_for(mission_id: String) -> String:
	if mission != null and mission.state == "done":
		return ""
	return mission_id if _can_restore(mission_id) else ""


## A saved active id is only restorable when it is a known, unfinished entry
## whose predecessor is already complete. Corrupt or hand-edited saves cannot
## skip the unlock order.
func _can_restore(mission_id: String) -> bool:
	if completed.has(mission_id):
		return false
	return _can_load(mission_id)


## Loading a finished definition is valid: the runner needs it to apply the
## saved `done` state, but the catalog must not point at it as active work.
func _can_load(mission_id: String) -> bool:
	var index := _index_of(mission_id)
	if index < 0:
		return false
	return completed.has(mission_id) or _unlocked(index)


func get_save_data() -> Dictionary:
	var completed_ids := completed.keys()
	completed_ids.sort()
	return {
		"completed": completed_ids,
		"active": active_id,
	}


func load_save_data(data: Dictionary) -> void:
	completed.clear()
	var completed_value: Variant = data.get("completed", [])
	if typeof(completed_value) == TYPE_ARRAY:
		for raw in completed_value as Array:
			var mission_id := str(raw)
			if _paths.has(mission_id):
				completed[mission_id] = true
	var saved_active := str(data.get("active", ""))
	active_id = saved_active if _can_restore(saved_active) else ""
	contracts_changed.emit()


func _status_for(index: int) -> String:
	var entry := _catalog[index]
	var mission_id := str(entry["id"])
	if _is_active(mission_id):
		if mission.is_failed():
			return "FAILED"
		return "ACTIVE"
	if completed.has(mission_id):
		return "COMPLETE"
	if _unlocked(index):
		return "AVAILABLE"
	return "LOCKED"


func _is_active(mission_id: String) -> bool:
	if mission == null or mission.definition == null:
		return false
	if mission.definition.id != mission_id or mission.state == "done":
		return false
	return true


func _unlocked(index: int) -> bool:
	if index <= 0:
		return true
	var previous_id := str(_catalog[index - 1]["id"])
	return completed.has(previous_id)


func _index_of(mission_id: String) -> int:
	for index in _catalog.size():
		if str(_catalog[index]["id"]) == mission_id:
			return index
	return -1


func _on_mission_started(definition: MissionDefinition) -> void:
	active_id = definition.id if _paths.has(definition.id) else ""
	contracts_changed.emit()


func _on_mission_completed(definition: MissionDefinition) -> void:
	if not _paths.has(definition.id):
		return
	completed[definition.id] = true
	active_id = ""
	contracts_changed.emit()
