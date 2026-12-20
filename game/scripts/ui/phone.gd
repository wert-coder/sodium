class_name Phone
extends CanvasLayer
## In-world phone: authored contracts, active work, story chapters, contacts,
## messages, and a map shortcut.
##
## The phone is a view over the mission catalog, side jobs, story director,
## contact book, and notification feed. It can start an available authored
## contract, but it never accepts side jobs, pays money, or changes a run by
## itself. `P` opens it during play; the pause menu exposes it for controller
## use.

const TAB_CONTRACTS := "CONTRACTS"
const TAB_JOBS := "JOBS"
const TAB_STORY := "STORY"
const TAB_CONTACTS := "CONTACTS"
const TAB_MESSAGES := "MESSAGES"
const TAB_ORDER := [TAB_CONTRACTS, TAB_JOBS, TAB_STORY, TAB_CONTACTS, TAB_MESSAGES]
const REFRESH_SECONDS := 0.5

const CATEGORY_COLORS := {
	"MISSION": Color("#6FE3C1"),
	"DELIVERY": Color("#F5C451"),
	"THEFT": Color("#F0A93B"),
	"SHAKEDOWN": Color("#C07CFF"),
	"CONTACT": Color("#6FE3C1"),
	"STORY": Color("#E8C56B"),
	"POLICE": Color("#FF6B72"),
	"ECONOMY": Color("#8FD3FF"),
	"SYSTEM": Color("#B7C4D0"),
}
const STATUS_COLORS := {
	"ACTIVE": Color("#6FE3C1"),
	"AVAILABLE": Color("#8FD3FF"),
	"READY": Color("#8FD3FF"),
	"FAILED": Color("#FF6B72"),
	"COMPLETE": Color("#93A4B1"),
	"LOCKED": Color("#6F7E8B"),
	"STRANGER": Color("#93A4B1"),
	"KNOWN": Color("#8FD3FF"),
	"TRUSTED": Color("#6FE3C1"),
	"INNER CIRCLE": Color("#F5C451"),
}

var player: PlayerController = null
var job_log: JobLog = null
var contacts: ContactBook = null
var catalog: MissionCatalog = null
var story: StoryDirector = null

var _root: Control = null
var _clock_label: Label = null
var _weather_label: Label = null
var _cash_label: Label = null
var _subtitle: Label = null
var _tab_buttons: Dictionary = {}
var _content: VBoxContainer = null
var _scroll: ScrollContainer = null
var _tab := TAB_CONTRACTS
var _job_entries: Array[Dictionary] = []
var _contract_entries: Array[Dictionary] = []
var _contact_entries: Array[Dictionary] = []
var _messages: Array[Dictionary] = []
var _refresh_timer := 0.0


func _ready() -> void:
	layer = 18
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("phone")
	_build_ui()
	visible = false


func setup(
	player_ref: PlayerController,
	job_log_ref: JobLog,
	contacts_ref: ContactBook = null,
	catalog_ref: MissionCatalog = null,
	story_ref: StoryDirector = null
) -> void:
	player = player_ref
	job_log = job_log_ref
	contacts = contacts_ref
	catalog = catalog_ref
	story = story_ref


func _process(delta: float) -> void:
	if not visible:
		return
	_refresh_timer -= delta
	if _refresh_timer > 0.0:
		return
	_refresh_timer = REFRESH_SECONDS
	_refresh()


func _input(event: InputEvent) -> void:
	if get_viewport().is_input_handled():
		return
	if event.is_action_pressed("toggle_phone"):
		if not visible and _other_modal_open():
			return
		toggle()
		get_viewport().set_input_as_handled()
		return
	if not visible:
		return
	if event.is_action_pressed("toggle_map"):
		show_map()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("cancel"):
		close()
		get_viewport().set_input_as_handled()


