class_name HudStatus
extends Control
## Top-left wallet, police heat, and story strip. Owns no game state; callers
## push values.

const POLICE_COLORS := [
	Color("#6FE3C1"),
	Color("#F5C451"),
	Color("#F08A3C"),
	Color("#E5484D"),
]
## Okabe-Ito-style tiers for players who cannot separate the teal/amber/red
## ramp. Blue, yellow, orange, and magenta stay distinct for common
## colour-vision deficiencies; the state name remains the primary cue.
const COLORBLIND_POLICE_COLORS := [
	Color("#56B4E9"),
	Color("#F0E442"),
	Color("#E69F00"),
	Color("#CC79A7"),
]

var money_label: Label
var police_panel: PanelContainer
var police_label: Label
var police_detail_label: Label
var police_bar: SegmentedBar
var story_panel: PanelContainer
var story_label: Label
var _police_district := 0
var _police_heat := 0.0
var _police_tier := 0
var _police_style: StyleBoxTexture
var _police_icon: UIStyle.Glyph


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()


func _ready() -> void:
	AccessibilitySettings.changed.connect(_on_accessibility_changed)
	_refresh_police()


func _build() -> void:
	# Wallet card: the number is the one thing the player checks at a glance,
	# so it gets the largest type on screen and its own quiet label.
	var wallet_panel := PanelContainer.new()
	wallet_panel.name = "WalletPanel"
	wallet_panel.position = Vector2(24, 18)
	wallet_panel.size = Vector2(300, 74)
	wallet_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wallet_panel.add_theme_stylebox_override(
		"panel", UIStyle.panel_box(UIStyle.GOLD, 12.0)
	)
	add_child(wallet_panel)

	var wallet_box := VBoxContainer.new()
	wallet_box.add_theme_constant_override("separation", 0)
	wallet_panel.add_child(wallet_box)

	var tag_row := HBoxContainer.new()
	tag_row.add_theme_constant_override("separation", 6)
	wallet_box.add_child(tag_row)

	var wallet_tag := Label.new()
	wallet_tag.text = "SODIUM"
	wallet_tag.add_theme_font_size_override("font_size", 10)
	wallet_tag.add_theme_color_override("font_color", Color("#8B9AA7"))
	tag_row.add_child(wallet_tag)

	var wallet_rule := ColorRect.new()
	wallet_rule.custom_minimum_size = Vector2(1.0, 10.0)
	wallet_rule.color = Color(0.55, 0.62, 0.70, 0.35)
	wallet_rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tag_row.add_child(wallet_rule)

	var cash_icon := UIStyle.Glyph.new()
	cash_icon.kind = UIStyle.Glyph.Kind.CASH
	cash_icon.color = UIStyle.GOLD
	cash_icon.custom_minimum_size = Vector2(12.0, 12.0)
	cash_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tag_row.add_child(cash_icon)

	var cash_tag := Label.new()
	cash_tag.text = "CASH"
	cash_tag.add_theme_font_size_override("font_size", 10)
	cash_tag.add_theme_color_override("font_color", Color("#8B9AA7"))
	tag_row.add_child(cash_tag)

	money_label = Label.new()
	money_label.text = "$0"
	money_label.add_theme_font_size_override("font_size", 34)
	money_label.add_theme_color_override("font_color", Color("#F5C451"))
	wallet_box.add_child(money_label)

	police_panel = PanelContainer.new()
	police_panel.name = "PolicePanel"
	police_panel.position = Vector2(24, 104)
	police_panel.size = Vector2(300, 96)
	police_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_police_style = UIStyle.panel_box(UIStyle.TEAL, 12.0)
	police_panel.add_theme_stylebox_override("panel", _police_style)
	add_child(police_panel)

	var police_box := VBoxContainer.new()
	police_box.add_theme_constant_override("separation", 5)
	police_panel.add_child(police_box)

	var police_head := HBoxContainer.new()
	police_head.add_theme_constant_override("separation", 7)
	police_box.add_child(police_head)

	_police_icon = UIStyle.Glyph.new()
	_police_icon.kind = UIStyle.Glyph.Kind.HEAT
	_police_icon.color = UIStyle.TEAL
	_police_icon.custom_minimum_size = Vector2(15.0, 15.0)
	_police_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	police_head.add_child(_police_icon)

	police_label = Label.new()
	police_label.text = "DOWNTOWN · CALM"
	police_label.add_theme_font_size_override("font_size", 16)
	police_label.add_theme_color_override("font_color", Color("#6FE3C1"))
	police_head.add_child(police_label)

	police_bar = SegmentedBar.new()
	police_bar.name = "HeatBar"
	police_bar.custom_minimum_size = Vector2(0.0, 11.0)
	police_bar.max_value = 100.0
	police_bar.value = 0.0
	police_bar.segments = 10
	police_bar.fill_color = UIStyle.TEAL
	police_box.add_child(police_bar)

	police_detail_label = Label.new()
	police_detail_label.text = "0 / 100 HEAT"
	police_detail_label.add_theme_font_size_override("font_size", 11)
	police_detail_label.add_theme_color_override("font_color", Color("#9AA3B2"))
	police_box.add_child(police_detail_label)

	# Story act/chapter strip below the heat panel. StoryDirector owns the
	# text; the HUD only presents it so the live act is readable at a glance.
	story_panel = PanelContainer.new()
	story_panel.name = "StoryPanel"
	story_panel.position = Vector2(24, 210)
	story_panel.size = Vector2(300, 36)
	story_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	story_panel.add_theme_stylebox_override(
		"panel", UIStyle.panel_box(UIStyle.GOLD, 8.0, 0.86)
	)
	story_panel.visible = false
	add_child(story_panel)

	story_label = Label.new()
	story_label.name = "StoryLabel"
	story_label.text = ""
	story_label.clip_text = true
	story_label.add_theme_font_size_override("font_size", 10)
	story_label.add_theme_color_override("font_color", Color("#F5C451"))
	story_panel.add_child(story_label)


