extends Node
## Registers gameplay actions at startup using physical keycodes and gamepad
## events. Keeping this in code makes the input map reviewable and
## layout-independent.
##
## Movement and steering share the left stick; the right stick drives the
## camera; triggers are analogue. Every core gameplay verb has both a keyboard
## and a gamepad binding so no scene has to branch on the active device.

const ACTION_KEYS := {
	"move_forward": [KEY_W, KEY_UP],
	"move_back": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"sprint": [KEY_SHIFT],
	"walk": [KEY_ALT],
	"jump": [KEY_SPACE],
	"crouch": [KEY_C],
	"toggle_view": [KEY_V],
	"bandage": [KEY_H],
	"interact": [KEY_E],
	"grab": [KEY_G],
	"retry_mission": [KEY_R],
	"reload": [KEY_R],
	"weapon_fists": [KEY_1],
	"weapon_pistol": [KEY_2],
	"enter_vehicle": [KEY_F],
	"radio_toggle": [KEY_T],
	"radio_next": [KEY_Y],
	"skip_guide": [KEY_BACKSPACE],
	"cancel": [KEY_ESCAPE],
	"save_game": [KEY_F5],
	"load_game": [KEY_F9],
	"toggle_map": [KEY_M],
	"toggle_jobs": [KEY_J],
	"toggle_phone": [KEY_P],
	"map_zoom_in": [KEY_EQUAL, KEY_KP_ADD],
	"map_zoom_out": [KEY_MINUS, KEY_KP_SUBTRACT],
	"toggle_traffic_debug": [KEY_F3],
	"release_mouse": [KEY_ESCAPE],
	"accelerate": [KEY_W],
	"brake_reverse": [KEY_S],
	"handbrake": [KEY_SPACE],
}

const ACTION_BUTTONS := {
	"jump": [JOY_BUTTON_A],
	"crouch": [JOY_BUTTON_LEFT_STICK],
	"toggle_view": [JOY_BUTTON_RIGHT_STICK],
	"bandage": [JOY_BUTTON_DPAD_UP],
	"interact": [JOY_BUTTON_X],
	"attack": [JOY_BUTTON_RIGHT_SHOULDER],
	"block": [JOY_BUTTON_LEFT_SHOULDER],
	"grab": [JOY_BUTTON_DPAD_DOWN],
	"enter_vehicle": [JOY_BUTTON_Y],
	"radio_toggle": [JOY_BUTTON_DPAD_RIGHT],
	"radio_next": [JOY_BUTTON_DPAD_LEFT],
	"retry_mission": [JOY_BUTTON_DPAD_UP],
	"reload": [JOY_BUTTON_DPAD_UP],
	"weapon_fists": [JOY_BUTTON_DPAD_LEFT],
	"weapon_pistol": [JOY_BUTTON_DPAD_RIGHT],
	"toggle_map": [JOY_BUTTON_BACK],
	"release_mouse": [JOY_BUTTON_START],
	"skip_guide": [JOY_BUTTON_B],
	"cancel": [JOY_BUTTON_B],
	"handbrake": [JOY_BUTTON_LEFT_SHOULDER],
}

## Mouse bindings are separate from keys so a physical mouse button can map to
## a gameplay verb without pretending it is a keyboard event.
const ACTION_MOUSE := {
	"attack": [MOUSE_BUTTON_LEFT],
	"block": [MOUSE_BUTTON_RIGHT],
}

## Axis bindings are [axis, direction] pairs. Direction is the sign of the
## axis value that activates the action.
const ACTION_AXES := {
	"move_forward": [[JOY_AXIS_LEFT_Y, -1.0]],
	"move_back": [[JOY_AXIS_LEFT_Y, 1.0]],
	"move_left": [[JOY_AXIS_LEFT_X, -1.0]],
	"move_right": [[JOY_AXIS_LEFT_X, 1.0]],
	"look_left": [[JOY_AXIS_RIGHT_X, -1.0]],
	"look_right": [[JOY_AXIS_RIGHT_X, 1.0]],
	"look_up": [[JOY_AXIS_RIGHT_Y, -1.0]],
	"look_down": [[JOY_AXIS_RIGHT_Y, 1.0]],
	"sprint": [[JOY_AXIS_TRIGGER_RIGHT, 1.0]],
	"accelerate": [[JOY_AXIS_TRIGGER_RIGHT, 1.0]],
	"brake_reverse": [[JOY_AXIS_TRIGGER_LEFT, 1.0]],
	"map_zoom_in": [[JOY_AXIS_TRIGGER_RIGHT, 1.0]],
	"map_zoom_out": [[JOY_AXIS_TRIGGER_LEFT, 1.0]],
}