func _other_modal_open() -> bool:
	for group in ["pause_menu", "job_log", "shop_menu", "map_screen"]:
		var modal := get_tree().get_first_node_in_group(group)
		if modal == null:
			continue
		if modal.has_method("is_open") and bool(modal.call("is_open")):
			return true
	return false


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func open() -> void:
	if visible or _other_modal_open():
		return
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.set_engine_paused(true)
	Sfx.play("ui_click", -8.0)
	_refresh_timer = 0.0
	_refresh()
	_focus_selected_tab.call_deferred()


func close() -> void:
	if not visible:
		return
	visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Sfx.set_engine_paused(false)
	Sfx.play("ui_click", -8.0, 1.05)


func is_open() -> bool:
	return visible


## Opens the full city map from the phone, closing the phone first so the two
## paused layers never stack.
func show_map() -> void:
	if not visible:
		return
	close()
	var map_screen := get_tree().get_first_node_in_group("map_screen") as MapScreen
	if map_screen != null:
		map_screen.open()


func tab() -> String:
	return _tab


## Test and UI hook: choose a tab without simulating a click.
func set_tab(value: String) -> void:
	if not TAB_ORDER.has(value):
		return
	_tab = value
	_refresh()


func job_entries() -> Array[Dictionary]:
	return _job_entries


func contract_entries() -> Array[Dictionary]:
	return _contract_entries


func contact_entries() -> Array[Dictionary]:
	return _contact_entries


func messages() -> Array[Dictionary]:
	return _messages


## Story tab data, kept on the phone so the view and tests read one snapshot.
func story_act() -> Dictionary:
	return story.act_snapshot() if story != null else {}


func story_acts() -> Array[Dictionary]:
	return story.act_entries() if story != null else []


func story_chapters() -> Array[Dictionary]:
	return story.chapter_entries() if story != null else []


## The mission is presented in CONTRACTS; JOBS is the three repeatable boards.
func side_job_entries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in _job_entries:
		if str(entry.get("category", "")) != "MISSION":
			result.append(entry)
	return result


func _refresh() -> void:
	if _content == null:
		return
	if job_log != null:
		job_log.refresh_now()
		_job_entries = job_log.entries()
		_contact_entries = job_log.contact_entries()
	else:
		_job_entries = []
		_contact_entries = []
	_contract_entries = catalog.entries() if catalog != null else []
	_messages.clear()
	for index in range(GameState.notifications.size() - 1, -1, -1):
		_messages.append(GameState.notifications[index])
	_update_header()
	_update_tabs()
	_rebuild_content()


func _update_header() -> void:
	var clock_node := get_tree().get_first_node_in_group("world_clock")
	if clock_node != null and clock_node.has_method("time_text"):
		_clock_label.text = String(clock_node.call("time_text"))
		_weather_label.text = String(clock_node.call("weather_text")).to_upper()
	else:
		_clock_label.text = "--:--"
		_weather_label.text = "NO SIGNAL"
	_cash_label.text = "$%d" % GameState.money
	_subtitle.text = "%s · %s · %s" % [
		_plural(_contract_entries.size(), "CONTRACT", "CONTRACTS"),
		_plural(_contact_entries.size(), "CONTACT", "CONTACTS"),
		_plural(_messages.size(), "MESSAGE", "MESSAGES"),
	]


func _plural(count: int, singular: String, plural: String) -> String:
	return "%d %s" % [count, singular if count == 1 else plural]


func _update_tabs() -> void:
	var counts := {
		TAB_CONTRACTS: _contract_entries.size(),
		TAB_JOBS: side_job_entries().size(),
		TAB_STORY: 1 if story != null and story.is_loaded() else 0,
		TAB_CONTACTS: _contact_entries.size(),
		TAB_MESSAGES: _messages.size(),
	}
	for key in _tab_buttons:
		var button := _tab_buttons[key] as Button
		if button == null:
			continue
		button.text = "%s  %d" % [key, int(counts.get(key, 0))]
		button.button_pressed = key == _tab


func _focus_selected_tab() -> void:
	if not visible:
		return
	var button := _tab_buttons.get(_tab) as Button
	if button != null:
		button.grab_focus()


