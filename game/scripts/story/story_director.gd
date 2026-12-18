class_name StoryDirector
extends Node
## Data-driven story layer over the authored contract catalog.
##
## Act 1 is a JSON file, not code. The director listens to the mission runner,
## tracks which chapter and beat the player has reached, narrates the act over
## the HUD, and pays the act reward once. It never starts, fails, or completes a
## contract itself: the catalog and runner still own every run.
##
## Older saves have no `story` block. Loading one derives the act state from the
## catalog's completed contracts instead of replaying narration or paying an
## old reward a second time.

signal story_changed
signal chapter_opened(chapter: Dictionary)
signal chapter_completed(chapter: Dictionary)
signal beat_delivered(beat: Dictionary)
signal line_presented(speaker: String, text: String, voice: String)
signal act_completed(act: Dictionary)

const STORY_PATH := "res://data/story/act1.json"
const VOICE_DIR := "res://assets/audio/vo/"
const STORY_DIALOGUE_SECONDS := 8.0
## Story lines never overwrite a contract line that is still on screen. Once the
## band is free, the queue advances with a short beat between narrations.
const PRESENT_GAP_SECONDS := 0.6
const BEAT_KINDS: Array[String] = ["chapter_open", "start", "complete"]

var mission: MissionManager = null
var catalog: MissionCatalog = null
var hud: HUD = null

## Last beat the director delivered, whether or not its HUD line has appeared.
var last_beat: Dictionary = {}
## Last beat whose subtitle actually reached the HUD band.
var last_presented_beat: Dictionary = {}
## Voice cue for the last presented line. A missing file stays silent.
var last_voice_cue := ""

var _act: Dictionary = {}
var _chapters: Array[Dictionary] = []
var _beat_chapter: Dictionary = {}
var _loaded := false

var _completed_chapters: Dictionary = {}
var _fired_beats: Dictionary = {}
var _current_chapter_index := 0
var _act_complete := false
var _epilogue_played := false
var _reward_paid := false

var _restoring := false
var _pending_lines: Array[Dictionary] = []
var _present_cooldown := 0.0
var _voice_player: AudioStreamPlayer = null


func _ready() -> void:
	add_to_group("story_director")
	_ensure_voice_player()


func setup(
	mission_ref: MissionManager,
	catalog_ref: MissionCatalog,
	hud_ref: HUD = null,
	path := STORY_PATH
) -> bool:
	mission = mission_ref
	catalog = catalog_ref
	hud = hud_ref
	_ensure_voice_player()
	_disconnect_runner()

	if not _load_act(path):
		if hud != null:
			hud.set_story_line("")
		return false

	if mission != null:
		if not mission.mission_started.is_connected(_on_mission_started):
			mission.mission_started.connect(_on_mission_started)
		if not mission.mission_completed.is_connected(_on_mission_completed):
			mission.mission_completed.connect(_on_mission_completed)

	# A scene is normally built before any save is loaded, so the catalog is
	# empty here. If a caller wires the director late, derive quietly instead of
	# replaying the chapter that is already in progress.
	if catalog != null and catalog.completed_count() > 0:
		reconcile_from_catalog()
	else:
		_start_fresh()
	return true


func _disconnect_runner() -> void:
	if mission == null:
		return
	if mission.mission_started.is_connected(_on_mission_started):
		mission.mission_started.disconnect(_on_mission_started)
	if mission.mission_completed.is_connected(_on_mission_completed):
		mission.mission_completed.disconnect(_on_mission_completed)


func _process(delta: float) -> void:
	if _pending_lines.is_empty():
		return
	if _present_cooldown > 0.0:
		_present_cooldown = maxf(0.0, _present_cooldown - delta)
		if _present_cooldown > 0.0:
			return
	if _hud_band_busy():
		return
	_present_next()


# --- Content loading ---------------------------------------------------------

