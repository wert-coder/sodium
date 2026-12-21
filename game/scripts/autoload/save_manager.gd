extends Node
## Save/load with three manual slots, a dedicated autosave slot, atomic
## writes, metadata, thumbnails, and v1 migration.
##
## Files live under user://saves. Each write goes to a temp file, is flushed
## and parsed back, then the previous slot is copied to .bak and the temp file
## renames over the slot. A killed process therefore leaves the old slot, the
## new slot, or a recoverable backup. Tests redirect storage with
## use_test_storage() so they never touch a player's real saves.

const SAVE_VERSION := 2
const LEGACY_VERSION := 1
const SLOT_COUNT := 3
const AUTOSAVE_SLOT := 0
const THUMBNAIL_SIZE := Vector2i(320, 180)

var current_slot := 1
var playtime_seconds := 0.0
var autosave_count := 0
var autosave_enabled := true
var save_root := "user://saves"
var legacy_path := "user://savegame.json"

## True after [method use_test_storage]. Systems that add nondeterministic
## world traffic read this so an acceptance suite sees only what it stages.
var test_storage := false

## Test hook: leaves the temp file in place and returns false just before the
## atomic replace. The existing slot and its backup must still load.
var interrupt_before_replace := false

var _started := false
var _last_tick_msec := 0
var _cached_thumbnail: Image = null
## Set by the title screen before it loads the game scene. While >= 0,
## autosaves are suppressed so the fresh scene's mission-start save cannot
## overwrite the save that is about to be restored. Consumed once by the game
## scene, which then calls load_game().
var startup_load_slot := -1
## Set by the title's New Game and consumed once by the game scene. It marks
## an explicit fresh start so the guided start only runs when the player chose
## New Game, not for Continue, tests, captures, or other direct scene loads.
var new_game_start_pending := false


func _ready() -> void:
	_last_tick_msec = Time.get_ticks_msec()
	# Deferred so tests can redirect storage before migration touches files.
	call_deferred("_startup")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("save_game"):
		save_game()
	elif event.is_action_pressed("load_game"):
		load_game()


## Grabs a thumbnail before the pause menu freezes the tree. Quick saves while
## unpaused capture directly, so the game never pays for a periodic readback.
func cache_thumbnail() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_cached_thumbnail = _grab_viewport_image()


## Redirects persistence to test-only paths and disables autosave until a test
## enables it. Called before the main scene is instantiated.
func use_test_storage() -> void:
	save_root = "user://test_saves"
	legacy_path = "user://test_savegame.json"
	test_storage = true
	autosave_enabled = false
	autosave_count = 0
	playtime_seconds = 0.0
	current_slot = 1
	startup_load_slot = -1
	new_game_start_pending = false
	_started = false
	_cached_thumbnail = null
	interrupt_before_replace = false
	_last_tick_msec = Time.get_ticks_msec()
	_ensure_save_dir()


func get_save_dir() -> String:
	return save_root


func get_legacy_path() -> String:
	return legacy_path


func get_slot_path(slot: int) -> String:
	return "%s/slot_%d.json" % [save_root, slot]


func get_backup_path(slot: int) -> String:
	return "%s/slot_%d.bak" % [save_root, slot]


func get_thumbnail_path(slot: int) -> String:
	return "%s/slot_%d.png" % [save_root, slot]


## Starts a fresh session from the title screen without deleting any save
## files. Manual slots stay untouched; the first mission autosave will replace
## slot 0 as usual. Any pending startup load is cancelled, and the game scene
## may offer the one-time guided start.
func begin_new_game() -> void:
	startup_load_slot = -1
	new_game_start_pending = true
	current_slot = 1
	playtime_seconds = 0.0
	autosave_count = 0
	_last_tick_msec = Time.get_ticks_msec()


## The newest readable save across the autosave slot and the three manual
## slots, keyed by the save file's saved_at_unix. A timestamp tie prefers the
## manual slot (higher slot number wins). Returns -1 when nothing is readable.
func latest_slot() -> int:
	_ensure_started()
	var best := -1
	var best_time := -1
	for slot in range(AUTOSAVE_SLOT, SLOT_COUNT + 1):
		var meta := get_slot_metadata(slot)
		if not bool(meta.get("exists", false)):
			continue
		var saved_at := int(meta.get("saved_at_unix", 0))
		if saved_at > best_time or (saved_at == best_time and slot > best):
			best = slot
			best_time = saved_at
	return best


