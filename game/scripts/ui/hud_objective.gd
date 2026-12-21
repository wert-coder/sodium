class_name HudObjective
extends Control
## Top-right objective card. Owns its PromptManager so priority arbitration
## lives with the text it controls; the HUD facade forwards public calls.

var objective_label: Label
var objective_manager: PromptManager


func _init(manager: PromptManager = null) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	objective_manager = manager if manager != null else PromptManager.new()
	_build()


func _build() -> void:
	var objective_panel := PanelContainer.new()
	objective_panel.anchor_left = 1.0
	objective_panel.anchor_right = 1.0
	objective_panel.offset_left = -364.0
	objective_panel.offset_right = -24.0
	objective_panel.offset_top = 20.0
	objective_panel.offset_bottom = 142.0
	objective_panel.add_theme_stylebox_override(
		"panel", UIStyle.panel_box(UIStyle.TEAL, 14.0)
	)
	add_child(objective_panel)

	var objective_box := VBoxContainer.new()
	objective_box.add_theme_constant_override("separation", 4)
	objective_panel.add_child(objective_box)

	var objective_head := HBoxContainer.new()
	objective_head.add_theme_constant_override("separation", 6)
	objective_box.add_child(objective_head)

	var objective_icon := UIStyle.Glyph.new()
	objective_icon.kind = UIStyle.Glyph.Kind.MISSION
	objective_icon.color = UIStyle.TEAL
	objective_icon.custom_minimum_size = Vector2(12.0, 12.0)
	objective_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	objective_head.add_child(objective_icon)

	var objective_tag := Label.new()
	objective_tag.text = "OBJECTIVE"
	objective_tag.add_theme_font_size_override("font_size", 10)
	objective_tag.add_theme_color_override("font_color", Color("#6FE3C1"))
	objective_head.add_child(objective_tag)

	objective_label = Label.new()
	objective_label.text = "First Job"
	objective_manager.set_base("First Job")
	objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective_label.add_theme_font_size_override("font_size", 19)
	objective_label.add_theme_color_override("font_color", Color("#F2F0EA"))
	objective_box.add_child(objective_label)


func set_objective(text: String) -> void:
	if not objective_manager.set_base(text):
		return
	refresh()


## A side job or a critical failure uses this while it owns the objective.
## Higher priority wins; equal priorities keep the most recently registered
## source. Clearing releases only this source's claim.
func set_objective_override(
	text: String,
	source: Object = null,
	priority: int = PromptManager.PRIORITY_ACTIVITY
) -> void:
	if not objective_manager.set_override(text, source, priority):
		return
	refresh()


func has_objective_override(exclude: Object = null) -> bool:
	return objective_manager.has_override(exclude)


## Re-formats the winning raw line through the active input glyphs.
func refresh() -> void:
	if objective_label != null:
		objective_label.text = InputGlyphs.format(objective_manager.resolve())
