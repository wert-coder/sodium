extends Node
## Story acceptance probe for E6-4 and E6-6.
##
## Exercises act schema validation, the story director's act/chapter/beat
## sequencing over the thirty-contract catalog, narration queueing behind
## contract dialogue, VO cue hooks, HUD strip and phone STORY tab, per-act
## rewards, act-to-act handoff, save/load round-trip, legacy-save
## reconciliation, and invalid content rejection. Run:
##   Godot --headless --path game res://tests/story_test.tscn
## Exits non-zero on failure so CI can gate on it.

var failures := 0
var check_count := 0
var main: Node = null
var mission: MissionManager = null
var catalog: MissionCatalog = null
var story: StoryDirector = null
var hud: HUD = null
var phone: Phone = null

var opened_chapters: Array[Dictionary] = []
var completed_chapters: Array[Dictionary] = []
var delivered_beats: Array[Dictionary] = []
var completed_acts: Array[Dictionary] = []
var presented_lines: Array[Dictionary] = []


func _ready() -> void:
	SaveManager.use_test_storage()
	SaveManager.autosave_enabled = false
	_check_schema()

	var packed := load("res://scenes/main.tscn") as PackedScene
	main = packed.instantiate()
	add_child(main)
	await _wait_physics(20)

	mission = get_tree().get_first_node_in_group("mission") as MissionManager
	catalog = main.get("mission_catalog") as MissionCatalog
	story = main.get("story_director") as StoryDirector
	hud = main.get("hud") as HUD
	phone = main.get("phone") as Phone
	_check(main != null and mission != null and catalog != null, "main wires the runner and catalog")
	_check(story != null, "main scene owns the story director")
	_check(hud != null and phone != null, "main scene exposes the HUD and phone")
	if story == null or mission == null or catalog == null or hud == null or phone == null:
		_finish()
		return

	story.chapter_opened.connect(_on_chapter_opened)
	story.chapter_completed.connect(_on_chapter_completed)
	story.beat_delivered.connect(_on_beat_delivered)
	story.act_completed.connect(_on_act_completed)
	story.line_presented.connect(_on_line_presented)

	_check_boot()
	await _check_presentation_queue()
	await _check_phone_story_tab()
	await _check_progression()
	await _check_saves_and_legacy()
	_finish()


# --- Schema ------------------------------------------------------------------

func _check_schema() -> void:
	_check(StoryDirector.ACT_PATHS.size() == 2, "the story ships two acts")
	_check(
		StoryDirector.ACT_PATHS[0] == StoryDirector.STORY_PATH,
		"the first act stays the default story path"
	)

	var act1 := _read_act(StoryDirector.ACT_PATHS[0])
	_check(not act1.is_empty(), "the shipped act 1 file exists")
	if not act1.is_empty():
		_check(StoryDirector.validate_act(act1).is_empty(), "act 1 passes schema validation")
		_check(str(act1.get("id", "")) == "act1", "act 1 keeps its id")
		_check(int(act1.get("number", 0)) == 1, "act 1 is numbered one")
		_check(str(act1.get("title", "")) == "The Clearing House", "act 1 keeps its title")
		_check(int(act1.get("reward", 0)) == 2500, "act 1 pays $2,500")
		var chapters := act1.get("chapters", []) as Array
		_check(chapters.size() == 3, "act 1 has three chapters")
		var expected_ids := ["lowline", "ash_row", "kilnworks"]
		var expected_titles := ["First Mile", "The Rent Roll", "The Closing Book"]
		var expected_completes := ["last_light", "clock_out", "closing_book"]
		var expected_districts := ["LOWLINE", "ASH ROW", "KILNWORKS"]
		var cues := {}
		var cue_ok := true
		var beat_count := 0
		for index in mini(chapters.size(), 3):
			var chapter := chapters[index] as Dictionary
			_check(
				str(chapter.get("id", "")) == expected_ids[index],
				"act 1 chapter %d keeps its id" % (index + 1)
			)
			_check(
				str(chapter.get("title", "")) == expected_titles[index],
				"act 1 chapter %d keeps its title" % (index + 1)
			)
			_check(
				str(chapter.get("district", "")) == expected_districts[index],
				"act 1 chapter %d names its district" % (index + 1)
			)
			_check(
				str(chapter.get("completes_on", "")) == expected_completes[index],
				"act 1 chapter %d closes on %s" % [index + 1, expected_completes[index]]
			)
			var beats := chapter.get("beats", []) as Array
			beat_count += beats.size()
			_check(beats.size() == 5, "act 1 chapter %d authors five beats" % (index + 1))
			cue_ok = _collect_cues(beats, cues) and cue_ok
		_check(beat_count == 15, "act 1 authors fifteen beats across its chapters")
		_check(cue_ok, "every act 1 beat carries a lowercase VO cue hook")
		var epilogue := act1.get("epilogue", {}) as Dictionary
		var epilogue_cue := str(epilogue.get("voice", ""))
		cues[epilogue_cue] = true
		_check(
			not epilogue.is_empty() and str(epilogue.get("speaker", "")) == "Narrator",
			"act 1 closes with a narrator epilogue"
		)
		_check(
			epilogue_cue == "story_act1_complete" and cues.size() == 16,
			"every act 1 beat and the epilogue have distinct VO cue names"
		)
		_check_malformed_act(act1)

	var act2 := _read_act(StoryDirector.ACT_PATHS[1])
	_check(not act2.is_empty(), "the shipped act 2 file exists")
	if act2.is_empty():
		return
	_check(StoryDirector.validate_act(act2).is_empty(), "act 2 passes schema validation")
	_check(str(act2.get("id", "")) == "act2", "act 2 keeps its id")
	_check(int(act2.get("number", 0)) == 2, "act 2 is numbered two")
	_check(str(act2.get("title", "")) == "The Collateral", "act 2 keeps its title")
	_check(int(act2.get("reward", 0)) == 4000, "act 2 pays $4,000")
	var act2_chapters := act2.get("chapters", []) as Array
	_check(act2_chapters.size() == 3, "act 2 has three chapters")
	var act2_ids := ["meridian_exchange", "meridian_margin", "meridian_last_guest"]
	var act2_titles := ["The Opening Position", "The Short Side", "The Last Guest"]
	var act2_completes := ["quiet_tape", "after_hours", "last_guest"]
	var act2_cues := {}
	var act2_cue_ok := true
	var act2_beats := 0
	for index in mini(act2_chapters.size(), 3):
		var chapter := act2_chapters[index] as Dictionary
		_check(
			str(chapter.get("id", "")) == act2_ids[index],
			"act 2 chapter %d keeps its id" % (index + 1)
		)
		_check(
			str(chapter.get("title", "")) == act2_titles[index],
			"act 2 chapter %d keeps its title" % (index + 1)
		)
		_check(
			str(chapter.get("district", "")) == "MERIDIAN",
			"act 2 chapter %d stays in Meridian" % (index + 1)
		)
		_check(
			str(chapter.get("completes_on", "")) == act2_completes[index],
			"act 2 chapter %d closes on %s" % [index + 1, act2_completes[index]]
		)
		var beats := chapter.get("beats", []) as Array
		act2_beats += beats.size()
		act2_cue_ok = _collect_cues(beats, act2_cues) and act2_cue_ok
	_check(act2_beats == 16, "act 2 authors sixteen beats across its chapters")
	_check(act2_cue_ok, "every act 2 beat carries a lowercase VO cue hook")
	var act2_epilogue := act2.get("epilogue", {}) as Dictionary
	act2_cues[str(act2_epilogue.get("voice", ""))] = true
	_check(
		str(act2_epilogue.get("voice", "")) == "story_act2_complete"
		and act2_cues.size() == 17,
		"every act 2 beat and the epilogue have distinct VO cue names"
	)
	var empty: Dictionary = act2.duplicate(true)
	empty.erase("epilogue")
	_check(not StoryDirector.validate_act(empty).is_empty(), "an act 2 without an epilogue is rejected")

	_check(StoryDirector.format_money(4000) == "$4,000", "reward formatting groups four thousands")
	_check(
		StoryDirector.has_voice("story_probe_missing_cue") == false,
		"an unrecorded VO cue reports no audio"
	)

	var broken := StoryDirector.new()
	add_child(broken)
	_check(
		not broken.setup(null, null, null, "res://data/story/does_not_exist.json"),
		"a missing act file fails safely"
	)
	_check(not broken.is_loaded(), "a failed load leaves no story loaded")
	broken.queue_free()


