extends Node
## Camera and control settings, persisted separately from save-game progress.
##
## Owns mouse sensitivity, invert-Y, and FOV. Gameplay reads this autoload; the
## pause menu writes it. Values are clamped at the boundary, saved with a
## debounce, and emitted as `changed(key, value)` so the camera reapplies at once.

signal changed(key: String, value: Variant)

const SETTINGS_PATH := "user://camera_settings.json"
const SETTINGS_VERSION := 1
const SAVE_DEBOUNCE := 0.4

const MIN_SENSITIVITY := 0.1
const MAX_SENSITIVITY := 3.0
const MIN_FOV := 50.0
const MAX_FOV := 100.0

const DEFAULTS := {
	"mouse_sensitivity": 1.0,
	"invert_y": false,
	"fov": 70.0,
}

var _values: Dictionary = {}
var _dirty := false
var _save_timer: Timer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_save_timer()
	load_settings()


func _exit_tree() -> void:
	if _dirty:
		save_settings()


func _build_save_timer() -> void:
	_save_timer = Timer.new()
	_save_timer.name = "SaveTimer"
	_save_timer.one_shot = true
	_save_timer.wait_time = SAVE_DEBOUNCE
	_save_timer.timeout.connect(save_settings)
	add_child(_save_timer)


func set_mouse_sensitivity(value: float) -> void:
	_set_value("mouse_sensitivity", clampf(value, MIN_SENSITIVITY, MAX_SENSITIVITY))


func get_mouse_sensitivity() -> float:
	return float(_values.get("mouse_sensitivity", DEFAULTS["mouse_sensitivity"]))


func set_invert_y(value: bool) -> void:
	_set_value("invert_y", value)


func is_inverted_y() -> bool:
	return bool(_values.get("invert_y", DEFAULTS["invert_y"]))


func set_fov(value: float) -> void:
	_set_value("fov", clampf(value, MIN_FOV, MAX_FOV))


func get_fov() -> float:
	return float(_values.get("fov", DEFAULTS["fov"]))


func get_values() -> Dictionary:
	return _values.duplicate()


func reset_to_defaults(persist := true) -> void:
	_values = DEFAULTS.duplicate()
	for key in _values:
		changed.emit(key, _values[key])
	if persist:
		save_settings()


func load_settings() -> void:
	_values = DEFAULTS.duplicate()

	if FileAccess.file_exists(SETTINGS_PATH):
		var file := FileAccess.open(SETTINGS_PATH, FileAccess.READ)
		if file != null:
			var parsed: Variant = JSON.parse_string(file.get_as_text())
			if typeof(parsed) == TYPE_DICTIONARY:
				var camera: Variant = (parsed as Dictionary).get("camera", {})
				if typeof(camera) == TYPE_DICTIONARY:
					var data := camera as Dictionary
					if data.has("mouse_sensitivity"):
						_values["mouse_sensitivity"] = clampf(
							float(data["mouse_sensitivity"]), MIN_SENSITIVITY, MAX_SENSITIVITY
						)
					if data.has("invert_y"):
						_values["invert_y"] = bool(data["invert_y"])
					if data.has("fov"):
						_values["fov"] = clampf(float(data["fov"]), MIN_FOV, MAX_FOV)
			else:
				push_warning("[CameraSettings] camera_settings.json is not a JSON object; using defaults")

	for key in _values:
		changed.emit(key, _values[key])


func save_settings() -> void:
	if _save_timer != null:
		_save_timer.stop()
	var payload := {
		"version": SETTINGS_VERSION,
		"camera": _values.duplicate(),
	}
	var file := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if file == null:
		push_error("[CameraSettings] Could not write %s" % SETTINGS_PATH)
		return
	file.store_string(JSON.stringify(payload, "\t"))
	_dirty = false


func _set_value(key: String, value: Variant) -> void:
	if _values.get(key) == value:
		return
	_values[key] = value
	_mark_dirty()
	changed.emit(key, value)


func _mark_dirty() -> void:
	_dirty = true
	if _save_timer != null:
		_save_timer.start()
