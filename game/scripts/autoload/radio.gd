extends Node
## In-world car radio. Owns the station stream, the track queue, and the
## power/vehicle state that the HUD reads.
##
## Two stations ship in the prototype, kept in a data-driven registry: adding
## another station is a new dictionary entry, its tracks, and an order entry;
## the player, HUD, and pause menu read the registry and never hardcode a
## station. Playback follows the fiction: the stereo only sounds while the
## player is in a car. Leaving the car stops the stream and remembers where the
## song was, so stepping into the next car picks up the same station where it
## left off. Cycling stations remembers each station's track and position, so
## tuning away and back does not restart the dial. Toggling power off keeps the
## station silent in every later car until it is switched back on.
##
## The stream rides the Radio bus, which sends to Music and follows the music
## slider. Nothing here is saved; a fresh launch starts with the radio on at
## SODIUM FM.

signal power_changed(on: bool)
signal track_changed(station_name: String, title: String)
signal station_changed(station_id: String)

const STATION_ORDER: Array[String] = ["sodium_fm", "kiln_fm"]
const DEFAULT_STATION_ID := "sodium_fm"

const STATIONS := {
	"sodium_fm": {
		"name": "SODIUM FM",
		"frequency": "88.4",
		"tagline": "Night drive",
		"ident": preload("res://assets/audio/radio_sodium_ident.wav"),
		"tracks": [
			{
				"title": "Lowline Nights",
				"artist": "Sodium House Band",
				"stream": preload("res://assets/audio/radio_lowline_nights.wav"),
			},
			{
				"title": "Meridian Glass",
				"artist": "Sodium House Band",
				"stream": preload("res://assets/audio/radio_meridian_glass.wav"),
			},
			{
				"title": "Ash Row Rain",
				"artist": "Sodium House Band",
				"stream": preload("res://assets/audio/radio_ash_row_rain.wav"),
			},
		],
	},
	"kiln_fm": {
		"name": "KILN FM",
		"frequency": "101.9",
		"tagline": "Furnace shift",
		"ident": preload("res://assets/audio/radio_kiln_ident.wav"),
		"tracks": [
			{
				"title": "Slag & Steam",
				"artist": "The Stack Choir",
				"stream": preload("res://assets/audio/radio_slag_and_steam.wav"),
			},
			{
				"title": "Gatehouse Static",
				"artist": "The Stack Choir",
				"stream": preload("res://assets/audio/radio_gatehouse_static.wav"),
			},
			{
				"title": "Stack Light",
				"artist": "The Stack Choir",
				"stream": preload("res://assets/audio/radio_stack_light.wav"),
			},
		],
	},
}

var _player: AudioStreamPlayer = null
var _station_id := DEFAULT_STATION_ID
## Per-station track and resume position, written whenever the dial moves.
var _station_states: Dictionary = {}
var _track_index := 0
var _pending_track := 0
var _ident_playing := false
var _pending_position := 0.0
var _power := true
var _in_vehicle := false
var _resume_position := 0.0


func _ready() -> void:
	# Pausable so opening the pause menu, map, or job log silences the stereo
	# with the engine loops; NOTIFICATION_PAUSED arrives with the tree pause.
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_player = AudioStreamPlayer.new()
	_player.name = "StationStream"
	_player.bus = "Radio"
	_player.process_mode = Node.PROCESS_MODE_PAUSABLE
	_player.finished.connect(_on_stream_finished)
	add_child(_player)


func _notification(what: int) -> void:
	if _player == null:
		return
	if what == NOTIFICATION_PAUSED:
		_player.stream_paused = true
	elif what == NOTIFICATION_UNPAUSED:
		# Clear the pause even on foot: the stereo may have been paused while
		# the player was walking around, and a new car must not resume silent.
		_player.stream_paused = false
	elif what == NOTIFICATION_PREDELETE:
		_player.stop()


# --- Vehicle lifecycle -------------------------------------------------------

