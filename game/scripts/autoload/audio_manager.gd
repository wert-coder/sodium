extends Node
## Central audio settings: bus volumes, master mute, and persistence.
##
## Gameplay and UI code must go through this autoload instead of touching
## AudioServer directly, so every level change is clamped, applied, and saved in
## one place. Audio files themselves arrive with E2-2.

signal volumes_changed
signal mute_changed(muted: bool)

const SETTINGS_PATH := "user://settings.json"
const SETTINGS_VERSION := 1
const SAVE_DEBOUNCE := 0.4

## All buses created by res://default_bus_layout.tres.
const BUS_NAMES: Array[String] = ["Master", "Music", "SFX", "Dialogue", "Radio", "Ambience"]

## Buses exposed in the pause menu for the audio foundation.
const MIXER_BUSES: Array[String] = ["Master", "Music", "SFX", "Radio", "Ambience"]

const DEFAULT_VOLUMES := {
	"Master": 0.8,
	"Music": 0.65,
	"SFX": 0.85,
	"Dialogue": 1.0,
	"Radio": 0.7,
	"Ambience": 0.7,
}

var _volumes: Dictionary = {}
var _muted := false
var _dirty := false
var _save_timer: Timer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_save_timer()
	reset_to_defaults(false)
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


func set_volume(bus_name: String, linear: float) -> void:
	if not _volumes.has(bus_name):
		push_warning("[Audio] Unknown bus '%s'" % bus_name)
		return
	var clamped := clampf(linear, 0.0, 1.0)
	if is_equal_approx(float(_volumes[bus_name]), clamped):
		return
	_volumes[bus_name] = clamped
	_apply_bus(bus_name, clamped)
	_mark_dirty()
	volumes_changed.emit()


func get_volume(bus_name: String) -> float:
	return float(_volumes.get(bus_name, DEFAULT_VOLUMES.get(bus_name, 1.0)))


func get_volumes() -> Dictionary:
	return _volumes.duplicate()


func set_muted(muted: bool) -> void:
	if _muted == muted:
		return
	_muted = muted
	_apply_master_mute()
	_mark_dirty()
	mute_changed.emit(_muted)


func is_muted() -> bool:
	return _muted


func toggle_muted() -> void:
	set_muted(not _muted)


func reset_to_defaults(persist := true) -> void:
	_volumes = DEFAULT_VOLUMES.duplicate()
	_muted = false
	apply_all()
	volumes_changed.emit()
	mute_changed.emit(_muted)
	if persist:
		save_settings()


## Applies every stored volume to the AudioServer. Safe to call repeatedly.
func apply_all() -> void:
	for bus_name in BUS_NAMES:
		_apply_bus(bus_name, get_volume(bus_name))
	_apply_master_mute()


func load_settings() -> void:
	_volumes = DEFAULT_VOLUMES.duplicate()
	_muted = false

	if FileAccess.file_exists(SETTINGS_PATH):
		var file := FileAccess.open(SETTINGS_PATH, FileAccess.READ)
		if file != null:
			var parsed: Variant = JSON.parse_string(file.get_as_text())
			if typeof(parsed) == TYPE_DICTIONARY:
				var data := parsed as Dictionary
				var audio: Variant = data.get("audio", {})
				if typeof(audio) == TYPE_DICTIONARY:
					for bus_name in BUS_NAMES:
						if (audio as Dictionary).has(bus_name):
							_volumes[bus_name] = clampf(
								float((audio as Dictionary)[bus_name]), 0.0, 1.0
							)
				_muted = bool(data.get("muted", false))
			else:
				push_warning("[Audio] settings.json is not a JSON object; using defaults")

	apply_all()
	volumes_changed.emit()
	mute_changed.emit(_muted)


func save_settings() -> void:
	if _save_timer != null:
		_save_timer.stop()
	var payload := {
		"version": SETTINGS_VERSION,
		"audio": _volumes.duplicate(),
		"muted": _muted,
	}
	var file := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if file == null:
		push_error("[Audio] Could not write %s" % SETTINGS_PATH)
		return
	file.store_string(JSON.stringify(payload, "\t"))
	_dirty = false


func _apply_bus(bus_name: String, linear: float) -> void:
	var index := AudioServer.get_bus_index(bus_name)
	if index < 0:
		push_warning("[Audio] Bus '%s' is missing from the layout" % bus_name)
		return
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(linear, 0.0001)))
	AudioServer.set_bus_mute(index, linear <= 0.0001)


func _apply_master_mute() -> void:
	var index := AudioServer.get_bus_index("Master")
	if index >= 0:
		AudioServer.set_bus_mute(index, _muted or get_volume("Master") <= 0.0001)


func _mark_dirty() -> void:
	_dirty = true
	if _save_timer != null:
		_save_timer.start()
