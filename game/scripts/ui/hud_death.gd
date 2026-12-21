class_name HudDeath
extends Control
## Full-screen death/arrest feedback. Display-only: it never captures input,
## so the pause menu and map keep working while the player is knocked out.

const DEFAULT_RESPAWN_HINT := "You wake up at the safehouse"

var death_overlay: Control
var death_title_label: Label
var death_detail_label: Label
var death_hint_label: Label
var _death_tween: Tween


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	death_overlay = Control.new()
	death_overlay.name = "DeathOverlay"
	death_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	death_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	death_overlay.visible = false
	add_child(death_overlay)

	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.02, 0.012, 0.018, 0.78)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	death_overlay.add_child(shade)

	var center := VBoxContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_theme_constant_override("separation", 10)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	death_overlay.add_child(center)

	death_title_label = Label.new()
	death_title_label.text = "KNOCKED OUT"
	death_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	death_title_label.add_theme_font_size_override("font_size", 56)
	death_title_label.add_theme_color_override("font_color", UIStyle.DANGER)
	death_title_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	death_title_label.add_theme_constant_override("shadow_offset_x", 2)
	death_title_label.add_theme_constant_override("shadow_offset_y", 3)
	center.add_child(death_title_label)

	death_detail_label = Label.new()
	death_detail_label.text = ""
	death_detail_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	death_detail_label.add_theme_font_size_override("font_size", 20)
	death_detail_label.add_theme_color_override("font_color", Color("#F2F0EA"))
	center.add_child(death_detail_label)

	var respawn_hint := Label.new()
	respawn_hint.text = DEFAULT_RESPAWN_HINT
	respawn_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	respawn_hint.add_theme_font_size_override("font_size", 13)
	respawn_hint.add_theme_color_override("font_color", Color("#9AA3B2"))
	center.add_child(respawn_hint)
	death_hint_label = respawn_hint


## Fades in the death/busted screen. `detail` is the medical bill or a short
## reason; `hint` replaces the respawn line when the outcome differs from a
## knockout (an arrest returns you to the safehouse instead of waking you up).
func show_death(title: String, detail := "", hint := DEFAULT_RESPAWN_HINT) -> void:
	if death_overlay == null:
		return
	death_title_label.text = title
	death_detail_label.text = detail
	death_detail_label.visible = not detail.is_empty()
	if death_hint_label != null:
		death_hint_label.text = hint
	death_overlay.visible = true
	death_overlay.modulate.a = 0.0
	if _death_tween and _death_tween.is_valid():
		_death_tween.kill()
	_death_tween = create_tween()
	_death_tween.tween_property(death_overlay, "modulate:a", 1.0, 0.45)


## Fades the death screen out and hides it once fully transparent.
func hide_death() -> void:
	if death_overlay == null or not death_overlay.visible:
		return
	if _death_tween and _death_tween.is_valid():
		_death_tween.kill()
	_death_tween = create_tween()
	_death_tween.tween_property(death_overlay, "modulate:a", 0.0, 0.35)
	_death_tween.tween_callback(func() -> void: death_overlay.visible = false)
