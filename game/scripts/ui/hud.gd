class_name HUD
extends CanvasLayer
## HUD composition facade. The individual panels live in their own widgets;
## this layer keeps the stable public fields and methods that gameplay and the
## test suites use, wires global signals, and forwards state to the widgets.

var money_label: Label
var objective_label: Label
var prompt_label: Label
## Priority arbitration for the bottom-centre prompt and the objective card.
## The managers are owned by their widgets and shared here for callers/tests.
var prompt_manager := PromptManager.new()
var objective_manager := PromptManager.new()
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
var hitmarker: Control
var toast_label: Label
var dialogue_panel: PanelContainer = null
var dialogue_speaker_label: Label = null
var dialogue_text_label: Label = null
var hint_label: Label
var police_panel: PanelContainer
var police_label: Label
var police_detail_label: Label
var police_bar: SegmentedBar
var damage_overlay: ColorRect
var death_overlay: Control
var death_title_label: Label
var death_detail_label: Label
var death_hint_label: Label
var toast_tween: Tween:
	get:
		return feed.toast_tween if feed != null else null

## Widgets, in child order. Public so tests can inspect the split.
var damage: HudDamage
var status: HudStatus
var objective: HudObjective
var clock: HudClock
var vitals: HudVitals
var vehicle: HudVehicle
var combat: HudCombat
var interaction: HudInteraction
var feed: HudFeed
var death: HudDeath

## Constant aliases kept for callers and tests that used the pre-split HUD.
const ACCENT_COLOR := UIStyle.GOLD
const DANGER_COLOR := UIStyle.DANGER
const DEFAULT_RESPAWN_HINT := HudDeath.DEFAULT_RESPAWN_HINT
const DIALOGUE_SECONDS := HudFeed.DIALOGUE_SECONDS
const POLICE_COLORS := HudStatus.POLICE_COLORS
const TARGET_HIDE_SECONDS := HudCombat.TARGET_HIDE_SECONDS
const HIT_FLASH_SECONDS := HudCombat.HIT_FLASH_SECONDS
const DAMAGE_FLASH_SECONDS := HudDamage.DAMAGE_FLASH_SECONDS

## Compatibility hooks used by existing acceptance tests.
var _toast_tag: Label
var _hitmarker_lines: Array[Line2D] = []
var _driving := false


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
	_fit_toast_width()
	_on_money_changed(GameState.money)
	set_health(100.0)
	set_speed(0.0)
	_apply_text()
	_refresh_hint()
	combat.sync_crosshair()


func _build_ui() -> void:
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	damage = HudDamage.new()
	damage.name = "Damage"
	root.add_child(damage)
	damage_overlay = damage.damage_overlay

	status = HudStatus.new()
	status.name = "Status"
	root.add_child(status)
	money_label = status.money_label
	police_panel = status.police_panel
	police_label = status.police_label
	police_detail_label = status.police_detail_label
	police_bar = status.police_bar
	story_panel = status.story_panel
	story_label = status.story_label

	objective = HudObjective.new(objective_manager)
	objective.name = "Objective"
	root.add_child(objective)
	objective_label = objective.objective_label

	clock = HudClock.new()
	clock.name = "Clock"
	root.add_child(clock)
	clock_panel = clock.clock_panel
	clock_label = clock.clock_label
	weather_label = clock.weather_label
	view_label = clock.view_label

	vitals = HudVitals.new()
	vitals.name = "Vitals"
	root.add_child(vitals)
	vitals_panel = vitals.vitals_panel
	health_bar = vitals.health_bar
	health_value_label = vitals.health_value_label
	condition_label = vitals.condition_label

	vehicle = HudVehicle.new()
	vehicle.name = "Vehicle"
	root.add_child(vehicle)
	speed_label = vehicle.speed_label
	vehicle_condition_label = vehicle.vehicle_condition_label
	radio_label = vehicle.radio_label

	combat = HudCombat.new()
	combat.name = "Combat"
	root.add_child(combat)
	target_panel = combat.target_panel
	target_name_label = combat.target_name_label
	target_bar = combat.target_bar
	weapon_panel = combat.weapon_panel
	weapon_label = combat.weapon_label
	ammo_label = combat.ammo_label
	crosshair = combat.crosshair
	hitmarker = combat.hitmarker
	_hitmarker_lines = combat.hitmarker_lines

	interaction = HudInteraction.new(prompt_manager)
	interaction.name = "Interaction"
	root.add_child(interaction)
	prompt_label = interaction.prompt_label
	hint_label = interaction.hint_label

	feed = HudFeed.new()
	feed.name = "Feed"
	root.add_child(feed)
	dialogue_panel = feed.dialogue_panel
	dialogue_speaker_label = feed.dialogue_speaker_label
	dialogue_text_label = feed.dialogue_text_label
	toast_label = feed.toast_label
	_toast_tag = feed.toast_tag

	death = HudDeath.new()
	death.name = "Death"
	root.add_child(death)
	death_overlay = death.death_overlay
	death_title_label = death.death_title_label
	death_detail_label = death.death_detail_label
	death_hint_label = death.death_hint_label


