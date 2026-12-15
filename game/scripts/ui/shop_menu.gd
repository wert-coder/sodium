class_name ShopMenu
extends CanvasLayer
## Paused walk-up shop panel for the ammo counter, repair bay, and car lot.
##
## ServicePoint owns every price, refusal, and transaction; this layer only
## renders the offer rows it is handed, keeps the ammo box quantity, and routes
## the chosen row back through `commit_offer()`. Opening pauses the world and
## releases the mouse, matching the pause menu and the contract desk. The panel
## is built on first use so a session that never shops pays no node cost.

const PANEL_WIDTH := 560.0

var player: PlayerController = null
var service = null

var title_label: Label = null
var cash_label: Label = null
var subtitle_label: Label = null
var offer_box: VBoxContainer = null
var quantity_row: HBoxContainer = null
var quantity_label: Label = null
var minus_button: Button = null
var plus_button: Button = null
var leave_button: Button = null
var hint_label: Label = null

var _root: Control = null
var _buttons: Dictionary = {}
var _rows: Array[Dictionary] = []
var _quantity := 1
var _max_quantity := 1


func _ready() -> void:
	layer = 17
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("shop_menu")
	visible = false


func setup(player_ref: PlayerController) -> void:
	player = player_ref


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("interact"):
		# The world's interact button is the panel's accept button: it presses
		# whatever row, stepper, or leave button currently holds focus.
		var focus := get_viewport().gui_get_focus_owner()
		if focus is Button and not (focus as Button).disabled:
			(focus as Button).pressed.emit()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("cancel") or event.is_action_pressed("release_mouse"):
		close()
		get_viewport().set_input_as_handled()


func open(point) -> void:
	if point == null or visible:
		return
	if _other_modal_open():
		return
	service = point
	if _root == null:
		_build_ui()
	_quantity = 1
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.set_engine_paused(true)
	Sfx.play("ui_click", -8.0)
	_refresh()
	_focus_first_enabled()


func close() -> void:
	if not visible:
		return
	visible = false
	service = null
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Sfx.set_engine_paused(false)
	Sfx.play("ui_click", -8.0, 1.05)


func is_open() -> bool:
	return visible


func _other_modal_open() -> bool:
	for group in ["pause_menu", "job_log", "map_screen", "phone"]:
		var modal := get_tree().get_first_node_in_group(group)
		if modal == null:
			continue
		if modal.has_method("is_open") and bool(modal.call("is_open")):
			return true
	return false


## Current ammo box count. Tests and gamepad navigation both use this.
func quantity() -> int:
	return _quantity


func max_quantity() -> int:
	return _max_quantity


func set_quantity(value: int) -> void:
	_quantity = clampi(value, 1, maxi(1, _max_quantity))
	_update_quantity()


func offer_rows() -> Array[Dictionary]:
	return _rows


func offer_button(id: String) -> Button:
	return _buttons.get(id, null) as Button


## Runs a row the same way a button press does. Returns true only when the
## service actually charged the player.
func activate_offer(id: String) -> bool:
	if service == null or not is_instance_valid(service):
		return false
	var row := _row_by_id(id)
	if row.is_empty() or not bool(row.get("enabled", false)):
		Sfx.play("error", -9.0)
		return false
	var count := _quantity if id == "ammo" else 1
	var ok: bool = service.commit_offer(id, count)
	if not ok:
		_refresh()
		return false
	if service.has_purchasable_offer():
		_refresh()
		_focus_first_enabled()
	else:
		close()
	return true


func _row_by_id(id: String) -> Dictionary:
	for row in _rows:
		if String(row.get("id", "")) == id:
			return row
	return {}


func _refresh() -> void:
	if service == null:
		return
	title_label.text = service.menu_title()
	cash_label.text = "$%d" % GameState.money
	subtitle_label.text = _subtitle()
	_rows = service.offers()
	_max_quantity = 1
	for row in _rows:
		if String(row.get("id", "")) == "ammo":
			_max_quantity = maxi(1, int(row.get("max_count", 1)))
	_quantity = clampi(_quantity, 1, _max_quantity)
	_render_rows()
	_update_quantity()


func _subtitle() -> String:
	if service == null:
		return ""
	match service.map_kind():
		"garage":
			return "Instant repairs · cash only"
		"lot":
			return "One used sedan · saved in your garage"
		_:
			return "Whole 24-round boxes · cash only"


func _render_rows() -> void:
	for child in offer_box.get_children():
		offer_box.remove_child(child)
		child.queue_free()
	_buttons.clear()
	for row in _rows:
		var id := String(row.get("id", "row"))
		var button := Button.new()
		button.name = "Offer_%s" % id
		button.text = _row_text(row)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size = Vector2(0.0, 62.0)
		button.add_theme_font_size_override("font_size", 16)
		button.disabled = not bool(row.get("enabled", false))
		if not button.disabled:
			button.pressed.connect(_on_offer_pressed.bind(id))
		offer_box.add_child(button)
		_buttons[id] = button


func _row_text(row: Dictionary) -> String:
	var title := String(row.get("title", "")).to_upper()
	var enabled := bool(row.get("enabled", false))
	if not enabled:
		var reason := String(row.get("reason", ""))
		if reason.is_empty():
			reason = String(row.get("detail", ""))
		return "%s\n%s" % [title, reason]
	var detail := String(row.get("detail", ""))
	var price := int(row.get("price", 0))
	if String(row.get("id", "")) == "ammo":
		return "%s\n%s · ×%d — $%d" % [title, detail, _quantity, price * _quantity]
	return "%s\n%s — $%d" % [title, detail, price]


