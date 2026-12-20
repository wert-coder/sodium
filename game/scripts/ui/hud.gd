class_name HUD
extends CanvasLayer
## Slice HUD, built in code for fast iteration.
## Displays money, health, objective, prompts, speed, and toasts. Owns no game state.

var money_label: Label
var objective_label: Label
var prompt_label: Label
var speed_label: Label
var vehicle_condition_label: Label
var radio_label: Label
var story_panel: PanelContainer = null
var story_label: Label = null
var weapon_panel: Control
var weapon_label: Label
var ammo_label: Label
var health_bar: SegmentedBar
var health_value_label: Label
var vitals_panel: PanelContainer
var clock_panel: PanelContainer
var clock_label: Label
var weather_label: Label
var view_label: Label
var condition_label: Label
var target_panel: Control
var target_name_label: Label
var target_bar: SegmentedBar
var crosshair: ColorRect
var _crosshair_dot: ColorRect = null
var _crosshair_ticks: Array[ColorRect] = []
var hitmarker: Control
var toast_label: Label
var _toast_panel: PanelContainer = null
var _toast_tag: Label = null
var _toast_style: StyleBoxTexture = null
## Mission dialogue is a transient subtitle card, separate from the toast feed.
## It sits above the interact prompt and never captures input.
var dialogue_panel: PanelContainer = null
var dialogue_speaker_label: Label = null
var dialogue_text_label: Label = null
var _dialogue_tween: Tween = null
const DIALOGUE_SECONDS := 5.5
var hint_label: Label
var _driving := false
var police_panel: PanelContainer
var police_label: Label
var police_detail_label: Label
var police_bar: SegmentedBar
var damage_overlay: ColorRect
var death_overlay: Control
var death_title_label: Label
var death_detail_label: Label
var death_hint_label: Label
var toast_tween: Tween
var _death_tween: Tween
var _hitmarker_tween: Tween
var _hitmarker_lines: Array[Line2D] = []
var _objective_raw := ""
var _objective_overrides: Dictionary = {}
var _prompt_raw := ""
var _prompt_overrides: Dictionary = {}
var _target_timer := 0.0
var _hit_flash := 0.0
var _damage_flash := 0.0
var _damage_flash_color := Color(0.72, 0.06, 0.06)
var _vehicle_condition := 100.0
var _vehicle_zone := ""
var _vehicle_state := ""
var _vehicle_name := ""
var _vehicle_flash := 0.0
var _crosshair_color := Color(1, 1, 1, 0.55)
var _police_district := 0
var _police_heat := 0.0
var _police_tier := 0
var _police_style: StyleBoxTexture
var _police_icon: UIStyle.Glyph = null
var _clock_icon: UIStyle.Glyph = null
var _weapon_name := "Pistol"
var _magazine := 12
var _reserve := 48
var _weapon_visible := false
var _aiming := false
var _reloading := false
var _firearm_spread := -1.0

const ACCENT_COLOR := Color("#F5C451")
const DANGER_COLOR := Color("#E5484D")
const DEFAULT_RESPAWN_HINT := "You wake up at the safehouse"
const POLICE_COLORS := [
	Color("#6FE3C1"),
	Color("#F5C451"),
	Color("#F08A3C"),
	Color("#E5484D"),
]
const TARGET_HIDE_SECONDS := 3.0
const HIT_FLASH_SECONDS := 0.12
const DAMAGE_FLASH_SECONDS := 0.3


func _ready() -> void:
	layer = 10
	add_to_group("hud")
	_build_ui()
	InputGlyphs.device_changed.connect(_on_device_changed)
	GameState.money_changed.connect(_on_money_changed)
	GameState.toast.connect(toast)
	Radio.track_changed.connect(_on_radio_changed)
	Radio.power_changed.connect(_on_radio_power_changed)
	Radio.station_changed.connect(_on_radio_station_changed)
	get_viewport().size_changed.connect(_fit_toast_width)
	_on_money_changed(GameState.money)
	set_health(100.0)
	set_speed(0.0)
	_apply_text()
	_refresh_hint()
	_sync_crosshair()