func _load_act(path: String) -> bool:
	_act = {}
	_chapters.clear()
	_beat_chapter.clear()
	_loaded = false

	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("[Story] Could not open %s" % path)
		return false
	var text := file.get_as_text()
	file.close()

	var json := JSON.new()
	if json.parse(text) != OK:
		push_error(
			"[Story] %s:%d — %s"
			% [path, json.get_error_line(), json.get_error_message()]
		)
		return false
	var error := validate_act(json.data, _catalog_contract_ids())
	if not error.is_empty():
		push_error("[Story] %s: %s" % [path, error])
		return false

	_act = (json.data as Dictionary).duplicate(true)
	_rebuild_index()
	_loaded = true
	return true


func _rebuild_index() -> void:
	_chapters.clear()
	_beat_chapter.clear()
	var chapters_value: Variant = _act.get("chapters", [])
	for raw in chapters_value as Array:
		var chapter := raw as Dictionary
		_chapters.append(chapter)
		var beats_value: Variant = chapter.get("beats", [])
		for beat_value in beats_value as Array:
			var beat := beat_value as Dictionary
			_beat_chapter[str(beat.get("id", ""))] = _chapters.size() - 1


func _catalog_contract_ids() -> Array[String]:
	var ids: Array[String] = []
	if catalog == null:
		return ids
	for entry in catalog.entries():
		ids.append(str(entry.get("id", "")))
	return ids


## Returns every schema error, or an empty string when the act is safe to run.
## `known_contracts` may be empty while validating content on its own; when it
## is supplied, every chapter and beat must name a contract the catalog owns.
static func validate_act(data: Variant, known_contracts: Array = []) -> String:
	if typeof(data) != TYPE_DICTIONARY:
		return "act must be a JSON object"
	var act := data as Dictionary
	if str(act.get("id", "")).strip_edges().is_empty():
		return "id is required"
	if str(act.get("title", "")).strip_edges().is_empty():
		return "title is required"
	if not _is_number(act.get("number", 1)) or int(act.get("number", 1)) < 1:
		return "number must be a positive integer"
	if not _is_number(act.get("reward", 0)) or int(act.get("reward", 0)) < 0:
		return "reward must be zero or positive"
	if str(act.get("tagline", "")).strip_edges().is_empty():
		return "tagline is required"
	if str(act.get("summary", "")).strip_edges().is_empty():
		return "summary is required"

	var epilogue_value: Variant = act.get("epilogue")
	if typeof(epilogue_value) != TYPE_DICTIONARY:
		return "epilogue must be an object"
	var epilogue := epilogue_value as Dictionary
	var epilogue_error := _validate_line(epilogue, "epilogue", true)
	if not epilogue_error.is_empty():
		return epilogue_error

	var known := {}
	for raw in known_contracts:
		known[str(raw)] = true

	var chapters_value: Variant = act.get("chapters")
	if typeof(chapters_value) != TYPE_ARRAY or (chapters_value as Array).is_empty():
		return "chapters must be a non-empty array"
	var chapters := chapters_value as Array
	var seen_chapters := {}
	var seen_beats := {}
	for index in chapters.size():
		var chapter_value: Variant = chapters[index]
		if typeof(chapter_value) != TYPE_DICTIONARY:
			return "chapters[%d] must be an object" % index
		var chapter := chapter_value as Dictionary
		var chapter_id := str(chapter.get("id", "")).strip_edges()
		if chapter_id.is_empty():
			return "chapters[%d].id is required" % index
		if seen_chapters.has(chapter_id):
			return "duplicate chapter id '%s'" % chapter_id
		seen_chapters[chapter_id] = true
		if not _is_number(chapter.get("number", 0)) or int(chapter.get("number", 0)) < 1:
			return "chapters[%d].number must be a positive integer" % index
		if str(chapter.get("title", "")).strip_edges().is_empty():
			return "chapters[%d].title is required" % index
		if str(chapter.get("district", "")).strip_edges().is_empty():
			return "chapters[%d].district is required" % index
		if str(chapter.get("summary", "")).strip_edges().is_empty():
			return "chapters[%d].summary is required" % index
		var completes_on := str(chapter.get("completes_on", "")).strip_edges()
		if completes_on.is_empty():
			return "chapters[%d].completes_on is required" % index
		if not known.is_empty() and not known.has(completes_on):
			return "chapters[%d].completes_on '%s' is not a catalog contract" % [
				index, completes_on
			]
		var beats_value: Variant = chapter.get("beats")
		if typeof(beats_value) != TYPE_ARRAY or (beats_value as Array).is_empty():
			return "chapters[%d].beats must be a non-empty array" % index
		var beats := beats_value as Array
		var opens_chapter := false
		var closes_chapter := false
		for beat_index in beats.size():
			var beat_value: Variant = beats[beat_index]
			if typeof(beat_value) != TYPE_DICTIONARY:
				return "chapters[%d].beats[%d] must be an object" % [index, beat_index]
			var beat := beat_value as Dictionary
			var beat_id := str(beat.get("id", "")).strip_edges()
			if beat_id.is_empty():
				return "chapters[%d].beats[%d].id is required" % [index, beat_index]
			if beat_id == "epilogue":
				return "beat id 'epilogue' is reserved"
			if seen_beats.has(beat_id):
				return "duplicate beat id '%s'" % beat_id
			seen_beats[beat_id] = true
			var at := str(beat.get("at", "")).strip_edges()
			if not BEAT_KINDS.has(at):
				return "chapters[%d].beats[%d].at must be chapter_open, start, or complete" % [
					index, beat_index
				]
			var line_error := _validate_line(beat, "chapters[%d].beats[%d]" % [
				index, beat_index
			], true)
			if not line_error.is_empty():
				return line_error
			if at == "chapter_open":
				opens_chapter = true
				if not str(beat.get("contract", "")).strip_edges().is_empty():
					return "chapters[%d].beats[%d] is chapter_open but names a contract" % [
						index, beat_index
					]
				continue
			var contract := str(beat.get("contract", "")).strip_edges()
			if contract.is_empty():
				return "chapters[%d].beats[%d].contract is required" % [index, beat_index]
			if not known.is_empty() and not known.has(contract):
				return "chapters[%d].beats[%d].contract '%s' is not a catalog contract" % [
					index, beat_index, contract
				]
			if at == "complete" and contract == completes_on:
				closes_chapter = true
		if not opens_chapter:
			return "chapters[%d] has no chapter_open beat" % index
		if not closes_chapter:
			return "chapters[%d] has no complete beat for completes_on '%s'" % [
				index, completes_on
			]
	return ""


