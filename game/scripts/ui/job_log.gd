class_name JobLog
extends CanvasLayer
## Contract desk: categorised job list, live detail, and notification history.
##
## The log is a read-only view over the mission runner, the three side jobs, and
## GameState's notification feed. It never accepts jobs or mutates run state, so
## opening it cannot change a timer, spawn a target, or bypass a board's rules.
## `J` opens it during play; the pause menu also exposes it for controller use.

const FILTER_ALL := "ALL"
const FILTER_MISSION := "MISSION"
const FILTER_SIDE := "SIDE JOBS"
const FILTER_CONTACTS := "CONTACTS"
const FILTER_LOG := "LOG"
const CONTACT_GROUP := "CONTACTS"
const REFRESH_SECONDS := 0.5

const CATEGORY_COLORS := {
	"MISSION": Color("#6FE3C1"),
	"DELIVERY": Color("#F5C451"),
	"THEFT": Color("#F0A93B"),
	"SHAKEDOWN": Color("#C07CFF"),
	"CONTACT": Color("#6FE3C1"),
	"POLICE": Color("#FF6B72"),
	"ECONOMY": Color("#8FD3FF"),
	"SYSTEM": Color("#B7C4D0"),
}
const STATUS_COLORS := {
	"ACTIVE": Color("#6FE3C1"),
	"READY": Color("#8FD3FF"),
	"FAILED": Color("#FF6B72"),
	"COMPLETE": Color("#93A4B1"),
	"STRANGER": Color("#93A4B1"),
	"KNOWN": Color("#8FD3FF"),
	"TRUSTED": Color("#6FE3C1"),
	"INNER CIRCLE": Color("#F5C451"),
}

var player: PlayerController = null
var mission: MissionManager = null
var contacts: ContactBook = null

var _root: Control = null
var _subtitle: Label = null
var _list_heading: Label = null
var _list_box: VBoxContainer = null
var _scroll: ScrollContainer = null
var _filter_buttons: Dictionary = {}
var _detail_category: Label = null
var _detail_title: Label = null
var _detail_status: Label = null
var _detail_summary: Label = null
var _detail_body: Label = null
var _detail_stats: Label = null
var _detail_tracked: Label = null
var _map_button: Button = null
var _filter := FILTER_ALL
var _selected_id := ""
var _entries: Array[Dictionary] = []
var _contact_entries: Array[Dictionary] = []
var _refresh_timer := 0.0
var _detail_position := Vector3.ZERO
var _has_detail_position := false


func _ready() -> void:
	layer = 16
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("job_log")
	_build_ui()
	visible = false


func setup(
	player_ref: PlayerController,
	mission_ref: MissionManager,
	contacts_ref: ContactBook = null
) -> void:
	player = player_ref
	mission = mission_ref
	contacts = contacts_ref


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
	if event.is_action_pressed("toggle_jobs"):
		if _pause_menu_open() or _shop_open() or _phone_open():
			return
		toggle()
		get_viewport().set_input_as_handled()
		return
	if visible and event.is_action_pressed("cancel"):
		close()
		get_viewport().set_input_as_handled()


func _pause_menu_open() -> bool:
	var menu := get_tree().get_first_node_in_group("pause_menu")
	return menu != null and menu.visible


func _shop_open() -> bool:
	var shop := get_tree().get_first_node_in_group("shop_menu")
	return shop != null and shop.has_method("is_open") and bool(shop.call("is_open"))


func _phone_open() -> bool:
	var phone := get_tree().get_first_node_in_group("phone")
	return phone != null and phone.has_method("is_open") and bool(phone.call("is_open"))


## Test and UI hook: rebuild the contract data without opening the desk. The
## phone reads the same entries while it is the visible paused layer.
func refresh_now() -> void:
	_refresh()


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func open() -> void:
	if visible or _pause_menu_open() or _shop_open():
		return
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.set_engine_paused(true)
	Sfx.play("ui_click", -8.0)
	_refresh_timer = 0.0
	_refresh()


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


func entries() -> Array[Dictionary]:
	return _entries