func _build_ui() -> void:
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	damage_overlay = ColorRect.new()
	damage_overlay.name = "DamageOverlay"
	damage_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	damage_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	damage_overlay.color = Color(0.72, 0.06, 0.06, 0.0)
	root.add_child(damage_overlay)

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
	root.add_child(wallet_panel)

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
	root.add_child(police_panel)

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
	root.add_child(story_panel)

	story_label = Label.new()
	story_label.name = "StoryLabel"
	story_label.text = ""
	story_label.clip_text = true
	story_label.add_theme_font_size_override("font_size", 10)
	story_label.add_theme_color_override("font_color", Color("#F5C451"))
	story_panel.add_child(story_label)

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
	root.add_child(objective_panel)

	# Time and weather sit at the top centre, where they are readable without
	# competing with money/heat on the left or the tracked job on the right.
	clock_panel = PanelContainer.new()
	clock_panel.name = "ClockPanel"
	clock_panel.anchor_left = 0.5
	clock_panel.anchor_right = 0.5
	clock_panel.offset_left = -112.0
	clock_panel.offset_right = 112.0
	clock_panel.offset_top = 16.0
	clock_panel.offset_bottom = 74.0
	clock_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clock_panel.add_theme_stylebox_override(
		"panel", UIStyle.panel_box(UIStyle.BLUE, 8.0, 0.78)
	)
	root.add_child(clock_panel)

	var clock_box := VBoxContainer.new()
	clock_box.add_theme_constant_override("separation", 0)
	clock_panel.add_child(clock_box)

	var clock_row := HBoxContainer.new()
	clock_row.alignment = BoxContainer.ALIGNMENT_CENTER
	clock_row.add_theme_constant_override("separation", 6)
	clock_box.add_child(clock_row)

	_clock_icon = UIStyle.Glyph.new()
	_clock_icon.kind = UIStyle.Glyph.Kind.MOON
	_clock_icon.color = UIStyle.BLUE
	_clock_icon.custom_minimum_size = Vector2(16.0, 16.0)
	_clock_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	clock_row.add_child(_clock_icon)

	clock_label = Label.new()
	clock_label.text = "21:30"
	clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clock_label.add_theme_font_size_override("font_size", 24)
	clock_label.add_theme_color_override("font_color", Color("#E8EDF4"))
	clock_row.add_child(clock_label)

	weather_label = Label.new()
	weather_label.text = "CLEAR"
	weather_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	weather_label.add_theme_font_size_override("font_size", 11)
	weather_label.add_theme_color_override("font_color", Color("#F2C879"))
	clock_box.add_child(weather_label)

	view_label = Label.new()
	view_label.name = "ViewLabel"
	view_label.text = "THIRD PERSON"
	view_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	view_label.add_theme_font_size_override("font_size", 10)
	view_label.add_theme_color_override("font_color", Color("#8B9AA7"))
	clock_box.add_child(view_label)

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
	_objective_raw = "First Job"
	objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective_label.add_theme_font_size_override("font_size", 19)
	objective_label.add_theme_color_override("font_color", Color("#F2F0EA"))
	objective_box.add_child(objective_label)

	_build_vitals(root)


	target_panel = Control.new()
	target_panel.anchor_left = 0.5
	target_panel.anchor_right = 0.5
	target_panel.anchor_top = 1.0
	target_panel.anchor_bottom = 1.0
	target_panel.offset_left = -220.0
	target_panel.offset_right = 220.0
	target_panel.offset_top = -260.0
	target_panel.offset_bottom = -212.0
	target_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	target_panel.visible = false
	root.add_child(target_panel)

	# The name and health strip need their own card: over a bright storefront
	# the old bare text disappeared into the world.
	var target_back := Panel.new()
	target_back.name = "TargetBack"
	target_back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	target_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	target_back.add_theme_stylebox_override(
		"panel", UIStyle.panel_box(DANGER_COLOR, 10.0, 0.92)
	)
	target_panel.add_child(target_back)

	target_name_label = Label.new()
	target_name_label.position = Vector2(0, 3)
	target_name_label.size = Vector2(440, 24)
	target_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	target_name_label.add_theme_font_size_override("font_size", 18)
	target_name_label.add_theme_color_override("font_color", ACCENT_COLOR)
	target_panel.add_child(target_name_label)

	target_bar = SegmentedBar.new()
	target_bar.name = "TargetBar"
	target_bar.position = Vector2(14, 31)
	target_bar.size = Vector2(412, 11)
	target_bar.max_value = 100.0
	target_bar.value = 100.0
	target_bar.segments = 10
	target_bar.fill_color = DANGER_COLOR
	target_panel.add_child(target_bar)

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
	root.add_child(prompt_label)

	hint_label = Label.new()
	hint_label.text = (
		"WASD move · Shift run · Alt walk · Space jump/handbrake · F vehicle · E interact · R retry · "
		+ "M map · F5/F9 save/load"
	)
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
	root.add_child(hint_panel)

	_build_dialogue(root)

	speed_label = Label.new()
	speed_label.anchor_left = 1.0
	speed_label.anchor_right = 1.0
	speed_label.anchor_top = 1.0
	speed_label.anchor_bottom = 1.0
	speed_label.offset_left = -220.0
	speed_label.offset_right = -24.0
	speed_label.offset_top = -56.0
	speed_label.offset_bottom = -20.0
	speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	speed_label.add_theme_font_size_override("font_size", 26)
	speed_label.add_theme_color_override("font_color", Color("#7CC7FF"))
	root.add_child(speed_label)

	vehicle_condition_label = Label.new()
	vehicle_condition_label.name = "VehicleConditionLabel"
	vehicle_condition_label.anchor_left = 1.0
	vehicle_condition_label.anchor_right = 1.0
	vehicle_condition_label.anchor_top = 1.0
	vehicle_condition_label.anchor_bottom = 1.0
	vehicle_condition_label.offset_left = -300.0
	vehicle_condition_label.offset_right = -24.0
	vehicle_condition_label.offset_top = -84.0
	vehicle_condition_label.offset_bottom = -58.0
	vehicle_condition_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	vehicle_condition_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	vehicle_condition_label.add_theme_font_size_override("font_size", 14)
	vehicle_condition_label.add_theme_color_override("font_color", Color("#8FB8C9"))
	vehicle_condition_label.visible = false
	root.add_child(vehicle_condition_label)

	# A dim one-line stereo readout sits above the body strip while driving.
	# It is the only radio UI: no marker, no extra panel, and it disappears the
	# moment the player steps out.
	radio_label = Label.new()
	radio_label.name = "RadioLabel"
	radio_label.anchor_left = 1.0
	radio_label.anchor_right = 1.0
	radio_label.anchor_top = 1.0
	radio_label.anchor_bottom = 1.0
	radio_label.offset_left = -360.0
	radio_label.offset_right = -24.0
	radio_label.offset_top = -112.0
	radio_label.offset_bottom = -86.0
	radio_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	radio_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	radio_label.add_theme_font_size_override("font_size", 13)
	radio_label.add_theme_color_override("font_color", Color("#8FB8C9"))
	radio_label.visible = false
	root.add_child(radio_label)

	weapon_panel = PanelContainer.new()
	weapon_panel.anchor_left = 1.0
	weapon_panel.anchor_right = 1.0
	weapon_panel.anchor_top = 1.0
	weapon_panel.anchor_bottom = 1.0
	weapon_panel.offset_left = -252.0
	weapon_panel.offset_right = -24.0
	weapon_panel.offset_top = -162.0
	weapon_panel.offset_bottom = -100.0
	weapon_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	weapon_panel.add_theme_stylebox_override(
		"panel", UIStyle.panel_box(UIStyle.TEAL, 10.0)
	)
	weapon_panel.visible = false
	root.add_child(weapon_panel)

	var weapon_box := VBoxContainer.new()
	weapon_box.add_theme_constant_override("separation", 0)
	weapon_panel.add_child(weapon_box)

	var weapon_head := HBoxContainer.new()
	weapon_head.add_theme_constant_override("separation", 5)
	weapon_box.add_child(weapon_head)

	var weapon_icon := UIStyle.Glyph.new()
	weapon_icon.kind = UIStyle.Glyph.Kind.AMMO
	weapon_icon.color = UIStyle.GOLD
	weapon_icon.custom_minimum_size = Vector2(11.0, 11.0)
	weapon_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	weapon_head.add_child(weapon_icon)

	weapon_label = Label.new()
	weapon_label.text = "PISTOL"
	weapon_label.add_theme_font_size_override("font_size", 13)
	weapon_label.add_theme_color_override("font_color", Color("#9AA3B2"))
	weapon_head.add_child(weapon_label)

	ammo_label = Label.new()
	ammo_label.text = "12 / 48"
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_label.add_theme_font_size_override("font_size", 26)
	ammo_label.add_theme_color_override("font_color", Color("#F2F0EA"))
	weapon_box.add_child(ammo_label)

	# Notifications sit under the clock as a compact card with a category tag,
	# so mission, job, police, and economy messages read differently at a glance
	# while the exact message text stays available to tests and callers.
	_toast_panel = PanelContainer.new()
	_toast_panel.name = "ToastPanel"
	_toast_panel.anchor_left = 0.5
	_toast_panel.anchor_right = 0.5
	_toast_panel.anchor_top = 0.0
	_toast_panel.anchor_bottom = 0.0
	_toast_panel.offset_left = -340.0
	_toast_panel.offset_right = 340.0
	_toast_panel.offset_top = 82.0
	_toast_panel.offset_bottom = 136.0
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_style = UIStyle.panel_box(UIStyle.TEAL, 10.0, 0.92)
	_toast_panel.add_theme_stylebox_override("panel", _toast_style)
	_toast_panel.modulate.a = 0.0
	root.add_child(_toast_panel)
	_fit_toast_width()

	var toast_box := VBoxContainer.new()
	toast_box.add_theme_constant_override("separation", 1)
	_toast_panel.add_child(toast_box)

	_toast_tag = Label.new()
	_toast_tag.text = "SYSTEM"
	_toast_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_tag.add_theme_font_size_override("font_size", 9)
	_toast_tag.add_theme_color_override("font_color", Color("#6FE3C1"))
	toast_box.add_child(_toast_tag)

	toast_label = Label.new()
	toast_label.text = ""
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast_label.add_theme_font_size_override("font_size", 17)
	toast_label.add_theme_color_override("font_color", Color("#F2F0EA"))
	toast_box.add_child(toast_label)

	# The named crosshair rect is a transparent layout proxy: tests and the
	# firearm read its spread from the offsets, while the visible reticle is
	# drawn by a centre dot and four ticks.
	crosshair = ColorRect.new()
	crosshair.anchor_left = 0.5
	crosshair.anchor_right = 0.5
	crosshair.anchor_top = 0.5
	crosshair.anchor_bottom = 0.5
	crosshair.offset_left = -2.0
	crosshair.offset_right = 2.0
	crosshair.offset_top = -2.0
	crosshair.offset_bottom = 2.0
	crosshair.color = Color(0.0, 0.0, 0.0, 0.0)
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(crosshair)

	_crosshair_dot = ColorRect.new()
	_crosshair_dot.name = "CrosshairDot"
	_crosshair_dot.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair_dot.offset_left = -2.0
	_crosshair_dot.offset_right = 2.0
	_crosshair_dot.offset_top = -2.0
	_crosshair_dot.offset_bottom = 2.0
	_crosshair_dot.color = _crosshair_color
	_crosshair_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_crosshair_dot)

	for index in 4:
		var tick := ColorRect.new()
		tick.name = "CrosshairTick%d" % index
		tick.set_anchors_preset(Control.PRESET_CENTER)
		tick.color = _crosshair_color
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(tick)
		_crosshair_ticks.append(tick)

	_build_hitmarker(root)
	_build_death_overlay(root)