## Title-screen Continue: remember the slot the game scene must restore after
## it finishes building. Returns false if the slot is not a readable save.
func request_startup_load(slot: int) -> bool:
	if not _is_valid_slot(slot):
		return false
	if not bool(get_slot_metadata(slot).get("exists", false)):
		return false
	startup_load_slot = slot
	new_game_start_pending = false
	return true


## True while the game scene is still being built for a title Continue.
func has_startup_load() -> bool:
	return startup_load_slot >= 0


## Returns the pending slot once and clears the guard so normal autosaves work
## after the game scene restores it. Returns -1 when none was requested.
func consume_startup_load() -> int:
	var slot := startup_load_slot
	startup_load_slot = -1
	return slot


## True while an explicit title New Game is waiting for the game scene.
func has_new_game_start() -> bool:
	return new_game_start_pending


## Returns the New Game handoff once and clears it. The guided start reads this
## so direct scene loads (tests, captures, demos) never show the first-run coach.
func consume_new_game_start() -> bool:
	var pending := new_game_start_pending
	new_game_start_pending = false
	return pending


func set_current_slot(slot: int) -> void:
	if slot >= 1 and slot <= SLOT_COUNT:
		current_slot = slot


func save_game(slot: int = -1, quiet := false) -> bool:
	_ensure_started()
	var target := current_slot if slot < 0 else slot
	if not _is_valid_slot(target):
		push_error("[Save] Invalid slot %d" % target)
		return false

	_accrue_playtime()
	var player := get_tree().get_first_node_in_group("player")
	var mission := get_tree().get_first_node_in_group("mission")
	var garage := get_tree().get_first_node_in_group("vehicle_garage")
	var delivery := get_tree().get_first_node_in_group("delivery_job")
	var theft := get_tree().get_first_node_in_group("theft_job")
	var intimidation := get_tree().get_first_node_in_group("intimidation_job")
	var contacts := get_tree().get_first_node_in_group("contact_book")
	var mission_catalog := get_tree().get_first_node_in_group("mission_catalog")
	var story := get_tree().get_first_node_in_group("story_director")
	var police := get_tree().get_first_node_in_group("police_director")
	var world_clock := get_tree().get_first_node_in_group("world_clock")
	var data := {
		"version": SAVE_VERSION,
		"slot": target,
		"saved_at_unix": int(Time.get_unix_time_from_system()),
		"playtime_seconds": playtime_seconds,
		"money": GameState.money,
		"mission": mission.get_save_data() if mission else {},
		"missions": mission_catalog.get_save_data() if mission_catalog else {},
		"story": story.get_save_data() if story else {},
		"player": player.get_save_data() if player else {},
		"garage": garage.get_save_data() if garage else {},
		"delivery": delivery.get_save_data() if delivery else {},
		"theft": theft.get_save_data() if theft else {},
		"intimidation": intimidation.get_save_data() if intimidation else {},
		"contacts": contacts.get_save_data() if contacts else {},
		"police": police.get_save_data() if police else {},
		"world": world_clock.get_save_data() if world_clock else {},
	}
	var thumbnail := _capture_thumbnail(target)
	if thumbnail.is_empty():
		_remove_thumbnail(target)
	data["meta"] = _build_meta(data, target, thumbnail)

	if not _write_slot(target, data):
		if not quiet:
			Sfx.play("error", -8.0)
			GameState.show_toast("Save failed — could not write slot %d" % target)
		return false

	if target > 0:
		current_slot = target
	if not quiet:
		Sfx.play("ui_confirm", -8.0)
		GameState.show_toast("Game saved to slot %d" % target)
	print("[Save] Saved slot %d to %s" % [target, get_slot_path(target)])
	return true