func _rebuild_content() -> void:
	for child in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	match _tab:
		TAB_CONTRACTS:
			_build_contracts()
		TAB_JOBS:
			_build_jobs()
		TAB_STORY:
			_build_story()
		TAB_CONTACTS:
			_build_contacts()
		TAB_MESSAGES:
			_build_messages()
	if _scroll != null:
		_scroll.scroll_vertical = 0


func _build_contracts() -> void:
	_add_heading("AUTHORED WORK", "%d CONTRACTS" % _contract_entries.size())
	if _contract_entries.is_empty():
		_add_empty("No contracts loaded.")
		return
	for entry in _contract_entries:
		var status := String(entry.get("status", "LOCKED"))
		var color := _status_color(status)
		var box := _add_card(color)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		box.add_child(top)
		var title := Label.new()
		title.text = String(entry.get("title", "Contract"))
		title.add_theme_font_size_override("font_size", 16)
		title.add_theme_color_override("font_color", Color("#F2F0EA"))
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(title)
		var status_label := Label.new()
		status_label.text = status
		status_label.add_theme_font_size_override("font_size", 9)
		status_label.add_theme_color_override("font_color", color)
		top.add_child(status_label)
		var giver := Label.new()
		giver.text = "%s · %d steps · $%d" % [
			String(entry.get("giver", "Fixer")),
			int(entry.get("steps", 0)),
			int(entry.get("reward", 0)),
		]
		giver.add_theme_font_size_override("font_size", 10)
		giver.add_theme_color_override("font_color", Color("#8B9AA7"))
		box.add_child(giver)
		var brief := Label.new()
		brief.text = String(entry.get("brief", ""))
		brief.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		brief.add_theme_font_size_override("font_size", 11)
		brief.add_theme_color_override("font_color", Color("#B7C4D0"))
		box.add_child(brief)
		match status:
			"AVAILABLE":
				var start := Button.new()
				start.text = "START CONTRACT"
				start.custom_minimum_size = Vector2(0.0, 30.0)
				_style_action(start, true)
				start.pressed.connect(_on_start_contract.bind(String(entry.get("id", ""))))
				box.add_child(start)
			"ACTIVE":
				_add_note(box, "TRACKED — close the phone to continue", color)
			"FAILED":
				_add_note(box, "FAILED — retry from the HUD", color)
			"LOCKED":
				_add_note(box, "LOCKED — finish the previous contract", color)
			"COMPLETE":
				_add_note(box, "COMPLETE", color)


func _add_note(box: VBoxContainer, text: String, color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 9)
	label.add_theme_color_override("font_color", color)
	box.add_child(label)


func _on_start_contract(mission_id: String) -> void:
	if catalog == null or mission_id.is_empty():
		return
	if catalog.start(mission_id):
		Sfx.play("ui_confirm", -6.0)
		GameState.show_toast("Contract started — %s" % catalog.title_for(mission_id))
		close()
	else:
		Sfx.play("error", -8.0)


func _build_jobs() -> void:
	var side_jobs := side_job_entries()
	_add_heading("SIDE JOBS", "%d ACTIVE" % side_jobs.size())
	if side_jobs.is_empty():
		_add_empty("No side work on the board.")
		return
	for entry in side_jobs:
		var box := _add_card(_entry_color(entry, Color("#6FE3C1")))
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		box.add_child(top)
		var title := Label.new()
		title.text = String(entry.get("title", "Contract"))
		title.add_theme_font_size_override("font_size", 16)
		title.add_theme_color_override("font_color", Color("#F2F0EA"))
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(title)
		var status := Label.new()
		status.text = String(entry.get("status", "READY"))
		status.add_theme_font_size_override("font_size", 9)
		status.add_theme_color_override(
			"font_color", _status_color(String(entry.get("status", "READY")))
		)
		top.add_child(status)
		var summary := Label.new()
		summary.text = String(entry.get("summary", ""))
		summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		summary.add_theme_font_size_override("font_size", 11)
		summary.add_theme_color_override("font_color", Color("#B7C4D0"))
		box.add_child(summary)
		var meta := Label.new()
		meta.text = _job_meta(entry)
		meta.add_theme_font_size_override("font_size", 9)
		meta.add_theme_color_override("font_color", Color("#7F8E9B"))
		box.add_child(meta)
		box.tooltip_text = String(entry.get("detail", ""))


