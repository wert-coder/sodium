class_name HudInteraction
extends Control
## Bottom-centre interaction prompt and the controls hint beneath it.
## Owns the prompt PromptManager; street furniture, shops, and missions all
## pass through priority arbitration.

const BASE_HINT := (
	"WASD move · Shift run · Alt walk · Space jump/handbrake · F vehicle · E interact · R retry · "
	+ "M map · F5/F9 save/load"
)

var prompt_label: Label
var prompt_manager: PromptManager
var hint_label: Label
var _driving := false


func _init(manager: PromptManager = null) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	prompt_manager = manager if manager != null else PromptManager.new()
	_build()


func _build() -> void:
	prompt_label = Label.new()
	prompt_label.anchor_left = 0.5
	prompt_label.anchor_right = 0.5
	prompt_label.anchor_top = 1.0
	prompt_label.anchor_bottom = 1.0
	prompt_label.offset_left = -300.0
	prompt_label.offset_right = 300.0
	prompt_label.offset_top = -120.0
	prompt_label.offset_bottom = -88.0
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.add_theme_font_size_override("font_size", 20)
	prompt_label.add_theme_color_override("font_color", Color("#6FE3C1"))
	add_child(prompt_label)

	hint_label = Label.new()
	hint_label.text = BASE_HINT
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.add_theme_font_size_override("font_size", 13)
	hint_label.add_theme_color_override("font_color", Color(0.74, 0.80, 0.86, 0.92))

	# The control legend is reference text, not a headline. A dim pill keeps it
	# off the world while still staying legible at 1080p.
	var hint_panel := PanelContainer.new()
	hint_panel.name = "HintPanel"
	hint_panel.anchor_left = 0.5
	hint_panel.anchor_right = 0.5
	hint_panel.anchor_top = 1.0
	hint_panel.anchor_bottom = 1.0
	hint_panel.offset_left = -400.0
	hint_panel.offset_right = 400.0
	hint_panel.offset_top = -62.0
	hint_panel.offset_bottom = -10.0
	hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_panel.add_theme_stylebox_override(
		"panel", UIStyle.panel_box(UIStyle.DIM, 6.0, 0.72)
	)
	hint_panel.add_child(hint_label)
	add_child(hint_panel)


func set_prompt(text: String) -> void:
	if not prompt_manager.set_base(text):
		return
	refresh_prompt()


## A walk-up service, side job, or critical alert uses this while it owns the
## prompt. Higher priority wins; equal priorities keep the most recently
## registered source. Clearing releases only this source's claim.
func set_prompt_override(
	text: String,
	source: Object = null,
	priority: int = PromptManager.PRIORITY_ACTIVITY
) -> void:
	if not prompt_manager.set_override(text, source, priority):
		return
	refresh_prompt()


## True when another system currently owns the interaction prompt. Street
## furniture uses this to stand down near a board, service, or mission marker.
func has_prompt_override(exclude: Object = null) -> bool:
	return prompt_manager.has_override(exclude)


func refresh_prompt() -> void:
	if prompt_label != null:
		prompt_label.text = InputGlyphs.format(prompt_manager.resolve())


func set_driving(value: bool) -> void:
	_driving = value
	refresh_hint()


func refresh_hint() -> void:
	if hint_label != null:
		hint_label.text = InputGlyphs.hud_hint(_driving)