## Autosaves never overwrite a manual slot. Mission transitions call this after
## they change state; the safehouse calls it on entry. Tests disable it unless
## they are explicitly checking autosave.
func autosave(reason := "") -> bool:
	if not autosave_enabled or startup_load_slot >= 0:
		return false
	var saved := save_game(AUTOSAVE_SLOT, true)
	if saved:
		autosave_count += 1
		if reason == "safehouse":
			GameState.show_toast("Safehouse — game autosaved")
			Sfx.play("ui_confirm", -7.0)
		var suffix := "" if reason.is_empty() else " (%s)" % reason
		print("[Save] Autosaved%s" % suffix)
	else:
		push_warning("[Save] Autosave failed (%s)" % reason)
	return saved


func load_game(slot: int = -1) -> bool:
	_ensure_started()
	startup_load_slot = -1
	new_game_start_pending = false
	var target := current_slot if slot < 0 else slot
	if not _is_valid_slot(target):
		push_error("[Save] Invalid slot %d" % target)
		return false

	var info: Dictionary = {}
	var data := _read_slot(target, info)
	if data.is_empty() and slot < 0:
		# F9 with an empty manual slot falls back to the autosave.
		var auto := _read_slot(AUTOSAVE_SLOT, info)
		if not auto.is_empty():
			target = AUTOSAVE_SLOT
			data = auto
	if data.is_empty():
		Sfx.play("error", -8.0)
		GameState.show_toast("No save found in slot %d" % target)
		return false

	if bool(info.get("recovered", false)):
		_repair_slot(target)

	var mission := get_tree().get_first_node_in_group("mission")
	var mission_data: Dictionary = {}
	if mission:
		var mission_value: Variant = data.get("mission", {})
		if typeof(mission_value) == TYPE_DICTIONARY:
			mission_data = mission_value as Dictionary

	# Restore the unlocked contract set first, then switch the runner to the
	# saved definition before applying its step and checkpoint. Older saves
	# without a missions block simply leave the catalog empty.
	var story := get_tree().get_first_node_in_group("story_director")
	if story != null and story.has_method("begin_restore"):
		story.begin_restore()
	var mission_catalog := get_tree().get_first_node_in_group("mission_catalog")
	if mission_catalog:
		var catalog_value: Variant = data.get("missions", {})
		if typeof(catalog_value) == TYPE_DICTIONARY:
			mission_catalog.load_save_data(catalog_value as Dictionary)
		mission_catalog.prepare_load(str(mission_data.get("mission_id", "")))
	if mission:
		mission.load_save_data(mission_data)
	if mission_catalog:
		mission_catalog.reconcile()

	# Story restores after the catalog and runner are settled. Saves written
	# before the story layer have no block, so derive chapter progress from
	# the restored catalog instead of replaying narration or reward payouts.
	if story:
		var story_value: Variant = data.get("story", {})
		if typeof(story_value) == TYPE_DICTIONARY and not (story_value as Dictionary).is_empty():
			story.load_save_data(story_value as Dictionary)
		else:
			story.reconcile_from_catalog()
		story.end_restore()

	GameState.set_money(int(data.get("money", GameState.STARTING_MONEY)))

	var player := get_tree().get_first_node_in_group("player")
	if player:
		var player_data: Variant = data.get("player", {})
		if typeof(player_data) == TYPE_DICTIONARY:
			player.load_save_data(player_data as Dictionary)

	# Wanted state restores after the player is placed so the response is
	# dispatched against the saved position. Older saves have no police block
	# and load calm instead of inheriting a live chase.
	var police := get_tree().get_first_node_in_group("police_director")
	if police:
		var police_data: Variant = data.get("police", {})
		if typeof(police_data) == TYPE_DICTIONARY:
			police.load_save_data(police_data as Dictionary)
		else:
			police.clear_heat()

	# Street incidents are transient. A slot written while a mugging or race
	# was live must not resume that scene on top of the restored player.
	var ambient := get_tree().get_first_node_in_group("ambient_events")
	if ambient != null and ambient.has_method("dismiss_active"):
		ambient.dismiss_active("loaded")

	# Player load exits a driving vehicle first; the garage then returns the
	# owned car to its lot instead of trusting a saved street position.
	var garage := get_tree().get_first_node_in_group("vehicle_garage")
	if garage:
		var garage_data: Variant = data.get("garage", {})
		if typeof(garage_data) == TYPE_DICTIONARY:
			garage.load_save_data(garage_data as Dictionary)

	# The courier board restores an in-progress run after the player position is
	# set; a missing block simply leaves the board idle for older saves.
	var delivery := get_tree().get_first_node_in_group("delivery_job")
	if delivery:
		var delivery_data: Variant = data.get("delivery", {})
		if typeof(delivery_data) == TYPE_DICTIONARY:
			delivery.load_save_data(delivery_data as Dictionary)

	# The chop shop restores its target after the player and owned car, so a
	# missing or stale block leaves the shutter idle without spawning a car.
	var theft := get_tree().get_first_node_in_group("theft_job")
	if theft:
		var theft_data: Variant = data.get("theft", {})
		if typeof(theft_data) == TYPE_DICTIONARY:
			theft.load_save_data(theft_data as Dictionary)

	# The collection board restores its debtor after the player position is set;
	# a missing block leaves the board idle for older saves.
	var intimidation := get_tree().get_first_node_in_group("intimidation_job")
	if intimidation:
		var intimidation_data: Variant = data.get("intimidation", {})
		if typeof(intimidation_data) == TYPE_DICTIONARY:
			intimidation.load_save_data(intimidation_data as Dictionary)

	# Relationship state restores after the jobs, so a loaded save cannot be
	# mistaken for a fresh session and reset both contacts.
	var contacts := get_tree().get_first_node_in_group("contact_book")
	if contacts:
		var contacts_data: Variant = data.get("contacts", {})
		if typeof(contacts_data) == TYPE_DICTIONARY:
			contacts.load_save_data(contacts_data as Dictionary)

	# Time and weather restore last so the environment is already built and the
	# sky can be re-evaluated immediately after the player is placed.
	var world_clock := get_tree().get_first_node_in_group("world_clock")
	if world_clock:
		var world_data: Variant = data.get("world", {})
		if typeof(world_data) == TYPE_DICTIONARY:
			world_clock.load_save_data(world_data as Dictionary)

	playtime_seconds = maxf(0.0, float(data.get("playtime_seconds", 0.0)))
	_last_tick_msec = Time.get_ticks_msec()
	if target > 0:
		current_slot = target

	var suffix := " (recovered backup)" if bool(info.get("recovered", false)) else ""
	GameState.show_toast("Game loaded from slot %d%s" % [target, suffix])
	Sfx.play("ui_confirm", -8.0)
	print("[Save] Loaded slot %d from %s%s" % [target, get_slot_path(target), suffix])
	return true