func show_dialogue(speaker: String, text: String, seconds := DIALOGUE_SECONDS) -> void:
	if feed != null:
		feed.show_dialogue(speaker, text, seconds)


func clear_dialogue() -> void:
	if feed != null:
		feed.clear_dialogue()


func _on_money_changed(amount: int) -> void:
	if status != null:
		status.set_money(amount)


func set_police_district(district: int) -> void:
	if status != null:
		status.set_police_district(district)


## Heat is per district, so updates for other districts are ignored until the
## player crosses a boundary.
func set_police_heat(district: int, value: float, tier: int) -> void:
	if status != null:
		status.set_police_heat(district, value, tier)


## Red screen edge when police fire lands on the player.
func flash_damage() -> void:
	if damage != null:
		damage.flash_damage()


## Shows a defeated-target health strip for a few seconds after a melee hit.
func show_target(target_name: String, current: float, maximum: float) -> void:
	if combat != null:
		combat.show_target(target_name, current, maximum)


func flash_hit() -> void:
	if combat != null:
		combat.flash_hit()


## Stronger, red hit marker for a headshot.
func flash_headshot() -> void:
	if combat != null:
		combat.flash_headshot()


func set_weapon_name(weapon_name: String) -> void:
	if combat != null:
		combat.set_weapon_name(weapon_name)


## Shows or hides the ammo panel and tightens the reticle while a gun is out.
func set_weapon_visible(visible: bool) -> void:
	if combat != null:
		combat.set_weapon_visible(visible)


func set_ammo(magazine: int, reserve: int) -> void:
	if combat != null:
		combat.set_ammo(magazine, reserve)


func set_aiming(aiming: bool) -> void:
	if combat != null:
		combat.set_aiming(aiming)


## Live cone radius from the firearm (radians). The reticle grows as the
## player moves or fires quickly and tightens when they stop and aim.
func set_firearm_spread(spread: float) -> void:
	if combat != null:
		combat.set_firearm_spread(spread)


func set_reloading(reloading: bool) -> void:
	if combat != null:
		combat.set_reloading(reloading)


func set_objective(text: String) -> void:
	if not objective_manager.set_base(text):
		return
	_apply_objective()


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
	_apply_objective()


func has_objective_override(exclude: Object = null) -> bool:
	return objective_manager.has_override(exclude)


func set_prompt(text: String) -> void:
	if not prompt_manager.set_base(text):
		return
	_apply_prompt()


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
	_apply_prompt()


## True when another system currently owns the interaction prompt. Street
## furniture uses this to stand down near a board, service, or mission marker.
func has_prompt_override(exclude: Object = null) -> bool:
	return prompt_manager.has_override(exclude)