## A speaker tag and one line of dialogue above the interact prompt. The band
## stays narrow enough to clear the wallet/heat stack and the objective card at
## 720p, and fades out on its own so it never blocks play.
func _build_dialogue(root: Control) -> void:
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
	dialogue_panel.offset_top = -204.0
	dialogue_panel.offset_bottom = -124.0
	dialogue_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dialogue_panel.add_theme_stylebox_override(
		"panel", UIStyle.panel_box(UIStyle.TEAL, 10.0, 0.93)
	)
	dialogue_panel.visible = false
	root.add_child(dialogue_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	dialogue_panel.add_child(box)

	dialogue_speaker_label = Label.new()
	dialogue_speaker_label.name = "DialogueSpeaker"
	dialogue_speaker_label.text = ""
	dialogue_speaker_label.add_theme_font_size_override("font_size", 10)
	dialogue_speaker_label.add_theme_color_override("font_color", Color("#6FE3C1"))
	box.add_child(dialogue_speaker_label)

	dialogue_text_label = Label.new()
	dialogue_text_label.name = "DialogueText"
	dialogue_text_label.text = ""
	dialogue_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialogue_text_label.add_theme_font_size_override("font_size", 17)
	dialogue_text_label.add_theme_color_override("font_color", Color("#F2F0EA"))
	box.add_child(dialogue_text_label)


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


## Four diagonal ticks around the reticle. Body hits are pale and quick;
## headshots are larger, red, and hold slightly longer.
func _build_hitmarker(root: Control) -> void:
	hitmarker = Control.new()
	hitmarker.name = "Hitmarker"
	hitmarker.set_anchors_preset(Control.PRESET_CENTER)
	hitmarker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hitmarker.visible = false
	root.add_child(hitmarker)
	for direction in [
		Vector2(-1.0, -1.0),
		Vector2(1.0, -1.0),
		Vector2(-1.0, 1.0),
		Vector2(1.0, 1.0),
	]:
		var tick := Line2D.new()
		tick.name = "Tick"
		tick.width = 2.0
		tick.antialiased = true
		tick.default_color = Color.WHITE
		tick.points = PackedVector2Array([direction * 5.0, direction * 12.0])
		hitmarker.add_child(tick)
		_hitmarker_lines.append(tick)


## Full-screen death feedback. Display-only: it never captures input, so the
## pause menu and map keep working while the player is knocked out.
func _build_death_overlay(root: Control) -> void:
	death_overlay = Control.new()
	death_overlay.name = "DeathOverlay"
	death_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	death_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	death_overlay.visible = false
	root.add_child(death_overlay)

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
	death_title_label.add_theme_color_override("font_color", DANGER_COLOR)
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


func _on_money_changed(amount: int) -> void:
	if money_label:
		money_label.text = "$%d" % amount


func _process(delta: float) -> void:
	if _target_timer > 0.0:
		_target_timer -= delta
		if _target_timer <= 0.0 and target_panel:
			target_panel.visible = false
	if _hit_flash > 0.0:
		_hit_flash -= delta
		if _hit_flash <= 0.0:
			_sync_crosshair()
	if _damage_flash > 0.0:
		_damage_flash = maxf(0.0, _damage_flash - delta)
		if damage_overlay:
			var flash_color := _damage_flash_color
			flash_color.a = 0.18 * (_damage_flash / DAMAGE_FLASH_SECONDS)
			damage_overlay.color = flash_color
	if _vehicle_flash > 0.0:
		_vehicle_flash = maxf(0.0, _vehicle_flash - delta)
		if _vehicle_flash <= 0.0:
			set_vehicle_condition(
				_vehicle_condition, _vehicle_zone, _vehicle_state, _vehicle_name
			)


## Bottom-left body readout. The named bars and condition label stay public so
## combat, movement, and the test suites keep their existing contract; the
## presentation around them is rebuilt as one compact dashboard.
func _build_vitals(root: Control) -> void:
	vitals_panel = PanelContainer.new()
	vitals_panel.name = "VitalsPanel"
	vitals_panel.anchor_left = 0.0
	vitals_panel.anchor_right = 0.0
	vitals_panel.anchor_top = 1.0
	vitals_panel.anchor_bottom = 1.0
	vitals_panel.offset_left = 24.0
	vitals_panel.offset_right = 344.0
	vitals_panel.offset_top = -166.0
	vitals_panel.offset_bottom = -68.0
	vitals_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vitals_panel.add_theme_stylebox_override(
		"panel", UIStyle.panel_box(UIStyle.TEAL, 12.0)
	)
	root.add_child(vitals_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	vitals_panel.add_child(box)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 7)
	box.add_child(header)

	var icon := VitalsIcon.new()
	icon.kind = "health"
	icon.color = DANGER_COLOR
	icon.custom_minimum_size = Vector2(14.0, 14.0)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(icon)

	var title := Label.new()
	title.text = "VITALS"
	title.add_theme_font_size_override("font_size", 11)
	title.add_theme_color_override("font_color", Color("#8B9CA8"))
	header.add_child(title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	condition_label = Label.new()
	condition_label.name = "ConditionLabel"
	condition_label.text = "STEADY"
	condition_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	condition_label.add_theme_font_size_override("font_size", 10)
	condition_label.add_theme_color_override("font_color", Color("#8FA5A0"))
	header.add_child(condition_label)

	var health_row := HBoxContainer.new()
	health_row.add_theme_constant_override("separation", 8)
	box.add_child(health_row)

	var health_tag := _vitals_tag("HP", DANGER_COLOR)
	health_row.add_child(health_tag)

	health_bar = SegmentedBar.new()
	health_bar.name = "HealthBar"
	health_bar.max_value = 100.0
	health_bar.value = 100.0
	health_bar.segments = 10
	health_bar.fill_color = UIStyle.TEAL
	health_bar.custom_minimum_size = Vector2(0.0, 14.0)
	health_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	health_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	health_row.add_child(health_bar)

	health_value_label = Label.new()
	health_value_label.text = "100"
	health_value_label.custom_minimum_size = Vector2(42.0, 0.0)
	health_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	health_value_label.add_theme_font_size_override("font_size", 14)
	health_value_label.add_theme_color_override("font_color", Color("#D8E2E8"))
	health_row.add_child(health_value_label)


func _vitals_tag(text: String, color: Color) -> Label:
	var tag := Label.new()
	tag.text = text
	tag.custom_minimum_size = Vector2(20.0, 0.0)
	tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tag.add_theme_font_size_override("font_size", 10)
	tag.add_theme_color_override("font_color", Color(color.r, color.g, color.b, 0.82))
	return tag


class VitalsIcon extends Control:
	var kind := "health"
	var color := Color.WHITE

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var center := size * 0.5
		if kind == "health":
			var lobe := color
			lobe.a *= 0.92
			draw_circle(center + Vector2(-3.0, -2.2), 3.8, lobe)
			draw_circle(center + Vector2(3.0, -2.2), 3.8, lobe)
			draw_colored_polygon(PackedVector2Array([
				center + Vector2(-6.9, 0.2),
				center + Vector2(6.9, 0.2),
				center + Vector2(0.0, 7.0),
			]), color)
		else:
			draw_colored_polygon(PackedVector2Array([
				center + Vector2(-1.5, -7.0),
				center + Vector2(4.8, -7.0),
				center + Vector2(-1.0, 0.2),
				center + Vector2(3.8, 0.2),
				center + Vector2(-4.8, 7.0),
				center + Vector2(-0.6, 1.1),
				center + Vector2(-4.2, 1.1),
			]), color)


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


func _refresh_police() -> void:
	if police_label == null:
		return
	var color: Color = POLICE_COLORS[_police_tier]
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


## Red screen edge when police fire lands on the player.
func flash_damage() -> void:
	_damage_flash = DAMAGE_FLASH_SECONDS
	_damage_flash_color = Color(0.72, 0.06, 0.06)
	if damage_overlay:
		damage_overlay.color = Color(_damage_flash_color, 0.18)


## Shows a defeated-target health strip for a few seconds after a melee hit.
func show_target(target_name: String, current: float, maximum: float) -> void:
	if target_panel == null:
		return
	target_panel.visible = true
	target_name_label.text = target_name
	target_bar.max_value = maxf(maximum, 1.0)
	target_bar.value = clampf(current, 0.0, maximum)
	_target_timer = TARGET_HIDE_SECONDS


func flash_hit() -> void:
	_hit_flash = HIT_FLASH_SECONDS
	_tint_crosshair(ACCENT_COLOR)
	_show_hitmarker(false)


## Stronger, red hit marker for a headshot.
func flash_headshot() -> void:
	_hit_flash = HIT_FLASH_SECONDS * 1.5
	_tint_crosshair(DANGER_COLOR)
	_show_hitmarker(true)


func _show_hitmarker(headshot: bool) -> void:
	if hitmarker == null:
		return
	if _hitmarker_tween != null and _hitmarker_tween.is_valid():
		_hitmarker_tween.kill()
	var color := DANGER_COLOR if headshot else Color(0.92, 0.98, 1.0)
	for tick in _hitmarker_lines:
		tick.default_color = color
		tick.width = 2.8 if headshot else 2.0
	hitmarker.visible = true
	hitmarker.modulate = Color(1, 1, 1, 1)
	hitmarker.scale = Vector2.ONE * (1.45 if headshot else 1.2)
	_hitmarker_tween = create_tween()
	_hitmarker_tween.set_parallel(true)
	_hitmarker_tween.tween_property(hitmarker, "scale", Vector2.ONE, 0.12)
	_hitmarker_tween.tween_property(
		hitmarker,
		"modulate:a",
		0.0,
		0.24 if headshot else 0.2
	)
	_hitmarker_tween.chain().tween_callback(func() -> void: hitmarker.visible = false)


func set_weapon_name(weapon_name: String) -> void:
	_weapon_name = weapon_name
	if weapon_label:
		weapon_label.text = weapon_name.to_upper()


## Shows or hides the ammo panel and tightens the reticle while a gun is out.
func set_weapon_visible(visible: bool) -> void:
	_weapon_visible = visible
	if weapon_panel:
		weapon_panel.visible = visible
	_sync_crosshair()


func set_ammo(magazine: int, reserve: int) -> void:
	_magazine = magazine
	_reserve = reserve
	_refresh_ammo_text()


func set_aiming(aiming: bool) -> void:
	_aiming = aiming
	_sync_crosshair()


## Live cone radius from the firearm (radians). The reticle grows as the
## player moves or fires quickly and tightens when they stop and aim.
func set_firearm_spread(spread: float) -> void:
	if absf(spread - _firearm_spread) < 0.0004:
		return
	_firearm_spread = spread
	_sync_crosshair()


func set_reloading(reloading: bool) -> void:
	_reloading = reloading
	_refresh_ammo_text()


func _refresh_ammo_text() -> void:
	if ammo_label == null:
		return
	if _reloading:
		ammo_label.text = "RELOADING"
	else:
		ammo_label.text = "%d / %d" % [_magazine, _reserve]


func _sync_crosshair() -> void:
	var spread := 2.0
	if _weapon_visible:
		_crosshair_color = Color(0.45, 0.95, 0.85, 0.9) if _aiming else Color(1, 1, 1, 0.72)
		spread = 2.5 if _aiming else 5.0
		if _firearm_spread >= 0.0:
			spread = clampf(2.0 + _firearm_spread / 0.06 * 6.0, 2.0, 9.0)
	else:
		_crosshair_color = Color(1, 1, 1, 0.55)
	if crosshair:
		crosshair.offset_left = -spread
		crosshair.offset_right = spread
		crosshair.offset_top = -spread
		crosshair.offset_bottom = spread
		crosshair.color = Color(0.0, 0.0, 0.0, 0.0)
	_paint_crosshair()
	_layout_crosshair(spread)


func _tint_crosshair(color: Color) -> void:
	_crosshair_color = color
	_paint_crosshair()


func _paint_crosshair() -> void:
	if _crosshair_dot != null:
		_crosshair_dot.color = _crosshair_color
	var tick_color := Color(
		_crosshair_color.r,
		_crosshair_color.g,
		_crosshair_color.b,
		minf(1.0, _crosshair_color.a + 0.25)
	)
	for tick in _crosshair_ticks:
		tick.color = tick_color


func _layout_crosshair(spread: float) -> void:
	var gap := spread + 2.0
	var length := 7.0
	var thickness := 2.0
	for index in _crosshair_ticks.size():
		var tick := _crosshair_ticks[index]
		tick.visible = _weapon_visible
		match index:
			0:
				tick.offset_left = -thickness * 0.5
				tick.offset_right = thickness * 0.5
				tick.offset_top = -(gap + length)
				tick.offset_bottom = -gap
			1:
				tick.offset_left = -thickness * 0.5
				tick.offset_right = thickness * 0.5
				tick.offset_top = gap
				tick.offset_bottom = gap + length
			2:
				tick.offset_left = -(gap + length)
				tick.offset_right = -gap
				tick.offset_top = -thickness * 0.5
				tick.offset_bottom = thickness * 0.5
			3:
				tick.offset_left = gap
				tick.offset_right = gap + length
				tick.offset_top = -thickness * 0.5
				tick.offset_bottom = thickness * 0.5
	if _crosshair_dot != null:
		var dot := 2.0 if _weapon_visible else 2.5
		_crosshair_dot.offset_left = -dot
		_crosshair_dot.offset_right = dot
		_crosshair_dot.offset_top = -dot
		_crosshair_dot.offset_bottom = dot


func set_objective(text: String) -> void:
	if _objective_raw == text and objective_label != null:
		return
	_objective_raw = text
	_apply_text()


## A side job uses this while a run is active. It wins over the mission
## objective until the same source clears it, so jobs and the mission manager
## cannot clear each other's text. The newest non-empty override is shown.
func set_objective_override(text: String, source: Object = null) -> void:
	var key: Object = source if source != null else self
	if text.is_empty():
		if not _objective_overrides.has(key):
			return
		_objective_overrides.erase(key)
	elif str(_objective_overrides.get(key, "")) == text:
		return
	else:
		_objective_overrides[key] = text
	_apply_text()


func set_prompt(text: String) -> void:
	if _prompt_raw == text and prompt_label != null:
		return
	_prompt_raw = text
	_apply_text()


## A walk-up service or side job uses this while it owns the prompt. It wins
## over the mission prompt until the same source clears it, so overlapping
## systems cannot clear each other's text. The newest non-empty override wins.
func set_prompt_override(text: String, source: Object = null) -> void:
	var key: Object = source if source != null else self
	if text.is_empty():
		if not _prompt_overrides.has(key):
			return
		_prompt_overrides.erase(key)
	elif str(_prompt_overrides.get(key, "")) == text:
		return
	else:
		_prompt_overrides[key] = text
	_apply_text()


## Replaces `{action}` tokens with the active device's glyphs. Raw strings are
## kept so a device change can re-render the same objective and prompt.
func _apply_text() -> void:
	if objective_label != null:
		var raw := _latest_override(_objective_overrides)
		objective_label.text = InputGlyphs.format(raw if not raw.is_empty() else _objective_raw)
	if prompt_label != null:
		var raw := _latest_override(_prompt_overrides)
		prompt_label.text = InputGlyphs.format(raw if not raw.is_empty() else _prompt_raw)


## True when another system currently owns the interaction prompt. Street
## furniture uses this to stand down near a board, service, or mission marker.
func has_prompt_override(exclude: Object = null) -> bool:
	for key in _prompt_overrides:
		if key == exclude:
			continue
		if key is Object and not is_instance_valid(key):
			continue
		if not str(_prompt_overrides[key]).is_empty():
			return true
	return false


func _latest_override(overrides: Dictionary) -> String:
	var keys := overrides.keys()
	for index in range(keys.size() - 1, -1, -1):
		var key: Variant = keys[index]
		if key is Object and not is_instance_valid(key):
			overrides.erase(key)
			continue
		return str(overrides[key])
	return ""


func set_driving(value: bool) -> void:
	if _driving == value:
		return
	_driving = value
	if vehicle_condition_label != null:
		vehicle_condition_label.visible = value
	_refresh_radio()
	_refresh_hint()


## One-line station/track readout for the driven car. Reads the radio autoload
## instead of caching state, so a track change during a long drive updates the
## HUD even if the player never leaves the seat.
func _refresh_radio() -> void:
	if radio_label == null:
		return
	radio_label.visible = _driving and Radio.in_vehicle()
	if not radio_label.visible:
		return
	if not Radio.power_on():
		radio_label.text = "RADIO OFF"
		radio_label.add_theme_color_override("font_color", Color("#66727E"))
		return
	radio_label.text = "%s %s · %s" % [
		Radio.station_frequency(), Radio.station_name(), Radio.track_title()
	]
	radio_label.add_theme_color_override("font_color", Color("#8FB8C9"))


func _on_radio_changed(_station_name: String, _title: String) -> void:
	_refresh_radio()


func _on_radio_power_changed(_on: bool) -> void:
	_refresh_radio()


func _on_radio_station_changed(_station_id: String) -> void:
	_refresh_radio()


## Story act/chapter strip under the heat panel. Empty hides the strip.
func set_story_line(text: String) -> void:
	if story_label == null:
		return
	story_label.text = text
	if story_panel != null:
		story_panel.visible = not text.is_empty()


## Vehicle body strip above the speed readout while driving. `zone` is the
## worst damaged panel and is omitted when the body is straight. `state` is
## empty, "STEAMING", "SMOKING", or "STALLED" once engine wear reaches a band.
func set_vehicle_condition(
	value: float,
	zone := "",
	state := "",
	vehicle_name := ""
) -> void:
	_vehicle_condition = clampf(value, 0.0, 100.0)
	_vehicle_zone = zone
	_vehicle_state = state
	_vehicle_name = vehicle_name
	if vehicle_condition_label == null:
		return
	vehicle_condition_label.text = _vehicle_strip_text()
	_apply_vehicle_condition_color()


func _vehicle_strip_text() -> String:
	var text := ""
	if not _vehicle_name.is_empty():
		text = _vehicle_name.to_upper() + " · "
	text += "BODY %d%%" % roundi(_vehicle_condition)
	if not _vehicle_zone.is_empty():
		text += " · %s" % _vehicle_zone.to_upper()
	if not _vehicle_state.is_empty():
		text += " · %s" % _vehicle_state
	return text


## Short amber pulse and a red condition strip on a crash. The condition value
## itself is refreshed by the player after the hit.
func flash_vehicle_damage(zone: String) -> void:
	_vehicle_zone = zone
	_vehicle_flash = 0.7
	if vehicle_condition_label != null:
		var prefix := ""
		if not _vehicle_name.is_empty():
			prefix = _vehicle_name.to_upper() + " · "
		var suffix := ""
		if not _vehicle_state.is_empty():
			suffix = " · " + _vehicle_state
		vehicle_condition_label.text = "%sBODY %d%% · %s HIT%s" % [
			prefix, roundi(_vehicle_condition), zone.to_upper(), suffix
		]
		vehicle_condition_label.add_theme_color_override("font_color", DANGER_COLOR)
	_damage_flash_color = Color(0.82, 0.38, 0.08)
	_damage_flash = DAMAGE_FLASH_SECONDS * 0.8
	if damage_overlay:
		damage_overlay.color = Color(_damage_flash_color, 0.12)


func _apply_vehicle_condition_color() -> void:
	if vehicle_condition_label == null:
		return
	if _vehicle_condition <= 30.0:
		vehicle_condition_label.add_theme_color_override("font_color", DANGER_COLOR)
	elif _vehicle_condition <= 60.0:
		vehicle_condition_label.add_theme_color_override("font_color", Color("#F5C451"))
	else:
		vehicle_condition_label.add_theme_color_override("font_color", Color("#8FB8C9"))


func _refresh_hint() -> void:
	if hint_label != null:
		hint_label.text = InputGlyphs.hud_hint(_driving)


func _on_device_changed(_device: String) -> void:
	_refresh_hint()
	_apply_text()


func set_speed(kilometers_per_hour: float) -> void:
	if speed_label == null:
		return
	if kilometers_per_hour > 0.5:
		speed_label.text = "%d km/h" % int(round(kilometers_per_hour))
	else:
		speed_label.text = ""


func set_health(value: float) -> void:
	if health_bar:
		health_bar.value = clampf(value, 0.0, 100.0)
		var fraction := health_bar.value / 100.0
		if fraction >= 0.6:
			health_bar.fill_color = UIStyle.TEAL
		elif fraction >= 0.3:
			health_bar.fill_color = UIStyle.GOLD.lerp(
				UIStyle.TEAL, (fraction - 0.3) / 0.3
			)
		else:
			health_bar.fill_color = UIStyle.DANGER.lerp(
				UIStyle.GOLD, fraction / 0.3
			)
	if health_value_label != null:
		health_value_label.text = "%d" % roundi(health_bar.value)
		health_value_label.add_theme_color_override(
			"font_color",
			Color("#F08A8D") if health_bar.value < 30.0 else Color("#D8E2E8")
		)


## 24-hour clock at the top of the screen. The phase is appended so the player
## can tell dawn from dusk at a glance.
func set_clock(hour: float, weather: String) -> void:
	if clock_label == null:
		return
	var hours := int(fposmod(hour, 24.0))
	var minutes := int(fposmod(hour, 1.0) * 60.0)
	var phase := "NIGHT"
	if hour >= 5.0 and hour < 8.0:
		phase = "DAWN"
	elif hour >= 8.0 and hour < 17.0:
		phase = "DAY"
	elif hour >= 17.0 and hour < 20.0:
		phase = "DUSK"
	clock_label.text = "%02d:%02d" % [hours, minutes]
	weather_label.text = "%s · %s" % [phase, weather]
	if _clock_icon != null:
		_clock_icon.kind = (
			UIStyle.Glyph.Kind.SUN if phase == "DAY"
			else UIStyle.Glyph.Kind.MOON
		)
		_clock_icon.color = UIStyle.GOLD if phase == "DAY" else UIStyle.BLUE


## Compact view indicator under the clock. The prompt is also repeated as a
## toast on toggle, but the persistent label prevents "which view am I in?"
## confusion after loading a save.
func set_view_mode(mode: int) -> void:
	if view_label == null:
		return
	view_label.text = CameraRig.view_name(mode)


func set_weather(label: String, state: String) -> void:
	if weather_label == null:
		return
	weather_label.text = "%s · %s" % [phase_for_clock(), label]
	match state:
		"rain":
			weather_label.add_theme_color_override("font_color", Color("#75A9D0"))
		"storm":
			weather_label.add_theme_color_override("font_color", Color("#C6A0F2"))
		"fog":
			weather_label.add_theme_color_override("font_color", Color("#A7B0BD"))
		"overcast":
			weather_label.add_theme_color_override("font_color", Color("#AEBBC9"))
		_:
			weather_label.add_theme_color_override("font_color", Color("#F2C879"))


func phase_for_clock() -> String:
	if clock_label == null:
		return "NIGHT"
	var parts := clock_label.text.split(":")
	if parts.size() != 2:
		return "NIGHT"
	var hour := float(parts[0]) + float(parts[1]) / 60.0
	if hour >= 5.0 and hour < 8.0:
		return "DAWN"
	if hour >= 8.0 and hour < 17.0:
		return "DAY"
	if hour >= 17.0 and hour < 20.0:
		return "DUSK"
	return "NIGHT"


## Body-condition strip above the health bar. Empty text hides it.
func set_condition(text: String, color := Color("#8FA5A0")) -> void:
	if condition_label == null:
		return
	condition_label.text = text
	condition_label.add_theme_color_override("font_color", color)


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


## The side cards are fixed-width, so a full-width toast would slide under the
## objective card on 720p and other short windows. Keep it centred between the
## money/heat stack and the objective card, capped at its designed 680 px.
func _fit_toast_width() -> void:
	if _toast_panel == null:
		return
	var width := get_viewport().get_visible_rect().size.x
	var half := clampf(width * 0.5 - 388.0, 200.0, 340.0)
	_toast_panel.offset_left = -half
	_toast_panel.offset_right = half


func toast(message: String) -> void:
	if toast_label == null or _toast_panel == null:
		return
	if toast_tween and toast_tween.is_valid():
		toast_tween.kill()

	var category := GameState.infer_category(message)
	if not GameState.notifications.is_empty():
		var latest: Dictionary = GameState.notifications[-1]
		if str(latest.get("message", "")) == message:
			category = str(latest.get("category", category))
	var color := _notification_color(category)
	if _toast_tag != null:
		_toast_tag.text = category
		_toast_tag.add_theme_color_override("font_color", color)
	_toast_style = UIStyle.panel_box(color, 10.0, 0.92)
	_toast_panel.add_theme_stylebox_override("panel", _toast_style)
	toast_label.text = message
	_toast_panel.modulate.a = 1.0
	toast_tween = create_tween()
	toast_tween.tween_interval(2.2)
	toast_tween.tween_property(_toast_panel, "modulate:a", 0.0, 0.5)


func _notification_color(category: String) -> Color:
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