static func _validate_line(line: Dictionary, label: String, voice_required: bool) -> String:
	if str(line.get("speaker", "")).strip_edges().is_empty():
		return "%s.speaker is required" % label
	if str(line.get("text", "")).strip_edges().is_empty():
		return "%s.text is required" % label
	var voice := str(line.get("voice", "")).strip_edges()
	if voice.is_empty():
		if voice_required:
			return "%s.voice is required" % label
		return ""
	if voice != voice.to_lower() or not voice.is_valid_identifier():
		return "%s.voice must be a lowercase cue name" % label
	return ""


static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT


# --- Progress ----------------------------------------------------------------

func _start_fresh() -> void:
	_reset_progress()
	_current_chapter_index = 0
	if _chapters.is_empty():
		_update_strip()
		story_changed.emit()
		return
	_open_chapter(0, true)


func _reset_progress() -> void:
	_completed_chapters.clear()
	_fired_beats.clear()
	_current_chapter_index = 0
	_act_complete = false
	_epilogue_played = false
	_reward_paid = false
	_restoring = false
	_pending_lines.clear()
	_present_cooldown = 0.0
	last_beat = {}
	last_presented_beat = {}
	last_voice_cue = ""


func _open_chapter(index: int, announce: bool) -> void:
	if index < 0 or index >= _chapters.size():
		return
	_current_chapter_index = index
	var chapter := _chapters[index]
	if announce:
		GameState.notify(
			GameState.CATEGORY_STORY,
			"Act %d · Chapter %d: %s" % [
				int(_act.get("number", 1)),
				int(chapter.get("number", index + 1)),
				str(chapter.get("title", "Chapter")),
			]
		)
	_update_strip()
	chapter_opened.emit(_chapter_snapshot(index))
	var beats_value: Variant = chapter.get("beats", [])
	for raw in beats_value as Array:
		var beat := raw as Dictionary
		if str(beat.get("at", "")) == "chapter_open":
			_deliver_beat(beat, index)
	story_changed.emit()


