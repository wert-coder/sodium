extends Node
## Registers gameplay actions at startup using physical keycodes.
## Keeping this in code makes the input map reviewable and layout-independent.

const ACTION_KEYS := {
	"move_forward": [KEY_W, KEY_UP],
	"move_back": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"sprint": [KEY_SHIFT],
	"jump": [KEY_SPACE],
	"interact": [KEY_E],
	"retry_mission": [KEY_R],
	"enter_vehicle": [KEY_F],
	"save_game": [KEY_F5],
	"load_game": [KEY_F9],
	"toggle_map": [KEY_M],
	"toggle_traffic_debug": [KEY_F3],
	"release_mouse": [KEY_ESCAPE],
}


func _ready() -> void:
	for action in ACTION_KEYS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for keycode in ACTION_KEYS[action]:
			if not _has_key(action, keycode):
				var event := InputEventKey.new()
				event.physical_keycode = keycode
				InputMap.action_add_event(action, event)


func _has_key(action: String, keycode: int) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey and event.physical_keycode == keycode:
			return true
	return false
