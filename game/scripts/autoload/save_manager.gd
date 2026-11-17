extends Node
## Quick save/load (F5/F9) for the vertical slice.
## Owns file IO and schema versioning; gameplay systems expose save data.

const SAVE_PATH := "user://savegame.json"
const SAVE_VERSION := 1


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("save_game"):
		save_game()
	elif event.is_action_pressed("load_game"):
		load_game()


func save_game() -> bool:
	var player := get_tree().get_first_node_in_group("player")
	var mission := get_tree().get_first_node_in_group("mission")

	var data := {
		"version": SAVE_VERSION,
		"saved_at_unix": int(Time.get_unix_time_from_system()),
		"money": GameState.money,
		"mission": mission.get_save_data() if mission else {},
		"player": player.get_save_data() if player else {},
	}

	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		Sfx.play("error", -8.0)
		GameState.show_toast("Save failed — could not open file")
		push_error("[Save] Could not open %s (error %s)" % [SAVE_PATH, FileAccess.get_open_error()])
		return false

	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	Sfx.play("ui_confirm", -8.0)
	GameState.show_toast("Game saved")
	print("[Save] Saved to %s" % SAVE_PATH)
	return true


func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		Sfx.play("error", -8.0)
		GameState.show_toast("No save found")
		return false

	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		Sfx.play("error", -8.0)
		GameState.show_toast("Load failed — could not read save")
		return false
	var text := file.get_as_text()
	file.close()

	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		Sfx.play("error", -8.0)
		GameState.show_toast("Load failed — save is corrupted")
		push_error("[Save] Invalid JSON")
		return false

	var data: Dictionary = parsed
	var version := int(data.get("version", 0))
	if version != SAVE_VERSION:
		Sfx.play("error", -8.0)
		GameState.show_toast("Unsupported save version")
		push_error("[Save] Unsupported save version: %s" % version)
		return false

	var mission := get_tree().get_first_node_in_group("mission")
	if mission:
		var mission_data: Variant = data.get("mission", {})
		if typeof(mission_data) == TYPE_DICTIONARY:
			mission.load_save_data(mission_data)

	GameState.set_money(int(data.get("money", GameState.STARTING_MONEY)))

	var player := get_tree().get_first_node_in_group("player")
	if player:
		var player_data: Variant = data.get("player", {})
		if typeof(player_data) == TYPE_DICTIONARY:
			player.load_save_data(player_data)

	GameState.show_toast("Game loaded")
	Sfx.play("ui_confirm", -8.0)
	print("[Save] Loaded from %s" % SAVE_PATH)
	return true