func _on_mission_started(definition: MissionDefinition) -> void:
	if _restoring or not _loaded or definition == null or _act_complete:
		return
	if _current_chapter_index < 0 or _current_chapter_index >= _chapters.size():
		return
	var chapter := _chapters[_current_chapter_index]
	var beats_value: Variant = chapter.get("beats", [])
	for raw in beats_value as Array:
		var beat := raw as Dictionary
		if (
			str(beat.get("at", "")) == "start"
			and str(beat.get("contract", "")) == definition.id
		):
			_deliver_beat(beat, _current_chapter_index)


func _on_mission_completed(definition: MissionDefinition) -> void:
	if _restoring or not _loaded or definition == null or _act_complete:
		return
	if _current_chapter_index < 0 or _current_chapter_index >= _chapters.size():
		return
	var chapter_index := _current_chapter_index
	var chapter := _chapters[chapter_index]
	var beats_value: Variant = chapter.get("beats", [])
	for raw in beats_value as Array:
		var beat := raw as Dictionary
		if (
			str(beat.get("at", "")) == "complete"
			and str(beat.get("contract", "")) == definition.id
		):
			_deliver_beat(beat, chapter_index)

	if definition.id != str(chapter.get("completes_on", "")):
		return

	_completed_chapters[str(chapter.get("id", ""))] = true
	chapter_completed.emit(_chapter_snapshot(chapter_index))
	if chapter_index + 1 < _chapters.size():
		_open_chapter(chapter_index + 1, true)
	else:
		_complete_act()


func _complete_act() -> void:
	_act_complete = true
	_current_chapter_index = _chapters.size()
	_update_strip()

	if not _epilogue_played:
		_epilogue_played = true
		var entry := _epilogue_entry()
		if not str(entry.get("text", "")).is_empty():
			last_beat = entry.duplicate(true)
			_queue_line(entry)
			GameState.record(GameState.CATEGORY_STORY, str(entry.get("text", "")))
			beat_delivered.emit(entry.duplicate(true))

	if not _reward_paid:
		_reward_paid = true
		var reward := int(_act.get("reward", 0))
		if reward > 0:
			GameState.add_money(reward)
			GameState.notify(
				GameState.CATEGORY_STORY,
				"%s complete — %s reward" % [
					str(_act.get("title", "Story")), format_money(reward)
				]
			)
		else:
			GameState.notify(
				GameState.CATEGORY_STORY,
				"%s complete" % str(_act.get("title", "Story"))
			)

	act_completed.emit(act_snapshot())
	story_changed.emit()


func _deliver_beat(beat: Dictionary, chapter_index: int) -> bool:
	var beat_id := str(beat.get("id", ""))
	if beat_id.is_empty() or _fired_beats.has(beat_id):
		return false
	_fired_beats[beat_id] = true
	var entry := _beat_entry(beat, chapter_index)
	last_beat = entry.duplicate(true)
	_queue_line(entry)
	GameState.record(GameState.CATEGORY_STORY, str(entry.get("text", "")))
	beat_delivered.emit(entry.duplicate(true))
	story_changed.emit()
	return true


func _beat_entry(beat: Dictionary, chapter_index: int) -> Dictionary:
	var chapter_id := ""
	if chapter_index >= 0 and chapter_index < _chapters.size():
		chapter_id = str(_chapters[chapter_index].get("id", ""))
	return {
		"id": str(beat.get("id", "")),
		"at": str(beat.get("at", "")),
		"contract": str(beat.get("contract", "")),
		"chapter": chapter_id,
		"speaker": str(beat.get("speaker", "")),
		"text": str(beat.get("text", "")),
		"voice": str(beat.get("voice", "")),
	}


func _epilogue_entry() -> Dictionary:
	var epilogue := _epilogue_data()
	return {
		"id": "epilogue",
		"at": "epilogue",
		"contract": "",
		"chapter": "",
		"speaker": str(epilogue.get("speaker", "Narrator")),
		"text": str(epilogue.get("text", "")),
		"voice": str(epilogue.get("voice", "")),
	}


# --- Presentation ------------------------------------------------------------

func _queue_line(entry: Dictionary) -> void:
	_pending_lines.append(entry.duplicate(true))
	if not _restoring and not _hud_band_busy() and _present_cooldown <= 0.0:
		_present_next()