## Contact cards are kept out of `entries()` so the contract list stays exactly
## the mission and side jobs. The contacts tab reads this list instead.
func contact_entries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if contacts == null:
		return result
	for person in contacts.contacts():
		var contact_id := String(person.get("id", ""))
		var trust := int(person.get("trust", 0))
		var next_tier := int(person.get("next_tier_at", -1))
		var next_text := (
			"Next tier at %d" % next_tier if next_tier >= 0 else "Top tier"
		)
		var last_text := String(person.get("last", ""))
		if last_text.is_empty():
			last_text = "No history yet"
		result.append({
			"id": "contact_%s" % contact_id,
			"contact_id": contact_id,
			"title": String(person.get("name", "Contact")),
			"category": "CONTACT",
			"group": CONTACT_GROUP,
			"status": String(person.get("tier", "STRANGER")),
			"summary": "%s · Trust %d / 100" % [
				String(person.get("role", "Contact")), trust
			],
			"detail": "%s\n\n%s\n\nLAST  %s" % [
				String(person.get("summary", "")),
				String(person.get("detail", "")),
				String(person.get("last", "No history yet")),
			],
			"reward": 0,
			"completed": int(person.get("completed", 0)),
			"failed": int(person.get("failed", 0)),
			"distance": -1,
			"tracked": false,
			"position": Vector3.ZERO,
			"is_contact": true,
			"trust": trust,
			"tier": String(person.get("tier", "STRANGER")),
			"next_tier": next_text,
			"role": String(person.get("role", "Contact")),
			"last": last_text,
		})
	return result


func filter() -> String:
	return _filter


## Test and UI hook: choose a filter without simulating a click.
func set_filter(value: String) -> void:
	if not [
		FILTER_ALL, FILTER_MISSION, FILTER_SIDE, FILTER_CONTACTS, FILTER_LOG
	].has(value):
		return
	_filter = value
	_refresh()


func _collect_entries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var mission_node := get_tree().get_first_node_in_group("mission")
	if mission_node != null and mission_node.has_method("get_job_entry"):
		var entry: Dictionary = mission_node.get_job_entry()
		if not entry.is_empty():
			result.append(entry)
	for group in ["delivery_job", "theft_job", "intimidation_job"]:
		for node in get_tree().get_nodes_in_group(group):
			if not node.has_method("get_job_entry"):
				continue
			var entry: Dictionary = node.get_job_entry()
			if not entry.is_empty():
				result.append(entry)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var rank_a := _status_rank(str(a.get("status", "")))
		var rank_b := _status_rank(str(b.get("status", "")))
		if rank_a != rank_b:
			return rank_a < rank_b
		return str(a.get("category", "")) < str(b.get("category", ""))
	)
	return result


func _status_rank(status: String) -> int:
	match status:
		"ACTIVE":
			return 0
		"FAILED":
			return 1
		"READY":
			return 2
		_:
			return 3


func _refresh() -> void:
	if _root == null:
		return
	_entries = _collect_entries()
	_contact_entries = contact_entries()
	var active := 0
	var completed := 0
	var failed := 0
	for entry in _entries:
		active += 1 if str(entry.get("status", "")) == "ACTIVE" else 0
		completed += int(entry.get("completed", 0))
		failed += int(entry.get("failed", 0))
	_subtitle.text = "%d CONTRACTS · %d ACTIVE · %d COMPLETED · %d FAILED" % [
		_entries.size(), active, completed, failed
	]
	_update_filter_buttons()
	_rebuild_list()
	_rebuild_detail()


func _update_filter_buttons() -> void:
	var mission_count := 0
	var side_count := 0
	for entry in _entries:
		if str(entry.get("group", "")) == "MISSION":
			mission_count += 1
		else:
			side_count += 1
	var counts := {
		FILTER_ALL: _entries.size(),
		FILTER_MISSION: mission_count,
		FILTER_SIDE: side_count,
		FILTER_CONTACTS: _contact_entries.size(),
		FILTER_LOG: GameState.notifications.size(),
	}
	for key in _filter_buttons:
		var button := _filter_buttons[key] as Button
		if button == null:
			continue
		button.text = "%s  %d" % [key, int(counts.get(key, 0))]
		button.button_pressed = key == _filter


func _rebuild_list() -> void:
	if _list_box == null:
		return
	var previous_scroll := 0
	if _scroll != null:
		previous_scroll = int(_scroll.scroll_vertical)
	for child in _list_box.get_children():
		child.queue_free()
	if _filter == FILTER_LOG:
		_list_heading.text = "NOTIFICATION LOG"
		_build_notifications()
	elif _filter == FILTER_CONTACTS:
		_list_heading.text = "CONTACTS"
		_build_cards(_contact_entries)
	else:
		_list_heading.text = "CONTRACTS" if _filter == FILTER_ALL else _filter
		_build_cards(_entries)
	if _scroll != null:
		_scroll.scroll_vertical = previous_scroll