func _job_meta(entry: Dictionary) -> String:
	var group := String(entry.get("group", "SIDE JOB"))
	var distance := int(entry.get("distance", -1))
	var distance_text := "NEARBY" if distance < 0 else "%d m" % distance
	var reward := int(entry.get("reward", 0))
	var reward_text := "$%d" % reward if reward > 0 else "NO PAY"
	return "%s · %s · %s" % [group, distance_text, reward_text]


func _build_story() -> void:
	var acts := story_acts()
	var loaded := story != null and story.is_loaded() and not acts.is_empty()
	_add_heading(
		"STORY",
		("ACTS %d" % acts.size()) if loaded else "NO STORY"
	)
	if not loaded:
		_add_empty("No story act is loaded.")
		return

	var current := story.current_act_index()
	for info in acts:
		_add_story_act(info, int(info.get("index", 0)) == current and not story.is_story_complete())


func _add_story_act(info: Dictionary, active: bool) -> void:
	var complete := bool(info.get("act_complete", false))
	var state_text := "COMPLETE" if complete else (
		"%d / %d CHAPTERS" % [
			int(info.get("chapters_completed", 0)), int(info.get("chapter_count", 0))
		] if active else "LOCKED"
	)
	var accent := Color("#E8C56B") if active or complete else Color("#52606D")
	var head := _add_card(accent)
	head.name = "StoryAct%d" % int(info.get("number", 1))
	var eyebrow := Label.new()
	eyebrow.text = "ACT %d · %s" % [int(info.get("number", 1)), state_text]
	eyebrow.add_theme_font_size_override("font_size", 9)
	eyebrow.add_theme_color_override("font_color", accent)
	head.add_child(eyebrow)
	var title := Label.new()
	title.text = str(info.get("title", "Story"))
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color("#F2F0EA"))
	head.add_child(title)
	var tagline := Label.new()
	tagline.text = str(info.get("tagline", ""))
	tagline.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tagline.add_theme_font_size_override("font_size", 11)
	tagline.add_theme_color_override("font_color", Color("#E8C56B"))
	head.add_child(tagline)
	var summary := Label.new()
	summary.text = str(info.get("summary", ""))
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.add_theme_font_size_override("font_size", 11)
	summary.add_theme_color_override("font_color", Color("#B7C4D0"))
	head.add_child(summary)
	var reward := Label.new()
	reward.text = "REWARD %s · %s" % [
		StoryDirector.format_money(int(info.get("reward", 0))),
		"CLAIMED" if bool(info.get("reward_paid", false)) else (
			"ON COMPLETION" if active else "LOCKED"
		),
	]
	reward.add_theme_font_size_override("font_size", 9)
	reward.add_theme_color_override("font_color", Color("#F5C451"))
	head.add_child(reward)

	var chapters_value: Variant = info.get("chapters", [])
	for raw in chapters_value as Array:
		var chapter := raw as Dictionary
		var status := str(chapter.get("status", "LOCKED"))
		var color := _status_color(status)
		var box := _add_card(color)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		box.add_child(top)
		var number := Label.new()
		number.text = "CH %d" % int(chapter.get("number", 0))
		number.add_theme_font_size_override("font_size", 9)
		number.add_theme_color_override("font_color", color)
		top.add_child(number)
		var chapter_title := Label.new()
		chapter_title.text = str(chapter.get("title", "Chapter"))
		chapter_title.add_theme_font_size_override("font_size", 16)
		chapter_title.add_theme_color_override("font_color", Color("#F2F0EA"))
		chapter_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(chapter_title)
		var status_label := Label.new()
		status_label.text = status
		status_label.add_theme_font_size_override("font_size", 9)
		status_label.add_theme_color_override("font_color", color)
		top.add_child(status_label)
		var district := Label.new()
		district.text = str(chapter.get("district", ""))
		district.add_theme_font_size_override("font_size", 9)
		district.add_theme_color_override("font_color", Color("#7F8E9B"))
		box.add_child(district)
		var chapter_summary := Label.new()
		chapter_summary.text = str(chapter.get("summary", ""))
		chapter_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		chapter_summary.add_theme_font_size_override("font_size", 11)
		chapter_summary.add_theme_color_override("font_color", Color("#B7C4D0"))
		box.add_child(chapter_summary)
		var meta := Label.new()
		meta.text = "Closes on %s · %d / %d beats" % [
			str(chapter.get("completes_on_title", "")),
			int(chapter.get("beats_fired", 0)),
			int(chapter.get("beats_total", 0)),
		]
		meta.add_theme_font_size_override("font_size", 9)
		meta.add_theme_color_override("font_color", Color("#7F8E9B"))
		box.add_child(meta)
		if status == "ACTIVE" and story != null and not story.last_beat.is_empty():
			var last := story.last_beat
			if str(last.get("chapter", "")) == str(chapter.get("id", "")):
				var thread := Label.new()
				thread.text = "THREAD — %s: %s" % [
					str(last.get("speaker", "Narrator")), str(last.get("text", ""))
				]
				thread.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				thread.add_theme_font_size_override("font_size", 10)
				thread.add_theme_color_override("font_color", Color("#93A4B1"))
				box.add_child(thread)

	if complete:
		var epilogue_value: Variant = info.get("epilogue", {})
		if typeof(epilogue_value) == TYPE_DICTIONARY:
			var epilogue := epilogue_value as Dictionary
			var epilogue_box := _add_card(Color("#E8C56B"))
			var epilogue_tag := Label.new()
			epilogue_tag.text = "EPILOGUE"
			epilogue_tag.add_theme_font_size_override("font_size", 9)
			epilogue_tag.add_theme_color_override("font_color", Color("#E8C56B"))
			epilogue_box.add_child(epilogue_tag)
			var epilogue_text := Label.new()
			epilogue_text.text = str(epilogue.get("text", ""))
			epilogue_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			epilogue_text.add_theme_font_size_override("font_size", 11)
			epilogue_text.add_theme_color_override("font_color", Color("#D8E1E7"))
			epilogue_box.add_child(epilogue_text)