## Returns autosave first when include_autosave is true, then slots 1–3.
func list_slots(include_autosave := true) -> Array[Dictionary]:
	_ensure_started()
	var result: Array[Dictionary] = []
	var first := AUTOSAVE_SLOT if include_autosave else 1
	for slot in range(first, SLOT_COUNT + 1):
		result.append(get_slot_metadata(slot))
	return result


## Metadata is derived from the save file itself, not trusted from a separate
## index, so it always matches what loading will apply.
func get_slot_metadata(slot: int) -> Dictionary:
	_ensure_started()
	if not _is_valid_slot(slot):
		return {"slot": slot, "exists": false, "corrupt": false}
	var info: Dictionary = {}
	var data := _read_slot(slot, info)
	if data.is_empty():
		return {
			"slot": slot,
			"exists": false,
			"corrupt": _slot_files_exist(slot),
			"recovered": false,
		}

	var mission_value: Variant = data.get("mission", {})
	var mission: Dictionary = mission_value as Dictionary if typeof(mission_value) == TYPE_DICTIONARY else {}
	var mission_id := str(mission.get("mission_id", ""))
	var title := str(mission.get("mission_title", ""))
	if title.is_empty():
		title = mission_id if not mission_id.is_empty() else "Free roam"

	var thumbnail := ""
	var thumb_path := get_thumbnail_path(slot)
	if FileAccess.file_exists(thumb_path):
		thumbnail = thumb_path

	return {
		"slot": slot,
		"exists": true,
		"corrupt": false,
		"recovered": bool(info.get("recovered", false)),
		"version": int(data.get("version", 0)),
		"saved_at_unix": int(data.get("saved_at_unix", 0)),
		"playtime_seconds": float(data.get("playtime_seconds", 0.0)),
		"money": int(data.get("money", 0)),
		"mission_id": mission_id,
		"mission_title": title,
		"mission_state": str(mission.get("state", "")),
		"thumbnail": thumbnail,
	}