func _update_quantity() -> void:
	if quantity_row == null:
		return
	var ammo: bool = service != null and service.map_kind() == "ammo"
	quantity_row.visible = ammo and _max_quantity > 0
	minus_button.disabled = _quantity <= 1
	plus_button.disabled = _quantity >= _max_quantity
	quantity_label.text = "×%d" % _quantity
	var row := _row_by_id("ammo")
	var button := offer_button("ammo")
	if button != null and not row.is_empty():
		button.text = _row_text(row)


func _on_offer_pressed(id: String) -> void:
	call_deferred("activate_offer", id)


func _on_minus() -> void:
	if _quantity <= 1:
		return
	Sfx.play("ui_click", -10.0, 0.94)
	set_quantity(_quantity - 1)


func _on_plus() -> void:
	if _quantity >= _max_quantity:
		return
	Sfx.play("ui_click", -10.0, 1.06)
	set_quantity(_quantity + 1)


func _focus_first_enabled() -> void:
	for row in _rows:
		if not bool(row.get("enabled", false)):
			continue
		var button := offer_button(String(row.get("id", "")))
		if button != null:
			button.grab_focus()
			return
	if leave_button != null:
		leave_button.grab_focus()


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var dim := ColorRect.new()
	dim.color = Color(0.004, 0.007, 0.012, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0.0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.026, 0.036, 0.048, 0.985)
	style.border_color = Color(0.27, 0.85, 0.75, 0.38)
	style.set_border_width_all(1)
	style.set_border_width(SIDE_LEFT, 3)
	style.set_corner_radius_all(14)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	style.shadow_size = 20
	style.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	box.add_child(header)

	var title_box := VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 0)
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_box)

	var eyebrow := Label.new()
	eyebrow.text = "SODIUM // STREET COMMERCE"
	eyebrow.add_theme_font_size_override("font_size", 10)
	eyebrow.add_theme_color_override("font_color", Color("#45E0D0"))
	title_box.add_child(eyebrow)

	title_label = Label.new()
	title_label.text = "SHOP"
	title_label.add_theme_font_size_override("font_size", 26)
	title_label.add_theme_color_override("font_color", Color("#F2F0EA"))
	title_box.add_child(title_label)

	var cash_box := VBoxContainer.new()
	cash_box.add_theme_constant_override("separation", 0)
	header.add_child(cash_box)

	var cash_eyebrow := Label.new()
	cash_eyebrow.text = "CASH"
	cash_eyebrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cash_eyebrow.add_theme_font_size_override("font_size", 10)
	cash_eyebrow.add_theme_color_override("font_color", Color("#8B9AA7"))
	cash_box.add_child(cash_eyebrow)

	cash_label = Label.new()
	cash_label.text = "$0"
	cash_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cash_label.add_theme_font_size_override("font_size", 24)
	cash_label.add_theme_color_override("font_color", Color("#8FE3B4"))
	cash_box.add_child(cash_label)

	subtitle_label = Label.new()
	subtitle_label.text = ""
	subtitle_label.add_theme_font_size_override("font_size", 12)
	subtitle_label.add_theme_color_override("font_color", Color("#8B9AA7"))
	box.add_child(subtitle_label)

	var rule := HSeparator.new()
	rule.add_theme_constant_override("separation", 8)
	box.add_child(rule)

	offer_box = VBoxContainer.new()
	offer_box.add_theme_constant_override("separation", 8)
	box.add_child(offer_box)

	quantity_row = HBoxContainer.new()
	quantity_row.alignment = BoxContainer.ALIGNMENT_CENTER
	quantity_row.add_theme_constant_override("separation", 12)
	box.add_child(quantity_row)
	var boxes_label := Label.new()
	boxes_label.text = "BOXES"
	boxes_label.add_theme_font_size_override("font_size", 11)
	boxes_label.add_theme_color_override("font_color", Color("#8B9AA7"))
	quantity_row.add_child(boxes_label)
	minus_button = _stepper_button("-")
	minus_button.pressed.connect(_on_minus)
	quantity_row.add_child(minus_button)
	quantity_label = Label.new()
	quantity_label.text = "×1"
	quantity_label.custom_minimum_size = Vector2(38.0, 0.0)
	quantity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	quantity_label.add_theme_font_size_override("font_size", 18)
	quantity_label.add_theme_color_override("font_color", Color("#F2F0EA"))
	quantity_row.add_child(quantity_label)
	plus_button = _stepper_button("+")
	plus_button.pressed.connect(_on_plus)
	quantity_row.add_child(plus_button)

	leave_button = Button.new()
	leave_button.text = "LEAVE"
	leave_button.custom_minimum_size = Vector2(0.0, 42.0)
	leave_button.add_theme_font_size_override("font_size", 14)
	leave_button.pressed.connect(close)
	box.add_child(leave_button)

	hint_label = Label.new()
	hint_label.text = InputGlyphs.format("{interact} — choose · {cancel} — leave")
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.add_theme_font_size_override("font_size", 11)
	hint_label.add_theme_color_override("font_color", Color("#8B9AA7"))
	box.add_child(hint_label)


func _stepper_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(40.0, 34.0)
	button.add_theme_font_size_override("font_size", 18)
	return button
