class_name GuidedStart
extends CanvasLayer
## One-time, non-blocking first-run coach shown after Title -> New Game.
##
## The coach teaches the verbs needed for First Job in order: move, look,
## sprint, pick up the package, and take a car. It observes the real player and
## mission instead of injecting input or changing them, never pauses the tree,
## and can be skipped with `skip_guide` (Backspace / B / Circle). Completion or
## a skip is stored in a profile file outside the save slots, so Continue and
## later New Game sessions stay quiet. Continue, captures, demos, and tests
## never start it because only Title's New Game sets the SaveManager handoff.

signal step_changed(step_id: String)
signal finished(skipped: bool)

const DEFAULT_STORAGE_PATH := "user://guided_start.json"
const TEST_STORAGE_PATH := "user://test_guided_start.json"
const STORAGE_VERSION := 1
const MOVE_DISTANCE := 4.0
const LOOK_YAW := 0.35
const LOOK_PITCH := 0.18
const SPRINT_SPEED := PlayerController.WALK_SPEED * 1.05

const STEPS: Array[Dictionary] = [
	{
		"id": "move",
		"title": "Move",
		"body": "Move with {move}. The gold marker leads to your first job.",
	},
	{
		"id": "look",
		"title": "Look around",
		"body": "Look with {look}. The objective card tracks the distance to the marker.",
	},
	{
		"id": "sprint",
		"title": "Sprint",
		"body": "Hold {sprint} while moving. Running is never gated by stamina.",
	},
	{
		"id": "pickup",
		"title": "First Job",
		"body": "Walk into reception and press {interact} to pick up the package.",
	},
	{
		"id": "vehicle",
		"title": "Take a car",
		"body": "Press {enter_vehicle} beside any car to drive, or finish the job on foot.",
	},
]

static var _storage_path := DEFAULT_STORAGE_PATH

var active := false
var step_index := -1
var panel: PanelContainer
var tag_label: Label
var title_label: Label
var body_label: Label
var skip_label: Label

var _player: PlayerController = null
var _mission: MissionManager = null
var _start_position := Vector3.ZERO
var _start_yaw := 0.0
var _start_pitch := 0.0


static func use_test_storage() -> void:
	_storage_path = TEST_STORAGE_PATH


static func use_default_storage() -> void:
	_storage_path = DEFAULT_STORAGE_PATH


static func storage_path() -> String:
	return _storage_path


static func clear_storage() -> void:
	if FileAccess.file_exists(_storage_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_storage_path))


## True once the player has completed or skipped the guided start.
static func has_completed() -> bool:
	if not FileAccess.file_exists(_storage_path):
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_storage_path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	var data := parsed as Dictionary
	return (
		int(data.get("version", 0)) == STORAGE_VERSION
		and bool(data.get("completed", false))
	)


func _ready() -> void:
	layer = 9
	add_to_group("guided_start")
	_build_ui()
	visible = false
	set_process(false)
	InputGlyphs.device_changed.connect(_on_device_changed)


func setup(player_ref: PlayerController, mission_ref: MissionManager) -> void:
	_player = player_ref
	_mission = mission_ref


func is_active() -> bool:
	return active


func current_step_id() -> String:
	if step_index < 0 or step_index >= STEPS.size():
		return ""
	return str(STEPS[step_index].get("id", ""))


## Starts only for an explicit New Game on a profile that has not seen the
## coach yet. Returns whether the coach became active.
func begin_if_eligible() -> bool:
	if active or has_completed():
		return false
	if _player == null or _mission == null:
		return false
	begin()
	return true


func begin() -> void:
	if _player == null or _mission == null:
		return
	active = true
	step_index = 0
	_start_position = _player.global_position
	if _player.camera_rig != null:
		_start_yaw = _player.camera_rig.rotation.y
		_start_pitch = _player.camera_rig.rotation.x
	visible = true
	set_process(true)
	_refresh_text()
	step_changed.emit(current_step_id())


func skip() -> void:
	if active:
		_finish(true)