func set_money(amount: int) -> void:
	if money_label:
		money_label.text = "$%d" % amount


## Switches the police readout to the district the player is standing in.
func set_police_district(district: int) -> void:
	_police_district = clampi(district, 0, PoliceDirector.DISTRICT_NAMES.size() - 1)
	_refresh_police()


## Heat is per district, so updates for other districts are ignored until the
## player crosses a boundary.
func set_police_heat(district: int, value: float, tier: int) -> void:
	if district != _police_district:
		return
	_police_heat = clampf(value, 0.0, 100.0)
	_police_tier = clampi(tier, 0, 3)
	_refresh_police()


## Active colour ramp for the given heat tier. Tests and the HUD palette both
## use this so the default and colour-blind ramps cannot drift apart.
func police_color(tier: int) -> Color:
	var palette := (
		COLORBLIND_POLICE_COLORS if AccessibilitySettings.is_colorblind_cues()
		else POLICE_COLORS
	)
	return palette[clampi(tier, 0, palette.size() - 1)]


func _on_accessibility_changed(key: String, _value: Variant) -> void:
	if key == "colorblind_cues":
		_refresh_police()


func _refresh_police() -> void:
	if police_label == null:
		return
	var color := police_color(_police_tier)
	police_label.text = "%s · %s" % [
		PoliceDirector.district_name(_police_district),
		PoliceDirector.state_name(_police_tier),
	]
	police_label.add_theme_color_override("font_color", color)
	police_detail_label.text = "%d / 100 HEAT" % roundi(_police_heat)
	police_bar.value = _police_heat
	police_bar.fill_color = color
	if _police_icon != null:
		_police_icon.color = color
	police_bar.set_hot(_police_tier >= 2)
	var accent_style := UIStyle.panel_box(color, 12.0)
	if _police_style != accent_style:
		_police_style = accent_style
		police_panel.add_theme_stylebox_override("panel", _police_style)


## Story act/chapter strip under the heat panel. Empty hides the strip.
func set_story_line(text: String) -> void:
	if story_label == null:
		return
	story_label.text = text
	if story_panel != null:
		story_panel.visible = not text.is_empty()
