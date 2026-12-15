class_name MissionDefinition
extends RefCounted
## Parsed and validated mission content loaded from JSON.
##
## The runner never hardcodes coordinates, text, rewards, or marker colours. A
## new mission is a JSON file plus a `start_mission(path)` call.

const DEFAULT_RADIUS := 3.0
const DEFAULT_MARKER_COLOR := "#FFC857"

var id := ""
var title := ""
var reward := 0
var complete_objective := "Mission complete"
var start_step := 0
var steps: Array[Dictionary] = []
## Authored lines keyed by beat: `start`, a step id, or `complete`. A line is a
## subtitle plus an optional voice cue; the cue is a logical name, not a path,
## so recorded VO can land in `assets/audio/vo/` without touching mission data.
var dialogue: Array[Dictionary] = []


static func load_file(path: String) -> MissionDefinition:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("[Mission] Could not open %s" % path)
		return null
	var text := file.get_as_text()
	file.close()

	var json := JSON.new()
	if json.parse(text) != OK:
		push_error(
			"[Mission] %s:%d — %s" % [path, json.get_error_line(), json.get_error_message()]
		)
		return null
	if typeof(json.data) != TYPE_DICTIONARY:
		push_error("[Mission] %s must contain a JSON object" % path)
		return null
	return from_dictionary(json.data as Dictionary, path)


static func from_dictionary(data: Dictionary, source := "mission") -> MissionDefinition:
	var errors := validate(data)
	if not errors.is_empty():
		for message in errors:
			push_error("[Mission] %s: %s" % [source, message])
		return null

	var definition := MissionDefinition.new()
	definition.id = str(data["id"]).strip_edges()
	definition.title = str(data["title"]).strip_edges()
	definition.reward = int(data.get("reward", 0))
	definition.complete_objective = str(data.get("complete_objective", "Mission complete"))
	definition.start_step = int(data.get("start_step", 0))

	for line_data in data.get("dialogue", []):
		var line := line_data as Dictionary
		definition.dialogue.append({
			"at": str(line["at"]).strip_edges(),
			"speaker": str(line["speaker"]).strip_edges(),
			"text": str(line["text"]),
			"voice": str(line.get("voice", "")).strip_edges(),
		})

	for step_data in data["steps"]:
		var step := step_data as Dictionary
		var position_data := step["position"] as Array
		definition.steps.append({
			"id": str(step["id"]).strip_edges(),
			"objective": str(step["objective"]),
			"prompt": str(step["prompt"]),
			"toast": str(step.get("toast", "")),
			"sound": str(step.get("sound", "")),
			"position": Vector3(
				float(position_data[0]), float(position_data[1]), float(position_data[2])
			),
			"anchor": str(step.get("anchor", "")).strip_edges(),
			"radius": float(step.get("radius", DEFAULT_RADIUS)),
			"time_limit": float(step.get("time_limit", 0.0)),
			"vehicle_required": bool(step.get("vehicle_required", false)),
			"in_vehicle": bool(step.get("in_vehicle", false)),
			"arrive": bool(step.get("arrive", false)),
			"heat": float(step.get("heat", 0.0)),
			"marker_color": Color.from_string(
				str(step.get("marker_color", DEFAULT_MARKER_COLOR)), Color(DEFAULT_MARKER_COLOR)
			),
		})
	return definition