func _build_cards(source: Array[Dictionary]) -> void:
	var visible_entries: Array[Dictionary] = []
	for entry in source:
		if _filter == FILTER_CONTACTS:
			visible_entries.append(entry)
			continue
		var group := str(entry.get("group", "SIDE JOB"))
		if _filter == FILTER_MISSION and group != "MISSION":
			continue
		if _filter == FILTER_SIDE and group == "MISSION":
			continue
		visible_entries.append(entry)
	if visible_entries.is_empty():
		_list_box.add_child(_empty_label("No contracts in this category."))
		return
	if _selected_id.is_empty() or not _entry_exists(_selected_id, visible_entries):
		_selected_id = str(visible_entries[0].get("id", ""))
	for entry in visible_entries:
		_list_box.add_child(_make_card(entry))


func _entry_exists(id: String, source: Array[Dictionary]) -> bool:
	for entry in source:
		if str(entry.get("id", "")) == id:
			return true
	return false


func _make_card(entry: Dictionary) -> Button:
	var id := str(entry.get("id", ""))
	var category := str(entry.get("category", "JOB"))
	var status := str(entry.get("status", "READY"))
	var color: Color = CATEGORY_COLORS.get(category, Color("#B7C4D0"))
	var status_color: Color = STATUS_COLORS.get(status, Color("#B7C4D0"))

	var card := Button.new()
	card.custom_minimum_size = Vector2(0.0, 70.0)
	card.alignment = HORIZONTAL_ALIGNMENT_LEFT
	card.focus_mode = Control.FOCUS_ALL
	_style_card(card, id == _selected_id, color)
	card.pressed.connect(_on_entry_selected.bind(id))

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 13)
	margin.add_theme_constant_override("margin_right", 13)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(box)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(title_row)

	var title := Label.new()
	title.text = str(entry.get("title", "Contract"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color("#F2F0EA"))
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_child(title)

	var status_label := Label.new()
	status_label.text = status
	status_label.add_theme_font_size_override("font_size", 9)
	status_label.add_theme_color_override("font_color", status_color)
	status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_child(status_label)

	var summary := Label.new()
	summary.text = str(entry.get("summary", ""))
	summary.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	summary.add_theme_font_size_override("font_size", 11)
	summary.add_theme_color_override("font_color", Color("#AEBBC6"))
	summary.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(summary)

	var meta := Label.new()
	if bool(entry.get("is_contact", false)):
		meta.text = "CONTACT  ·  TRUST %d / 100  ·  %s" % [
			int(entry.get("trust", 0)),
			str(entry.get("next_tier", "")),
		]
	else:
		var distance := int(entry.get("distance", -1))
		var distance_text := "%d m" % distance if distance >= 0 else "—"
		meta.text = "%s  ·  %s  ·  $%d  ·  %s" % [
			str(entry.get("group", "SIDE JOB")), category,
			int(entry.get("reward", 0)), distance_text
		]
	meta.add_theme_font_size_override("font_size", 9)
	meta.add_theme_color_override("font_color", color)
	meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(meta)
	return card


func _style_card(card: Button, selected: bool, accent: Color) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.055, 0.078, 0.095, 0.92) if selected else Color(0.035, 0.050, 0.064, 0.82)
	normal.border_color = accent if selected else Color(0.15, 0.23, 0.28, 0.85)
	normal.set_border_width_all(1)
	normal.set_border_width(SIDE_LEFT, 3 if selected else 1)
	normal.set_corner_radius_all(7)
	normal.set_content_margin_all(2)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = normal.bg_color.lightened(0.08)
	hover.border_color = Color(accent.r, accent.g, accent.b, 0.85)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = normal.bg_color.darkened(0.08)
	card.add_theme_stylebox_override("normal", normal)
	card.add_theme_stylebox_override("hover", hover)
	card.add_theme_stylebox_override("pressed", pressed)
	card.add_theme_stylebox_override("focus", hover)


func _on_entry_selected(id: String) -> void:
	_selected_id = id
	Sfx.play("ui_click", -13.0)
	_rebuild_list()
	_rebuild_detail()