## Copies a v1 savegame.json into slot 1 and archives the legacy file. Safe to
## call repeatedly: the legacy file is renamed after a successful migration.
## An existing slot 1 is never overwritten; the legacy file is still archived.
func migrate_legacy_save() -> bool:
	_ensure_save_dir()
	if not FileAccess.file_exists(legacy_path):
		return false

	var data := _read_json_file(legacy_path)
	if data.is_empty():
		push_warning("[Save] Legacy save is unreadable; leaving it untouched")
		return false
	var version := int(data.get("version", LEGACY_VERSION))
	if version != LEGACY_VERSION:
		push_warning("[Save] Legacy save has unsupported version %d" % version)
		return false

	var upgraded := _upgrade_save(data, 1)
	if upgraded.is_empty():
		return false

	if FileAccess.file_exists(get_slot_path(1)):
		push_warning("[Save] Slot 1 already exists; archiving legacy save without overwriting")
	else:
		if not _write_slot(1, upgraded):
			push_error("[Save] Could not migrate legacy save into slot 1")
			return false

	var archive := legacy_path + ".migrated"
	if FileAccess.file_exists(archive):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(archive))
	var error := DirAccess.rename_absolute(
		ProjectSettings.globalize_path(legacy_path),
		ProjectSettings.globalize_path(archive)
	)
	if error != OK:
		push_warning("[Save] Migrated slot 1 but could not archive the legacy file")
	else:
		print("[Save] Migrated legacy save into slot 1")
	return true


func _startup() -> void:
	if _started:
		return
	_started = true
	_ensure_save_dir()
	migrate_legacy_save()


func _ensure_started() -> void:
	if _started:
		return
	_startup()


func _ensure_save_dir() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(save_root))


func _is_valid_slot(slot: int) -> bool:
	return slot >= AUTOSAVE_SLOT and slot <= SLOT_COUNT


func _accrue_playtime() -> void:
	var now := Time.get_ticks_msec()
	if _last_tick_msec > 0 and now >= _last_tick_msec:
		playtime_seconds += float(now - _last_tick_msec) / 1000.0
	_last_tick_msec = now


func _write_slot(slot: int, data: Dictionary) -> bool:
	_ensure_save_dir()
	var path := get_slot_path(slot)
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		push_error("[Save] Could not open %s (error %s)" % [temp, FileAccess.get_open_error()])
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.flush()
	file.close()

	var verified := _read_json_file(temp)
	if verified.is_empty() or int(verified.get("version", 0)) != SAVE_VERSION:
		push_error("[Save] Temp file failed validation: %s" % temp)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temp))
		return false

	var backup := get_backup_path(slot)
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(backup):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(backup))
		# DirAccess.copy() resolves relative paths against the project, not the
		# opened directory, so use absolute paths here.
		var copy_error := DirAccess.copy_absolute(
			ProjectSettings.globalize_path(path),
			ProjectSettings.globalize_path(backup)
		)
		if copy_error != OK:
			push_error("[Save] Could not back up slot %d (error %d)" % [slot, copy_error])
			DirAccess.remove_absolute(ProjectSettings.globalize_path(temp))
			return false

	if interrupt_before_replace:
		# Leave the fully written temp file behind, as a killed process would.
		# Consume the hook before returning so one test cannot affect later saves.
		interrupt_before_replace = false
		push_warning("[Save] Simulated interruption before replacing slot %d" % slot)
		return false

	# rename() replaces an existing file atomically on POSIX. If a platform
	# refuses to replace, remove the old file and retry; .bak still covers it.
	var rename_error := DirAccess.rename_absolute(
		ProjectSettings.globalize_path(temp),
		ProjectSettings.globalize_path(path)
	)
	if rename_error != OK:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		rename_error = DirAccess.rename_absolute(
			ProjectSettings.globalize_path(temp),
			ProjectSettings.globalize_path(path)
		)
	if rename_error != OK:
		push_error("[Save] Could not finalise slot %d (error %d)" % [slot, rename_error])
		if FileAccess.file_exists(backup):
			DirAccess.copy_absolute(
				ProjectSettings.globalize_path(backup),
				ProjectSettings.globalize_path(path)
			)
		return false
	return true