func _hud_band_busy() -> bool:
	return (
		hud != null
		and hud.dialogue_panel != null
		and hud.dialogue_panel.visible
	)


func _present_next() -> Dictionary:
	if _pending_lines.is_empty():
		return {}
	var entry: Dictionary = _pending_lines.pop_front()
	_show_line(entry)
	_present_cooldown = PRESENT_GAP_SECONDS
	return entry.duplicate(true)


func _show_line(entry: Dictionary) -> void:
	last_presented_beat = entry.duplicate(true)
	last_voice_cue = str(entry.get("voice", ""))
	if hud != null:
		hud.show_dialogue(
			str(entry.get("speaker", "Narrator")),
			str(entry.get("text", "")),
			STORY_DIALOGUE_SECONDS
		)
	_play_voice(last_voice_cue)
	line_presented.emit(
		str(entry.get("speaker", "Narrator")),
		str(entry.get("text", "")),
		last_voice_cue
	)


func _ensure_voice_player() -> void:
	if _voice_player != null:
		return
	_voice_player = AudioStreamPlayer.new()
	_voice_player.name = "Voice"
	_voice_player.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	add_child(_voice_player)


func _play_voice(cue: String) -> void:
	if cue.is_empty() or _voice_player == null:
		return
	for extension in ["wav", "ogg"]:
		var path := VOICE_DIR + cue + "." + str(extension)
		if not ResourceLoader.exists(path):
			continue
		var stream := load(path) as AudioStream
		if stream == null:
			continue
		_voice_player.stream = stream
		_voice_player.play()
		return


## Test and debug hook: present one queued line even if a contract line is on
## screen. Normal play uses the pausable process loop and never interrupts.
func present_next_line() -> Dictionary:
	if _pending_lines.is_empty():
		return {}
	return _present_next()


## Test and debug hook: drain the queue in order. Returns the presented beats.
func flush_presentation() -> Array[Dictionary]:
	var presented: Array[Dictionary] = []
	while not _pending_lines.is_empty():
		presented.append(_present_next())
	_present_cooldown = 0.0
	return presented


func pending_line_count() -> int:
	return _pending_lines.size()


static func voice_path(cue: String) -> String:
	return VOICE_DIR + cue + ".wav"


static func has_voice(cue: String) -> bool:
	if cue.is_empty():
		return false
	for extension in ["wav", "ogg"]:
		if ResourceLoader.exists(VOICE_DIR + cue + "." + str(extension)):
			return true
	return false


static func format_money(amount: int) -> String:
	var digits := str(maxi(amount, 0))
	var grouped := ""
	while digits.length() > 3:
		grouped = "," + digits.substr(digits.length() - 3) + grouped
		digits = digits.substr(0, digits.length() - 3)
	return "$" + digits + grouped


# --- Queries -----------------------------------------------------------------

func is_loaded() -> bool:
	return _loaded


func is_act_complete() -> bool:
	return _act_complete


func reward_paid() -> bool:
	return _reward_paid


func epilogue_played() -> bool:
	return _epilogue_played


func chapter_count() -> int:
	return _chapters.size()


func active_chapter_index() -> int:
	if _act_complete or _current_chapter_index >= _chapters.size():
		return -1
	return _current_chapter_index


func active_chapter() -> Dictionary:
	var index := active_chapter_index()
	return _chapter_snapshot(index) if index >= 0 else {}


func chapter_entries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for index in _chapters.size():
		result.append(_chapter_snapshot(index))
	return result


func _chapter_snapshot(index: int) -> Dictionary:
	if index < 0 or index >= _chapters.size():
		return {}
	var chapter := _chapters[index]
	var chapter_id := str(chapter.get("id", ""))
	var status := "LOCKED"
	if _completed_chapters.has(chapter_id):
		status = "COMPLETE"
	elif index == _current_chapter_index and not _act_complete:
		status = "ACTIVE"
	var beats_value: Variant = chapter.get("beats", [])
	var beats := beats_value as Array
	var fired := 0
	for raw in beats:
		if _fired_beats.has(str((raw as Dictionary).get("id", ""))):
			fired += 1
	var completes_on := str(chapter.get("completes_on", ""))
	var completes_on_title := completes_on
	if catalog != null:
		var title := catalog.title_for(completes_on)
		if not title.is_empty():
			completes_on_title = title
	return {
		"id": chapter_id,
		"number": int(chapter.get("number", index + 1)),
		"title": str(chapter.get("title", "Chapter")),
		"district": str(chapter.get("district", "")),
		"summary": str(chapter.get("summary", "")),
		"completes_on": completes_on,
		"completes_on_title": completes_on_title,
		"status": status,
		"beats_total": beats.size(),
		"beats_fired": fired,
	}