func _build_contacts() -> void:
	_add_heading("PEOPLE", "%d CONTACTS" % _contact_entries.size())
	if _contact_entries.is_empty():
		_add_empty("No contacts yet.")
		return
	for entry in _contact_entries:
		var tier := String(entry.get("tier", "STRANGER"))
		var box := _add_card(_status_color(tier))
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		box.add_child(top)
		var name_label := Label.new()
		name_label.text = String(entry.get("title", "Contact"))
		name_label.add_theme_font_size_override("font_size", 16)
		name_label.add_theme_color_override("font_color", Color("#F2F0EA"))
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(name_label)
		var tier_label := Label.new()
		tier_label.text = tier
		tier_label.add_theme_font_size_override("font_size", 9)
		tier_label.add_theme_color_override("font_color", _status_color(tier))
		top.add_child(tier_label)
		var role := Label.new()
		role.text = "%s · Trust %d / 100" % [
			String(entry.get("role", "Contact")), int(entry.get("trust", 0))
		]
		role.add_theme_font_size_override("font_size", 11)
		role.add_theme_color_override("font_color", Color("#B7C4D0"))
		box.add_child(role)
		var bar := ProgressBar.new()
		bar.min_value = 0.0
		bar.max_value = 100.0
		bar.value = float(entry.get("trust", 0))
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0.0, 6.0)
		bar.add_theme_stylebox_override("background", _bar_style(Color("#1A2430")))
		bar.add_theme_stylebox_override("fill", _bar_style(_status_color(tier)))
		box.add_child(bar)
		var next_label := Label.new()
		next_label.text = "%s · Completed %d · Failed %d" % [
			String(entry.get("next_tier", "Top tier")),
			int(entry.get("completed", 0)),
			int(entry.get("failed", 0)),
		]
		next_label.add_theme_font_size_override("font_size", 9)
		next_label.add_theme_color_override("font_color", Color("#7F8E9B"))
		box.add_child(next_label)
		var last := String(entry.get("last", ""))
		if not last.is_empty():
			var last_label := Label.new()
			last_label.text = "LAST  %s" % last
			last_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			last_label.add_theme_font_size_override("font_size", 10)
			last_label.add_theme_color_override("font_color", Color("#93A4B1"))
			box.add_child(last_label)


