class_name HudFeed
extends Control
## Transient HUD messages: the mission dialogue band above the prompt and the
## top-centre notification toast. Both fade themselves and never take input.

const DIALOGUE_SECONDS := 5.5
const DIALOGUE_BASE_FONT := 17
const DIALOGUE_SPEAKER_FONT := 10
const DIALOGUE_BOTTOM := -124.0
const DIALOGUE_BASE_HEIGHT := 80.0
const DIALOGUE_SCALE_GROWTH := 48.0
const DIALOGUE_BASE_ALPHA := 0.93
const DIALOGUE_SOLID_ALPHA := 1.0

var dialogue_panel: PanelContainer
var dialogue_speaker_label: Label
var dialogue_text_label: Label
var toast_label: Label
var toast_panel: PanelContainer
var toast_tag: Label
var toast_tween: Tween
var _dialogue_tween: Tween
var _toast_style: StyleBoxTexture


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_dialogue()
	_build_toast()


func _ready() -> void:
	AccessibilitySettings.changed.connect(_on_accessibility_changed)
	apply_accessibility()


## A speaker tag and one line of dialogue above the interact prompt. The band
## stays narrow enough to clear the wallet/heat stack and the objective card at
## 720p, and fades out on its own so it never blocks play.
func _build_dialogue() -> void:
	dialogue_panel = PanelContainer.new()
	dialogue_panel.name = "DialoguePanel"
	dialogue_panel.anchor_left = 0.5
	dialogue_panel.anchor_right = 0.5
	dialogue_panel.anchor_top = 1.0
	dialogue_panel.anchor_bottom = 1.0
	# Keep the band clear of the vitals card on the left and the target strip
	# above it; subtitles own the low-centre lane on their own.
	dialogue_panel.offset_left = -296.0
	dialogue_panel.offset_right = 296.0
	dialogue_panel.offset_top = DIALOGUE_BOTTOM - DIALOGUE_BASE_HEIGHT
	dialogue_panel.offset_bottom = DIALOGUE_BOTTOM
	dialogue_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dialogue_panel.add_theme_stylebox_override(
		"panel", UIStyle.panel_box(UIStyle.TEAL, 10.0, DIALOGUE_BASE_ALPHA)
	)
	dialogue_panel.visible = false
	add_child(dialogue_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	dialogue_panel.add_child(box)

	dialogue_speaker_label = Label.new()
	dialogue_speaker_label.name = "DialogueSpeaker"
	dialogue_speaker_label.text = ""
	dialogue_speaker_label.add_theme_font_size_override("font_size", DIALOGUE_SPEAKER_FONT)
	dialogue_speaker_label.add_theme_color_override("font_color", Color("#6FE3C1"))
	box.add_child(dialogue_speaker_label)

	dialogue_text_label = Label.new()
	dialogue_text_label.name = "DialogueText"
	dialogue_text_label.text = ""
	dialogue_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialogue_text_label.add_theme_font_size_override("font_size", DIALOGUE_BASE_FONT)
	dialogue_text_label.add_theme_color_override("font_color", Color("#F2F0EA"))
	box.add_child(dialogue_text_label)


## Applies the subtitle preferences: text scale grows the band upward from the
## prompt, and the solid option removes the last bit of world bleed-through.
func apply_accessibility() -> void:
	if dialogue_text_label == null or dialogue_panel == null:
		return
	var scale := AccessibilitySettings.get_subtitle_scale()
	dialogue_text_label.add_theme_font_size_override(
		"font_size", roundi(DIALOGUE_BASE_FONT * scale)
	)
	if dialogue_speaker_label != null:
		dialogue_speaker_label.add_theme_font_size_override(
			"font_size", roundi(DIALOGUE_SPEAKER_FONT * scale)
		)
	var height := DIALOGUE_BASE_HEIGHT + DIALOGUE_SCALE_GROWTH * (scale - 1.0)
	dialogue_panel.offset_top = DIALOGUE_BOTTOM - height
	var alpha := (
		DIALOGUE_SOLID_ALPHA if AccessibilitySettings.solid_subtitles()
		else DIALOGUE_BASE_ALPHA
	)
	dialogue_panel.add_theme_stylebox_override(
		"panel", UIStyle.panel_box(UIStyle.TEAL, 10.0, alpha)
	)


func _on_accessibility_changed(key: String, _value: Variant) -> void:
	if key == "subtitle_scale" or key == "solid_subtitles":
		apply_accessibility()


## Notifications sit under the clock as a compact card with a category tag,
## so mission, job, police, and economy messages read differently at a glance
## while the exact message text stays available to tests and callers.
func _build_toast() -> void:
	toast_panel = PanelContainer.new()
	toast_panel.name = "ToastPanel"
	toast_panel.anchor_left = 0.5
	toast_panel.anchor_right = 0.5
	toast_panel.anchor_top = 0.0
	toast_panel.anchor_bottom = 0.0
	toast_panel.offset_left = -340.0
	toast_panel.offset_right = 340.0
	toast_panel.offset_top = 82.0
	toast_panel.offset_bottom = 136.0
	toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_style = UIStyle.panel_box(UIStyle.TEAL, 10.0, 0.92)
	toast_panel.add_theme_stylebox_override("panel", _toast_style)
	toast_panel.modulate.a = 0.0
	add_child(toast_panel)

	var toast_box := VBoxContainer.new()
	toast_box.add_theme_constant_override("separation", 1)
	toast_panel.add_child(toast_box)

	toast_tag = Label.new()
	toast_tag.text = "SYSTEM"
	toast_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_tag.add_theme_font_size_override("font_size", 9)
	toast_tag.add_theme_color_override("font_color", Color("#6FE3C1"))
	toast_box.add_child(toast_tag)

	toast_label = Label.new()
	toast_label.text = ""
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast_label.add_theme_font_size_override("font_size", 17)
	toast_label.add_theme_color_override("font_color", Color("#F2F0EA"))
	toast_box.add_child(toast_label)


## Shows a mission line for a few seconds. Calling again replaces the line and
## restarts the hold, so rapid beats never stack two subtitles.
func show_dialogue(speaker: String, text: String, seconds := DIALOGUE_SECONDS) -> void:
	if dialogue_panel == null:
		return
	if _dialogue_tween != null and _dialogue_tween.is_valid():
		_dialogue_tween.kill()
	if dialogue_speaker_label != null:
		dialogue_speaker_label.text = speaker
	if dialogue_text_label != null:
		dialogue_text_label.text = text
	dialogue_panel.modulate.a = 1.0
	dialogue_panel.visible = true
	_dialogue_tween = create_tween()
	_dialogue_tween.tween_interval(maxf(0.5, seconds))
	_dialogue_tween.tween_property(dialogue_panel, "modulate:a", 0.0, 0.35)
	_dialogue_tween.tween_callback(func() -> void: dialogue_panel.visible = false)


func clear_dialogue() -> void:
	if _dialogue_tween != null and _dialogue_tween.is_valid():
		_dialogue_tween.kill()
	if dialogue_panel != null:
		dialogue_panel.modulate.a = 1.0
		dialogue_panel.visible = false


## The side cards are fixed-width, so a full-width toast would slide under the
## objective card on 720p and other short windows. Keep it centred between the
## money/heat stack and the objective card, capped at its designed 680 px.
func fit_toast_width() -> void:
	if toast_panel == null:
		return
	var width := get_viewport().get_visible_rect().size.x
	var half := clampf(width * 0.5 - 388.0, 200.0, 340.0)
	toast_panel.offset_left = -half
	toast_panel.offset_right = half


func toast(message: String) -> void:
	if toast_label == null or toast_panel == null:
		return
	if toast_tween and toast_tween.is_valid():
		toast_tween.kill()

	var category := GameState.infer_category(message)
	if not GameState.notifications.is_empty():
		var latest: Dictionary = GameState.notifications[-1]
		if str(latest.get("message", "")) == message:
			category = str(latest.get("category", category))
	var color := notification_color(category)
	if toast_tag != null:
		toast_tag.text = category
		toast_tag.add_theme_color_override("font_color", color)
	_toast_style = UIStyle.panel_box(color, 10.0, 0.92)
	toast_panel.add_theme_stylebox_override("panel", _toast_style)
	toast_label.text = message
	toast_panel.modulate.a = 1.0
	toast_tween = create_tween()
	toast_tween.tween_interval(2.2)
	toast_tween.tween_property(toast_panel, "modulate:a", 0.0, 0.5)


func notification_color(category: String) -> Color:
	match category:
		GameState.CATEGORY_MISSION:
			return Color("#6FE3C1")
		GameState.CATEGORY_JOB:
			return Color("#F5C451")
		GameState.CATEGORY_CONTACT:
			return Color("#6FE3C1")
		GameState.CATEGORY_STORY:
			return Color("#E8C56B")
		GameState.CATEGORY_POLICE:
			return Color("#FF6B72")
		GameState.CATEGORY_ECONOMY:
			return Color("#8FD3FF")
		_:
			return Color("#B7C4D0")