func _process(_delta: float) -> void:
	if not active:
		return
	if _player == null or _mission == null:
		_finish(true)
		return
	if _player.dead:
		return
	# A car ends the on-foot lesson. If the player reaches the vehicle step
	# first, entering one is that step's completion instead.
	if _player.in_vehicle and current_step_id() != "vehicle":
		_finish(false)
		return
	match current_step_id():
		"move":
			var offset := Vector2(
				_player.global_position.x - _start_position.x,
				_player.global_position.z - _start_position.z
			)
			if offset.length() >= MOVE_DISTANCE:
				_next()
		"look":
			if _player.camera_rig != null:
				var yaw := absf(
					angle_difference(_player.camera_rig.rotation.y, _start_yaw)
				)
				var pitch := absf(_player.camera_rig.rotation.x - _start_pitch)
				if yaw >= LOOK_YAW or pitch >= LOOK_PITCH:
					_next()
		"sprint":
			var planar_speed := Vector2(_player.velocity.x, _player.velocity.z).length()
			if Input.is_action_pressed("sprint") and planar_speed > SPRINT_SPEED:
				_next()
		"pickup":
			if _mission.definition == null:
				_finish(true)
			elif str(_mission.definition.id) != "first_job":
				_finish(false)
			elif _mission.state != "pickup":
				_next()
		"vehicle":
			if _mission.definition == null or str(_mission.definition.id) != "first_job":
				_finish(false)
			elif _player.in_vehicle or _mission.state == "done":
				_finish(false)


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event.is_action_pressed("skip_guide"):
		skip()
		get_viewport().set_input_as_handled()


func _next() -> void:
	step_index += 1
	if step_index >= STEPS.size():
		_finish(false)
		return
	_refresh_text()
	step_changed.emit(current_step_id())


func _finish(skipped: bool) -> void:
	if not active:
		return
	active = false
	set_process(false)
	visible = false
	_save_completion()
	finished.emit(skipped)


func _save_completion() -> void:
	var file := FileAccess.open(_storage_path, FileAccess.WRITE)
	if file == null:
		push_warning("[GuidedStart] Could not write %s" % _storage_path)
		return
	file.store_string(JSON.stringify({
		"version": STORAGE_VERSION,
		"completed": true,
	}, "\t"))
	file.close()


func _refresh_text() -> void:
	if tag_label == null or step_index < 0 or step_index >= STEPS.size():
		return
	var step := STEPS[step_index]
	tag_label.text = "GUIDED START · %d / %d" % [step_index + 1, STEPS.size()]
	title_label.text = str(step.get("title", ""))
	body_label.text = InputGlyphs.format(str(step.get("body", "")))
	skip_label.text = "%s — Skip guide" % InputGlyphs.glyph("skip_guide")


func _on_device_changed(_device: String) -> void:
	if active:
		_refresh_text()


func _build_ui() -> void:
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	panel = PanelContainer.new()
	panel.name = "CoachPanel"
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.offset_left = -230.0
	panel.offset_right = 230.0
	panel.offset_top = 150.0
	panel.offset_bottom = 278.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override(
		"panel", UIStyle.panel_box(UIStyle.GOLD, 12.0, 0.94)
	)
	root.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	panel.add_child(box)

	tag_label = Label.new()
	tag_label.name = "GuideTag"
	tag_label.add_theme_font_size_override("font_size", 10)
	tag_label.add_theme_color_override("font_color", UIStyle.GOLD)
	box.add_child(tag_label)

	title_label = Label.new()
	title_label.name = "GuideTitle"
	title_label.add_theme_font_size_override("font_size", 17)
	title_label.add_theme_color_override("font_color", UIStyle.TEXT)
	box.add_child(title_label)

	body_label = Label.new()
	body_label.name = "GuideBody"
	body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_label.add_theme_font_size_override("font_size", 13)
	body_label.add_theme_color_override("font_color", Color("#D8E2EA"))
	box.add_child(body_label)

	skip_label = Label.new()
	skip_label.name = "GuideSkip"
	skip_label.add_theme_font_size_override("font_size", 11)
	skip_label.add_theme_color_override("font_color", Color("#8B9AA7"))
	box.add_child(skip_label)