func act_snapshot() -> Dictionary:
	return {
		"loaded": _loaded,
		"id": str(_act.get("id", "")),
		"number": int(_act.get("number", 1)),
		"title": str(_act.get("title", "")),
		"tagline": str(_act.get("tagline", "")),
		"summary": str(_act.get("summary", "")),
		"reward": int(_act.get("reward", 0)),
		"act_complete": _act_complete,
		"reward_paid": _reward_paid,
		"epilogue_played": _epilogue_played,
		"current_chapter": _current_chapter_index,
		"chapters_completed": _completed_chapters.size(),
		"chapter_count": _chapters.size(),
		"epilogue": _epilogue_data(),
	}


func _epilogue_data() -> Dictionary:
	var epilogue_value: Variant = _act.get("epilogue", {})
	if typeof(epilogue_value) != TYPE_DICTIONARY:
		return {}
	return (epilogue_value as Dictionary).duplicate(true)


func beat_ids() -> Array[String]:
	var ids: Array[String] = []
	for chapter in _chapters:
		var beats_value: Variant = chapter.get("beats", [])
		for raw in beats_value as Array:
			ids.append(str((raw as Dictionary).get("id", "")))
	return ids


func fired_beat_ids() -> Array[String]:
	var ids: Array[String] = []
	for raw in _fired_beats.keys():
		ids.append(str(raw))
	ids.sort()
	return ids


func has_fired(beat_id: String) -> bool:
	return _fired_beats.has(beat_id)


func _update_strip() -> void:
	if hud == null:
		return
	if not _loaded or _chapters.is_empty():
		hud.set_story_line("")
		return
	if _act_complete:
		hud.set_story_line(
			"ACT %d · %s · COMPLETE" % [
				int(_act.get("number", 1)),
				str(_act.get("title", "STORY")).to_upper(),
			]
		)
		return
	var chapter := _chapters[_current_chapter_index]
	hud.set_story_line(
		"ACT %d · %s · CH %d/%d" % [
			int(_act.get("number", 1)),
			str(_act.get("title", "STORY")).to_upper(),
			int(chapter.get("number", _current_chapter_index + 1)),
			_chapters.size(),
		]
	)


# --- Persistence -------------------------------------------------------------

func get_save_data() -> Dictionary:
	var completed: Array[String] = []
	for chapter in _chapters:
		var chapter_id := str(chapter.get("id", ""))
		if _completed_chapters.has(chapter_id):
			completed.append(chapter_id)
	var fired := fired_beat_ids()
	var active_id := ""
	var index := active_chapter_index()
	if index >= 0:
		active_id = str(_chapters[index].get("id", ""))
	return {
		"act_id": str(_act.get("id", "")),
		"active_chapter": active_id,
		"completed_chapters": completed,
		"fired_beats": fired,
		"epilogue_played": _epilogue_played,
		"reward_paid": _reward_paid,
		"act_complete": _act_complete,
	}


## Called by SaveManager before it restores the catalog. A quiet start_mission
## during that restore still emits `mission_started`; suppressing beats here
## keeps a load from narrating the contract it is switching to.
func begin_restore() -> void:
	_restoring = true
	_pending_lines.clear()
	_present_cooldown = 0.0


func end_restore() -> void:
	_restoring = false


func is_restoring() -> bool:
	return _restoring