## Replaces `{action}` tokens with the active device's glyphs. Raw strings are
## kept so a device change can re-render the same objective and prompt.
func _apply_text() -> void:
	_apply_objective()
	_apply_prompt()


func _apply_objective() -> void:
	if objective != null:
		objective.refresh()


func _apply_prompt() -> void:
	if interaction != null:
		interaction.refresh_prompt()


func set_driving(value: bool) -> void:
	if _driving == value:
		return
	_driving = value
	if vehicle != null:
		vehicle.set_driving(value)
	if interaction != null:
		interaction.set_driving(value)


func _refresh_radio() -> void:
	if vehicle != null:
		vehicle.refresh_radio()


func _on_radio_changed(_station_name: String, _title: String) -> void:
	_refresh_radio()


func _on_radio_power_changed(_on: bool) -> void:
	_refresh_radio()


func _on_radio_station_changed(_station_id: String) -> void:
	_refresh_radio()


## Story act/chapter strip under the heat panel. Empty hides the strip.
func set_story_line(text: String) -> void:
	if status != null:
		status.set_story_line(text)


## Vehicle body strip above the speed readout while driving. `zone` is the
## worst damaged panel and is omitted when the body is straight. `state` is
## empty, "STEAMING", "SMOKING", or "STALLED" once engine wear reaches a band.
func set_vehicle_condition(
	value: float,
	zone := "",
	state := "",
	vehicle_name := ""
) -> void:
	if vehicle != null:
		vehicle.set_vehicle_condition(value, zone, state, vehicle_name)


## Short amber pulse and a red condition strip on a crash. The condition value
## itself is refreshed by the player after the hit.
func flash_vehicle_damage(zone: String) -> void:
	if vehicle != null:
		vehicle.flash_vehicle_damage(zone)
	if damage != null:
		damage.flash_vehicle()


func _refresh_hint() -> void:
	if interaction != null:
		interaction.refresh_hint()


func _on_device_changed(_device: String) -> void:
	_refresh_hint()
	_apply_text()


func set_speed(kilometers_per_hour: float) -> void:
	if vehicle != null:
		vehicle.set_speed(kilometers_per_hour)


func set_health(value: float) -> void:
	if vitals != null:
		vitals.set_health(value)


## 24-hour clock at the top of the screen. The phase is appended so the player
## can tell dawn from dusk at a glance.
func set_clock(hour: float, weather: String) -> void:
	if clock != null:
		clock.set_clock(hour, weather)


## Compact view indicator under the clock. The prompt is also repeated as a
## toast on toggle, but the persistent label prevents "which view am I in?"
## confusion after loading a save.
func set_view_mode(mode: int) -> void:
	if clock != null:
		clock.set_view_mode(mode)


func set_weather(label: String, state: String) -> void:
	if clock != null:
		clock.set_weather(label, state)


func phase_for_clock() -> String:
	return clock.phase_for_clock() if clock != null else "NIGHT"


## Body-condition strip above the health bar. Empty text hides it.
func set_condition(text: String, color := Color("#8FA5A0")) -> void:
	if vitals != null:
		vitals.set_condition(text, color)


## Fades in the death/busted screen. `detail` is the medical bill or a short
## reason; `hint` replaces the respawn line when the outcome differs from a
## knockout (an arrest returns you to the safehouse instead of waking you up).
func show_death(title: String, detail := "", hint := DEFAULT_RESPAWN_HINT) -> void:
	if death != null:
		death.show_death(title, detail, hint)


## Fades the death screen out and hides it once fully transparent.
func hide_death() -> void:
	if death != null:
		death.hide_death()


func _fit_toast_width() -> void:
	if feed != null:
		feed.fit_toast_width()


func toast(message: String) -> void:
	if feed != null:
		feed.toast(message)


func _notification_color(category: String) -> Color:
	if feed != null:
		return feed.notification_color(category)
	return Color("#B7C4D0")