## The player has taken the wheel. Resumes the station if the radio is on;
## a car entered after exiting another one picks up mid-track.
func enter_vehicle() -> void:
	if _in_vehicle:
		return
	_in_vehicle = true
	if _power:
		_resume()


## The player has left the car. Stops the stream at its current position so a
## later car can continue, and drops a half-played ident instead of resuming it.
func exit_vehicle() -> void:
	if not _in_vehicle:
		return
	_in_vehicle = false
	_remember_station()
	_player.stop()


## Switches the stereo off or back on. Returns false outside a car, where the
## action has no meaning and the HUD hint does not advertise it.
func toggle() -> bool:
	if not _in_vehicle:
		return false
	_power = not _power
	if _power:
		_resume()
	else:
		_remember_station()
		_player.stop()
	power_changed.emit(_power)
	return true


## Tunes to the next station in the registry (or the previous one with a
## negative direction). Only meaningful while the radio is on in a car.
func cycle_station(direction := 1) -> bool:
	if not _in_vehicle or not _power or direction == 0 or STATION_ORDER.size() <= 1:
		return false
	var current := STATION_ORDER.find(_station_id)
	if current < 0:
		current = 0
	var step := 1 if direction > 0 else -1
	var next := posmod(current + step, STATION_ORDER.size())
	return set_station(STATION_ORDER[next])


## Tunes directly to a registered station. Saves the outgoing station's track
## and position, restores the incoming station's, and plays its ident before
## resuming that track. Returns false when the dial cannot move.
func set_station(station_id: String) -> bool:
	if (
		not _in_vehicle
		or not _power
		or not STATIONS.has(station_id)
		or station_id == _station_id
	):
		return false
	_remember_station()
	_station_id = station_id
	_load_station_state(station_id)
	_player.stop()
	station_changed.emit(_station_id)
	_play_ident(_track_index, _resume_position)
	return true


## Advances one track immediately, as the next-track control does. Only
## meaningful while the radio is on in a car.
func next_track() -> bool:
	if not _in_vehicle or not _power:
		return false
	var index := _pending_track if _ident_playing else (_track_index + 1) % track_count()
	_start_track(index)
	return true


# --- Playback ----------------------------------------------------------------

func _resume() -> void:
	if not _power or not _in_vehicle or _player.playing:
		return
	if _ident_playing:
		# Power cycled mid-ident: skip the rest of the tuning or station
		# imaging and start the track it was introducing.
		_start_track(_pending_track, _pending_position)
		return
	_start_track(_track_index, _resume_position)


func _start_track(index: int, position := 0.0) -> void:
	_track_index = wrapi(index, 0, track_count())
	_pending_track = _track_index
	_pending_position = 0.0
	_ident_playing = false
	_resume_position = 0.0
	_player.stream = _track_stream(_track_index)
	_player.stream_paused = false
	_player.play(maxf(position, 0.0))
	track_changed.emit(station_name(), track_title())


func _play_ident(next_track_index: int, next_position := 0.0) -> void:
	_pending_track = wrapi(next_track_index, 0, track_count())
	_pending_position = maxf(next_position, 0.0)
	_ident_playing = true
	_player.stream = _station()["ident"] as AudioStream
	_player.stream_paused = false
	_player.play()


func _on_stream_finished() -> void:
	if not _in_vehicle or not _power:
		return
	if _ident_playing:
		_start_track(_pending_track, _pending_position)
	else:
		_play_ident((_track_index + 1) % track_count())


## Saves where the song was before a stop. Idents are not resumed; the track
## they introduce is the one that plays next. A stereo already switched off
## keeps the position captured when it was muted instead of reading zero from
## the stopped player.
func _remember_position() -> void:
	if _ident_playing:
		_track_index = wrapi(_pending_track, 0, track_count())
		_resume_position = maxf(_pending_position, 0.0)
		_pending_track = _track_index
		_pending_position = 0.0
		_ident_playing = false
		return
	if _player.playing:
		_resume_position = _player.get_playback_position()


## Captures the live track and position under the current station id, so the
## dial can leave and come back to the same spot.
func _remember_station() -> void:
	_remember_position()
	_station_states[_station_id] = {
		"track_index": _track_index,
		"position": maxf(_resume_position, 0.0),
	}