func _build_messages() -> void:
	_add_heading("MESSAGES", "%d TOTAL" % _messages.size())
	if _messages.is_empty():
		_add_empty("No messages yet.")
		return
	for entry in _messages:
		var category := String(entry.get("category", "SYSTEM"))
		var color := _category_color(category)
		var box := _add_card(color)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		box.add_child(top)
		var category_label := Label.new()
		category_label.text = category
		category_label.add_theme_font_size_override("font_size", 9)
		category_label.add_theme_color_override("font_color", color)
		category_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(category_label)
		var time_label := Label.new()
		time_label.text = String(entry.get("time", ""))
		time_label.add_theme_font_size_override("font_size", 9)
		time_label.add_theme_color_override("font_color", Color("#6F7E8B"))
		top.add_child(time_label)
		var message := Label.new()
		message.text = String(entry.get("message", ""))
		message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		message.add_theme_font_size_override("font_size", 11)
		message.add_theme_color_override("font_color", Color("#D8E1E7"))
		box.add_child(message)


func _add_heading(title: String, detail: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_content.add_child(row)
	var heading := Label.new()
	heading.text = title
	heading.add_theme_font_size_override("font_size", 10)
	heading.add_theme_color_override("font_color", Color("#45E0D0"))
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(heading)
	var count := Label.new()
	count.text = detail
	count.add_theme_font_size_override("font_size", 9)
	count.add_theme_color_override("font_color", Color("#6F7E8B"))
	row.add_child(count)


func _add_card(accent: Color) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _card_style(accent))
	_content.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	return box


func _add_empty(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color("#7F8E9B"))
	_content.add_child(label)


func _entry_color(entry: Dictionary, fallback: Color) -> Color:
	var value: Variant = entry.get("color", fallback)
	return value if value is Color else fallback


func _category_color(category: String) -> Color:
	return CATEGORY_COLORS.get(category, Color("#B7C4D0")) as Color


func _status_color(status: String) -> Color:
	return STATUS_COLORS.get(status, Color("#B7C4D0")) as Color


func _bar_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(3)
	return style