func _rebuild_detail() -> void:
	if _detail_title == null:
		return
	if _filter == FILTER_LOG:
		_detail_category.text = "NOTIFICATION LOG"
		_detail_title.text = "Signal history"
		_detail_status.text = "LIVE"
		_detail_status.add_theme_color_override("font_color", Color("#8FD3FF"))
		_detail_summary.text = "Every mission, job, police, and economy message is recorded here."
		_detail_body.text = "Use the log to catch a payout, refusal, or alert that faded before you read it. Newest entries appear first."
		_detail_stats.text = "%d recorded" % GameState.notifications.size()
		_detail_tracked.text = ""
		_detail_tracked.visible = false
		_has_detail_position = false
		_map_button.disabled = true
		return
	var entry := _selected_entry()
	if entry.is_empty():
		_detail_category.text = "NO CONTRACT"
		_detail_title.text = "Nothing selected"
		_detail_status.text = ""
		_detail_summary.text = ""
		_detail_body.text = ""
		_detail_stats.text = ""
		_detail_tracked.visible = false
		_has_detail_position = false
		_map_button.disabled = true
		return

	var category := str(entry.get("category", "JOB"))
	var color: Color = CATEGORY_COLORS.get(category, Color("#B7C4D0"))
	var status := str(entry.get("status", "READY"))
	var group := str(entry.get("group", "SIDE JOB"))
	if bool(entry.get("is_contact", false)):
		_detail_category.text = "CONTACT / RELATIONSHIP"
		_detail_category.add_theme_color_override("font_color", color)
		_detail_title.text = str(entry.get("title", "Contact"))
		_detail_status.text = status
		_detail_status.add_theme_color_override(
			"font_color", STATUS_COLORS.get(status, Color("#B7C4D0"))
		)
		_detail_summary.text = str(entry.get("summary", ""))
		_detail_body.text = str(entry.get("detail", ""))
		_detail_stats.text = "TRUST  %d / 100\nTIER  %s\n%s\nCOMPLETED  %d\nFAILED  %d" % [
			int(entry.get("trust", 0)),
			status,
			str(entry.get("next_tier", "")),
			int(entry.get("completed", 0)),
			int(entry.get("failed", 0)),
		]
		_detail_tracked.visible = false
		_has_detail_position = false
		_map_button.disabled = true
		return
	_detail_category.text = category if group == category else "%s / %s" % [group, category]
	_detail_category.add_theme_color_override("font_color", color)
	_detail_title.text = str(entry.get("title", "Contract"))
	_detail_status.text = status
	_detail_status.add_theme_color_override("font_color", STATUS_COLORS.get(status, Color("#B7C4D0")))
	_detail_summary.text = str(entry.get("summary", ""))
	_detail_body.text = str(entry.get("detail", ""))
	var distance := int(entry.get("distance", -1))
	var distance_text := "%d m" % distance if distance >= 0 else "—"
	_detail_stats.text = "REWARD  $%d\nCOMPLETED  %d\nFAILED  %d\nDISTANCE  %s" % [
		int(entry.get("reward", 0)),
		int(entry.get("completed", 0)),
		int(entry.get("failed", 0)),
		distance_text,
	]
	_detail_tracked.visible = bool(entry.get("tracked", false))
	_detail_tracked.text = "TRACKED ON HUD"
	var position: Vector3 = entry.get("position", Vector3.ZERO)
	_has_detail_position = position != Vector3.ZERO
	_detail_position = position
	_map_button.disabled = not _has_detail_position


func _selected_entry() -> Dictionary:
	var source := _contact_entries if _filter == FILTER_CONTACTS else _entries
	for entry in source:
		if str(entry.get("id", "")) == _selected_id:
			return entry
	if not source.is_empty():
		return source[0]
	return {}


func _build_notifications() -> void:
	if GameState.notifications.is_empty():
		_list_box.add_child(_empty_label("No notifications yet."))
		return
	for index in range(GameState.notifications.size() - 1, -1, -1):
		var entry: Dictionary = GameState.notifications[index]
		var category := str(entry.get("category", "SYSTEM"))
		var color: Color = CATEGORY_COLORS.get(category, Color("#B7C4D0"))
		var row := PanelContainer.new()
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.035, 0.050, 0.064, 0.82)
		style.border_color = Color(0.15, 0.23, 0.28, 0.85)
		style.set_border_width_all(1)
		style.set_border_width(SIDE_LEFT, 3)
		style.border_color = Color(color.r, color.g, color.b, 0.55)
		style.set_corner_radius_all(6)
		style.set_content_margin_all(9)
		row.add_theme_stylebox_override("panel", style)
		_list_box.add_child(row)

		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		row.add_child(line)

		var tag := Label.new()
		tag.text = category
		tag.custom_minimum_size = Vector2(78.0, 0.0)
		tag.add_theme_font_size_override("font_size", 9)
		tag.add_theme_color_override("font_color", color)
		line.add_child(tag)

		var message := Label.new()
		message.text = str(entry.get("message", ""))
		message.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		message.add_theme_font_size_override("font_size", 11)
		message.add_theme_color_override("font_color", Color("#D6E0E6"))
		line.add_child(message)

		var stamp := Label.new()
		stamp.text = str(entry.get("time", ""))
		stamp.add_theme_font_size_override("font_size", 9)
		stamp.add_theme_color_override("font_color", Color("#6F7E8B"))
		line.add_child(stamp)


