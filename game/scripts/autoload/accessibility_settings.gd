extends Node
## Accessibility preferences, persisted separately from save-game progress.
##
## Owns subtitle scale and background, colour-blind HUD cues, and reduced
## camera motion. The shared settings panel writes this autoload; the HUD
## widgets and the camera rig read it. Values are clamped at the boundary,
## saved with a debounce, and emitted as `changed(key, value)` so every open
## surface reapplies at once.

signal changed(key: String, value: Variant)

const DEFAULT_SETTINGS_PATH := "user://accessibility_settings.json"
const TEST_SETTINGS_PATH := "user://test_accessibility_settings.json"
const SETTINGS_VERSION := 1
const SAVE_DEBOUNCE := 0.4

const MIN_SUBTITLE_SCALE := 1.0
const MAX_SUBTITLE_SCALE := 1.5

const DEFAULTS := {
	"subtitle_scale": 1.0,
	"solid_subtitles": false,
	"colorblind_cues": false,
	"reduce_motion": false,
}

static var _settings_path := DEFAULT_SETTINGS_PATH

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


static func use_test_storage() -> void:
	_settings_path = TEST_SETTINGS_PATH


static func use_default_storage() -> void:
	_settings_path = DEFAULT_SETTINGS_PATH


static func settings_path() -> String:
	return _settings_path


static func clear_test_storage() -> void:
	if FileAccess.file_exists(_settings_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_settings_path))


func _build_save_timer() -> void:
	_save_timer = Timer.new()
	_save_timer.name = "SaveTimer"
	_save_timer.one_shot = true
	_save_timer.wait_time = SAVE_DEBOUNCE
	_save_timer.timeout.connect(save_settings)
	add_child(_save_timer)


func set_subtitle_scale(value: float) -> void:
	_set_value(
		"subtitle_scale", clampf(value, MIN_SUBTITLE_SCALE, MAX_SUBTITLE_SCALE)
	)


func get_subtitle_scale() -> float:
	return float(_values.get("subtitle_scale", DEFAULTS["subtitle_scale"]))


func set_solid_subtitles(value: bool) -> void:
	_set_value("solid_subtitles", value)


func solid_subtitles() -> bool:
	return bool(_values.get("solid_subtitles", DEFAULTS["solid_subtitles"]))


func set_colorblind_cues(value: bool) -> void:
	_set_value("colorblind_cues", value)


func is_colorblind_cues() -> bool:
	return bool(_values.get("colorblind_cues", DEFAULTS["colorblind_cues"]))


func set_reduce_motion(value: bool) -> void:
	_set_value("reduce_motion", value)


func is_reduce_motion() -> bool:
	return bool(_values.get("reduce_motion", DEFAULTS["reduce_motion"]))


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

	if FileAccess.file_exists(_settings_path):
		var file := FileAccess.open(_settings_path, FileAccess.READ)
		if file != null:
			var parsed: Variant = JSON.parse_string(file.get_as_text())
			if typeof(parsed) == TYPE_DICTIONARY:
				var data: Variant = (parsed as Dictionary).get("accessibility", {})
				if typeof(data) == TYPE_DICTIONARY:
					var values := data as Dictionary
					if values.has("subtitle_scale"):
						_values["subtitle_scale"] = clampf(
							float(values["subtitle_scale"]),
							MIN_SUBTITLE_SCALE,
							MAX_SUBTITLE_SCALE
						)
					if values.has("solid_subtitles"):
						_values["solid_subtitles"] = bool(values["solid_subtitles"])
					if values.has("colorblind_cues"):
						_values["colorblind_cues"] = bool(values["colorblind_cues"])
					if values.has("reduce_motion"):
						_values["reduce_motion"] = bool(values["reduce_motion"])
			else:
				push_warning(
					"[AccessibilitySettings] accessibility_settings.json is not a JSON object; "
					+ "using defaults"
				)

	for key in _values:
		changed.emit(key, _values[key])


func save_settings() -> void:
	if _save_timer != null:
		_save_timer.stop()
	var payload := {
		"version": SETTINGS_VERSION,
		"accessibility": _values.duplicate(),
	}
	var file := FileAccess.open(_settings_path, FileAccess.WRITE)
	if file == null:
		push_error("[AccessibilitySettings] Could not write %s" % _settings_path)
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
