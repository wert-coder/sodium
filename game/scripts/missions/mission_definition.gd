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
## Display name of the contact who gives the contract. The catalog uses the
## same string; the contact book maps it to a relationship id on completion.
var giver := "Rosa"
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
	definition.giver = str(data.get("giver", "Rosa")).strip_edges()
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
		definition.steps.append(_parse_step(step_data as Dictionary))
	return definition


## Parses one beat plus any alternative approaches. An approach inherits the
## beat's fields and overrides only what it names, so a branch can change its
## target, prompt, heat, timer, or next beat without repeating the whole step.
static func _parse_step(step_data: Dictionary) -> Dictionary:
	var step := _parse_step_fields(step_data, {})
	step["id"] = str(step_data["id"]).strip_edges()
	step["next"] = str(step_data.get("next", "")).strip_edges()
	var approaches: Array[Dictionary] = []
	for raw in step_data.get("approaches", []):
		var approach_data := raw as Dictionary
		var approach := _parse_step_fields(approach_data, step)
		approach["id"] = str(approach_data["id"]).strip_edges()
		approach["step_id"] = step["id"]
		approach["when"] = (approach_data.get("when", {}) as Dictionary).duplicate(true)
		approach["next"] = str(approach_data.get("next", step["next"])).strip_edges()
		approaches.append(approach)
	step["approaches"] = approaches
	return step


static func _parse_step_fields(step_data: Dictionary, base: Dictionary) -> Dictionary:
	var has_position := step_data.has("position")
	var raw_position: Variant = (
		step_data["position"] if has_position else base.get("position", [0.0, 0.0, 0.0])
	)
	var position := Vector3.ZERO
	if typeof(raw_position) == TYPE_ARRAY and (raw_position as Array).size() == 3:
		var position_data := raw_position as Array
		position = Vector3(
			float(position_data[0]), float(position_data[1]), float(position_data[2])
		)
	var anchor := str(step_data.get("anchor", base.get("anchor", ""))).strip_edges()
	if has_position and not step_data.has("anchor"):
		# An approach that overrides its target should not keep the base
		# step's semantic anchor and snap back to the old room.
		anchor = ""
	var marker_color: Color = base.get("marker_color", Color(DEFAULT_MARKER_COLOR))
	if step_data.has("marker_color"):
		marker_color = Color.from_string(
			str(step_data["marker_color"]), Color(DEFAULT_MARKER_COLOR)
		)
	return {
		"objective": str(step_data.get("objective", base.get("objective", ""))),
		"prompt": str(step_data.get("prompt", base.get("prompt", ""))),
		"toast": str(step_data.get("toast", base.get("toast", ""))),
		"sound": str(step_data.get("sound", base.get("sound", ""))),
		"position": position,
		"anchor": anchor,
		"radius": float(step_data.get("radius", base.get("radius", DEFAULT_RADIUS))),
		"time_limit": float(step_data.get("time_limit", base.get("time_limit", 0.0))),
		"vehicle_required": bool(
			step_data.get("vehicle_required", base.get("vehicle_required", false))
		),
		"in_vehicle": bool(step_data.get("in_vehicle", base.get("in_vehicle", false))),
		"arrive": bool(step_data.get("arrive", base.get("arrive", false))),
		"heat": float(step_data.get("heat", base.get("heat", 0.0))),
		"marker_color": marker_color,
	}


