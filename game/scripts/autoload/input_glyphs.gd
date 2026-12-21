extends Node
## Tracks which input device the player used last and exposes matching glyphs.
##
## UI never hardcodes "E" or "A": it calls `glyph()`/`format()` so prompts switch
## the moment a key, mouse button, gamepad button, or stick is used. Face
## buttons follow the connected controller family (Xbox letters or PlayStation
## shapes); without a recognised pad the Xbox set is used.

signal device_changed(device: String)

const KEYBOARD := "keyboard"
const GAMEPAD := "gamepad"

const FAMILY_XBOX := "xbox"
const FAMILY_PLAYSTATION := "playstation"

const STICK_THRESHOLD := 0.5
const MOUSE_MOTION_THRESHOLD := 2.0

## Keyboard text, Xbox text, PlayStation text. Actions without a PlayStation
## variant reuse the Xbox string.
const GLYPHS := {
	"move_forward": ["W", "LS", "LS"],
	"move_back": ["S", "LS", "LS"],
	"move_left": ["A", "LS", "LS"],
	"move_right": ["D", "LS", "LS"],
	"move": ["WASD", "Left stick", "Left stick"],
	"look": ["Mouse", "Right stick", "Right stick"],
	"sprint": ["Shift", "RT", "R2"],
	"walk": ["Alt", "Stick", "Stick"],
	"jump": ["Space", "A", "Cross"],
	"crouch": ["C", "L3", "L3"],
	"toggle_view": ["V", "R3", "R3"],
	"bandage": ["H", "D-pad Up", "D-pad Up"],
	"interact": ["E", "X", "Square"],
	"attack": ["LMB", "RB", "R1"],
	"block": ["RMB", "LB", "L1"],
	"grab": ["G", "D-pad Down", "D-pad Down"],
	"enter_vehicle": ["F", "Y", "Triangle"],
	"radio_toggle": ["T", "D-pad Right", "D-pad Right"],
	"radio_next": ["Y", "D-pad Left", "D-pad Left"],
	"retry_mission": ["R", "D-pad Up", "D-pad Up"],
	"reload": ["R", "D-pad Up", "D-pad Up"],
	"weapon_fists": ["1", "D-pad Left", "D-pad Left"],
	"weapon_pistol": ["2", "D-pad Right", "D-pad Right"],
	"toggle_map": ["M", "View", "Create"],
	"toggle_jobs": ["J", "Pause menu", "Options"],
	"toggle_phone": ["P", "Pause menu", "Options"],
	"release_mouse": ["Esc", "Menu", "Options"],
	"cancel": ["Esc", "B", "Circle"],
	"menu_accept": ["Enter", "A", "Cross"],
	"menu_back": ["Esc", "B", "Circle"],
	"skip_guide": ["Backspace", "B", "Circle"],
	"accelerate": ["W", "RT", "R2"],
	"brake_reverse": ["S", "LT", "L2"],
	"handbrake": ["Space", "LB", "L1"],
	"map_zoom_in": ["+", "RT", "R2"],
	"map_zoom_out": ["-", "LT", "L2"],
	"save_game": ["F5", "F5", "F5"],
	"load_game": ["F9", "F9", "F9"],
	"toggle_traffic_debug": ["F3", "F3", "F3"],
}

var active_device := KEYBOARD
var _pad_family := FAMILY_XBOX


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	_refresh_pad_family()


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		if (event as InputEventJoypadButton).pressed:
			set_device(GAMEPAD)
	elif event is InputEventJoypadMotion:
		if absf((event as InputEventJoypadMotion).axis_value) >= STICK_THRESHOLD:
			set_device(GAMEPAD)
	elif event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo:
			set_device(KEYBOARD)
	elif event is InputEventMouseButton:
		if (event as InputEventMouseButton).pressed:
			set_device(KEYBOARD)
	elif event is InputEventMouseMotion:
		if (event as InputEventMouseMotion).relative.length() >= MOUSE_MOTION_THRESHOLD:
			set_device(KEYBOARD)


func set_device(device: String) -> void:
	if device != KEYBOARD and device != GAMEPAD:
		return
	if active_device == device:
		return
	active_device = device
	if device == GAMEPAD:
		_refresh_pad_family()
	device_changed.emit(active_device)


func is_gamepad() -> bool:
	return active_device == GAMEPAD


func controller_family() -> String:
	return _pad_family


## Glyph text for an action on the active device. Unknown actions return the
## action name so a missing entry is visible rather than silently blank.
func glyph(action: String) -> String:
	var entry: Array = GLYPHS.get(action, [])
	if entry.is_empty():
		return action
	if active_device == KEYBOARD:
		return str(entry[0])
	var index := 1
	if _pad_family == FAMILY_PLAYSTATION and entry.size() > 2:
		index = 2
	return str(entry[index])


## Replaces `{action}` tokens in mission and UI text with the active glyph.
func format(text: String) -> String:
	if text.is_empty():
		return text
	var result := text
	for action in GLYPHS:
		var token := "{%s}" % action
		if result.contains(token):
			result = result.replace(token, glyph(action))
	return result


## One-line control hint under the HUD. Driving swaps the on-foot verbs for
## the pedals and handbrake so the player is never told to sprint or crouch
## while sitting in a car.
func hud_hint(driving := false) -> String:
	if driving:
		if is_gamepad():
			return (
				"%s throttle · %s brake/reverse · %s steer · %s handbrake · %s radio · %s station · %s exit · %s map"
				% [
					glyph("accelerate"),
					glyph("brake_reverse"),
					glyph("move"),
					glyph("handbrake"),
					glyph("radio_toggle"),
					glyph("radio_next"),
					glyph("enter_vehicle"),
					glyph("toggle_map"),
				]
			)
		return (
			"%s/%s throttle/brake · %s/%s steer · %s handbrake · %s radio · %s station · %s exit · %s map"
			% [
				glyph("accelerate"),
				glyph("brake_reverse"),
				glyph("move_left"),
				glyph("move_right"),
				glyph("handbrake"),
				glyph("radio_toggle"),
				glyph("radio_next"),
				glyph("enter_vehicle"),
				glyph("toggle_map"),
			]
		)
	if is_gamepad():
		return (
			"%s move · %s sprint · %s attack · %s block/aim · %s grab · %s reload · %s vehicle · %s map"
			% [
				glyph("move"),
				glyph("sprint"),
				glyph("attack"),
				glyph("block"),
				glyph("grab"),
				glyph("reload"),
				glyph("enter_vehicle"),
				glyph("toggle_map"),
			]
		)
	return (
		"WASD move · Shift run · Alt walk · C crouch · V view · LMB attack/fire · RMB block/aim · "
		+ "G grab · 1 fists · 2 pistol · R reload · F vehicle · E interact · H bandage · M map"
	)


func _refresh_pad_family() -> void:
	_pad_family = FAMILY_XBOX
	for id in Input.get_connected_joypads():
		var pad_name := Input.get_joy_name(id).to_lower()
		var guid := Input.get_joy_guid(id).to_lower()
		if (
			pad_name.contains("dualsense")
			or pad_name.contains("dualshock")
			or pad_name.contains("playstation")
			or pad_name.contains("sony")
			or pad_name.contains("ps4")
			or pad_name.contains("ps5")
			# Sony's USB vendor id (054c) appears byte-swapped in SDL GUIDs.
			or guid.contains("4c05")
			or guid.contains("054c")
		):
			_pad_family = FAMILY_PLAYSTATION
			return


func _on_joy_connection_changed(_device: int, _connected: bool) -> void:
	_refresh_pad_family()