const ACTION_DEADZONES := {
	"move_forward": 0.2,
	"move_back": 0.2,
	"move_left": 0.2,
	"move_right": 0.2,
	"look_left": 0.25,
	"look_right": 0.25,
	"look_up": 0.25,
	"look_down": 0.25,
	"sprint": 0.2,
	"accelerate": 0.15,
	"brake_reverse": 0.15,
	"map_zoom_in": 0.15,
	"map_zoom_out": 0.15,
}


func _ready() -> void:
	for action in ACTION_KEYS:
		_ensure_action(action)

	for action in ACTION_KEYS:
		for keycode in ACTION_KEYS[action]:
			_add_key(action, keycode)

	for action in ACTION_BUTTONS:
		_ensure_action(action)
		for button in ACTION_BUTTONS[action]:
			_add_button(action, button)

	for action in ACTION_MOUSE:
		_ensure_action(action)
		for button in ACTION_MOUSE[action]:
			_add_mouse_button(action, button)

	for action in ACTION_AXES:
		_ensure_action(action)
		for binding in ACTION_AXES[action]:
			_add_axis(action, int(binding[0]), float(binding[1]))

	for action in ACTION_DEADZONES:
		InputMap.action_set_deadzone(action, float(ACTION_DEADZONES[action]))

	_ensure_ui_controller()


## The UI actions come from Godot's built-in map. Ensure keyboard events and
## controller d-pad/stick/face-button events exist explicitly so focus
## navigation and A/B activation keep working even if defaults are stripped.
func _ensure_ui_controller() -> void:
	for action in ["ui_accept", "ui_cancel", "ui_left", "ui_right", "ui_up", "ui_down"]:
		_ensure_action(action)
	_add_key("ui_accept", KEY_ENTER)
	_add_key("ui_accept", KEY_KP_ENTER)
	_add_key("ui_accept", KEY_SPACE)
	_add_key("ui_cancel", KEY_ESCAPE)
	_add_key("ui_left", KEY_LEFT)
	_add_key("ui_right", KEY_RIGHT)
	_add_key("ui_up", KEY_UP)
	_add_key("ui_down", KEY_DOWN)
	_add_button("ui_accept", JOY_BUTTON_A)
	_add_button("ui_cancel", JOY_BUTTON_B)
	_add_axis("ui_left", JOY_AXIS_LEFT_X, -1.0)
	_add_axis("ui_right", JOY_AXIS_LEFT_X, 1.0)
	_add_axis("ui_up", JOY_AXIS_LEFT_Y, -1.0)
	_add_axis("ui_down", JOY_AXIS_LEFT_Y, 1.0)


## True when the action has at least one gamepad button or axis event.
func has_gamepad_binding(action: String) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadButton or event is InputEventJoypadMotion:
			return true
	return false


## True when the action has at least one physical key event.
func has_keyboard_binding(action: String) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			return true
	return false


## True when the action has at least one mouse button event.
func has_mouse_binding(action: String) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventMouseButton:
			return true
	return false


## True when the action has a gamepad axis event whose direction matches.
func has_axis_binding(action: String, axis: int, direction: float) -> bool:
	for event in InputMap.action_get_events(action):
		if event is not InputEventJoypadMotion:
			continue
		var motion := event as InputEventJoypadMotion
		if motion.axis == axis and signf(motion.axis_value) == signf(direction):
			return true
	return false


func _ensure_action(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)


func _add_key(action: String, keycode: int) -> void:
	if _has_key(action, keycode):
		return
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	InputMap.action_add_event(action, event)


func _add_button(action: String, button: int) -> void:
	if _has_button(action, button):
		return
	var event := InputEventJoypadButton.new()
	event.button_index = button
	InputMap.action_add_event(action, event)


func _add_mouse_button(action: String, button: int) -> void:
	if _has_mouse_button(action, button):
		return
	var event := InputEventMouseButton.new()
	event.button_index = button
	InputMap.action_add_event(action, event)


func _add_axis(action: String, axis: int, direction: float) -> void:
	if _has_axis(action, axis, direction):
		return
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = direction
	InputMap.action_add_event(action, event)


func _has_key(action: String, keycode: int) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey and event.physical_keycode == keycode:
			return true
	return false


func _has_button(action: String, button: int) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadButton and event.button_index == button:
			return true
	return false


func _has_mouse_button(action: String, button: int) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventMouseButton and event.button_index == button:
			return true
	return false


func _has_axis(action: String, axis: int, direction: float) -> bool:
	return has_axis_binding(action, axis, direction)