func _read_act(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var text := file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed as Dictionary


func _collect_cues(beats: Array, cues: Dictionary) -> bool:
	var ok := true
	for raw in beats:
		var beat := raw as Dictionary
		var cue := str(beat.get("voice", ""))
		if cue.is_empty() or cue != cue.to_lower() or not cue.is_valid_identifier():
			ok = false
		cues[cue] = true
		if StoryDirector.voice_path(cue) != "res://assets/audio/vo/%s.wav" % cue:
			ok = false
	return ok


func _check_malformed_act(act: Dictionary) -> void:
	# Malformed content must fail closed rather than half-loading an act.
	var empty: Dictionary = act.duplicate(true)
	empty["chapters"] = []
	_check(not StoryDirector.validate_act(empty).is_empty(), "an act without chapters is rejected")
	empty = act.duplicate(true)
	empty["reward"] = -5
	_check(not StoryDirector.validate_act(empty).is_empty(), "a negative reward is rejected")
	empty = act.duplicate(true)
	empty.erase("epilogue")
	_check(not StoryDirector.validate_act(empty).is_empty(), "an act without an epilogue is rejected")

	empty = act.duplicate(true)
	var bad_chapters := empty["chapters"] as Array
	var first_chapter := bad_chapters[0] as Dictionary
	var first_beats := first_chapter["beats"] as Array
	var bad_beat := first_beats[0] as Dictionary
	bad_beat["at"] = "midpoint"
	_check(not StoryDirector.validate_act(empty).is_empty(), "an unknown beat kind is rejected")

	empty = act.duplicate(true)
	bad_chapters = empty["chapters"] as Array
	first_chapter = bad_chapters[0] as Dictionary
	first_beats = first_chapter["beats"] as Array
	bad_beat = first_beats[0] as Dictionary
	bad_beat["voice"] = "Bad Cue"
	_check(not StoryDirector.validate_act(empty).is_empty(), "a malformed VO cue is rejected")

	empty = act.duplicate(true)
	bad_chapters = empty["chapters"] as Array
	first_chapter = bad_chapters[0] as Dictionary
	first_beats = first_chapter["beats"] as Array
	(first_beats[0] as Dictionary)["id"] = str((first_beats[1] as Dictionary)["id"])
	_check(not StoryDirector.validate_act(empty).is_empty(), "a duplicate beat id is rejected")

	empty = act.duplicate(true)
	bad_chapters = empty["chapters"] as Array
	first_chapter = bad_chapters[0] as Dictionary
	first_beats = first_chapter["beats"] as Array
	first_beats.remove_at(0)
	_check(not StoryDirector.validate_act(empty).is_empty(), "a chapter without an opening beat is rejected")

	empty = act.duplicate(true)
	bad_chapters = empty["chapters"] as Array
	first_chapter = bad_chapters[0] as Dictionary
	first_beats = first_chapter["beats"] as Array
	first_beats.remove_at(first_beats.size() - 1)
	_check(not StoryDirector.validate_act(empty).is_empty(), "a chapter without its closing beat is rejected")

	_check(
		not StoryDirector.validate_act(act, ["first_job"]).is_empty(),
		"a beat naming a non-catalog contract is rejected"
	)


# --- Boot and presentation ---------------------------------------------------

func _check_boot() -> void:
	_check(story.is_in_group("story_director"), "the story director joins its group")
	_check(story.is_loaded(), "the director loads the story")
	_check(story.act_count() == 2, "the director loads both acts")
	_check(story.total_chapter_count() == 6, "the story holds six chapters")
	var info := story.act_snapshot()
	_check(str(info.get("title", "")) == "The Clearing House", "the live act is The Clearing House")
	_check(int(info.get("reward", 0)) == 2500, "the live act carries the $2,500 reward")
	_check(int(info.get("chapter_count", 0)) == 3, "the live act has three chapters")
	_check(not bool(info.get("act_complete", true)), "a new run starts before act 1 is complete")
	_check(not story.reward_paid(), "a new run has not paid the act reward")
	var act2 := story.act_snapshot(1)
	var act2_chapters := act2.get("chapters", []) as Array
	_check(
		str(act2.get("title", "")) == "The Collateral"
		and act2_chapters.size() == 3
		and str((act2_chapters[0] as Dictionary).get("status", "")) == "LOCKED",
		"act 2 waits locked behind act 1"
	)
	var active := story.active_chapter()
	_check(str(active.get("id", "")) == "lowline", "chapter one opens on Lowline")
	_check(str(active.get("status", "")) == "ACTIVE", "chapter one starts active")
	_check(str(active.get("completes_on", "")) == "last_light", "Lowline closes on Last Light")
	_check(str(active.get("completes_on_title", "")) == "Last Light", "the chapter names its closing contract")
	_check(int(active.get("act_number", 0)) == 1, "the active chapter belongs to act 1")
	var chapters := story.chapter_entries()
	_check(
		chapters.size() == 3
		and str(chapters[0].get("status", "")) == "ACTIVE"
		and str(chapters[1].get("status", "")) == "LOCKED"
		and str(chapters[2].get("status", "")) == "LOCKED",
		"later chapters start locked"
	)
	_check(story.has_fired("act1_ch1_open"), "the opening beat fires at chapter one start")
	_check(not story.has_fired("act2_ch1_open"), "act 2 narration waits for act 1 to close")
	_check(story.pending_line_count() >= 1, "the opening narration waits behind the contract line")
	_check(hud.story_panel.visible, "the HUD shows the story strip")
	_check(
		hud.story_label.text.contains("ACT 1")
		and hud.story_label.text.contains("THE CLEARING HOUSE")
		and hud.story_label.text.contains("CH 1/3"),
		"the story strip names the act and chapter"
	)
	var mission_line := str(mission.last_dialogue.get("text", ""))
	_check(not mission_line.is_empty(), "First Job publishes its opening line")
	_check(
		hud.dialogue_text_label.text == mission_line
		and hud.dialogue_speaker_label.text == "Rosa",
		"the opening narration does not overwrite Rosa's contract line"
	)
	var story_messages := _story_messages()
	_check(
		story_messages.has("Act 1 · Chapter 1: First Mile"),
		"opening chapter one posts a story notification"
	)
	_check(
		story_messages.any(func(message: String) -> bool: return message.begins_with("Every district keeps a book")),
		"the opening narration enters the story feed"
	)
	_check(
		GameState.notifications[-1].get("category", "") == GameState.CATEGORY_STORY
		or story_messages.size() >= 2,
		"story notifications keep their own category"
	)
	_check(
		GameState.infer_category("story act update") == GameState.CATEGORY_STORY,
		"toast classification recognises story wording"
	)
	_check(hud._notification_color(GameState.CATEGORY_STORY) != Color("#B7C4D0"), "the HUD colours story toasts")
	_check(JobLog.CATEGORY_COLORS.has("STORY"), "the contract desk colours story entries")
	_check(Phone.CATEGORY_COLORS.has("STORY"), "the phone message list colours story entries")


func _check_presentation_queue() -> void:
	var presented := story.flush_presentation()
	_check(not presented.is_empty(), "the queued opening narration can be presented")
	if not presented.is_empty():
		var line := presented[0]
		_check(str(line.get("id", "")) == "act1_ch1_open", "the first presented line is the chapter opening")
		_check(str(story.last_presented_beat.get("id", "")) == "act1_ch1_open", "the director records the presented beat")
		_check(hud.dialogue_panel.visible, "the presented story line shows in the HUD band")
		_check(hud.dialogue_speaker_label.text == "Narrator", "the opening narration names the Narrator")
		_check(
			hud.dialogue_text_label.text == str(line.get("text", "")),
			"the HUD band shows the authored narration text"
		)
		_check(str(story.last_voice_cue) == "story_act1_ch1_open", "the presented line carries its VO cue")
		var voice := story.get_node_or_null("Voice") as AudioStreamPlayer
		_check(voice != null, "the director owns one shared voice player")
		if voice != null:
			_check(
				not voice.playing or StoryDirector.has_voice("story_act1_ch1_open"),
				"a missing VO file falls back to a silent subtitle"
			)
		_check(
			not presented_lines.is_empty()
			and str(presented_lines[0].get("voice", "")) == "story_act1_ch1_open",
			"presenting emits the line signal with its cue"
		)
	hud.clear_dialogue()
	_check(not hud.dialogue_panel.visible, "the HUD band clears after review")


func _check_phone_story_tab() -> void:
	_check(Phone.TAB_ORDER.size() == 5, "the phone carries five tabs")
	_check(
		Phone.TAB_ORDER.has(Phone.TAB_STORY),
		"the phone exposes a STORY tab"
	)
	phone.open()
	_check(phone.is_open() and get_tree().paused, "the phone opens for the story tab check")
	phone.set_tab(Phone.TAB_STORY)
	_check(phone.tab() == Phone.TAB_STORY, "the phone switches to the story tab")
	var info := phone.story_act()
	_check(str(info.get("title", "")) == "The Clearing House", "the story tab reads the live act")
	var acts := phone.story_acts()
	_check(
		acts.size() == 2
		and str(acts[0].get("title", "")) == "The Clearing House"
		and str(acts[1].get("title", "")) == "The Collateral",
		"the story tab lists both acts in order"
	)
	var chapters := phone.story_chapters()
	_check(chapters.size() == 3, "the story tab lists act 1's three chapters")
	_check(
		chapters.size() == 3
		and str(chapters[0].get("status", "")) == "ACTIVE"
		and str(chapters[1].get("status", "")) == "LOCKED"
		and str(chapters[2].get("status", "")) == "LOCKED",
		"the story tab shows chapter statuses"
	)
	var texts: Array[String] = []
	_collect_texts(phone.get_node("Root"), texts)
	_check(_texts_contain(texts, "The Clearing House"), "the story card names act 1")
	_check(_texts_contain(texts, "The Collateral"), "the story tab teases act 2")
	_check(_texts_contain(texts, "First Mile"), "the story tab names chapter one")
	_check(_texts_contain(texts, "The Rent Roll"), "the story tab lists chapter two")
	_check(_texts_contain(texts, "The Closing Book"), "the story tab lists chapter three")
	_check(_texts_contain(texts, "REWARD $2,500 · ON COMPLETION"), "the story tab shows the pending reward")
	_check(_texts_contain(texts, "REWARD $4,000 · LOCKED"), "the story tab locks act 2's reward")
	_check(_texts_contain(texts, "LOWLINE"), "the story tab names the chapter district")
	_check(_texts_contain(texts, "Closes on Last Light"), "the story tab names the closing contract")
	_check(
		phone.get_node("Root").find_children("*", "Button", true, false).size() >= 7,
		"the phone keeps its five tabs and two footer actions"
	)
	phone.close()
	_check(not phone.is_open() and not get_tree().paused, "the phone closes after the story tab check")


# --- Progression -------------------------------------------------------------

func _check_progression() -> void:
	var money_before := GameState.money
	_check(_complete_contract("first_job"), "First Job closes for the story probe")
	_check(story.has_fired("act1_ch1_first_job"), "First Job fires its story beat")
	_check(
		str(story.active_chapter().get("id", "")) == "lowline",
		"Lowline remains active after First Job"
	)
	_check(GameState.money == money_before, "a mid-act beat does not pay the story reward")
	var first_job_complete := str(mission.last_dialogue.get("text", ""))
	_check(
		hud.dialogue_text_label.text == first_job_complete,
		"the First Job closing line stays on screen while its story beat waits"
	)
	_check(story.pending_line_count() >= 1, "the First Job beat queues behind the closing line")
	_check(
		_story_messages().any(func(message: String) -> bool: return message.begins_with("The first envelope clears")),
		"the First Job beat posts to the story feed"
	)
	story.flush_presentation()
	_check(
		hud.dialogue_speaker_label.text == "Narrator"
		and hud.dialogue_text_label.text.begins_with("The first envelope clears"),
		"the queued beat presents the narrator line"
	)
	hud.clear_dialogue()

	# Completing the rest of Lowline in catalog order.
	for mission_id in ["the_short_straw", "heavy_weather", "the_quiet_part", "rain_check"]:
		_check(_complete_contract(mission_id), "%s closes for the story probe" % mission_id)
		story.flush_presentation()
		hud.clear_dialogue()
	_check(story.has_fired("act1_ch1_short_straw"), "The Short Straw fires its story beat")
	_check(story.has_fired("act1_ch1_heavy_weather"), "Heavy Weather fires its story beat")
	_check(
		not story.has_fired("act1_ch1_last_light") and not bool(story.act_snapshot().get("act_complete", false)),
		"the chapter waits for Last Light"
	)
	_check(str(story.active_chapter().get("id", "")) == "lowline", "Lowline is still active before Last Light")

	_check(_complete_contract("last_light"), "Last Light closes the first chapter")
	_check(story.has_fired("act1_ch1_last_light"), "Last Light fires its story beat")
	_check(story.has_fired("act1_ch2_open"), "closing Lowline opens Ash Row")
	_check(
		completed_chapters.any(func(chapter: Dictionary) -> bool: return str(chapter.get("id", "")) == "lowline"),
		"the director emits chapter completion for Lowline"
	)
	_check(
		opened_chapters.any(func(chapter: Dictionary) -> bool: return str(chapter.get("id", "")) == "ash_row"),
		"the director emits chapter open for Ash Row"
	)
	var info := story.act_snapshot()
	_check(int(info.get("chapters_completed", 0)) == 1, "one chapter is complete")
	_check(not bool(info.get("act_complete", true)), "the act continues after chapter one")
	_check(str(story.active_chapter().get("id", "")) == "ash_row", "chapter two is active")
	_check(
		str(story.chapter_entries()[0].get("status", "")) == "COMPLETE"
		and str(story.chapter_entries()[1].get("status", "")) == "ACTIVE"
		and str(story.chapter_entries()[2].get("status", "")) == "LOCKED",
		"chapter statuses advance to Lowline complete, Ash Row active, Kilnworks locked"
	)
	_check(
		hud.story_label.text.contains("CH 2/3"),
		"the HUD story strip advances to chapter two"
	)
	_check(
		_story_messages().has("Act 1 · Chapter 2: The Rent Roll"),
		"opening Ash Row posts a story notification"
	)
	_check(GameState.money == money_before, "closing chapter one does not pay the act reward")
	_check(story.pending_line_count() >= 2, "the Last Light beat and Ash Row opening both queue")
	_check(
		story.last_beat.get("id", "") == "act1_ch2_open",
		"the latest delivered beat is the Ash Row opening"
	)
	story.flush_presentation()
	hud.clear_dialogue()

	# Starting a contract with an authored start beat: rent_day.
	_check(catalog.start("rent_day"), "the catalog starts Rent Day")
	_check(story.has_fired("act1_ch2_rent_start"), "Rent Day fires its start beat")
	_check(
		str(mission.last_dialogue.get("at", "")) == "start"
		and hud.dialogue_text_label.text == str(mission.last_dialogue.get("text", "")),
		"Rent Day's start line stays in the HUD band"
	)
	_check(story.pending_line_count() >= 1, "Rent Day's start beat queues behind the contract line")
	var start_before := str(hud.dialogue_text_label.text)
	_check(start_before != str(story.last_presented_beat.get("text", "")), "the story narration has not replaced the start line")
	story.flush_presentation()
	_check(
		hud.dialogue_speaker_label.text == "Narrator"
		and hud.dialogue_text_label.text.begins_with("Mara's row keeps its books"),
		"the Rent Day start beat presents as narration"
	)
	hud.clear_dialogue()
	_check(_complete_contract("rent_day"), "Rent Day closes for the story probe")
	story.flush_presentation()
	hud.clear_dialogue()
	_check(story.has_fired("act1_ch2_rent_day"), "Rent Day fires its completion beat")

	for mission_id in ["thin_walls", "second_bell", "cold_wash", "paper_trail"]:
		_check(_complete_contract(mission_id), "%s closes for the story probe" % mission_id)
		story.flush_presentation()
		hud.clear_dialogue()
	_check(story.has_fired("act1_ch2_cold_wash"), "Cold Wash fires its story beat")
	_check(
		not story.has_fired("act1_ch2_clock_out") and str(story.active_chapter().get("id", "")) == "ash_row",
		"Ash Row waits for Clock Out"
	)
	_check(_complete_contract("clock_out"), "Clock Out closes the second chapter")
	_check(story.has_fired("act1_ch2_clock_out"), "Clock Out fires its story beat")
	_check(story.has_fired("act1_ch3_open"), "closing Ash Row opens Kilnworks")
	_check(str(story.active_chapter().get("id", "")) == "kilnworks", "chapter three is active")
	_check(int(story.act_snapshot().get("chapters_completed", 0)) == 2, "two chapters are complete")
	_check(
		hud.story_label.text.contains("CH 3/3"),
		"the HUD story strip reaches chapter three"
	)
	_check(
		_story_messages().has("Act 1 · Chapter 3: The Closing Book"),
		"opening Kilnworks posts a story notification"
	)
	_check(GameState.money == money_before, "the act reward waits for the closing book")
	_check(
		story.get("_fired_beats").size() == 11,
		"Lowline and Ash Row delivered every beat plus the Kilnworks opening"
	)
	story.flush_presentation()
	hud.clear_dialogue()

	# Mid-act save round-trip: chapter three active, no Kilnworks beats yet.
	_check(SaveManager.save_game(1, true), "a mid-act save writes slot 1")
	var parsed: Variant = JSON.parse_string(
		FileAccess.get_file_as_string(SaveManager.get_slot_path(1))
	)
	_check(typeof(parsed) == TYPE_DICTIONARY, "the mid-act save parses")
	if typeof(parsed) == TYPE_DICTIONARY:
		var save := parsed as Dictionary
		var story_value: Variant = save.get("story", {})
		_check(typeof(story_value) == TYPE_DICTIONARY, "the save carries a story block")
		if typeof(story_value) == TYPE_DICTIONARY:
			var story_save := story_value as Dictionary
			_check(str(story_save.get("act_id", "")) == "act1", "the story save names act 1")
			_check(
				str(story_save.get("active_chapter", "")) == "kilnworks",
				"the story save records the active chapter"
			)
			_check(
				(story_save.get("completed_chapters", []) as Array) == ["lowline", "ash_row"],
				"the story save records completed chapters in order"
			)
			_check(
				(story_save.get("fired_beats", []) as Array).has("act1_ch3_open"),
				"the story save records fired beats"
			)
			_check(
				not bool(story_save.get("reward_paid", true))
				and not bool(story_save.get("act_complete", true)),
				"the mid-act save keeps the act open and unpaid"
			)

	# Corrupt the live story state, then let SaveManager restore it.
	story.load_save_data({
		"act_id": "act1",
		"completed_chapters": ["lowline", "ash_row", "kilnworks"],
		"fired_beats": [],
		"act_complete": true,
		"reward_paid": true,
	})
	_check(
		bool(story.act_snapshot(0).get("act_complete", false)),
		"the probe pushes the live story to an act 1 completion"
	)
	_check(SaveManager.load_game(1), "the mid-act save loads")
	_check(not story.is_act_complete(), "the load restores the open act")
	_check(
		str(story.active_chapter().get("id", "")) == "kilnworks",
		"the load restores the active chapter"
	)
	_check(int(story.act_snapshot().get("chapters_completed", 0)) == 2, "the load restores two completed chapters")
	_check(story.has_fired("act1_ch3_open"), "the load restores fired beats")
	_check(not story.has_fired("act1_ch3_night_shift"), "the load does not invent later beats")
	_check(not story.reward_paid(), "loading a mid-act save does not pay the reward")
	_check(GameState.money == money_before, "loading a mid-act save leaves cash untouched")
	_check(story.pending_line_count() == 0, "loading a save leaves no queued narration")
	_check(story.last_presented_beat.is_empty(), "loading a save clears the presented beat")
	_check(not hud.dialogue_panel.visible, "loading a save clears the subtitle")
	_check(mission.last_dialogue.is_empty(), "loading a save clears the contract line")
	_check(hud.story_label.text.contains("CH 3/3"), "the loaded HUD strip restores chapter three")
	_check(catalog.completed_count() == 12, "the loaded catalog keeps twelve completions")

	phone.open()
	phone.set_tab(Phone.TAB_STORY)
	var loaded_chapters := phone.story_chapters()
	_check(
		loaded_chapters.size() == 3
		and str(loaded_chapters[0].get("status", "")) == "COMPLETE"
		and str(loaded_chapters[1].get("status", "")) == "COMPLETE"
		and str(loaded_chapters[2].get("status", "")) == "ACTIVE",
		"the loaded phone story tab shows two complete chapters and an active third"
	)
	phone.close()

	# Legacy mid-act save: copy slot 1 without the story block.
	_check(_write_legacy_copy(1, 2), "a legacy copy without the story block is written")
	_check(SaveManager.load_game(2), "the legacy mid-act save loads")
	_check(not story.is_act_complete(), "the legacy load keeps the act open")
	_check(str(story.active_chapter().get("id", "")) == "kilnworks", "the legacy load derives chapter three from the catalog")
	_check(int(story.act_snapshot().get("chapters_completed", 0)) == 2, "the legacy load derives two completed chapters")
	_check(story.has_fired("act1_ch1_last_light"), "the legacy load treats completed chapter beats as fired")
	_check(story.has_fired("act1_ch2_clock_out"), "the legacy load treats second-chapter beats as fired")
	_check(story.has_fired("act1_ch3_open"), "the legacy load opens the active chapter beat")
	_check(not story.has_fired("act1_ch3_night_shift"), "the legacy load leaves unmet beats unfired")
	_check(not story.reward_paid(), "the legacy mid-act load does not mark the reward paid")
	_check(GameState.money == money_before, "the legacy mid-act load leaves cash untouched")
	_check(story.pending_line_count() == 0, "the legacy mid-act load queues no narration")
	_check(not hud.dialogue_panel.visible, "the legacy mid-act load clears the subtitle")
	_check(hud.story_label.text.contains("CH 3/3"), "the legacy load restores the HUD strip")
	_check(
		str(story.last_beat.get("id", "")) == "act1_ch3_open",
		"the legacy load derives the latest thread beat"
	)

	# Finish Kilnworks from the legacy-loaded state.
	_check(catalog.start("night_shift"), "the catalog starts Night Shift after the legacy load")
	_check(_complete_contract("night_shift"), "Night Shift closes for the story probe")
	story.flush_presentation()
	hud.clear_dialogue()
	_check(story.has_fired("act1_ch3_night_shift"), "Night Shift fires its story beat")
	for mission_id in ["hot_lot", "stack_watch", "last_load", "waybill", "paper_cut", "freight_line"]:
		_check(_complete_contract(mission_id), "%s closes for the story probe" % mission_id)
		story.flush_presentation()
		hud.clear_dialogue()
	_check(story.has_fired("act1_ch3_waybill"), "Waybill fires its story beat")
	_check(
		not bool(story.act_snapshot().get("act_complete", true)),
		"the act stays open before Closing Book"
	)

	_check(catalog.start("closing_book"), "the catalog starts Closing Book")
	_check(story.has_fired("act1_ch3_closing_start"), "Closing Book fires its start beat")
	_check(story.pending_line_count() >= 1, "the Closing Book start beat queues behind the contract line")
	story.flush_presentation()
	hud.clear_dialogue()
	_check(_complete_contract("closing_book"), "Closing Book ends act 1")
	_check(story.has_fired("act1_ch3_closing_book"), "Closing Book fires its completion beat")
	var act1 := story.act_snapshot(0)
	_check(bool(act1.get("act_complete", false)), "act 1 is complete")
	_check(bool(act1.get("reward_paid", false)), "act 1's reward is paid")
	_check(bool(act1.get("epilogue_played", false)), "act 1's epilogue fires")
	_check(not story.is_story_complete(), "the story continues past act 1")
	_check(
		GameState.money == money_before + 2500,
		"finishing act 1 pays $2,500 once"
	)
	_check(
		completed_acts.size() == 1
		and str(completed_acts[0].get("id", "")) == "act1",
		"the director emits act 1 completion"
	)
	_check(
		_story_messages().has("The Clearing House complete — $2,500 reward"),
		"act 1 completion posts the reward notification"
	)
	_check(
		str(story.active_chapter().get("id", "")) == "meridian_exchange",
		"act 2 opens on the Meridian exchange"
	)
	_check(story.has_fired("act2_ch1_open"), "act 2's opening beat fires")
	_check(
		_story_messages().has("Act 2 · Chapter 1: The Opening Position"),
		"opening act 2 posts a story notification"
	)
	_check(
		hud.story_label.text.contains("ACT 2")
		and hud.story_label.text.contains("THE COLLATERAL")
		and hud.story_label.text.contains("CH 1/3"),
		"the HUD strip hands over to act 2"
	)
	_check(
		story.fired_beat_ids().size() == 16,
		"act 1's fifteen beats and act 2's opening fired"
	)
	_check(story.pending_line_count() >= 2, "act 1's closing beat and epilogue queue before act 2")
	var handoff := story.flush_presentation()
	_check(
		handoff.size() >= 3
		and str(handoff[0].get("id", "")) == "act1_ch3_closing_book"
		and str(handoff[1].get("id", "")) == "epilogue"
		and str(handoff[2].get("id", "")) == "act2_ch1_open",
		"act 1's closing beat, epilogue, and act 2 opening present in order"
	)
	_check(
		handoff.size() >= 2
		and str(handoff[1].get("text", "")).begins_with("The Clearing House book is whole"),
		"act 1's epilogue presents before act 2's opening"
	)
	_check(
		handoff.size() >= 2 and str(handoff[1].get("voice", "")) == "story_act1_complete",
		"act 1's epilogue carries its VO cue"
	)
	hud.clear_dialogue()

	# Act 2 chapter 1: Opening Bell through Quiet Tape.
	_check(_complete_contract("opening_bell"), "Opening Bell closes for the story probe")
	_check(story.has_fired("act2_ch1_opening_bell"), "Opening Bell fires its act 2 beat")
	for mission_id in ["margin_call"]:
		_check(_complete_contract(mission_id), "%s closes for the story probe" % mission_id)
		story.flush_presentation()
		hud.clear_dialogue()
	_check(story.has_fired("act2_ch1_margin_call"), "Margin Call fires its act 2 beat")
	_check(catalog.start("quiet_tape"), "the catalog starts Quiet Tape")
	_check(story.has_fired("act2_ch1_quiet_start"), "Quiet Tape fires its start beat")
	story.flush_presentation()
	hud.clear_dialogue()
	_check(_complete_contract("quiet_tape"), "Quiet Tape closes act 2's first chapter")
	_check(story.has_fired("act2_ch1_quiet_tape"), "Quiet Tape fires its act 2 beat")
	_check(story.has_fired("act2_ch2_open"), "closing Quiet Tape opens The Short Side")
	_check(
		str(story.active_chapter().get("id", "")) == "meridian_margin",
		"act 2's second chapter is active"
	)
	_check(
		hud.story_label.text.contains("CH 2/3"),
		"the act 2 strip reaches chapter two"
	)
	_check(
		_story_messages().has("Act 2 · Chapter 2: The Short Side"),
		"opening act 2 chapter two posts a story notification"
	)
	_check(GameState.money == money_before + 2500, "act 2's reward waits for the last guest")
	story.flush_presentation()
	hud.clear_dialogue()

	# Mid-act 2 save: chapter two active, after_hours not started.
	_check(SaveManager.save_game(2, true), "a mid-act 2 save writes slot 2")
	var act2_parsed: Variant = JSON.parse_string(
		FileAccess.get_file_as_string(SaveManager.get_slot_path(2))
	)
	if typeof(act2_parsed) == TYPE_DICTIONARY:
		var act2_save := (act2_parsed as Dictionary).get("story", {}) as Dictionary
		_check(str(act2_save.get("act_id", "")) == "act2", "the mid-act 2 save names act 2")
		_check(
			str(act2_save.get("active_chapter", "")) == "meridian_margin",
			"the mid-act 2 save records the short side"
		)
		var saved_acts: Array = act2_save.get("acts", []) as Array
		_check(saved_acts.size() == 2, "the story save records both acts")
		if saved_acts.size() == 2:
			_check(
				bool((saved_acts[0] as Dictionary).get("reward_paid", false))
				and not bool((saved_acts[1] as Dictionary).get("reward_paid", true)),
				"the story save keeps act 1 paid and act 2 unpaid"
			)
	_check(
		(story.get("_completed_chapters") as Dictionary).size() == 4,
		"four chapters are complete before act 2's third chapter"
	)

	for mission_id in ["short_position", "closing_bell", "spare_key", "service_lift"]:
		_check(_complete_contract(mission_id), "%s closes for the story probe" % mission_id)
		story.flush_presentation()
		hud.clear_dialogue()
	_check(story.has_fired("act2_ch2_short_position"), "Short Position fires its act 2 beat")
	_check(story.has_fired("act2_ch2_closing_bell"), "Closing Bell fires its act 2 beat")
	_check(story.has_fired("act2_ch2_spare_key"), "Spare Key fires its act 2 beat")
	_check(story.has_fired("act2_ch2_service_lift"), "Service Lift fires its act 2 beat")
	_check(catalog.start("after_hours"), "the catalog starts After Hours")
	_check(story.has_fired("act2_ch2_after_hours_start"), "After Hours fires its start beat")
	story.flush_presentation()
	hud.clear_dialogue()
	_check(_complete_contract("after_hours"), "After Hours closes act 2's second chapter")
	_check(story.has_fired("act2_ch2_after_hours"), "After Hours fires its act 2 beat")
	_check(story.has_fired("act2_ch3_open"), "closing After Hours opens The Last Guest")
	_check(
		str(story.active_chapter().get("id", "")) == "meridian_last_guest",
		"act 2's third chapter is active"
	)
	_check(
		hud.story_label.text.contains("CH 3/3"),
		"the act 2 strip reaches chapter three"
	)
	_check(
		_story_messages().has("Act 2 · Chapter 3: The Last Guest"),
		"opening act 2 chapter three posts a story notification"
	)
	story.flush_presentation()
	hud.clear_dialogue()

	# Act 2 chapter 3: Lost Property and Last Guest.
	_check(_complete_contract("lost_property"), "Lost Property closes for the story probe")
	_check(story.has_fired("act2_ch3_lost_property"), "Lost Property fires its act 2 beat")
	_check(catalog.start("last_guest"), "the catalog starts Last Guest")
	_check(story.has_fired("act2_ch3_last_guest_start"), "Last Guest fires its start beat")
	story.flush_presentation()
	hud.clear_dialogue()
	_check(_complete_contract("last_guest"), "Last Guest ends act 2")
	_check(story.has_fired("act2_ch3_last_guest"), "Last Guest fires its completion beat")
	var act2 := story.act_snapshot(1)
	_check(bool(act2.get("act_complete", false)), "act 2 is complete")
	_check(bool(act2.get("reward_paid", false)), "act 2's reward is paid")
	_check(bool(act2.get("epilogue_played", false)), "act 2's epilogue fires")
	_check(story.is_story_complete(), "the story is complete")
	_check(story.reward_paid() and story.epilogue_played(), "the final act reports paid and epilogue played")
	_check(
		GameState.money == money_before + 2500 + 4000,
		"finishing act 2 pays $4,000 on top of act 1"
	)
	_check(
		completed_acts.size() == 2
		and str(completed_acts[1].get("id", "")) == "act2",
		"the director emits act 2 completion"
	)
	_check(
		_story_messages().has("The Collateral complete — $4,000 reward"),
		"act 2 completion posts the reward notification"
	)
	_check(
		hud.story_label.text.contains("ACT 2")
		and hud.story_label.text.contains("COMPLETE"),
		"the HUD strip marks act 2 complete"
	)
	_check(story.fired_beat_ids().size() == 31, "all thirty-one authored beats fired by story end")
	_check(
		str(story.last_beat.get("id", "")) == "epilogue",
		"act 2's epilogue is the final delivered beat"
	)
	_check(story.pending_line_count() >= 2, "act 2's closing beat and epilogue queue together")
	story.flush_presentation()
	_check(
		hud.dialogue_speaker_label.text == "Narrator"
		and hud.dialogue_text_label.text.begins_with("The Meridian position closes flat"),
		"act 2's epilogue presents in the HUD band"
	)
	_check(str(story.last_voice_cue) == "story_act2_complete", "act 2's epilogue carries its VO cue")
	hud.clear_dialogue()

	var chapters := story.chapter_entries()
	_check(
		chapters.size() == 3
		and str(chapters[0].get("status", "")) == "COMPLETE"
		and str(chapters[1].get("status", "")) == "COMPLETE"
		and str(chapters[2].get("status", "")) == "COMPLETE",
		"every act 2 chapter reads complete at story end"
	)
	phone.open()
	phone.set_tab(Phone.TAB_STORY)
	var final_texts: Array[String] = []
	_collect_texts(phone.get_node("Root"), final_texts)
	_check(_texts_contain(final_texts, "ACT 1 · COMPLETE"), "the phone story tab shows act 1 complete")
	_check(_texts_contain(final_texts, "ACT 2 · COMPLETE"), "the phone story tab shows act 2 complete")
	_check(_texts_contain(final_texts, "REWARD $2,500 · CLAIMED"), "the phone story tab shows act 1's claimed reward")
	_check(_texts_contain(final_texts, "REWARD $4,000 · CLAIMED"), "the phone story tab shows act 2's claimed reward")
	_check(_texts_contain(final_texts, "EPILOGUE"), "the phone story tab shows the epilogue cards")
	phone.close()

	# A duplicate completion event must not pay or narrate again.
	var money_after := GameState.money
	var story_feed_size := _story_messages().size()
	var closing := mission.definition
	mission.mission_completed.emit(closing)
	_check(GameState.money == money_after, "a repeated completion cannot pay a story reward twice")
	_check(_story_messages().size() == story_feed_size, "a repeated completion posts no extra story entry")
	_check(story.fired_beat_ids().size() == 31, "a repeated completion does not duplicate beats")
	_check(completed_acts.size() == 2, "a repeated completion emits no extra act completion")


# --- Save and legacy coverage ------------------------------------------------

func _check_saves_and_legacy() -> void:
	var money := GameState.money
	var slot := 3
	_check(SaveManager.save_game(slot, true), "a completed-story save writes slot 3")
	var parsed: Variant = JSON.parse_string(
		FileAccess.get_file_as_string(SaveManager.get_slot_path(slot))
	)
	_check(typeof(parsed) == TYPE_DICTIONARY, "the completed-story save parses")
	if typeof(parsed) == TYPE_DICTIONARY:
		var story_value: Variant = (parsed as Dictionary).get("story", {})
		_check(typeof(story_value) == TYPE_DICTIONARY, "the completed-story save carries the story block")
		if typeof(story_value) == TYPE_DICTIONARY:
			var story_save := story_value as Dictionary
			_check(bool(story_save.get("story_complete", false)), "the completed-story save records story completion")
			_check(bool(story_save.get("act_complete", false)), "the completed-story save records the final act")
			_check(bool(story_save.get("reward_paid", false)), "the completed-story save records the payout")
			_check(bool(story_save.get("epilogue_played", false)), "the completed-story save records the epilogue")
			_check(
				(story_save.get("completed_chapters", []) as Array).size() == 6,
				"the completed-story save lists all six chapters"
			)
			var saved_acts: Array = story_save.get("acts", []) as Array
			_check(saved_acts.size() == 2, "the completed-story save lists both acts")
			if saved_acts.size() == 2:
				_check(
					bool((saved_acts[0] as Dictionary).get("reward_paid", false))
					and bool((saved_acts[1] as Dictionary).get("reward_paid", false)),
					"the completed-story save marks both rewards paid"
				)

	# Mutate, load the completed save, and confirm nothing is paid again.
	story.load_save_data({
		"act_id": "act2",
		"completed_chapters": ["lowline", "ash_row", "kilnworks"],
		"fired_beats": [],
		"act_complete": false,
		"reward_paid": false,
	})
	_check(not story.is_story_complete(), "the probe resets the live story before reloading")
	_check(SaveManager.load_game(slot), "the completed-story save loads")
	_check(story.is_story_complete(), "loading restores story completion")
	_check(story.reward_paid() and story.epilogue_played(), "loading restores reward and epilogue flags")
	_check(GameState.money == money, "loading a completed story does not pay a reward again")
	_check(story.pending_line_count() == 0, "loading a completed story queues no narration")
	_check(not hud.dialogue_panel.visible, "loading a completed story clears the subtitle")
	_check(story.fired_beat_ids().size() == 31, "loading a completed story restores every fired beat")
	_check(
		str(story.last_beat.get("id", "")) == "epilogue",
		"loading a completed story restores the epilogue as the latest beat"
	)
	_check(
		bool(story.act_snapshot(0).get("reward_paid", false))
		and bool(story.act_snapshot(1).get("reward_paid", false)),
		"loading restores both act rewards as settled"
	)

	# Legacy completed save: same slot without a story block.
	_check(_write_legacy_copy(slot, 0), "a legacy completed copy is written to the autosave slot")
	_check(SaveManager.load_game(0), "the legacy completed save loads")
	_check(story.is_story_complete(), "the legacy completed load derives story completion from the catalog")
	_check(story.reward_paid() and story.epilogue_played(), "the legacy completed load marks the final act settled")
	_check(GameState.money == money, "the legacy completed load pays nothing on top of saved cash")
	_check(story.fired_beat_ids().size() == 31, "the legacy completed load derives every beat as fired")
	_check(story.pending_line_count() == 0, "the legacy completed load queues no narration")
	_check(not hud.dialogue_panel.visible, "the legacy completed load clears the subtitle")
	_check(hud.story_label.text.contains("COMPLETE"), "the legacy completed load marks the HUD strip complete")
	_check(
		(story.get("_completed_chapters") as Dictionary).size() == 6,
		"the legacy completed load marks all six chapters complete"
	)
	_check(
		bool(story.act_snapshot(0).get("act_complete", false))
		and bool(story.act_snapshot(1).get("act_complete", false)),
		"the legacy completed load marks both acts complete"
	)


# --- Helpers -----------------------------------------------------------------

func _complete_contract(mission_id: String) -> bool:
	if mission.definition == null or mission.definition.id != mission_id:
		if not catalog.start(mission_id):
			return false
	var definition := mission.definition
	if definition == null or definition.id != mission_id:
		return false
	# Mirror the runner's completion order: show the closing line, then emit.
	mission.call("_play_dialogue", "complete")
	mission.state = "done"
	mission.mission_completed.emit(definition)
	return true


func _write_legacy_copy(from_slot: int, to_slot: int) -> bool:
	var text := FileAccess.get_file_as_string(SaveManager.get_slot_path(from_slot))
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	var data := (parsed as Dictionary).duplicate(true)
	data.erase("story")
	var file := FileAccess.open(SaveManager.get_slot_path(to_slot), FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	return true


func _story_messages() -> Array[String]:
	var result: Array[String] = []
	for entry in GameState.notifications:
		if str(entry.get("category", "")) == GameState.CATEGORY_STORY:
			result.append(str(entry.get("message", "")))
	return result


func _collect_texts(node: Node, out: Array[String]) -> void:
	if node is Label:
		out.append((node as Label).text)
	for child in node.get_children():
		_collect_texts(child, out)


func _texts_contain(texts: Array[String], fragment: String) -> bool:
	for text in texts:
		if text.contains(fragment):
			return true
	return false


func _on_chapter_opened(chapter: Dictionary) -> void:
	opened_chapters.append(chapter.duplicate(true))


func _on_chapter_completed(chapter: Dictionary) -> void:
	completed_chapters.append(chapter.duplicate(true))


func _on_beat_delivered(beat: Dictionary) -> void:
	delivered_beats.append(beat.duplicate(true))


func _on_act_completed(act: Dictionary) -> void:
	completed_acts.append(act.duplicate(true))


func _on_line_presented(speaker: String, text: String, voice: String) -> void:
	presented_lines.append({"speaker": speaker, "text": text, "voice": voice})


func _wait_physics(count: int) -> void:
	for _index in count:
		await get_tree().physics_frame


func _check(condition: bool, label: String) -> void:
	check_count += 1
	if condition:
		print("[PASS] %s" % label)
	else:
		_fail(label)


func _fail(label: String) -> void:
	failures += 1
	push_error("[FAIL] %s" % label)


func _finish() -> void:
	if failures == 0:
		print("[STORY] %d checks passed." % check_count)
		get_tree().quit(0)
	else:
		push_error("[STORY] %d check(s) failed." % failures)
		get_tree().quit(1)