## Returns every schema error. Empty means the definition is safe to run.
static func validate(data: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	if str(data.get("id", "")).strip_edges().is_empty():
		errors.append("id is required")
	if str(data.get("title", "")).strip_edges().is_empty():
		errors.append("title is required")
	if int(data.get("reward", 0)) < 0:
		errors.append("reward must be zero or positive")

	if not str(data.get("complete_objective", "")).is_empty() \
			and typeof(data.get("complete_objective")) != TYPE_STRING:
		errors.append("complete_objective must be a string")

	var steps_value: Variant = data.get("steps")
	if typeof(steps_value) != TYPE_ARRAY:
		errors.append("steps must be an array")
		return errors
	var steps_array := steps_value as Array
	if steps_array.is_empty():
		errors.append("steps must not be empty")
		return errors

	var start_step := int(data.get("start_step", 0))
	if start_step < 0 or start_step >= steps_array.size():
		errors.append("start_step is outside the steps array")

	var seen_ids := {}
	for index in steps_array.size():
		var step_value: Variant = steps_array[index]
		if typeof(step_value) != TYPE_DICTIONARY:
			errors.append("steps[%d] must be an object" % index)
			continue
		var step := step_value as Dictionary
		var step_id := str(step.get("id", "")).strip_edges()
		if step_id.is_empty():
			errors.append("steps[%d].id is required" % index)
		elif seen_ids.has(step_id):
			errors.append("duplicate step id '%s'" % step_id)
		else:
			seen_ids[step_id] = true
		if str(step.get("objective", "")).strip_edges().is_empty():
			errors.append("steps[%d].objective is required" % index)
		if str(step.get("prompt", "")).strip_edges().is_empty():
			errors.append("steps[%d].prompt is required" % index)
		if step.has("anchor") and typeof(step["anchor"]) != TYPE_STRING:
			errors.append("steps[%d].anchor must be a string" % index)
		if not _is_position(step.get("position")):
			errors.append("steps[%d].position must be [x, y, z]" % index)
		if float(step.get("radius", DEFAULT_RADIUS)) <= 0.0:
			errors.append("steps[%d].radius must be positive" % index)
		if float(step.get("time_limit", 0.0)) < 0.0:
			errors.append("steps[%d].time_limit must be zero or positive" % index)
		if step.has("vehicle_required") and typeof(step["vehicle_required"]) != TYPE_BOOL:
			errors.append("steps[%d].vehicle_required must be a boolean" % index)
		if step.has("in_vehicle") and typeof(step["in_vehicle"]) != TYPE_BOOL:
			errors.append("steps[%d].in_vehicle must be a boolean" % index)
		if step.has("arrive") and typeof(step["arrive"]) != TYPE_BOOL:
			errors.append("steps[%d].arrive must be a boolean" % index)
		if float(step.get("heat", 0.0)) < 0.0:
			errors.append("steps[%d].heat must be zero or positive" % index)
		if step.has("marker_color") and not Color.html_is_valid(str(step["marker_color"])):
			errors.append("steps[%d].marker_color must be an HTML colour" % index)

	var dialogue_value: Variant = data.get("dialogue", [])
	if typeof(dialogue_value) != TYPE_ARRAY:
		errors.append("dialogue must be an array")
		return errors
	var seen_beats := {}
	var dialogue_array := dialogue_value as Array
	for index in dialogue_array.size():
		var line_value: Variant = dialogue_array[index]
		if typeof(line_value) != TYPE_DICTIONARY:
			errors.append("dialogue[%d] must be an object" % index)
			continue
		var line := line_value as Dictionary
		var at := str(line.get("at", "")).strip_edges()
		if at.is_empty():
			errors.append("dialogue[%d].at is required" % index)
		elif at != "start" and at != "complete" and not seen_ids.has(at):
			errors.append("dialogue[%d].at '%s' is not a step id, start, or complete" % [index, at])
		elif seen_beats.has(at):
			errors.append("dialogue[%d].at '%s' is already used" % [index, at])
		else:
			seen_beats[at] = true
		if str(line.get("speaker", "")).strip_edges().is_empty():
			errors.append("dialogue[%d].speaker is required" % index)
		if str(line.get("text", "")).strip_edges().is_empty():
			errors.append("dialogue[%d].text is required" % index)
		if line.has("voice"):
			var voice := str(line["voice"]).strip_edges()
			if voice.is_empty():
				errors.append("dialogue[%d].voice must not be empty when present" % index)
			elif voice != voice.to_lower() or not voice.is_valid_identifier():
				errors.append("dialogue[%d].voice must be a lowercase cue name" % index)
	return errors


func step_count() -> int:
	return steps.size()


func step_id(index: int) -> String:
	if index < 0 or index >= steps.size():
		return ""
	return str(steps[index]["id"])


func step_position(index: int) -> Vector3:
	if index < 0 or index >= steps.size():
		return Vector3.ZERO
	return steps[index]["position"]


func find_step_index(step_id_value: String) -> int:
	for index in steps.size():
		if str(steps[index]["id"]) == step_id_value:
			return index
	return -1


## Returns the authored line for `start`, a step id, or `complete`. Missions
## may omit dialogue entirely; callers treat an empty result as "say nothing".
func dialogue_for(at: String) -> Dictionary:
	for line in dialogue:
		if str(line["at"]) == at:
			return line
	return {}


static func _is_position(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	var position := value as Array
	if position.size() != 3:
		return false
	for component in position:
		if typeof(component) != TYPE_INT and typeof(component) != TYPE_FLOAT:
			return false
	return true