func load_save_data(data: Dictionary) -> void:
	if not _loaded:
		return
	if data.is_empty():
		reconcile_from_catalog()
		return
	var saved_act := str(data.get("act_id", "")).strip_edges()
	if not saved_act.is_empty() and saved_act != str(_act.get("id", "")):
		reconcile_from_catalog()
		return

	_reset_progress()
	var saved_completed := {}
	var completed_value: Variant = data.get("completed_chapters", [])
	if typeof(completed_value) == TYPE_ARRAY:
		for raw in completed_value as Array:
			saved_completed[str(raw)] = true
	var leading := 0
	for index in _chapters.size():
		var chapter_id := str(_chapters[index].get("id", ""))
		if not saved_completed.has(chapter_id):
			break
		_completed_chapters[chapter_id] = true
		leading += 1
	_act_complete = leading == _chapters.size() and not _chapters.is_empty()
	_current_chapter_index = leading

	var saved_fired := {}
	var fired_value: Variant = data.get("fired_beats", [])
	if typeof(fired_value) == TYPE_ARRAY:
		for raw in fired_value as Array:
			saved_fired[str(raw)] = true
	for index in _chapters.size():
		var chapter := _chapters[index]
		var chapter_complete := index < leading
		var beats_value: Variant = chapter.get("beats", [])
		for raw in beats_value as Array:
			var beat_id := str((raw as Dictionary).get("id", ""))
			if chapter_complete or (index == leading and saved_fired.has(beat_id)):
				_fired_beats[beat_id] = true

	_epilogue_played = _act_complete
	# A completed act has already paid. A mid-act save keeps its own flag, and
	# loading never adds money.
	_reward_paid = bool(data.get("reward_paid", false)) or _act_complete
	last_beat = _latest_fired_beat()
	last_presented_beat = {}
	last_voice_cue = ""
	_pending_lines.clear()
	_present_cooldown = 0.0
	if hud != null:
		hud.clear_dialogue()
	_update_strip()
	story_changed.emit()


## Older saves have no story block. The catalog's completed contracts are the
## source of truth: complete chapters stay complete, the first unfinished
## chapter opens silently, and no reward or narration is replayed.
func reconcile_from_catalog() -> void:
	if not _loaded:
		return
	_reset_progress()
	if catalog == null:
		_start_fresh()
		return

	var leading := 0
	for index in _chapters.size():
		var chapter := _chapters[index]
		var completes_on := str(chapter.get("completes_on", ""))
		if not catalog.completed.has(completes_on):
			break
		_completed_chapters[str(chapter.get("id", ""))] = true
		leading += 1
	_act_complete = leading == _chapters.size() and not _chapters.is_empty()
	_current_chapter_index = leading

	var active_contract := str(catalog.active_id)
	if (
		active_contract.is_empty()
		and mission != null
		and mission.definition != null
		and mission.state != "done"
	):
		active_contract = mission.definition.id

	for index in _chapters.size():
		var chapter := _chapters[index]
		var chapter_complete := index < leading
		var beats_value: Variant = chapter.get("beats", [])
		for raw in beats_value as Array:
			var beat := raw as Dictionary
			var at := str(beat.get("at", ""))
			var contract := str(beat.get("contract", ""))
			var fired := chapter_complete
			if not fired and index == leading and not _act_complete:
				if at == "chapter_open":
					fired = true
				elif at == "complete" and catalog.completed.has(contract):
					fired = true
				elif at == "start":
					fired = catalog.completed.has(contract) or contract == active_contract
			if fired:
				_fired_beats[str(beat.get("id", ""))] = true

	_epilogue_played = _act_complete
	_reward_paid = _act_complete
	last_beat = _latest_fired_beat()
	last_presented_beat = {}
	last_voice_cue = ""
	_pending_lines.clear()
	_present_cooldown = 0.0
	if hud != null:
		hud.clear_dialogue()
	_update_strip()
	story_changed.emit()


func _latest_fired_beat() -> Dictionary:
	var latest: Dictionary = {}
	for index in _chapters.size():
		var chapter := _chapters[index]
		var beats_value: Variant = chapter.get("beats", [])
		for raw in beats_value as Array:
			var beat := raw as Dictionary
			if _fired_beats.has(str(beat.get("id", ""))):
				latest = _beat_entry(beat, index)
	if _epilogue_played:
		var epilogue := _epilogue_entry()
		if not str(epilogue.get("text", "")).is_empty():
			latest = epilogue
	return latest