func _load_station_state(station_id: String) -> void:
	var saved: Dictionary = _station_states.get(station_id, {})
	_track_index = wrapi(int(saved.get("track_index", 0)), 0, track_count())
	_pending_track = _track_index
	_pending_position = 0.0
	_resume_position = maxf(float(saved.get("position", 0.0)), 0.0)
	_ident_playing = false


# --- Station data ------------------------------------------------------------

func _station() -> Dictionary:
	return STATIONS[_station_id] as Dictionary


func _track_stream(index: int) -> AudioStream:
	var tracks := _station()["tracks"] as Array
	return tracks[wrapi(index, 0, tracks.size())]["stream"] as AudioStream


## Station ids in dial order.
func station_ids() -> Array[String]:
	return STATION_ORDER.duplicate()


## All audio belonging to the current station: the ident first, then tracks.
## Tests use this to verify every file carries samples.
func station_audio() -> Array[AudioStream]:
	var audio: Array[AudioStream] = [_station()["ident"] as AudioStream]
	for track in _station()["tracks"] as Array:
		audio.append(track["stream"] as AudioStream)
	return audio


## Every ident and track in the registry, for asset-audibility checks that run
## before the player has reached a car.
func all_station_audio() -> Array[AudioStream]:
	var audio: Array[AudioStream] = []
	for station_id in STATION_ORDER:
		var station: Dictionary = STATIONS[station_id] as Dictionary
		audio.append(station["ident"] as AudioStream)
		for track in station["tracks"] as Array:
			audio.append(track["stream"] as AudioStream)
	return audio


func station_count() -> int:
	return STATION_ORDER.size()


func station_id() -> String:
	return _station_id


func station_name() -> String:
	return str(_station()["name"])


func station_frequency() -> String:
	return str(_station()["frequency"])


func station_tagline() -> String:
	return str(_station()["tagline"])


func track_count() -> int:
	return (_station()["tracks"] as Array).size()


func track_index() -> int:
	return _track_index


func track_title_at(index: int) -> String:
	var tracks := _station()["tracks"] as Array
	if tracks.is_empty():
		return ""
	return str(tracks[wrapi(index, 0, tracks.size())]["title"])


func track_artist_at(index: int) -> String:
	var tracks := _station()["tracks"] as Array
	if tracks.is_empty():
		return ""
	return str(tracks[wrapi(index, 0, tracks.size())]["artist"])


func track_title() -> String:
	return track_title_at(_track_index)


func track_artist() -> String:
	return track_artist_at(_track_index)


func track_titles() -> Array[String]:
	var titles: Array[String] = []
	for index in track_count():
		titles.append(track_title_at(index))
	return titles


func ident_playing() -> bool:
	return _ident_playing


func power_on() -> bool:
	return _power


func in_vehicle() -> bool:
	return _in_vehicle


func is_playing() -> bool:
	return _player != null and _player.playing and not _player.stream_paused


func stream_bus() -> String:
	return _player.bus if _player != null else ""


func stream_position() -> float:
	return _player.get_playback_position() if _player != null else 0.0


func stream_paused() -> bool:
	return _player.stream_paused if _player != null else false


## Invokes the track/ident transition without waiting for the stream to end.
## Headless playback does not advance a real mixer clock, so acceptance tests
## drive the same handler the finished signal calls.
func finish_stream_for_test() -> void:
	if _player == null or not _in_vehicle or not _power:
		return
	_on_stream_finished()


## Clears car, power, and station state between acceptance cases without
## restarting the autoload. Leaves the stream stopped and the power switch on.
func reset_for_test() -> void:
	_station_id = DEFAULT_STATION_ID
	_station_states.clear()
	_in_vehicle = false
	_power = true
	_ident_playing = false
	_track_index = 0
	_pending_track = 0
	_resume_position = 0.0
	_pending_position = 0.0
	if _player != null:
		_player.stop()
		_player.stream_paused = false