func _empty_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color("#7C8B98"))
	return label


func _on_show_map_pressed() -> void:
	if not _has_detail_position:
		return
	var world := Vector2(_detail_position.x, _detail_position.z)
	close()
	var map_screen := get_tree().get_first_node_in_group("map_screen") as MapScreen
	if map_screen != null:
		map_screen.open_at(world, 2.6)


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var dim := ColorRect.new()
	dim.color = Color(0.004, 0.007, 0.012, 0.94)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 22)
	_root.add_child(margin)

	var panel := PanelContainer.new()
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.026, 0.036, 0.048, 0.985)
	panel_style.border_color = Color(0.27, 0.85, 0.75, 0.38)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(14)
	panel_style.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	panel_style.shadow_size = 18
	panel_style.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", panel_style)
	margin.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	box.add_child(header)

	var title_box := VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 0)
	header.add_child(title_box)

	var eyebrow := Label.new()
	eyebrow.text = "SODIUM // CONTRACT DESK"
	eyebrow.add_theme_font_size_override("font_size", 10)
	eyebrow.add_theme_color_override("font_color", Color("#45E0D0"))
	title_box.add_child(eyebrow)

	var title := Label.new()
	title.text = "JOBS & LOG"
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color("#F2F0EA"))
	title_box.add_child(title)

	_subtitle = Label.new()
	_subtitle.text = "0 CONTRACTS"
	_subtitle.add_theme_font_size_override("font_size", 10)
	_subtitle.add_theme_color_override("font_color", Color("#8B9AA7"))
	title_box.add_child(_subtitle)

	var header_spacer := Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_spacer)

	var close_button := Button.new()
	close_button.text = "CLOSE  [J]"
	close_button.custom_minimum_size = Vector2(118.0, 36.0)
	_style_action_button(close_button, true)
	close_button.pressed.connect(close)
	header.add_child(close_button)

	var rule := ColorRect.new()
	rule.custom_minimum_size = Vector2(0.0, 1.0)
	rule.color = Color(0.27, 0.85, 0.75, 0.18)
	box.add_child(rule)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	box.add_child(body)

	# ---- Filters and session totals --------------------------------------
	var sidebar := VBoxContainer.new()
	sidebar.custom_minimum_size = Vector2(168.0, 0.0)
	sidebar.add_theme_constant_override("separation", 6)
	body.add_child(sidebar)

	var view_heading := Label.new()
	view_heading.text = "VIEW"
	view_heading.add_theme_font_size_override("font_size", 9)
	view_heading.add_theme_color_override("font_color", Color("#6F7E8B"))
	sidebar.add_child(view_heading)

	for key in [FILTER_ALL, FILTER_MISSION, FILTER_SIDE, FILTER_CONTACTS, FILTER_LOG]:
		var button := Button.new()
		button.text = key
		button.toggle_mode = true
		button.custom_minimum_size = Vector2(0.0, 34.0)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_style_filter_button(button)
		button.pressed.connect(_on_filter_pressed.bind(key))
		sidebar.add_child(button)
		_filter_buttons[key] = button

	var sidebar_spacer := Control.new()
	sidebar_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sidebar.add_child(sidebar_spacer)

	var tip := Label.new()
	tip.text = "The log is read-only. Start contracts on the phone; accept side work at its board."
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.add_theme_font_size_override("font_size", 9)
	tip.add_theme_color_override("font_color", Color("#64737F"))
	sidebar.add_child(tip)

	# ---- Contract list ----------------------------------------------------
	var center := VBoxContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.add_theme_constant_override("separation", 6)
	body.add_child(center)

	_list_heading = Label.new()
	_list_heading.text = "CONTRACTS"
	_list_heading.add_theme_font_size_override("font_size", 10)
	_list_heading.add_theme_color_override("font_color", Color("#45E0D0"))
	center.add_child(_list_heading)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	center.add_child(_scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 6)
	_scroll.add_child(_list_box)

	# ---- Detail ----------------------------------------------------------
	var detail_panel := PanelContainer.new()
	detail_panel.custom_minimum_size = Vector2(312.0, 0.0)
	var detail_style := StyleBoxFlat.new()
	detail_style.bg_color = Color(0.035, 0.050, 0.064, 0.92)
	detail_style.border_color = Color(0.15, 0.23, 0.28, 0.90)
	detail_style.set_border_width_all(1)
	detail_style.set_corner_radius_all(8)
	detail_style.set_content_margin_all(14)
	detail_panel.add_theme_stylebox_override("panel", detail_style)
	body.add_child(detail_panel)

	var detail := VBoxContainer.new()
	detail.add_theme_constant_override("separation", 5)
	detail_panel.add_child(detail)

	_detail_category = Label.new()
	_detail_category.text = "SIDE JOB"
	_detail_category.add_theme_font_size_override("font_size", 9)
	_detail_category.add_theme_color_override("font_color", Color("#F5C451"))
	detail.add_child(_detail_category)

	_detail_title = Label.new()
	_detail_title.text = "Contract"
	_detail_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_title.add_theme_font_size_override("font_size", 20)
	_detail_title.add_theme_color_override("font_color", Color("#F2F0EA"))
	detail.add_child(_detail_title)

	_detail_status = Label.new()
	_detail_status.text = "READY"
	_detail_status.add_theme_font_size_override("font_size", 9)
	_detail_status.add_theme_color_override("font_color", Color("#8FD3FF"))
	detail.add_child(_detail_status)

	var detail_rule := ColorRect.new()
	detail_rule.custom_minimum_size = Vector2(0.0, 1.0)
	detail_rule.color = Color(0.15, 0.23, 0.28, 0.90)
	detail.add_child(detail_rule)

	_detail_summary = Label.new()
	_detail_summary.text = ""
	_detail_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_summary.add_theme_font_size_override("font_size", 12)
	_detail_summary.add_theme_color_override("font_color", Color("#D6E0E6"))
	detail.add_child(_detail_summary)

	_detail_body = Label.new()
	_detail_body.text = ""
	_detail_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_body.add_theme_font_size_override("font_size", 10)
	_detail_body.add_theme_color_override("font_color", Color("#8B9AA7"))
	detail.add_child(_detail_body)

	_detail_stats = Label.new()
	_detail_stats.text = ""
	_detail_stats.add_theme_font_size_override("font_size", 10)
	_detail_stats.add_theme_color_override("font_color", Color("#B9C6D0"))
	detail.add_child(_detail_stats)

	_detail_tracked = Label.new()
	_detail_tracked.text = "TRACKED ON HUD"
	_detail_tracked.add_theme_font_size_override("font_size", 9)
	_detail_tracked.add_theme_color_override("font_color", Color("#45E0D0"))
	detail.add_child(_detail_tracked)

	var detail_spacer := Control.new()
	detail_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail.add_child(detail_spacer)

	_map_button = Button.new()
	_map_button.text = "SHOW ON MAP"
	_map_button.custom_minimum_size = Vector2(0.0, 36.0)
	_style_action_button(_map_button, false)
	_map_button.pressed.connect(_on_show_map_pressed)
	detail.add_child(_map_button)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	box.add_child(footer)

	var hint := Label.new()
	hint.text = "Click a contract to inspect it · J or Esc closes · J opens the desk during play"
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.add_theme_font_size_override("font_size", 10)
	hint.add_theme_color_override("font_color", Color("#6F7E8B"))
	footer.add_child(hint)

	var read_only := Label.new()
	read_only.text = "READ-ONLY CONTRACT VIEW"
	read_only.add_theme_font_size_override("font_size", 9)
	read_only.add_theme_color_override("font_color", Color("#5E6C78"))
	footer.add_child(read_only)


func _on_filter_pressed(key: String) -> void:
	Sfx.play("ui_click", -13.0)
	_filter = key
	_selected_id = ""
	_refresh()


func _style_filter_button(button: Button) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.035, 0.050, 0.060, 0.80)
	normal.border_color = Color(0.15, 0.23, 0.28, 0.75)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(6)
	normal.set_content_margin_all(7)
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


func _style_action_button(button: Button, primary: bool) -> void:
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
	button.add_theme_color_override("font_disabled_color", Color("#5E6C78"))