func _card_style(accent: Color) -> StyleBoxTexture:
	return UIStyle.panel_box(accent, 10.0, 0.94)


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var dim := ColorRect.new()
	dim.color = Color(0.004, 0.007, 0.012, 0.80)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)

	var body := PanelContainer.new()
	body.custom_minimum_size = Vector2(500.0, 660.0)
	body.add_theme_stylebox_override(
		"panel", UIStyle.panel_box(UIStyle.TEAL, 18.0, 0.995)
	)
	center.add_child(body)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 9)
	body.add_child(box)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	box.add_child(header)

	var title_box := VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 0)
	header.add_child(title_box)

	var eyebrow := Label.new()
	eyebrow.text = "NIGHTFALL // MOBILE"
	eyebrow.add_theme_font_size_override("font_size", 9)
	eyebrow.add_theme_color_override("font_color", Color("#45E0D0"))
	title_box.add_child(eyebrow)

	var title := Label.new()
	title.text = "PHONE"
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color("#F2F0EA"))
	title_box.add_child(title)

	_subtitle = Label.new()
	_subtitle.text = "0 JOBS · 0 CONTACTS · 0 MESSAGES"
	_subtitle.add_theme_font_size_override("font_size", 9)
	_subtitle.add_theme_color_override("font_color", Color("#8B9AA7"))
	title_box.add_child(_subtitle)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	var status_box := VBoxContainer.new()
	status_box.add_theme_constant_override("separation", 0)
	header.add_child(status_box)

	_clock_label = Label.new()
	_clock_label.text = "--:--"
	_clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_clock_label.add_theme_font_size_override("font_size", 20)
	_clock_label.add_theme_color_override("font_color", Color("#F2F0EA"))
	status_box.add_child(_clock_label)

	_weather_label = Label.new()
	_weather_label.text = "NO SIGNAL"
	_weather_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_weather_label.add_theme_font_size_override("font_size", 9)
	_weather_label.add_theme_color_override("font_color", Color("#75A9D0"))
	status_box.add_child(_weather_label)

	_cash_label = Label.new()
	_cash_label.text = "$0"
	_cash_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_cash_label.add_theme_font_size_override("font_size", 11)
	_cash_label.add_theme_color_override("font_color", Color("#F5C451"))
	status_box.add_child(_cash_label)

	var rule := ColorRect.new()
	rule.custom_minimum_size = Vector2(0.0, 1.0)
	rule.color = Color(0.27, 0.85, 0.75, 0.20)
	box.add_child(rule)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	box.add_child(tabs)
	for key in TAB_ORDER:
		var button := Button.new()
		button.text = key
		button.toggle_mode = true
		button.custom_minimum_size = Vector2(0.0, 34.0)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_tab(button)
		button.pressed.connect(_on_tab_pressed.bind(key))
		tabs.add_child(button)
		_tab_buttons[key] = button

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.focus_mode = Control.FOCUS_ALL
	box.add_child(_scroll)

	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 7)
	_scroll.add_child(_content)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	box.add_child(footer)

	var map_button := Button.new()
	map_button.text = "CITY MAP  [M]"
	map_button.custom_minimum_size = Vector2(0.0, 36.0)
	map_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_action(map_button, true)
	map_button.pressed.connect(show_map)
	footer.add_child(map_button)

	var close_button := Button.new()
	close_button.text = "CLOSE  [P]"
	close_button.custom_minimum_size = Vector2(112.0, 36.0)
	_style_action(close_button, false)
	close_button.pressed.connect(close)
	footer.add_child(close_button)


func _on_tab_pressed(key: String) -> void:
	Sfx.play("ui_click", -13.0)
	set_tab(key)


func _style_tab(button: Button) -> void:
	button.add_theme_font_size_override("font_size", 9)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.035, 0.050, 0.060, 0.86)
	normal.border_color = Color(0.15, 0.23, 0.28, 0.75)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(6)
	normal.set_content_margin_all(6)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = normal.bg_color.lightened(0.08)
	hover.border_color = Color(0.27, 0.85, 0.75, 0.55)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.12, 0.32, 0.30, 0.92)
	pressed.border_color = Color(0.45, 0.95, 0.85, 0.75)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", hover)
	button.add_theme_color_override("font_color", Color("#AEBBC6"))
	button.add_theme_color_override("font_pressed_color", Color("#EAF3F1"))
	button.add_theme_color_override("font_hover_color", Color.WHITE)


func _style_action(button: Button, primary: bool) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.16, 0.55, 0.49, 0.95) if primary else Color(0.055, 0.080, 0.095, 0.95)
	normal.border_color = Color(0.45, 0.95, 0.85, 0.75) if primary else Color(0.27, 0.85, 0.75, 0.45)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(7)
	normal.set_content_margin_all(8)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = normal.bg_color.lightened(0.10)
	hover.border_color = Color(0.45, 0.95, 0.85, 0.85)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = normal.bg_color.darkened(0.12)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", hover)
	button.add_theme_color_override("font_color", Color("#E8F2F0"))
	button.add_theme_color_override("font_hover_color", Color.WHITE)