func _read_slot(slot: int, info: Dictionary = {}) -> Dictionary:
	var data := _read_json_file(get_slot_path(slot))
	if not data.is_empty():
		return _upgrade_save(data, slot)
	var backup := get_backup_path(slot)
	data = _read_json_file(backup)
	if not data.is_empty():
		push_warning("[Save] Recovered slot %d from backup" % slot)
		info["recovered"] = true
		return _upgrade_save(data, slot)
	return {}


func _read_json_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("[Save] Could not open %s" % path)
		return {}
	var text := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(text) != OK:
		push_warning("[Save] Ignoring unreadable JSON at %s (line %d)" % [path, json.get_error_line()])
		return {}
	var parsed: Variant = json.data
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("[Save] Ignoring non-object JSON at %s" % path)
		return {}
	return parsed as Dictionary


func _upgrade_save(data: Dictionary, slot: int) -> Dictionary:
	var version := int(data.get("version", 0))
	if version == SAVE_VERSION:
		return data
	if version == 0 and data.has("money") and data.has("player"):
		# Tolerate an unversioned v1 file written by an early build.
		version = LEGACY_VERSION
	if version != LEGACY_VERSION:
		push_warning("[Save] Unsupported save version %d at slot %d" % [version, slot])
		return {}

	var upgraded := data.duplicate(true)
	upgraded["version"] = SAVE_VERSION
	upgraded["slot"] = slot
	if not upgraded.has("playtime_seconds"):
		upgraded["playtime_seconds"] = 0.0
	upgraded["meta"] = _build_meta(upgraded, slot, "")
	return upgraded


func _build_meta(data: Dictionary, slot: int, thumbnail: String) -> Dictionary:
	var mission_value: Variant = data.get("mission", {})
	var mission: Dictionary = mission_value as Dictionary if typeof(mission_value) == TYPE_DICTIONARY else {}
	var mission_id := str(mission.get("mission_id", ""))
	var title := str(mission.get("mission_title", ""))
	if title.is_empty():
		title = mission_id if not mission_id.is_empty() else "Free roam"
	return {
		"slot": slot,
		"saved_at_unix": int(data.get("saved_at_unix", 0)),
		"playtime_seconds": float(data.get("playtime_seconds", 0.0)),
		"mission_id": mission_id,
		"mission_title": title,
		"mission_state": str(mission.get("state", "")),
		"money": int(data.get("money", 0)),
		"thumbnail": thumbnail,
	}


func _slot_files_exist(slot: int) -> bool:
	return (
		FileAccess.file_exists(get_slot_path(slot))
		or FileAccess.file_exists(get_backup_path(slot))
	)


## Rewrites a corrupt primary from its backup after a successful recovery.
func _repair_slot(slot: int) -> void:
	var backup := get_backup_path(slot)
	if not FileAccess.file_exists(backup):
		return
	var path := get_slot_path(slot)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var error := DirAccess.copy_absolute(
		ProjectSettings.globalize_path(backup),
		ProjectSettings.globalize_path(path)
	)
	if error != OK:
		push_warning("[Save] Could not repair slot %d from backup (error %d)" % [slot, error])
	else:
		print("[Save] Repaired slot %d from backup" % slot)


func _capture_thumbnail(slot: int) -> String:
	var image := _cached_thumbnail
	if image == null and not get_tree().paused:
		image = _grab_viewport_image()
	if image == null:
		return ""
	_ensure_save_dir()
	var path := get_thumbnail_path(slot)
	if image.save_png(path) != OK:
		return ""
	return path


func _remove_thumbnail(slot: int) -> void:
	var path := get_thumbnail_path(slot)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _grab_viewport_image() -> Image:
	if DisplayServer.get_name() == "headless":
		return null
	var viewport := get_viewport()
	if viewport == null:
		return null
	var texture := viewport.get_texture()
	if texture == null:
		return null
	var image := texture.get_image()
	if image == null or image.is_empty():
		return null
	image.resize(THUMBNAIL_SIZE.x, THUMBNAIL_SIZE.y, Image.INTERPOLATE_BILINEAR)
	return image