## Returns every schema error. Empty means the definition is safe to run.
static func validate(data: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	if str(data.get("id", "")).strip_edges().is_empty():
		errors.append("id is required")
	if str(data.get("title", "")).strip_edges().is_empty():
		errors.append("title is required")
	if data.has("giver") and str(data.get("giver", "")).strip_edges().is_empty():
		errors.append("giver must not be empty when present")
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
		var step_id := str((step_value as Dictionary).get("id", "")).strip_edges()
		if step_id.is_empty():
			errors.append("steps[%d].id is required" % index)
		elif seen_ids.has(step_id):
			errors.append("duplicate step id '%s'" % step_id)
		else:
			seen_ids[step_id] = true

	for index in steps_array.size():
		var step_value: Variant = steps_array[index]
		if typeof(step_value) != TYPE_DICTIONARY:
			continue
		var step := step_value as Dictionary
		var step_id := str(step.get("id", "")).strip_edges()
		_validate_step_fields(step, "steps[%d]" % index, errors)
		if not step.has("position"):
			var has_approaches: Variant = step.get("approaches", [])
			if typeof(has_approaches) != TYPE_ARRAY or (has_approaches as Array).is_empty():
				errors.append("steps[%d].position must be [x, y, z]" % index)
		_validate_next(step.get("next"), "steps[%d]" % index, step_id, seen_ids, errors)
		var approaches_value: Variant = step.get("approaches", [])
		if typeof(approaches_value) != TYPE_ARRAY:
			errors.append("steps[%d].approaches must be an array" % index)
			continue
		var approaches_array := approaches_value as Array
		if step.has("approaches") and approaches_array.is_empty():
			errors.append("steps[%d].approaches must not be empty" % index)
			continue
		var seen_approach_ids := {}
		for approach_index in approaches_array.size():
			var approach_value: Variant = approaches_array[approach_index]
			var label := "steps[%d].approaches[%d]" % [index, approach_index]
			if typeof(approach_value) != TYPE_DICTIONARY:
				errors.append("%s must be an object" % label)
				continue
			var approach := approach_value as Dictionary
			var approach_id := str(approach.get("id", "")).strip_edges()
			if approach_id.is_empty():
				errors.append("%s.id is required" % label)
			elif seen_approach_ids.has(approach_id):
				errors.append("%s duplicate approach id '%s'" % [label, approach_id])
			else:
				seen_approach_ids[approach_id] = true
			if not _is_position(approach.get("position")):
				errors.append("%s.position must be [x, y, z]" % label)
			_validate_step_fields(approach, label, errors, true)
			_validate_next(approach.get("next"), label, step_id, seen_ids, errors)
			if approach.has("when"):
				var when_value: Variant = approach["when"]
				if typeof(when_value) != TYPE_DICTIONARY:
					errors.append("%s.when must be an object" % label)
				else:
					for key in (when_value as Dictionary):
						if str(key) != "in_vehicle":
							errors.append("%s.when has unknown condition '%s'" % [label, str(key)])
						elif typeof((when_value as Dictionary)[key]) != TYPE_BOOL:
							errors.append("%s.when.in_vehicle must be a boolean" % label)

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


static func _validate_step_fields(
	step: Dictionary, label: String, errors: PackedStringArray, is_approach := false
) -> void:
	if not is_approach and str(step.get("objective", "")).strip_edges().is_empty():
		errors.append("%s.objective is required" % label)
	if not is_approach and str(step.get("prompt", "")).strip_edges().is_empty():
		errors.append("%s.prompt is required" % label)
	if is_approach and step.has("objective") and str(step["objective"]).strip_edges().is_empty():
		errors.append("%s.objective must not be empty" % label)
	if is_approach and step.has("prompt") and str(step["prompt"]).strip_edges().is_empty():
		errors.append("%s.prompt must not be empty" % label)
	if step.has("anchor") and typeof(step["anchor"]) != TYPE_STRING:
		errors.append("%s.anchor must be a string" % label)
	if not is_approach and not _is_position(step.get("position")) \
			and not step.has("approaches"):
		errors.append("%s.position must be [x, y, z]" % label)
	if is_approach and step.has("position") and not _is_position(step.get("position")):
		errors.append("%s.position must be [x, y, z]" % label)
	if float(step.get("radius", DEFAULT_RADIUS)) <= 0.0:
		errors.append("%s.radius must be positive" % label)
	if float(step.get("time_limit", 0.0)) < 0.0:
		errors.append("%s.time_limit must be zero or positive" % label)
	if step.has("vehicle_required") and typeof(step["vehicle_required"]) != TYPE_BOOL:
		errors.append("%s.vehicle_required must be a boolean" % label)
	if step.has("in_vehicle") and typeof(step["in_vehicle"]) != TYPE_BOOL:
		errors.append("%s.in_vehicle must be a boolean" % label)
	if step.has("arrive") and typeof(step["arrive"]) != TYPE_BOOL:
		errors.append("%s.arrive must be a boolean" % label)
	if float(step.get("heat", 0.0)) < 0.0:
		errors.append("%s.heat must be zero or positive" % label)
	if step.has("marker_color") and not Color.html_is_valid(str(step["marker_color"])):
		errors.append("%s.marker_color must be an HTML colour" % label)


static func _validate_next(
	value: Variant, label: String, step_id: String, step_ids: Dictionary, errors: PackedStringArray
) -> void:
	if value == null:
		return
	if typeof(value) != TYPE_STRING:
		errors.append("%s.next must be a string" % label)
		return
	var next_id := str(value).strip_edges()
	if next_id.is_empty() or next_id == "complete":
		return
	if next_id == step_id:
		errors.append("%s.next '%s' cannot point to itself" % [label, next_id])
	elif not step_ids.has(next_id):
		errors.append("%s.next '%s' is not a step id or complete" % [label, next_id])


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
